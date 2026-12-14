package net.eratiem.randogeddon.server.admin

import net.eratiem.randogeddon.server.config.english
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.server.session.PlayerYamls
import net.eratiem.randogeddon.server.session.Room
import net.eratiem.randogeddon.server.session.RoomSlot
import net.eratiem.randogeddon.server.state.LOCKAGEDDON_GAME
import net.eratiem.randogeddon.server.state.WORLD_LOCKS_GAME
import io.ktor.http.HttpStatusCode
import net.eratiem.randogeddon.shared.GenerateResult
import net.eratiem.randogeddon.shared.Suspect
import net.eratiem.randogeddon.shared.KeyRange
import net.eratiem.randogeddon.shared.SessionOptions
import net.eratiem.randogeddon.shared.WorldPlan
import net.eratiem.randogeddon.shared.YamlWorld
import net.eratiem.randogeddon.database.SessionSetup
import java.time.Instant
import kotlin.random.Random
import kotlin.uuid.Uuid
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue

class SessionAdminTest {
  private val slots = listOf("Alice-HK", "Alice-Celeste", "Bob-Timespinner", "Bob-Yacht", "Team-RoR2")

  @Test
  fun `random locks leave exactly the asked number open`() {
    repeat(50) { seed ->
      val locked = pickLocked(slots, 2, Random(seed))
      assertEquals(3, locked.size)
      assertTrue(slots.containsAll(locked))
      // In the order of the slots
      assertEquals(slots.filter { it in locked }, locked)
    }
    // Every slot gets locked now and then
    val ever = (0 until 200).flatMap { pickLocked(slots, 1, Random(it)) }.toSet()
    assertEquals(slots.toSet(), ever)
  }

  @Test
  fun `at least one slot starts open, and at least one is locked`() {
    assertFailsWith<SessionProblem> { pickLocked(slots, 0, Random(1)) }
    assertFailsWith<SessionProblem> { pickLocked(slots, 5, Random(1)) }
    assertEquals(4, pickLocked(slots, 1, Random(1)).size)
    // A single slot can't be locked at all
    assertFailsWith<SessionProblem> { pickLocked(listOf("Solo"), 1, Random(1)) }
  }

  @Test
  fun `mixed locks keep the fixed slots, and pick among the random ones`() {
    val plans = listOf(
      WorldPlan("Open"), WorldPlan("Locked", locked = true),
      WorldPlan("R1", random = true), WorldPlan("R2", random = true), WorldPlan("R3", random = true),
    )
    // At least 2 open in all: 2 to 4 (the bar's most is "Open" and all three random ones), picked at random
    val counts = (0 until 100).map { seed ->
      val locked = pickMixed(plans, 2, Random(seed))
      assertTrue("Open" !in locked && "Locked" in locked, locked.toString())
      5 - locked.size
    }.toSet()
    assertEquals(setOf(2, 3, 4), counts)
    // At the bar's end it is exact
    assertEquals(listOf("Locked"), pickMixed(plans, 4, Random(1)))
    assertTrue((0 until 20).all { "Locked" in pickMixed(plans, 1, Random(it)) })
    // Fewer than the sure ones, or more than can be open
    assertFailsWith<SessionProblem> { pickMixed(plans, 0, Random(1)) }
    assertFailsWith<SessionProblem> { pickMixed(plans, 5, Random(1)) }
    // Nothing open for sure: still one at least
    val chance = listOf(WorldPlan("L", locked = true), WorldPlan("R", random = true))
    assertFailsWith<SessionProblem> { pickMixed(chance, 0, Random(1)) }
    assertEquals(listOf("L"), pickMixed(chance, 1, Random(1)))
  }

  @Test
  fun `a failure names the suspects before the log`() {
    val refusal = failure(
      GenerateResult(
        log = listOf("KeyError: 'Dash'"),
        suspects = listOf(Suspect("Celeste", "named in the error", "celeste.apworld", "0.6.7")),
      )
    )
    assertEquals(Problem.GENERATION_SUSPECTS, refusal.problem)
    assertEquals("• Celeste (celeste.apworld, Archipelago 0.6.7): named in the error", refusal.args["suspects"])
    assertEquals("KeyError: 'Dash'", refusal.detail)
    val message = refusal.english()
    assertTrue(message.startsWith("Generation failed, possibly because of:\n• Celeste"), message)
    assertTrue(message.endsWith("Generate.py said:\nKeyError: 'Dash'"), message)
    assertEquals(Problem.GENERATION_FAILED, failure(GenerateResult(log = listOf("boom"))).problem)
    // Stopped for its time: that is the reason, not a game
    val stopped = failure(GenerateResult(log = listOf("Current fill step (Progression) at 4000/5086 items placed."), stoppedAfterMinutes = 60))
    assertEquals(Problem.GENERATION_TOO_LONG, stopped.problem)
    assertTrue(stopped.english().startsWith("Generating took longer than 60 minutes and was stopped"), stopped.english())
  }

