package net.eratiem.randogeddon.server.state

import io.ktor.http.HttpStatusCode
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import net.eratiem.randogeddon.server.admin.SessionProblem
import net.eratiem.randogeddon.server.config.blockedItemNames
import net.eratiem.randogeddon.server.config.blockedItemQuestion
import net.eratiem.randogeddon.server.config.blockedQuestion
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AvailableSlot
import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedCheck
import net.eratiem.randogeddon.shared.BlockedItem
import net.eratiem.randogeddon.shared.BlockedItemFound
import net.eratiem.randogeddon.shared.BlockedItemRequest
import net.eratiem.randogeddon.shared.BlockedItemStep
import net.eratiem.randogeddon.shared.BlockedNeed
import net.eratiem.randogeddon.shared.BlockedNote
import net.eratiem.randogeddon.shared.BlockedRequest
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.BlockedStep
import net.eratiem.randogeddon.shared.ItemFlags
import net.eratiem.randogeddon.shared.LocksFound
import net.eratiem.randogeddon.shared.Problem
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull

private fun json(text: String): JsonObject = ApiJson.parseToJsonElement(text).jsonObject

private fun item(item: Int, location: Int, player: Int, flags: Int = 0) =
  """{"item":$item,"location":$location,"player":$player,"flags":$flags,"class":"NetworkItem"}"""

/**
 * A session for what blocks a check: Alice-HK (slot 1) and Bob-Lantern (2) play, Carol (3) is locked, Locks (4) is the
 * World Locks slot holding Carol's key. Alice checked Chest A and received a Sword (useful, flags 2) from Bob's Chest A
 * besides her starting Lamp; Carol's Chest A holds Alice's Rope (a progression item, from scouting it). The game's
 * items have an arrow too, named in small letters.
 */
internal fun blockedSession(): SessionState {
  val slotInfo = """{"1":{"name":"Alice-HK","game":"APQuest","type":1},
                     "2":{"name":"Bob-Lantern","game":"APQuest","type":1},
                     "3":{"name":"Carol","game":"APQuest","type":1},
                     "4":{"name":"Locks","game":"World Locks","type":1}}"""
  fun connected(slot: Int, checked: List<Int>, missing: List<Int>) = json(
    """{"cmd":"Connected","team":0,"slot":$slot,"players":[],"slot_info":$slotInfo,
       "checked_locations":$checked,"missing_locations":$missing}"""
  )
  return SessionState { 0L }.apply {
    onRoomInfo(
      json(
        """{"cmd":"RoomInfo","seed_name":"1234","games":["APQuest","World Locks"],
           "version":{"major":0,"minor":6,"build":8,"class":"Version"},
           "generator_version":{"major":0,"minor":6,"build":8,"class":"Version"},"hint_cost":10,"permissions":{}}"""
      ),
    )
    onConnected(1, connected(1, listOf(10), listOf(11, 12)))
    onConnected(2, connected(2, listOf(), listOf(10, 11, 12)))
    onConnected(3, connected(3, listOf(), listOf(10, 11, 12)))
    onConnected(4, connected(4, listOf(), listOf()))
    onDataPackage(json(
      """{"data":{"games":{"APQuest":{"item_name_to_id":{"Sword":100,"Lamp":101,"Rope":102,"arrow":103},
           "location_name_to_id":{"Chest A":10,"Chest B":11,"Boss":12}},
           "World Locks":{"item_name_to_id":{"World Key 1":7400000},"location_name_to_id":{}}}}}"""
    ))
    onSetReply("_read_slot_data_4", ApiJson.parseToJsonElement("""{"locks":{"World Key 1":"Carol"}}"""))
    onReceivedItems(1, json("""{"index":0,"items":[${item(101, -2, 0)},${item(100, 10, 2, 2)}]}"""))
    onLocationInfo(3, json("""{"cmd":"LocationInfo","locations":[${item(102, 10, 1, 1)}]}"""))
  }
}

/**
 * The logic's answer about Alice-HK's Boss: it needs her Rope, which lies in Carol's Chest A; that check needs the key
 * to Carol (the Locks slot's), which lies in Alice-HK's Chest B, reachable now.
 */
internal val blockedAnswer = BlockedCheck(
  1, 12, BlockedState.BLOCKED, BlockedBy.ANY,
  needs = listOf(
    BlockedItem(
      102, 1,
      at = listOf(
        BlockedCheck(
          3, 10, BlockedState.BLOCKED, BlockedBy.ANY,
          needs = listOf(BlockedItem(7400000, 4, at = listOf(BlockedCheck(1, 11, BlockedState.REACHABLE)), copies = 1)),
        ),
      ),
      copies = 1,
    ),
  ),
)

/**
 * The logic's answer about where Alice-HK's Rope lies: the seed has two copies for her, one still to come, in Carol's
 * Chest A, which needs the key to Carol, in Alice-HK's Chest B (reachable now).
 */
