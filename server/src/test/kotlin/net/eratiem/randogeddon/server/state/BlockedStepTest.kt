package net.eratiem.randogeddon.server.state

import io.ktor.http.HttpStatusCode
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import net.eratiem.randogeddon.server.admin.SessionProblem
import net.eratiem.randogeddon.server.config.blockedQuestion
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AvailableSlot
import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedCheck
import net.eratiem.randogeddon.shared.BlockedItem
import net.eratiem.randogeddon.shared.BlockedNeed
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
 * besides her starting Lamp; Carol's Chest A holds Alice's Rope (a progression item, from scouting it).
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
      """{"data":{"games":{"APQuest":{"item_name_to_id":{"Sword":100,"Lamp":101,"Rope":102},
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
}
