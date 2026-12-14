package net.eratiem.randogeddon.server.admin

import io.ktor.http.HttpStatusCode
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import net.eratiem.randogeddon.database.SlotPasswordStore
import net.eratiem.randogeddon.database.User
import net.eratiem.randogeddon.server.TrackerHarness
import net.eratiem.randogeddon.shared.CreateSessionRequest
import net.eratiem.randogeddon.shared.Creation
import net.eratiem.randogeddon.shared.CreationState
import net.eratiem.randogeddon.shared.GenerateResult
import net.eratiem.randogeddon.shared.GenerationStage
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.SeedUpload
import net.eratiem.randogeddon.shared.UploadedYaml
import net.eratiem.randogeddon.shared.WorldPlan
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

/** New sessions' creations on the real stores, with the gateway's answers held where the test says. */
class CreationTest {
  private lateinit var tracker: TrackerHarness

  @BeforeTest
  fun start() {
    tracker = TrackerHarness()
  }

  @AfterTest
  fun stop() {
    tracker.close()
  }

  /** A new session [id] of one slot, [player]'s. */
  private fun request(id: String, player: User) = CreateSessionRequest(
    id,
    listOf(UploadedYaml("${player.name}.yaml", "name: ${player.name}-HK\ngame: Hollow Knight\n")),
    listOf(WorldPlan("${player.name}-HK", userIds = listOf(player.id.toString()))),
  )

  /** [block] until it no longer throws (what a creation does after it ended, in the background), for 10 s at most. */
  private suspend fun <T> eventually(block: suspend () -> T): T = withTimeout(10.seconds) {
    var result = runCatching { block() }
    while (result.isFailure) {
      delay(50.milliseconds)
      result = runCatching { block() }
    }
    result.getOrThrow()
  }

  /** New session [id]'s creation once it ended, as [user] (its creator) sees it. */
  private suspend fun ended(id: String, user: User): Creation = withTimeout(30.seconds) {
    var creation = tracker.admin.creation(id, user)
    while (creation?.state == CreationState.RUNNING) {
      delay(50.milliseconds)
      creation = tracker.admin.creation(id, user)
    }
    creation!!
  }

  /** Why the form's check refuses [id]. */
  private suspend fun taken(id: String): Problem =
    assertFailsWith<SessionProblem> { tracker.admin.checkId(id) }.refusal.problem

  @Test
  fun `an ID is reserved from the creation's checks on, a second creation is refused, the first goes on`() = runBlocking<Unit> {
    val ann = tracker.user("Ann")
    val ben = tracker.user("Ben")
    val gateway = tracker.gateway
    gateway.listing.close()
    gateway.generating.close()
    withTimeout(60.seconds) {
      val first = async(Dispatchers.IO) { tracker.admin.create(request("brave-otter", ann), ann) }
      // Ann's creation is in its checks (the gateway lists the release's games), long before the session has the ID
      gateway.listing.reached.await()
      val second = assertFailsWith<SessionProblem> { tracker.admin.create(request("brave-otter", ben), ben) }
      assertEquals(HttpStatusCode.Conflict, second.status)
      assertEquals(Problem.ID_TAKEN, second.refusal.problem)
      // Ben's refusal leaves Ann's stage as it was
      assertEquals(GenerationStage.CHECKING, tracker.admin.generationProgress("brave-otter")?.stage)

      gateway.listing.open()
      assertEquals(CreationState.RUNNING, first.await().state)
      gateway.generating.reached.await()
      // While its seed generates: taken, for the form's check too
      assertEquals(Problem.ID_TAKEN, taken("brave-otter"))
      gateway.generating.open()
      val done = ended("brave-otter", ann)
      assertEquals(CreationState.DONE, done.state)
      assertEquals("seed-brave-otter", done.created?.seedName)
    }
    // The session has it now; Ann manages it, and it counts as hers
    assertEquals("seed-brave-otter", tracker.sessionStore.byId("brave-otter")?.seedName)
    val setup = tracker.setups.of("seed-brave-otter")!!
    assertEquals("manager", setup.roles[ann.id]?.role)
    assertEquals(ann.id, setup.createdBy)
    assertEquals(Problem.ID_TAKEN, taken("brave-otter"))
  }