internal val blockedItemFound = BlockedItemFound(blockedAnswer.needs.single(), placed = 2)

/** What blocks a check, as the tracker asks the logic and names its answer. */
class BlockedStepTest {
  @Test
  fun `the logic is asked about every slot but the lock slot, without the starting inventory, with the keys found`() {
    val s = blockedSession()
    val slots = listOf(AvailableSlot(1, listOf(100), listOf(10)), AvailableSlot(2, emptyList(), emptyList()), AvailableSlot(3, emptyList(), emptyList()))
    assertEquals(slots, s.logicSlots())
    // Whether they changed or not: the available checks' question asks only the changed ones
    assertEquals(BlockedRequest(slots, 1, 12, locks = LocksFound(4, emptyList())), s.blockedQuestion(1, "Boss"))
    assertEquals(11L, s.locationId(1, "Chest B"))
    // A checked one is still one of the slot's
    assertEquals(10L, s.locationId(1, "Chest A"))
    assertNull(s.locationId(1, "Attic"))
    assertNull(s.locationId(9, "Boss"))
    // Several at once, by the slot's name: checked or not, a name it has none of left out
    assertEquals(mapOf("Chest B" to 11L, "Chest A" to 10L), s.locationIds("Alice-HK", listOf("Chest B", "Chest A", "Attic")))
    assertEquals(emptyMap(), s.locationIds("Nobody", listOf("Boss")))
  }

  @Test
  fun `no such slot, a lock slot or no such check is a 404`() {
    val s = blockedSession()
    for (slot in listOf(9, 4)) {
      val e = assertFailsWith<SessionProblem> { s.blockedQuestion(slot, "Boss") }
      assertEquals(HttpStatusCode.NotFound to Problem.NO_SLOT, e.status to e.refusal.problem)
    }
    val e = assertFailsWith<SessionProblem> { s.blockedQuestion(1, "Attic") }
    assertEquals(HttpStatusCode.NotFound to Problem.NOT_A_LOCATION, e.status to e.refusal.problem)
    assertEquals(mapOf("value" to "Attic", "slot" to "Alice-HK"), e.refusal.args)
  }

  @Test
  fun `the answer by names, the checks' names only where asked for, a key by the world it opens`() {
    val s = blockedSession()
    val key = BlockedStep(1, "Alice-HK", "APQuest", null, BlockedState.REACHABLE)
    val carol = BlockedStep(
      3, "Carol", "APQuest", null, BlockedState.BLOCKED, BlockedBy.ANY,
      // The lock slot named as the dashboard names it; flags not at hand: 0
      needs = listOf(BlockedNeed("Key to Carol", 0, "Locks", listOf(key), 1)),
    )
    val expected = BlockedStep(
      1, "Alice-HK", "APQuest", "Boss", BlockedState.BLOCKED, BlockedBy.ANY,
      // The rope's flags from scouting Carol's Chest A
      needs = listOf(BlockedNeed("Rope", ItemFlags.PROGRESSION, "Alice-HK", listOf(carol), 1)),
    )
    assertEquals(expected, s.blockedStep(blockedAnswer, checks = false))
    // With the checks' names: every check along the chain
    val named = s.blockedStep(blockedAnswer, checks = true)
    val carolNamed = named.needs.single().at.single()
    assertEquals("Chest A", carolNamed.location)
    assertEquals("Chest B", carolNamed.needs.single().at.single().location)
    assertEquals(expected.location, named.location)
  }

  @Test
  fun `a check's number and a check that stands again are passed on, the one again named as any other`() {
    val s = blockedSession()
    // Carol's Chest A holds the rope and is reached again through the key: worked out once, then standing again
    val carol = BlockedCheck(
      3, 10, BlockedState.BLOCKED, BlockedBy.ANY,
      needs = listOf(BlockedItem(7400000, 4, at = listOf(BlockedCheck(1, 11, BlockedState.REACHABLE, ref = 3)), copies = 1)),
      ref = 2,
    )
    val answer = BlockedCheck(
      1, 12, BlockedState.BLOCKED, BlockedBy.ALL,
      needs = listOf(
        BlockedItem(102, 1, at = listOf(carol), copies = 1),
        BlockedItem(100, 1, at = listOf(BlockedCheck(3, 10, BlockedState.BLOCKED, ref = 2, again = true)), copies = 1),
      ),
      ref = 1,
    )
    val plain = s.blockedStep(answer, checks = false)
    assertEquals(1 to false, plain.ref to plain.again)
    val first = plain.needs[0].at.single()
    assertEquals(2 to false, first.ref to first.again)
    assertEquals(3, first.needs.single().at.single().ref)
    val again = plain.needs[1].at.single()
    assertEquals(BlockedStep(3, "Carol", "APQuest", null, BlockedState.BLOCKED, ref = 2, again = true), again)
    // With the checks' names: the one standing again named too
    val named = s.blockedStep(answer, checks = true)
    assertEquals("Chest A" to true, named.needs[1].at.single().location to named.needs[1].at.single().again)
    // A check not worked out has no number
    val depth = s.blockedStep(BlockedCheck(2, 11, BlockedState.UNKNOWN, note = BlockedNote.DEPTH), checks = false)
    assertEquals(null to false, depth.ref to depth.again)
  }

