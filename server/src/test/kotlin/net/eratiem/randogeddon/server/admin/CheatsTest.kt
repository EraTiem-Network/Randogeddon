package net.eratiem.randogeddon.server.admin

import kotlinx.coroutines.runBlocking
import net.eratiem.randogeddon.database.DatabaseConfig
import net.eratiem.randogeddon.server.config.TrackerConfig
import net.eratiem.randogeddon.shared.CheatAction
import net.eratiem.randogeddon.shared.CheatRequest
import net.eratiem.randogeddon.shared.HintDetail
import net.eratiem.randogeddon.shared.HintPick
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.server.session.Placement
import net.eratiem.randogeddon.server.state.keyHintLine
import net.eratiem.randogeddon.server.state.slotHintLine
import java.nio.file.Path
import kotlin.random.Random
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class CheatsTest {
  @Test
  fun `names go to the console in double quotes, with quotes and backslashes escaped`() {
    assertEquals("\"Mantis Claw\"", consoleWord("Mantis Claw"))
    assertEquals("\"Queen's Gardens\"", consoleWord("Queen's Gardens"))
    assertEquals("\"A \\\"B\\\" C\"", consoleWord("A \"B\" C"))
    assertEquals("\"back\\\\slash\"", consoleWord("back\\slash"))
  }

  @Test
  fun `no control character reaches the console`() {
    // A line break would start a command of its own
    assertEquals("\"Mantis Claw/release Bob\"", consoleWord("Mantis Claw\n/release Bob"))
    assertEquals("/release Bob-Yacht/collect Ann", cheatCommand(CheatAction.RELEASE, "Bob-Yacht\r\n/collect Ann", null))
    val client = GameServerClient(
      TrackerConfig(
        0, "Randogeddon", Path.of("."), Path.of("."), Path.of("."), "{id}.randogeddon.eratiem.net:443", "localhost",
        DatabaseConfig("", "", ""), "http://localhost:1", "",
      ),
    )
    // Refused before the gateway is asked (there is none here)
    val refused = assertFailsWith<SessionProblem> { runBlocking { client.command("brave-otter", "/send \"A\" \"B\"\n/release C") } }
    assertEquals(Problem.COMMAND_CONTROL, refused.refusal.problem)
  }

  @Test
  fun `each cheat is its server command`() {
    assertEquals("/send \"Alice-HK\" \"Mantis Claw\"", cheatCommand(CheatAction.ITEM, "Alice-HK", "Mantis Claw"))
    assertEquals("/send_location \"Team-RoR2\" \"Titanic Plains: Chest 1\"",
      cheatCommand(CheatAction.LOCATION, "Team-RoR2", "Titanic Plains: Chest 1"))
    // These two take the rest of the line as the name, quotes included
    assertEquals("/release Bob's Yacht", cheatCommand(CheatAction.RELEASE, "Bob's Yacht", null))
    assertEquals("/collect Bob-Yacht", cheatCommand(CheatAction.COLLECT, "Bob-Yacht", null))
    assertEquals("/hint \"Alice-HK\" \"Mantis Claw\"", cheatCommand(CheatAction.HINT, "Alice-HK", "Mantis Claw"))
    assertEquals("/hint_location \"Alice-HK\" \"King's Pass\"", cheatCommand(CheatAction.HINT_LOCATION, "Alice-HK", "King's Pass"))
    // A locked slot: its key's location in the world it is in, checked (Unlock) or hinted
    assertEquals("/send_location \"Bob\" \"Chest B\"", cheatCommand(CheatAction.UNLOCK, "Bob", "Chest B"))
    assertEquals("/hint_location \"Bob\" \"Chest B\"", cheatCommand(CheatAction.KEY_HINT, "Bob", "Chest B"))
    assertEquals("/send_location \"Bob\" \"Chest B\"", cheatCommand(CheatAction.KEY_LOCATION, "Bob", "Chest B"))
  }

  @Test
  fun `a hint names one copy that is neither checked nor hinted`() {
    val placed = listOf(
      Placement("Crossroads", "Alice-HK", "Progressive Sword", "Bob-LttP"),
      Placement("Tower", "Bob-LttP", "Progressive Sword", "Bob-LttP"),
      Placement("Lake", "Carol-SM", "Progressive Sword", "Bob-LttP"),
      Placement("Cave", "Carol-SM", "Progressive Sword", "Dave-OoT"),
      Placement("Shop", "Alice-HK", "Bombs", "Bob-LttP"),
    )
    val checked = mapOf("Alice-HK" to setOf("Crossroads"))
    val hinted = mapOf("Bob-LttP" to setOf("Tower"))
    // Only Lake is left: Crossroads is checked, Tower hinted, Cave is another slot's sword
    repeat(20) { n ->
      assertEquals(placed[2], pickHint(placed, "Bob-LttP", "Progressive Sword", checked, hinted, Random(n)))
    }
    assertNull(pickHint(placed, "Bob-LttP", "Progressive Sword", checked, hinted + ("Carol-SM" to setOf("Lake")), Random(1)))
    assertNull(pickHint(placed, "Bob-LttP", "Mantis Claw", checked, hinted, Random(1)))
    // Both copies are picked now and then, never another one
    val free = (0 until 50).map { pickHint(placed, "Bob-LttP", "Progressive Sword", emptyMap(), emptyMap(), Random(it))!!.location }.toSet()
    assertEquals(setOf("Crossroads", "Tower", "Lake"), free)
    // The items a hint can still name
    assertEquals(listOf("Progressive Sword", "Bombs"), unhinted(placed, "Bob-LttP", checked, hinted).map { it.item }.distinct())
  }

  @Test
  fun `a hint never names an event of the spoiler log, only a real item at a real location`() {
    val placed = listOf(
      // Hollow Knight's rooms and transitions: events, placed at themselves
      Placement("Abyss_01", "Alice-HK", "Abyss_01", "Alice-HK"),
      Placement("Abyss_01[left1]", "Alice-HK", "Abyss_01[left1]", "Alice-HK"),
      Placement("Crossroads", "Alice-HK", "Mantis Claw", "Alice-HK"),
      Placement("Tower", "Bob-LttP", "Mantis Claw", "Alice-HK"),
      Placement("Lake", "Bob-LttP", "Abyss_Shriek", "Alice-HK"),
      // A real item at an event's location, and one at a location its world doesn't have
      Placement("Abyss_01[right1]", "Alice-HK", "Abyss_Shriek", "Alice-HK"),
      Placement("Nowhere", "Carol-WL", "Mantis Claw", "Alice-HK"),
      Placement("Cave", "Bob-LttP", "Bombs", "Bob-LttP"),
    )
    val items = listOf("Abyss_Shriek", "Mantis Claw")
    val locations = mapOf("Alice-HK" to setOf("Crossroads", "Abyss_Shriek"), "Bob-LttP" to setOf("Tower", "Lake", "Cave"))
    val mine = hintable(placed, "Alice-HK", items, locations)
    assertEquals(listOf(placed[2], placed[3], placed[4]), mine)
    // The items offered: each one a hint takes, by chance or as the next, with its location or by its slot alone
    val offered = unhinted(mine, "Alice-HK", emptyMap(), emptyMap()).map { it.item }.distinct()
    assertEquals(listOf("Mantis Claw", "Abyss_Shriek"), offered)
    for (item in offered) {
      repeat(20) { n -> assertTrue(pickHint(mine, "Alice-HK", item, emptyMap(), emptyMap(), Random(n))!!.location in locations.values.flatten()) }
      assertTrue(pickHint(mine, "Alice-HK", item, emptyMap(), emptyMap(), Random(1), HintPick.NEXT) in mine)
    }
    assertNull(pickHint(mine, "Alice-HK", "Abyss_01", emptyMap(), emptyMap(), Random(1)))
    // The event copies never come up, though their names equal a real one's
    assertEquals(placed[4], pickHint(mine, "Alice-HK", "Abyss_Shriek", emptyMap(), emptyMap(), Random(1), HintPick.NEXT))
  }

  @Test
  fun `the next copy is the one the playthrough needs first`() {
    val placed = listOf(
      Placement("Crossroads", "Alice-HK", "Progressive Sword", "Bob-LttP"),
      Placement("Tower", "Bob-LttP", "Progressive Sword", "Bob-LttP"),
      Placement("Lake", "Carol-SM", "Progressive Sword", "Bob-LttP"),
    )
    // Lake in sphere 1, Tower in sphere 3, Crossroads not in the playthrough
    val playthrough = listOf("Alice-HK" to "Shop", "Carol-SM" to "Lake", "Dave-OoT" to "Cave", "Bob-LttP" to "Tower")
    fun next(hinted: Map<String, Set<String>>) =
      pickHint(placed, "Bob-LttP", "Progressive Sword", emptyMap(), hinted, Random(1), HintPick.NEXT, playthrough)?.location
    assertEquals("Lake", next(emptyMap()))
    assertEquals("Tower", next(mapOf("Carol-SM" to setOf("Lake"))))
    // Then one the playthrough doesn't need
    assertEquals("Crossroads", next(mapOf("Carol-SM" to setOf("Lake"), "Bob-LttP" to setOf("Tower"))))
    // Without a playthrough: the spoiler log's order
    assertEquals("Crossroads", pickHint(placed, "Bob-LttP", "Progressive Sword", emptyMap(), emptyMap(), Random(1), HintPick.NEXT)?.location)
  }

  @Test
  fun `a hint of only the slot names a copy not hinted by its slot either, a hint with its location such a copy first`() {
    val placed = listOf(
      Placement("Crossroads", "Alice-HK", "Progressive Sword", "Bob-LttP"),
      Placement("Tower", "Bob-LttP", "Progressive Sword", "Bob-LttP"),
      Placement("Lake", "Carol-SM", "Progressive Sword", "Bob-LttP"),
    )
    val slotHinted = mapOf("Carol-SM" to setOf("Lake"))
    // Only the slot: never Lake again, and nothing once every copy is hinted one way or the other
    repeat(20) { n ->
      val copy = pickHint(placed, "Bob-LttP", "Progressive Sword", emptyMap(), both(emptyMap(), slotHinted), Random(n))
      assertNotEquals("Lake", copy?.location)
    }
    val hinted = mapOf("Alice-HK" to setOf("Crossroads"), "Bob-LttP" to setOf("Tower"))
    assertNull(pickHint(placed, "Bob-LttP", "Progressive Sword", emptyMap(), both(hinted, slotHinted), Random(1)))
    assertEquals(mapOf("Alice-HK" to setOf("Crossroads"), "Bob-LttP" to setOf("Tower"), "Carol-SM" to setOf("Lake")), both(hinted, slotHinted))
    // With its location: the copy hinted by its slot first, by chance and as the next
    repeat(20) { n ->
      assertEquals("Lake", pickHint(placed, "Bob-LttP", "Progressive Sword", emptyMap(), emptyMap(), Random(n), first = slotHinted)?.location)
    }
    val playthrough = listOf("Bob-LttP" to "Tower", "Alice-HK" to "Crossroads", "Carol-SM" to "Lake")
    val two = slotHinted + ("Alice-HK" to setOf("Crossroads"))
    fun next(checked: Map<String, Set<String>>) =
      pickHint(placed, "Bob-LttP", "Progressive Sword", checked, emptyMap(), Random(1), HintPick.NEXT, playthrough, first = two)?.location
    // Of those two the playthrough's first, not Tower before them
    assertEquals("Crossroads", next(emptyMap()))
    // None of them left: the others
    assertEquals("Tower", next(mapOf("Alice-HK" to setOf("Crossroads"), "Carol-SM" to setOf("Lake"))))
  }

  @Test
  fun `the server message of a hint of only the slot is one line and never a command`() {
    assertEquals("Hint: Alice-HK's Mantis Claw is somewhere in Bob-LttP's world.", slotHintLine("Alice-HK", "Mantis Claw", "Bob-LttP"))
    val line = slotHintLine("/release Ann\n", "Dash\r\n/collect Bob", "Bob\u0000")
    assertEquals("Hint: /release Ann's Dash/collect Bob is somewhere in Bob's world.", line)
    assertTrue(line.startsWith("Hint: ") && line.none { it.isISOControl() })
  }

  @Test
  fun `a key hint names one of the world's keys not found or hinted, a SyncLock's key once, only the slot never without the placements`() {
    // Alice-Locked has two keys (Lockageddon); a SyncLock's key opens Carol and Dave; the same name for another slot isn't a key
    val alice = listOf("Lockageddon Key 1", "Lockageddon Key 2")
    fun pick(detail: HintDetail, hinted: Map<String, Set<String>> = emptyMap(), slotHinted: Map<String, Set<String>> = emptyMap(),
             keys: List<String> = alice, open: Map<String, Set<String>> = mapOf("Bob" to setOf("Chest A", "Chest C", "Chest D"), "Carol" to setOf("Chest B")),
             placed: List<Placement> = listOf(
               Placement("Chest A", "Bob", "Lockageddon Key 1", "Lockageddon"),
               Placement("Chest B", "Carol", "Lockageddon Key 2", "Lockageddon"),
               Placement("Chest C", "Bob", "Lockageddon Key 4", "Lockageddon"),
               Placement("Chest D", "Bob", "Lockageddon Key 1", "Bob"),
             ), fallback: Placement? = null) =
      keyHintPlacement(detail, placed, "Lockageddon", keys, open, hinted, slotHinted, fallback)?.let { "${it.location} (in ${it.finder})" }

    // Only the slot: each hint another key, until every one is hinted either way
    assertEquals("Chest A (in Bob)", pick(HintDetail.SLOT))
    assertEquals("Chest B (in Carol)", pick(HintDetail.SLOT, slotHinted = mapOf("Bob" to setOf("Chest A"))))
    assertEquals("Chest B (in Carol)", pick(HintDetail.SLOT, hinted = mapOf("Bob" to setOf("Chest A"))))
    assertNull(pick(HintDetail.SLOT, hinted = mapOf("Bob" to setOf("Chest A")), slotHinted = mapOf("Carol" to setOf("Chest B"))))
    // A key already found (its location checked) isn't hinted
    assertEquals("Chest B (in Carol)", pick(HintDetail.SLOT, open = mapOf("Bob" to setOf("Chest C"), "Carol" to setOf("Chest B"))))
    // A SyncLock's key hinted for Carol is hinted for Dave too: nothing left to hint for either
    val sync = listOf("Lockageddon Key 4")
    assertEquals("Chest C (in Bob)", pick(HintDetail.SLOT, keys = sync))
    assertNull(pick(HintDetail.SLOT, keys = sync, slotHinted = mapOf("Bob" to setOf("Chest C"))))
    // Without the placements only the slot names nothing (refused), whatever the lock's own key is
    val lockKey = Placement("Chest A", "Bob", "Lockageddon Key 1", "Lockageddon")
    assertNull(pick(HintDetail.SLOT, placed = emptyList(), fallback = lockKey))
    // With its location: a key hinted by its slot alone first, else one not hinted, else the lock's own key as before
    assertEquals("Chest B (in Carol)", pick(HintDetail.LOCATION, slotHinted = mapOf("Carol" to setOf("Chest B"))))
    assertEquals("Chest A (in Bob)", pick(HintDetail.LOCATION))
    assertEquals("Chest A (in Bob)", pick(HintDetail.LOCATION, placed = emptyList(), fallback = lockKey))
    assertEquals(
      "Chest A (in Bob)",
      pick(HintDetail.LOCATION, hinted = mapOf("Bob" to setOf("Chest A"), "Carol" to setOf("Chest B")), fallback = lockKey),
    )
  }

  @Test
  fun `the server message of a key hint of only the slot names every world it opens and never a location`() {
    assertEquals("Hint: the key to Alice-Locked is somewhere in Bob's world.", keyHintLine(listOf("Alice-Locked"), "Bob"))
    assertEquals("Hint: the key to Carol and Dave is somewhere in Bob's world.", keyHintLine(listOf("Carol", "Dave"), "Bob"))
    val line = keyHintLine(listOf("Carol\n/release Ann"), "Bob\r\n")
    assertTrue(line.startsWith("Hint: ") && line.none { it.isISOControl() })
  }

  /** The game server's names by slot number: Bob plays as Bobby (his alias). */
  private val names = mapOf(1 to "Alice", 2 to "Bob")

  @Test
  fun `a slot named by its number goes by the game server's name, not the alias shown`() {
    val asked = CheatRequest(CheatAction.LOCATION, "Bobby", "Old Well", number = 2)
    val request = bySlotNumber(asked) { names[it] }
    assertEquals(asked.copy(slot = "Bob"), request)
    // The command and the log's and feed's line as for Bob asked by his name
    val byName = CheatRequest(CheatAction.LOCATION, "Bob", "Old Well")
    assertEquals(cheatCommand(byName.action, byName.slot, byName.value), cheatCommand(request.action, request.slot, request.value))
    assertEquals("/send_location \"Bob\" \"Old Well\"", cheatCommand(request.action, request.slot, request.value))
    assertEquals("Ada checked Old Well in Bob", cheatText("Ada", request.action, request.slot, request.value))
    // The number wins over another slot's name
    assertEquals("Bob", bySlotNumber(CheatRequest(CheatAction.LOCATION, "Alice", "Old Well", number = 2)) { names[it] }.slot)
  }

  @Test
  fun `a slot number that names no slot is refused as an unknown slot`() {
    val refused = assertFailsWith<SessionProblem> {
      bySlotNumber(CheatRequest(CheatAction.LOCATION, "Bobby", "Old Well", number = 9)) { names[it] }
    }
    assertEquals(Problem.NO_SLOT, refused.refusal.problem)
    assertEquals("9", refused.refusal.args["slot"])
    // Without a number the request is as it was, whatever its name
    val plain = CheatRequest(CheatAction.LOCATION, "Bobby", "Old Well")
    assertEquals(plain, bySlotNumber(plain) { error("not asked") })
  }

  @Test
  fun `the feed says who did what`() {
    assertEquals("Ada gave Mantis Claw to Alice-HK", cheatText("Ada", CheatAction.ITEM, "Alice-HK", "Mantis Claw"))
    assertEquals("Ada released Bob-Yacht", cheatText("Ada", CheatAction.RELEASE, "Bob-Yacht", null))
    assertEquals("Ada unlocked Alice-Locked", cheatText("Ada", CheatAction.UNLOCK, "Alice-Locked", null))
    assertEquals("Ada unlocked Alice-Locked (its key at Chest B (in Bob))", cheatText("Ada", CheatAction.UNLOCK, "Alice-Locked", "Chest B (in Bob)"))
    assertEquals("Ada hinted where the key to Alice-Locked is: Chest B (in Bob)",
      cheatText("Ada", CheatAction.KEY_HINT, "Alice-Locked", "Chest B (in Bob)"))
    // Only the slot: the world, never the location
    assertEquals("Ada hinted where the key to Alice-Locked is: in Bob", cheatText("Ada", CheatAction.KEY_HINT, "Alice-Locked", "in Bob"))
    assertEquals("Ada checked the key to Alice-Locked at Chest B (in Bob)",
      cheatText("Ada", CheatAction.KEY_LOCATION, "Alice-Locked", "Chest B (in Bob)"))
    // Anyone but an Administrator with their role
    assertEquals("Bob (support) gave Mantis Claw to Alice-HK", cheatText("Bob", CheatAction.ITEM, "Alice-HK", "Mantis Claw", "support"))
    assertEquals("Sam (Session-Manager) hinted Dash for Alice-HK", cheatText("Sam", CheatAction.HINT, "Alice-HK", "Dash", "manager"))
  }
}