  @Test
  fun `a seed that became another session meanwhile is refused, and that session stays as it is`() = runBlocking<Unit> {
    val ann = tracker.user("Ann", administrator = true)
    // The same uploaded seed twice (two tabs): both pass the upload's check before either is a session
    tracker.gateway.results["first-otter"] = GenerateResult(seedName = "same-seed")
    tracker.gateway.results["second-otter"] = GenerateResult(seedName = "same-seed")
    tracker.admin.create(request("first-otter", ann), ann)
    assertEquals(CreationState.DONE, ended("first-otter", ann).state)
    tracker.admin.create(request("second-otter", ann), ann)
    val second = ended("second-otter", ann)
    assertEquals(CreationState.FAILED, second.state)
    assertEquals(Problem.SEED_IN_USE, second.error?.code)
    assertEquals("same-seed", tracker.sessionStore.byId("first-otter")?.seedName)
    assertNull(tracker.sessionStore.byId("second-otter"))
    assertEquals(setOf(ann.id), tracker.setups.of("same-seed")!!.members.keys)
  }

  @Test
  fun `what the panel offers only Administrators the tracker refuses everyone else`() = runBlocking<Unit> {
    val ben = tracker.user("Ben")
    // A seed generated elsewhere, before the gateway sees it
    val seed = assertFailsWith<SessionProblem> { tracker.admin.takeSeed(SeedUpload("seed.zip", "UEs="), ben) }
    assertEquals(HttpStatusCode.Forbidden, seed.status)
    assertEquals(Problem.ONLY_ADMINISTRATORS_SEED, seed.refusal.problem)
    // A hosted Minecraft server Randogeddon runs itself (direct): in a new session, and its ID stays free
    val hosted = request("quiet-heron", ben).let { it.copy(worlds = it.worlds.map { w -> w.copy(hosted = true, direct = true) }) }
    val created = assertFailsWith<SessionProblem> { tracker.admin.create(hosted, ben) }
    assertEquals(HttpStatusCode.Forbidden, created.status)
    assertEquals(Problem.ONLY_ADMINISTRATORS, created.refusal.problem)
    tracker.admin.checkId("quiet-heron")
    // And switched on in a running one, which Ben manages
    tracker.admin.create(request("quiet-heron", ben), ben)
    assertEquals(CreationState.DONE, ended("quiet-heron", ben).state)
    val switched = assertFailsWith<SessionProblem> {
      tracker.admin.setDirect("quiet-heron", "Ben-HK", direct = true, administrator = false, actor = "Ben")
    }
    assertEquals(HttpStatusCode.Forbidden, switched.status)
    assertEquals(Problem.ONLY_ADMINISTRATORS, switched.refusal.problem)
  }

  @Test
  fun `a new session with locks has passwords for its worlds alone, no stray Locks row`() = runBlocking<Unit> {
    val ann = tracker.user("Ann")
    val request = CreateSessionRequest(
      "locked-otter",
      listOf(
        UploadedYaml("open.yaml", "name: Ann-HK\ngame: Hollow Knight\n"),
        UploadedYaml("locked.yaml", "name: Ann-Celeste\ngame: Celeste\n"),
      ),
      listOf(
        WorldPlan("Ann-HK", userIds = listOf(ann.id.toString())),
        WorldPlan("Ann-Celeste", userIds = listOf(ann.id.toString()), locked = true),
      ),
    )
    tracker.admin.create(request, ann)
    assertEquals(CreationState.DONE, ended("locked-otter", ann).state)
    // The lock slot's row comes with the seed's room.json (the tracker locks it then), World Locks' Locks never
    val passwords = SlotPasswordStore(tracker.db)
    assertEquals(setOf("Ann-HK", "Ann-Celeste"), passwords.passwords("seed-locked-otter").keys)
    assertEquals(setOf("Ann-Celeste"), passwords.locked("seed-locked-otter"))
  }

  @Test
  fun `a creation that failed leaves its ID free again`() = runBlocking<Unit> {
    val ben = tracker.user("Ben")
    tracker.gateway.results["quiet-heron"] = GenerateResult(log = listOf("Exception: no seed"))
    tracker.admin.create(request("quiet-heron", ben), ben)
    assertEquals(CreationState.FAILED, ended("quiet-heron", ben).state)
    eventually { tracker.admin.checkId("quiet-heron") }
    // And Ben may create it again
    tracker.gateway.results.remove("quiet-heron")
    tracker.admin.create(request("quiet-heron", ben), ben)
    assertEquals(CreationState.DONE, ended("quiet-heron", ben).state)
    assertEquals("seed-quiet-heron", tracker.sessionStore.byId("quiet-heron")?.seedName)
  }
}