  @Test
  fun `a question resolved fully says so, for a check and for an item`() {
    val s = blockedSession()
    assertEquals(s.blockedQuestion(1, "Boss").copy(full = true), s.blockedQuestion(1, "Boss", full = true))
    assertEquals(false, s.blockedQuestion(1, "Boss").full)
    assertEquals(s.blockedItemQuestion(1, "Rope").copy(full = true), s.blockedItemQuestion(1, "Rope", full = true))
    assertEquals(false, s.blockedItemQuestion(1, "Rope").full)
  }

  @Test
  fun `an item's flags come from a copy received where one is`() {
    val s = blockedSession()
    val sword = BlockedCheck(
      2, 11, BlockedState.BLOCKED, BlockedBy.ANY,
      needs = listOf(BlockedItem(100, 1, at = listOf(BlockedCheck(3, 11, BlockedState.REACHABLE)), copies = 1)),
    )
    val step = s.blockedStep(sword, checks = false)
    assertEquals("Bob-Lantern" to "Chest B", step.slotName to step.location)
    assertEquals(BlockedNeed("Sword", 2, "Alice-HK", listOf(BlockedStep(3, "Carol", "APQuest", null, BlockedState.REACHABLE)), 1), step.needs.single())
  }

  @Test
  fun `the question about an item has its ID in the slot's game, with every slot and the keys found`() {
    val s = blockedSession()
    val slots = s.logicSlots()
    assertEquals(BlockedItemRequest(slots, 1, 102, locks = LocksFound(4, emptyList())), s.blockedItemQuestion(1, "Rope"))
    assertEquals(103L, s.itemId(2, "arrow"))
    assertNull(s.itemId(1, "rope"))
    assertNull(s.itemId(9, "Rope"))
  }

  @Test
  fun `no such slot, a lock slot or no such item is a 404 for an item's question`() {
    val s = blockedSession()
    for (slot in listOf(9, 4)) {
      val e = assertFailsWith<SessionProblem> { s.blockedItemQuestion(slot, "World Key 1") }
      assertEquals(HttpStatusCode.NotFound to Problem.NO_SLOT, e.status to e.refusal.problem)
      val names = assertFailsWith<SessionProblem> { s.blockedItemNames(slot) }
      assertEquals(HttpStatusCode.NotFound to Problem.NO_SLOT, names.status to names.refusal.problem)
    }
    // Names are matched as they are written; another game's item isn't the slot's
    for (item in listOf("rope", "World Key 1", "")) {
      val e = assertFailsWith<SessionProblem> { s.blockedItemQuestion(1, item) }
      assertEquals(HttpStatusCode.NotFound to Problem.NOT_AN_ITEM, e.status to e.refusal.problem)
      assertEquals(mapOf("value" to item, "slot" to "Alice-HK"), e.refusal.args)
    }
  }

  @Test
  fun `a slot's items' names are its game's, each once, sorted without regard to case`() {
    val s = blockedSession()
    assertEquals(listOf("arrow", "Lamp", "Rope", "Sword"), s.blockedItemNames(1).items)
    assertEquals(s.blockedItemNames(1), s.blockedItemNames(3))
  }

  @Test
  fun `where an item lies by names, the checks' names only where asked for`() {
    val s = blockedSession()
    val key = BlockedStep(1, "Alice-HK", "APQuest", null, BlockedState.REACHABLE)
    val carol = BlockedStep(
      3, "Carol", "APQuest", null, BlockedState.BLOCKED, BlockedBy.ANY,
      needs = listOf(BlockedNeed("Key to Carol", 0, "Locks", listOf(key), 1)),
    )
    // The rope's flags from scouting Carol's Chest A, as in a check's chain; no check named without the tick
    val expected = BlockedItemStep(1, "Alice-HK", "APQuest", BlockedNeed("Rope", ItemFlags.PROGRESSION, "Alice-HK", listOf(carol), 1), 2)
    assertEquals(expected, s.blockedItemStep(1, blockedItemFound, checks = false))
    val named = s.blockedItemStep(1, blockedItemFound, checks = true)
    val carolNamed = named.need.at.single()
    assertEquals("Chest A", carolNamed.location)
    assertEquals("Chest B", carolNamed.needs.single().at.single().location)
    assertEquals(expected.copy(need = expected.need.copy(at = emptyList())), named.copy(need = named.need.copy(at = emptyList())))
  }
}
