package net.eratiem.randogeddon.server.admin

import kotlinx.coroutines.runBlocking
import net.eratiem.randogeddon.database.DatabaseConfig
import net.eratiem.randogeddon.server.config.TrackerConfig
import net.eratiem.randogeddon.server.state.AvailableNow
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AvailableUnknown
import net.eratiem.randogeddon.shared.CheatAction
import net.eratiem.randogeddon.shared.CheatNames
import net.eratiem.randogeddon.shared.CheatPick
import net.eratiem.randogeddon.shared.CheatRequest
import net.eratiem.randogeddon.shared.HintDetail
import net.eratiem.randogeddon.shared.HintPick
import net.eratiem.randogeddon.shared.IncomingCheck
import net.eratiem.randogeddon.shared.LogicProgress
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.MAX_CHEAT_COPIES
import net.eratiem.randogeddon.shared.MAX_CHEAT_PICKS
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.Refusal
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

  /** Alice-HK's and Bob's items and open locations; Bob's Lake Chest holds an item for Alice-HK. */
  private val known = mapOf(
    "Alice-HK" to CheatNames(
      items = listOf("Bow", "Lamp", "Small Key"),
      locations = (1..12).map { "Grass $it" } + "Old Well",
      incoming = listOf(IncomingCheck("Lake Chest", "Bob", "Lamp")),
    ),
    "Bob" to CheatNames(items = listOf("Hammer"), locations = listOf("Cave", "Lake Chest")),
  )
  private val open = listOf("Alice-HK", "Bob")

  /** What [planned] sends, every command taken: the commands in order. */
  private fun commandsOf(action: CheatAction, planned: List<PlannedPick>): List<String> {
    val sent = mutableListOf<String>()
    val result = runBlocking { sendPicks(action, planned) { sent += it; true } }
    assertEquals(sent, result.commands)
    assertEquals(planned, result.done)
    assertEquals(false, result.stopped)
    return sent
  }

  @Test
  fun `several locations of one slot go one after the other and are logged and shown once with their count`() {
    val request = CheatRequest(CheatAction.LOCATION, "Alice-HK", picks = (1..12).map { CheatPick("Grass $it") })
    val planned = planPicks(request.action, picksBySlot(request) { error("no number") }, open, known)
    assertEquals((1..12).map { PlannedPick("Alice-HK", "Alice-HK", "Grass $it") }, planned)
    assertEquals((1..12).map { "/send_location \"Alice-HK\" \"Grass $it\"" }, commandsOf(request.action, planned))
    val record = picksRecord(planned)
    assertEquals(PicksRecord("Alice-HK", "Grass 1, Grass 2, Grass 3", 12, (1..12).map { "Grass $it" }), record)
    assertEquals("Ada checked 12 locations in Alice-HK: Grass 1, Grass 2, Grass 3, …", picksText("Ada", request.action, record))
    // All of them named where there are three at most
    assertEquals("Bob (support) checked Grass 1, Grass 2 in Alice-HK",
      picksText("Bob", request.action, picksRecord(planned.take(2)), "support"))
  }

  @Test
  fun `locations whose IDs are known go many in one command a world, the others by name after them`() {
    val picks = slotted((1..12).map { CheatPick("Grass $it") } + CheatPick("Old Well") + CheatPick("Lake Chest", from = "Bob"))
    val planned = planPicks(CheatAction.LOCATION, picks, open, known)
    // Old Well's ID isn't known (a name the tracker can't place)
    val ids = (1..12).associate { ("Alice-HK" to "Grass $it") to it.toLong() } + (("Bob" to "Lake Chest") to 70L)
    val sent = mutableListOf<String>()
    val result = runBlocking { sendPicks(CheatAction.LOCATION, planned, ids) { sent += it; true } }
    assertEquals(
      listOf(
        "/send_locations \"Alice-HK\" ${(1..12).joinToString(" ")}",
        "/send_locations \"Bob\" 70",
        "/send_location \"Alice-HK\" \"Old Well\"",
      ),
      sent,
    )
    assertEquals(sent, result.commands)
    // Done in the order asked, whatever order they went in
    assertEquals(planned, result.done)
    assertEquals(false, result.stopped)
  }

  @Test
  fun `many locations go in parts and a part not taken keeps the parts before it`() {
    val many = (1..450).map { PlannedPick("Alice-HK", "Alice-HK", "Blade $it") }
    val ids = many.associate { (it.world to it.value) to it.value.removePrefix("Blade ").toLong() }
    val sent = mutableListOf<String>()
    val all = runBlocking { sendPicks(CheatAction.LOCATION, many, ids) { sent += it; true } }
    assertEquals(listOf(LOCATIONS_A_COMMAND, LOCATIONS_A_COMMAND, 50), sent.map { it.split(' ').size - 2 })
    assertEquals(many, all.done)
    // The game server stops after the first part: only that one is done
    var taken = 1
    val stopped = runBlocking { sendPicks(CheatAction.LOCATION, many, ids) { taken-- > 0 } }
    assertEquals(many.take(LOCATIONS_A_COMMAND), stopped.done)
    assertEquals(true, stopped.stopped)
    assertEquals(1, stopped.commands.size)
    // A world's name is quoted as for every console command
    assertEquals("/send_locations \"Bob \\\"B\\\"\" 1 2", locationsCommand("Bob \"B\"", listOf(1L, 2L)))
  }

  @Test
  fun `the same location twice is checked once, the same item twice as often as both say`() {
    val locations = listOf(CheatPick("Grass 1"), CheatPick("Grass 2"), CheatPick(" Grass 1 "))
    assertEquals(listOf("Grass 1", "Grass 2"), planPicks(CheatAction.LOCATION, slotted(locations), open, known).map { it.value })
    val items = listOf(CheatPick("Small Key", count = 3), CheatPick("Bow"), CheatPick("Small Key", count = 2))
    val planned = planPicks(CheatAction.ITEM, slotted(items), open, known)
    assertEquals(listOf(PlannedPick("Alice-HK", "Alice-HK", "Small Key", 5), PlannedPick("Alice-HK", "Alice-HK", "Bow")), planned)
    // At most as many copies as one pick may ask for
    val many = planPicks(CheatAction.ITEM, slotted(listOf(CheatPick("Small Key", count = 90), CheatPick("Small Key", count = 20))), open, known)
    assertEquals(MAX_CHEAT_COPIES, many.single().count)
  }

  /** [picks] for Alice-HK, as the request names its slot. */
  private fun slotted(picks: List<CheatPick>) = picksBySlot(CheatRequest(CheatAction.ITEM, "Alice-HK", picks = picks)) { null }

  @Test
  fun `items go one command a copy and are logged with their counts`() {
    val request = CheatRequest(CheatAction.ITEM, "Alice-HK", picks = listOf(CheatPick("Small Key", count = 5), CheatPick("Bow")))
    val planned = planPicks(request.action, picksBySlot(request) { null }, open, known)
    val commands = commandsOf(request.action, planned)
    assertEquals(List(5) { "/send \"Alice-HK\" \"Small Key\"" } + "/send \"Alice-HK\" \"Bow\"", commands)
    val record = picksRecord(planned)
    assertEquals(PicksRecord("Alice-HK", "5 × Small Key, Bow", 6, listOf("5 × Small Key", "Bow")), record)
    assertEquals("Ada gave 5 × Small Key, Bow to Alice-HK", picksText("Ada", request.action, record))
    // Copies out of range refuse the cheat
    for (count in listOf(0, MAX_CHEAT_COPIES + 1)) {
      val refused = assertFailsWith<SessionProblem> {
        planPicks(CheatAction.ITEM, slotted(listOf(CheatPick("Bow"), CheatPick("Small Key", count = count))), open, known)
      }
      assertEquals(Problem.CHEAT_COPIES, refused.refusal.problem)
      assertEquals(mapOf("value" to "Small Key", "max" to "$MAX_CHEAT_COPIES"), refused.refusal.args)
    }
  }

  @Test
  fun `picks of two slots go by their numbers, not the alias shown, and each is logged with its slot`() {
    // Bob plays as Bobby; the request's own slot is the first pick's
    val request = CheatRequest(
      CheatAction.LOCATION, "Alice-HK", number = 1,
      picks = listOf(CheatPick("Old Well", slot = "Alice-HK", number = 1), CheatPick("Cave", slot = "Bobby", number = 2)),
    )
    val byNumber = mapOf(1 to "Alice-HK", 2 to "Bob")
    val picks = picksBySlot(bySlotNumber(request) { byNumber[it] }) { byNumber[it] }
    assertEquals(listOf("Alice-HK", "Bob"), picks.map { it.slot })
    val planned = planPicks(request.action, picks, open, known)
    assertEquals(listOf("/send_location \"Alice-HK\" \"Old Well\"", "/send_location \"Bob\" \"Cave\""), commandsOf(request.action, planned))
    val record = picksRecord(planned)
    assertEquals(PicksRecord("Alice-HK, Bob", "Alice-HK · Old Well, Bob · Cave", 2, listOf("Alice-HK · Old Well", "Bob · Cave")), record)
    assertEquals("Ada checked Alice-HK · Old Well, Bob · Cave in Alice-HK, Bob", picksText("Ada", request.action, record))
    // A number that names no slot refuses everything
    val refused = assertFailsWith<SessionProblem> {
      picksBySlot(request.copy(picks = request.picks + CheatPick("Cave", number = 9))) { byNumber[it] }
    }
    assertEquals(Problem.NO_SLOT, refused.refusal.problem)
  }

  @Test
  fun `a location checked to the slot goes in the world that holds it and is logged under that world`() {
    val picks = listOf(CheatPick("Lake Chest", from = "Bob"), CheatPick("Grass 1", from = "Alice-HK"))
    val planned = planPicks(CheatAction.LOCATION, slotted(picks), open, known)
    assertEquals(listOf(PlannedPick("Alice-HK", "Bob", "Lake Chest"), PlannedPick("Alice-HK", "Alice-HK", "Grass 1")), planned)
    assertEquals(listOf("/send_location \"Bob\" \"Lake Chest\"", "/send_location \"Alice-HK\" \"Grass 1\""),
      commandsOf(CheatAction.LOCATION, planned))
    // Bob's own Lake Chest asked as well is the same check
    assertEquals(2, planPicks(CheatAction.LOCATION, slotted(picks) + CheatPick("Lake Chest", slot = "Bob"), open, known).size)
    // Only one of the incoming ones
    val refused = assertFailsWith<SessionProblem> {
      planPicks(CheatAction.LOCATION, slotted(listOf(CheatPick("Cave", from = "Bob"))), open, known)
    }
    assertEquals(Refusal.of(Problem.NOT_A_LOCATION, "value" to "Cave", "slot" to "Bob"), refused.refusal)
  }

  @Test
  fun `a pick that isn't an open location refuses the whole cheat and nothing is sent`() {
    val sent = mutableListOf<String>()
    val picks = slotted(listOf(CheatPick("Grass 1"), CheatPick("Grass 2"), CheatPick("Nowhere"), CheatPick("Grass 3")))
    val refused = assertFailsWith<SessionProblem> {
      runBlocking { sendPicks(CheatAction.LOCATION, planPicks(CheatAction.LOCATION, picks, open, known)) { sent += it; true } }
    }
    assertEquals(Refusal.of(Problem.NOT_A_LOCATION, "value" to "Nowhere", "slot" to "Alice-HK"), refused.refusal)
    assertEquals(emptyList(), sent)
    // The same for an item that isn't the game's, a slot that is done or unknown
    fun problem(action: CheatAction, picks: List<CheatPick>, slots: List<String> = open) =
      assertFailsWith<SessionProblem> { planPicks(action, picks, slots, known) }.refusal.problem
    assertEquals(Problem.NOT_AN_ITEM, problem(CheatAction.ITEM, slotted(listOf(CheatPick("Bow"), CheatPick("Hammer")))))
    assertEquals(Problem.SLOT_ALL_CHECKED, problem(CheatAction.ITEM, slotted(listOf(CheatPick("Bow"))), listOf("Bob")))
    assertEquals(Problem.NO_SLOT, problem(CheatAction.ITEM, listOf(CheatPick("Bow", slot = "Carol"))))
    // Only items and locations go several at once
    assertEquals(Problem.CHEAT_PICKS_ACTION, problem(CheatAction.RELEASE, slotted(listOf(CheatPick("Bow")))))
  }

  /** Elden Ring's location names may end in a space (so may any game's): Alice-ER's and Bob's here, and one item's. */
  private val seedtree = "LL/RVV: Golden Seed - seedtree to SW "
  private val spaced = mapOf(
    "Alice-ER" to CheatNames(
      items = listOf("Golden Seed ", "Flask"),
      locations = listOf(seedtree, "Church of Elleh"),
      incoming = listOf(IncomingCheck("Cellar ", "Bob", "Flask")),
    ),
    "Bob" to CheatNames(items = listOf("Hammer"), locations = listOf("Cellar ")),
  )
  private val spacedOpen = listOf("Alice-ER", "Bob")

  @Test
  fun `a single name ending in a space is found with and without its space, as the game has it`() {
    val alice = spaced.getValue("Alice-ER")
    for (asked in listOf(seedtree, seedtree.trim(), " ${seedtree.trim()}  ")) {
      assertEquals(seedtree, knownName(asked, alice.locations))
    }
    assertEquals("Golden Seed ", knownName("Golden Seed", alice.items))
    assertEquals("Golden Seed ", knownName("Golden Seed ", alice.items))
    // A name without a space at its end as before, also asked with spaces around it
    assertEquals("Flask", knownName(" Flask ", alice.items))
    assertEquals("Church of Elleh", knownName("Church of Elleh", alice.locations))
    // Nothing for a blank value or a name the list doesn't have
    assertNull(knownName("", alice.locations))
    assertNull(knownName("   ", alice.locations))
    assertNull(knownName("Golden Seed", alice.locations))
    // The log's and the feed's line name it as the game does
    val found = knownName(seedtree.trim(), alice.locations)
    assertEquals("Ada checked $seedtree in Alice-ER", cheatText("Ada", CheatAction.LOCATION, "Alice-ER", found))
  }

  @Test
  fun `several names ending in a space are found with and without it and planned as the game has them`() {
    val asked = listOf(
      CheatPick(seedtree.trim()), CheatPick("Church of Elleh"), CheatPick(seedtree), CheatPick("Cellar", from = "Bob"),
    )
    val request = CheatRequest(CheatAction.LOCATION, "Alice-ER", picks = asked)
    val picks = picksBySlot(request) { null }
    val planned = planPicks(request.action, picks, spacedOpen, spaced)
    assertEquals(
      listOf(
        PlannedPick("Alice-ER", "Alice-ER", seedtree),
        PlannedPick("Alice-ER", "Alice-ER", "Church of Elleh"),
        PlannedPick("Alice-ER", "Bob", "Cellar "),
      ),
      planned,
    )
    // Bob's own Cellar, asked without its space, is the same check
    assertEquals(planned, planPicks(request.action, picks + CheatPick("Cellar", slot = "Bob"), spacedOpen, spaced))
    // Items likewise, the copies of both ways of asking counted together
    val seeds = listOf(CheatPick("Golden Seed", count = 2), CheatPick("Golden Seed "), CheatPick("Flask"))
    val items = CheatRequest(CheatAction.ITEM, "Alice-ER", picks = seeds)
    assertEquals(
      listOf(PlannedPick("Alice-ER", "Alice-ER", "Golden Seed ", 3), PlannedPick("Alice-ER", "Alice-ER", "Flask")),
      planPicks(items.action, picksBySlot(items) { null }, spacedOpen, spaced),
    )
    // The location's ID found by that name: it goes by its ID
    val ids = mapOf(("Alice-ER" to seedtree) to 7000894L)
    val sent = mutableListOf<String>()
    runBlocking { sendPicks(CheatAction.LOCATION, planned.take(1), ids) { sent += it; true } }
    assertEquals(listOf("/send_locations \"Alice-ER\" 7000894"), sent)
  }

  @Test
  fun `two names that differ only by their end spaces are found exactly, a value matching neither is refused`() {
    val twins = listOf("Chest ", "Chest  ")
    assertEquals("Chest ", knownName("Chest ", twins))
    assertEquals("Chest  ", knownName("Chest  ", twins))
    for (asked in listOf("Chest", " Chest", "Chest   ")) assertNull(knownName(asked, twins))
    val names = mapOf("Carol" to CheatNames(items = twins, locations = twins))
    fun refusal(action: CheatAction, value: String) = assertFailsWith<SessionProblem> {
      val picks = picksBySlot(CheatRequest(action, "Carol", picks = listOf(CheatPick(value)))) { null }
      planPicks(action, picks, listOf("Carol"), names)
    }.refusal
    fun refused(problem: Problem, value: String) = Refusal.of(problem, "value" to value, "slot" to "Carol")
    assertEquals(refused(Problem.NOT_A_LOCATION, "Chest"), refusal(CheatAction.LOCATION, "Chest"))
    assertEquals(refused(Problem.NOT_AN_ITEM, "Chest"), refusal(CheatAction.ITEM, "Chest   "))
    // A blank value as before
    assertEquals(refused(Problem.NOT_A_LOCATION, "–"), refusal(CheatAction.LOCATION, "  "))
    // Each of them asked exactly is planned as it is
    val both = CheatRequest(CheatAction.LOCATION, "Carol", picks = twins.map { CheatPick(it) })
    assertEquals(twins, planPicks(both.action, picksBySlot(both) { null }, listOf("Carol"), names).map { it.value })
  }

  @Test
  fun `a single location goes by its ID where the tracker knows it, else by its name`() {
    assertEquals("/send_locations \"Alice-ER\" 7000894", oneLocationCommand("Alice-ER", seedtree, 7000894L))
    val byName = oneLocationCommand("Alice-ER", "Church of Elleh", null)
    assertEquals("/send_location \"Alice-ER\" \"Church of Elleh\"", byName)
    // One checked to the slot goes in the world that holds it
    assertEquals("/send_locations \"Bob\" 70", oneLocationCommand("Bob", "Cellar ", 70L))
    assertEquals(cheatCommand(CheatAction.LOCATION, "Bob", "Cellar "), oneLocationCommand("Bob", "Cellar ", null))
  }

  @Test
  fun `more picks than one cheat takes are refused before any is looked at`() {
    val request = CheatRequest(CheatAction.LOCATION, "Alice-HK", picks = List(MAX_CHEAT_PICKS + 1) { CheatPick("Grass 1", number = 9) })
    val refused = assertFailsWith<SessionProblem> { picksBySlot(request) { error("not asked") } }
    assertEquals(Refusal.of(Problem.TOO_MANY_PICKS, "max" to MAX_CHEAT_PICKS), refused.refusal)
    assertEquals(MAX_CHEAT_PICKS, picksBySlot(request.copy(picks = List(MAX_CHEAT_PICKS) { CheatPick("Grass 1") })) { null }.size)
  }

  @Test
  fun `the game server stopping on the way keeps what was done, copies counted`() = runBlocking {
    val planned = listOf(PlannedPick("Alice-HK", "Alice-HK", "Small Key", 3), PlannedPick("Alice-HK", "Alice-HK", "Bow"))
    var taken = 2
    val stopped = sendPicks(CheatAction.ITEM, planned) { taken-- > 0 }
    assertEquals(PicksSent(listOf(planned[0].copy(count = 2)), List(2) { "/send \"Alice-HK\" \"Small Key\"" }, stopped = true), stopped)
    assertEquals(PicksRecord("Alice-HK", "2 × Small Key", 2, listOf("2 × Small Key")), picksRecord(stopped.done))
    assertEquals("Ada gave 2 × Small Key to Alice-HK", picksText("Ada", CheatAction.ITEM, picksRecord(stopped.done)))
    // Nothing taken: nothing done
    assertEquals(PicksSent(emptyList(), emptyList(), stopped = true), sendPicks(CheatAction.ITEM, planned) { false })
    // A failure on the way likewise, with the failure kept
    var calls = 0
    val failed = sendPicks(CheatAction.ITEM, planned) { if (++calls > 3) error("gateway gone") else true }
    assertEquals(listOf(planned[0]), failed.done)
    assertEquals("gateway gone", failed.failure?.message)
  }

  @Test
  fun `one pick of one copy is logged and shown as the single cheat`() {
    val record = picksRecord(listOf(PlannedPick("Alice-HK", "Alice-HK", "Bow")))
    assertEquals(PicksRecord("Alice-HK", "Bow", 1, emptyList()), record)
    assertEquals(cheatText("Ada", CheatAction.ITEM, "Alice-HK", "Bow"), picksText("Ada", CheatAction.ITEM, record))
    // A location checked to the slot: under the world that holds it, as the single cheat logs it
    val incoming = picksRecord(listOf(PlannedPick("Alice-HK", "Bob", "Lake Chest")))
    assertEquals(PicksRecord("Bob", "Lake Chest", 1, emptyList()), incoming)
    assertEquals("Ada checked Lake Chest in Bob", picksText("Ada", CheatAction.LOCATION, incoming))
    // One item of two copies is a cheat for several
    assertEquals(PicksRecord("Alice-HK", "2 × Bow", 2, listOf("2 × Bow")), picksRecord(listOf(PlannedPick("Alice-HK", "Alice-HK", "Bow", 2))))
  }

  @Test
  fun `the copies of each item the seed places for the slot are counted, checked or not, real items only`() {
    val placed = listOf(
      Placement("Crossroads", "Alice-HK", "Small Key", "Alice-HK"),
      Placement("Tower", "Bob", "Small Key", "Alice-HK"),
      Placement("Lake", "Bob", "Small Key", "Alice-HK"),
      Placement("Shop", "Alice-HK", "Bow", "Alice-HK"),
      Placement("Cave", "Bob", "Small Key", "Bob"),
      // An event of the spoiler log, placed at itself
      Placement("Room_01", "Alice-HK", "Room_01", "Alice-HK"),
    )
    val locations = mapOf("Alice-HK" to setOf("Crossroads", "Shop"), "Bob" to setOf("Tower", "Lake", "Cave"))
    val mine = hintable(placed, "Alice-HK", listOf("Small Key", "Bow", "Lamp"), locations)
    assertEquals(mapOf("Small Key" to 3, "Bow" to 1), itemCopies(mine, "Alice-HK"))
    assertEquals(emptyMap(), itemCopies(emptyList(), "Alice-HK"))
  }

  private val running = LogicProgress(LogicStatus.RUNNING, since = 1)

  @Test
  fun `the locations available now are the pack's where that is the count, else the session logic's while it runs`() {
    val ours = AvailableNow(pack = null, ours = listOf("Grass 1", "Old Well"), asked = true)
    assertEquals(listOf("Grass 1", "Old Well") to null, availableLocations(true, running, ours))
    // The pack's where it is the slot's count, also while the session's logic can't say (as the dashboard counts it)
    val pack = ours.copy(pack = listOf("Grass 2"))
    assertEquals(listOf("Grass 2") to null, availableLocations(true, running, pack))
    for (logic in listOf(null, LogicProgress(LogicStatus.STOPPED), LogicProgress(LogicStatus.FAILED))) {
      assertEquals(listOf("Grass 2") to null, availableLocations(true, logic, pack.copy(ours = null, asked = false)))
    }
    // Nothing reachable: an empty list, not "can't say"
    assertEquals(emptyList<String>() to null, availableLocations(true, running, ours.copy(ours = emptyList())))
  }

  @Test
  fun `the logic can't say without a running game server, without a running logic, or before it counted the slot`() {
    val ours = AvailableNow(pack = null, ours = listOf("Grass 1"), asked = true)
    // Not running (or the tracker not connected): never, not even the pack's
    assertEquals(null to AvailableUnknown.NOT_RUNNING, availableLocations(false, running, ours))
    assertEquals(null to AvailableUnknown.NOT_RUNNING, availableLocations(false, running, ours.copy(pack = listOf("Grass 1"))))
    // No logic for the session; the logic being built, stopped or failed: its last count isn't listed
    assertEquals(null to AvailableUnknown.NO_LOGIC, availableLocations(true, null, ours))
    assertEquals(null to AvailableUnknown.LOGIC_STARTING, availableLocations(true, LogicProgress(LogicStatus.STARTING), ours))
    assertEquals(null to AvailableUnknown.LOGIC_STOPPED, availableLocations(true, LogicProgress(LogicStatus.STOPPED), ours))
    assertEquals(null to AvailableUnknown.LOGIC_FAILED, availableLocations(true, LogicProgress(LogicStatus.FAILED, problem = "x"), ours))
    // Asked without a count: no answer for its game; not asked yet: not yet
    assertEquals(null to AvailableUnknown.NO_LOGIC, availableLocations(true, running, ours.copy(ours = null)))
    assertEquals(null to AvailableUnknown.NOT_YET, availableLocations(true, running, ours.copy(ours = null, asked = false)))
    // An unknown slot
    assertEquals(null to AvailableUnknown.NO_LOGIC, availableLocations(true, running, null))
  }

  @Test
  fun `the names of before still read, and a tracker of before says neither list nor reason`() {
    val before = """{"items":["Bow"],"locations":["Old Well"],"placementsKnown":false}"""
    val names = ApiJson.decodeFromString(CheatNames.serializer(), before)
    assertNull(names.availableLocations)
    assertNull(names.availableUnknown)
    // Each way round
    val now = names.copy(availableLocations = listOf("Old Well"))
    assertEquals(now, ApiJson.decodeFromString(CheatNames.serializer(), ApiJson.encodeToString(CheatNames.serializer(), now)))
    val unknown = names.copy(availableUnknown = AvailableUnknown.LOGIC_STARTING)
    val json = ApiJson.encodeToString(CheatNames.serializer(), unknown)
    assertTrue("\"availableUnknown\":\"logic_starting\"" in json)
    assertEquals(unknown, ApiJson.decodeFromString(CheatNames.serializer(), json))
  }
}