  @Test
  fun `World Locks' refusals are said in plain words, before the suspects`() {
    val suspects = listOf(Suspect("World Locks", "named in the error", null, null))
    val fillers = failure(
      GenerateResult(
        log = listOf("Traceback (most recent call last):", "Options.OptionError: Not enough filler items in the " +
          "multiworld to make room for 3 world keys"),
        suspects = suspects,
      )
    )
    assertEquals(Problem.GENERATION_LOCK_FILLERS, fillers.problem)
    assertTrue(fillers.english().startsWith("Generation failed: the other worlds have too few filler items"), fillers.english())
    assertTrue(fillers.detail!!.endsWith("3 world keys"), fillers.detail)
    val allLocked = failure(GenerateResult(log = listOf("Options.OptionError: Locks: no world would stay open"), suspects = suspects))
    assertEquals(Problem.GENERATION_ALL_LOCKED, allLocked.problem)
    assertEquals(Problem.GENERATION_ALL_LOCKED, worldLocksRefusal(listOf("OptionError: at least one world must stay open")))
    // Other failures as before
    assertEquals(null, worldLocksRefusal(listOf("Game appears as unbeatable. Aborting.", "No more spots to place")))
  }

  private val ann = Uuid.random()
  private val ben = Uuid.random()

  /** Ann and Ben play together, Ben alone; Team is open to all, Hollow hosted elsewhere, Dig hosted here. */
  private val setup = SessionSetup(
    "seed", "0.6.8", "{}", Instant.EPOCH,
    worlds = mapOf("Pair" to listOf("Ann", "Ben"), "Ben-HK" to listOf("Ben"), "Hollow" to listOf("Ben"), "Dig" to listOf("Ben")),
    members = mapOf(ann to "Ann", ben to "Ben"),
    hosted = setOf("Hollow", "Dig", "Open-Hollow"),
    direct = setOf("Dig"),
    open = setOf("Team", "Open-Hollow"),
  )

  @Test
  fun `whoever is left without a slot loses the open slots' passwords too`() {
    // Ann loses her last slot: Team gets a new password, the hosted open slot whose server runs elsewhere has none
    assertEquals(setOf("Team"), openSlotsToRenew(setup, "Pair", setOf("Ben"), open = false, hosted = false, direct = false))
    // Ben still plays others; nobody loses anything when a slot gets more players
    assertEquals(emptySet(), openSlotsToRenew(setup, "Ben-HK", emptySet(), open = false, hosted = false, direct = false))
    assertEquals(emptySet(), openSlotsToRenew(setup, "Ben-HK", setOf("Ben", "Ann"), open = false, hosted = false, direct = false))
    // The slot becomes open to all, and Ann has no other one: it is among the open ones renewed
    assertEquals(setOf("Team", "Pair"), openSlotsToRenew(setup, "Pair", emptySet(), open = true, hosted = false, direct = false))
  }

  @Test
  fun `an account kept out or deleted renews only the slots nobody else plays`() {
    // Ben's own (Dig's server runs here, its tunnel comes from the password); Pair is Ann's too, Hollow's server elsewhere
    assertEquals(setOf("Ben-HK", "Dig"), slotsOnlyOf(setup, ben))
    assertEquals(emptySet(), slotsOnlyOf(setup, ann))
    assertEquals(emptySet(), slotsOnlyOf(setup, Uuid.random()))
    // With Ann's account gone, the open slot is Ben's alone
    assertEquals(setOf("Ben-HK", "Dig", "Team"), slotsOnlyOf(setup.copy(deleted = setOf(ann)), ben))
  }

  @Test
  fun `games the release lacks, each of a weighted game on its own`() {
    val worlds = listOf(
      YamlWorld("a.yaml", "Alice-HK", "Hollow Knight"),
      YamlWorld("b.yaml", "Bob", "Celeste / Hollow Knight"),
      YamlWorld("c.yaml", "Carol", "Celeste"),
    )
    assertEquals(listOf("Celeste"), PlayerYamls.missingGames(worlds, setOf("Hollow Knight", "Timespinner")))
    assertEquals(emptyList(), PlayerYamls.missingGames(worlds, setOf("Hollow Knight", "Celeste")))
  }

  private fun plans(vararg plan: WorldPlan) = plan.associateBy { it.name }

  @Test
  fun `the number of open slots picked by chance stays in the bar's range`() {
    // Nothing locked for sure, one open for sure, three left to chance: the bar is 0..2 of them, 1..3 open in all
    val withSure = listOf(WorldPlan("Open"), WorldPlan("R1", random = true), WorldPlan("R2", random = true), WorldPlan("R3", random = true))
    val counts = (0 until 300).map { seed -> withSure.size - pickMixed(withSure, 1, Random(seed), byChance = true).size }.toSet()
    assertEquals(setOf(1, 2, 3), counts)
    // Nothing open for sure: at least one of the random ones, and not all of them
    val none = listOf(WorldPlan("R1", random = true), WorldPlan("R2", random = true), WorldPlan("R3", random = true))
    assertEquals(setOf(1, 2), (0 until 300).map { 3 - pickMixed(none, 1, Random(it), byChance = true).size }.toSet())
    // With a slot locked for sure (a SyncLock's too) all of them may start open
    assertEquals(
      setOf(1, 2, 3),
      (0 until 300).map { 3 - pickMixed(none, 1, Random(it), byChance = true, lockedElsewhere = 2).size }.toSet(),
    )
    // A lone random slot with nothing to lock: no way
    assertFailsWith<SessionProblem> { pickMixed(listOf(WorldPlan("R", random = true)), 1, Random(1), byChance = true) }
  }

  @Test
  fun `SyncLocks are locked slots left out of the picking, the keys are the form's`() {
    val plan = planLocks(
      plans(
        WorldPlan("Open"), WorldPlan("Locked", locked = true), WorldPlan("A", syncLock = 1), WorldPlan("B", syncLock = 1, keys = KeyRange(2, 3)),
        WorldPlan("C", syncLock = 2), WorldPlan("D", syncLock = 2, keys = KeyRange(1, 2)), WorldPlan("E", syncLock = 2, keys = KeyRange(4)),
      ),
      SessionOptions(keysMin = 1, keysMax = 2), Random(1),
    )
    assertEquals(listOf("Locked"), plan.locked)
    assertEquals(listOf(listOf("A", "B"), listOf("C", "D", "E")), plan.syncGroups)
    assertEquals(KeyRange(1, 2), plan.keys)
    // A SyncLock's first slot with keys of its own names it; a plain locked slot without any has none
    assertEquals(mapOf("B" to KeyRange(2, 3), "D" to KeyRange(1, 2)), plan.keysPerSlot)
  }

  @Test
  fun `the locks of a session without any are empty, and the form's mistakes are refused`() {
    assertEquals(LockPlan(), planLocks(plans(WorldPlan("A"), WorldPlan("B")), SessionOptions(), Random(1)))
    fun refused(options: SessionOptions, vararg plan: WorldPlan): Problem? =
      assertFailsWith<SessionProblem> { planLocks(plans(*plan), options, Random(1)) }.refusal.problem
    // A SyncLock with a single slot
    assertEquals(Problem.SYNC_LOCK_ALONE, refused(SessionOptions(), WorldPlan("A"), WorldPlan("B", syncLock = 3)))
    // Everything locked
    assertEquals(Problem.ONE_OPEN, refused(SessionOptions(), WorldPlan("A", syncLock = 1), WorldPlan("B", syncLock = 1)))
    // Keys out of range
    assertEquals(Problem.KEYS_RANGE, refused(SessionOptions(keysMin = 3, keysMax = 2), WorldPlan("A"), WorldPlan("B", locked = true)))
    assertEquals(
      Problem.KEYS_RANGE, refused(SessionOptions(), WorldPlan("A"), WorldPlan("B", locked = true, keys = KeyRange(1, 17))),
    )
    // Balancing and accessibility the form doesn't offer
    assertEquals(Problem.NOT_POSSIBLE, refused(SessionOptions(locksProgressionBalancing = 100), WorldPlan("A"), WorldPlan("B", locked = true)))
    assertEquals(Problem.NOT_POSSIBLE, refused(SessionOptions(locksAccessibility = "items"), WorldPlan("A"), WorldPlan("B", locked = true)))
  }

  @Test
  fun `the lock slot of either game can't be given to anyone, opened to all or hosted`() {
    val room = Room(
      "1234",
      listOf(
        RoomSlot(1, "Alice-HK", "Hollow Knight", 1), RoomSlot(2, "Lockageddon", LOCKAGEDDON_GAME, 1),
        RoomSlot(3, "Locks", WORLD_LOCKS_GAME, 1),
      ),
    )
    requireGivable(room, "Alice-HK")
    for (slot in listOf("Lockageddon", "Locks")) {
      val refused = assertFailsWith<SessionProblem> { requireGivable(room, slot) }
      assertEquals(HttpStatusCode.BadRequest to Problem.NOT_POSSIBLE, refused.status to refused.refusal.problem)
    }
    // No such slot, or no room.json yet: as before
    for (none in listOf(room, null)) {
      val missing = assertFailsWith<SessionProblem> { requireGivable(none, "Carol-Celeste") }
      assertEquals(HttpStatusCode.NotFound to Problem.NOT_POSSIBLE, missing.status to missing.refusal.problem)
    }
  }
}
