package net.eratiem.randogeddon.server.state

import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import net.eratiem.randogeddon.database.SessionEventStore
import net.eratiem.randogeddon.server.session.PackCount
import net.eratiem.randogeddon.server.session.PackJudged
import net.eratiem.randogeddon.server.session.handOut
import net.eratiem.randogeddon.server.session.packAsks
import net.eratiem.randogeddon.server.session.withoutLogicReason
import net.eratiem.randogeddon.server.session.withoutLogicReasons
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.ArchivedSession
import net.eratiem.randogeddon.shared.AvailableAnswer
import net.eratiem.randogeddon.shared.AvailableBy
import net.eratiem.randogeddon.shared.CheatAction
import net.eratiem.randogeddon.shared.CheckList
import net.eratiem.randogeddon.shared.EventType
import net.eratiem.randogeddon.shared.LocksFound
import net.eratiem.randogeddon.shared.MapNeedView
import net.eratiem.randogeddon.shared.MapRegion
import net.eratiem.randogeddon.shared.MapRegionView
import net.eratiem.randogeddon.shared.MapView
import net.eratiem.randogeddon.shared.PackItemState
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.PlayerStatus
import net.eratiem.randogeddon.shared.PopTrackerReport
import net.eratiem.randogeddon.shared.SentItemView
import net.eratiem.randogeddon.shared.SlotMap
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.Totals
import net.eratiem.randogeddon.shared.checksOf
import net.eratiem.randogeddon.shared.web.shownAvailable
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** Recorded-shape packets of Archipelago 0.6.8 for two players (Alice, Bob) and an item link group. */
class SessionStateTest {
  private fun json(text: String): JsonObject = ApiJson.parseToJsonElement(text).jsonObject
  private fun element(text: String): JsonElement = ApiJson.parseToJsonElement(text)

  private val roomInfo = json(
    """{"cmd":"RoomInfo","seed_name":"1234","games":["APQuest","Archipelago"],
       "version":{"major":0,"minor":6,"build":8,"class":"Version"},
       "generator_version":{"major":0,"minor":6,"build":8,"class":"Version"},"hint_cost":10,"permissions":{}}"""
  )

  private fun connected(slot: Int, checked: List<Int>, missing: List<Int>) = json(
    """{"cmd":"Connected","team":0,"slot":$slot,
       "players":[{"team":0,"slot":1,"alias":"Alice","name":"Alice","class":"NetworkPlayer"},
                  {"team":0,"slot":2,"alias":"Bobby","name":"Bob","class":"NetworkPlayer"}],
       "slot_info":{"1":{"name":"Alice","game":"APQuest","type":1,"group_members":[],"class":"NetworkSlot"},
                    "2":{"name":"Bob","game":"APQuest","type":1,"group_members":[],"class":"NetworkSlot"},
                    "3":{"name":"Link","game":"APQuest","type":2,"group_members":[1,2],"class":"NetworkSlot"}},
       "checked_locations":$checked,"missing_locations":$missing,"hint_points":0}"""
  )

  private fun item(item: Int, location: Int, player: Int, flags: Int = 0) =
    """{"item":$item,"location":$location,"player":$player,"flags":$flags,"class":"NetworkItem"}"""

  private fun makeState(clock: () -> Long = { 0L }) = SessionState(clock).apply {
    assertTrue(onRoomInfo(roomInfo))
    onConnected(1, connected(1, listOf(10), listOf(11, 12, 13)))
    onConnected(2, connected(2, listOf(), listOf(20, 21)))
    onDataPackage(json(
      """{"data":{"games":{"APQuest":{
           "item_name_to_id":{"Sword":100,"Key":101},
           "location_name_to_id":{"Chest A":10,"Chest B":11,"Chest C":12,"Boss":13,"Pot":20,"Door":21}}}}}"""
    ))
  }

  @Test
  fun `the session is done once every slot reached its goal or was released`() {
    val s = makeState()
    assertFalse(SessionState().allDone()) // nothing known yet
    assertFalse(s.allDone())
    s.onPrintJson(json("""{"cmd":"PrintJSON","type":"Goal","slot":1}"""))
    assertFalse(s.allDone())
    s.onPrintJson(json("""{"cmd":"PrintJSON","type":"Release","slot":2}"""))
    assertTrue(s.allDone())
  }

  @Test
  fun `cheats from the panel are feed lines, and know the slot's items and open locations`() {
    val s = makeState()
    s.onCheat("Ada gave Sword to Alice", now = 7)
    val event = s.summary("t", null).events.last()
    assertEquals(EventType.CHEAT, event.type)
    assertEquals("Ada gave Sword to Alice", event.message)
    assertTrue(event.cheat)
    val names = s.cheatNames("Alice")!!
    assertEquals(listOf("Key", "Sword"), names.items)
    assertEquals(listOf("Boss", "Chest B", "Chest C"), names.locations)
    assertEquals(listOf("Alice", "Bob"), s.cheatSlots())
    assertEquals(null, s.cheatNames("Nobody"))
    // A slot with every location checked is no longer offered; with all of them, nothing is left
    s.players.getValue(1).let { it.checked += it.missing; it.missing.clear() }
    assertEquals(listOf("Bob"), s.cheatSlots())
    assertFalse(s.everyCheckDone())
    s.players.getValue(2).let { it.checked += it.missing; it.missing.clear() }
    assertEquals(emptyList(), s.cheatSlots())
    assertTrue(s.everyCheckDone())
  }

  @Test
  fun `players and groups`() {
    val s = makeState()
    assertEquals(setOf(1, 2), s.players.keys) // the group slot is not a player card
    assertEquals("Bobby", s.players[2]!!.alias)
    assertEquals("Link", s.playerName(3))
    val summary = s.summary("t", null)
    val alice = summary.players[0]
    assertEquals(Triple(1, 4, 25.0), Triple(alice.checked, alice.total, alice.percent))
    assertEquals(Totals(checked = 1, total = 6, percent = 16.7, players = 2, goals = 0, online = 0), summary.totals)
  }

  @Test
  fun `room update and item send update the progress`() {
    val s = makeState()
    s.onRoomUpdate(1, json("""{"cmd":"RoomUpdate","checked_locations":[11]}"""))
    assertEquals(setOf(10L, 11L), s.players[1]!!.checked)
    // An ItemSend from Bob updates Bob's progress before his RoomUpdate arrives
    s.onPrintJson(json("""{"cmd":"PrintJSON","type":"ItemSend","receiving":1,"item":${item(100, 20, 2, 1)}}"""), now = 50)
    val bob = s.players[2]!!
    assertTrue(20L in bob.checked && 20L !in bob.missing)
    assertEquals(50L, bob.lastActivity)
    val event = s.summary("t", null).events.last()
    assertEquals(listOf("Bobby", "Alice", "Sword", "Pot"),
      listOf(event.senderName, event.receiverName, event.itemName, event.locationName))
  }

  @Test
  fun `received items resync and append`() {
    val s = makeState()
    s.onReceivedItems(1, json("""{"index":0,"items":[${item(100, 20, 2, 1)}]}"""))
    s.onReceivedItems(1, json("""{"index":1,"items":[${item(101, 11, 1, 0)}]}"""))
    assertEquals(2, s.players[1]!!.items.size)
    s.onReceivedItems(1, json("""{"index":0,"items":[${item(100, 20, 2, 1)}]}""")) // reconnect resync
    assertEquals(1, s.players[1]!!.items.size)
    assertEquals(1, s.summary("t", null).players[0].progressionReceived)
  }

  @Test
  fun `a slot's sent items are the items its locations held, to whoever got them, by location`() {
    val s = makeState()
    // Bob's Pot held Alice's Sword; Alice's own Chest B held her Key; the server's gift isn't anyone's
    s.onReceivedItems(1, json("""{"index":0,"items":[${item(100, 20, 2, 1)},${item(101, 11, 1, 0)},${item(101, -2, 0, 0)}]}"""))
    val bob = s.playerDetail(2)!!.sentItems
    assertEquals(listOf(SentItemView("Sword", "Alice", "Pot", 1)), bob)
    assertEquals(listOf(SentItemView("Key", "Alice", "Chest B", 0)), s.playerDetail(1)!!.sentItems)
  }

  @Test
  fun `a slot's map is asked for once per build, its locations named in its detail`() {
    val s = makeState()
    assertEquals(listOf(1, 2), s.mapsWanted())
    val map = SlotMap(listOf(MapRegion("Menu"), MapRegion("Cave", listOf(10, 11))), listOf(listOf(0, 1)))
    s.onAvailable(emptyList(), AvailableAnswer(maps = mapOf(1 to map)), maps = listOf(1, 2))
    // Slot 2 had none: not asked again until the logic is built again
    assertEquals(emptyList(), s.mapsWanted())
    assertEquals(
      MapView(listOf(MapRegionView("Menu"), MapRegionView("Cave", listOf("Chest A", "Chest B"))), listOf(listOf(0, 1))),
      s.playerDetail(1)!!.map,
    )
    assertEquals(null, s.playerDetail(2)!!.map)
    s.forgetAvailableAsks()
    assertEquals(listOf(2), s.mapsWanted())
  }

  @Test
  fun `a blocked region's needs name the items that open it, and nothing of where they are, hinted or not`() {
    val s = makeState()
    // Alice's Key is hinted: in Bob's world, at his Door
    s.onSetReply("_read_hints_0_1", element(
      """[{"receiving_player":1,"finding_player":2,"location":21,"item":101,"found":false,
           "entrance":"","item_flags":1,"status":30,"class":"Hint"}]"""
    ))
    assertEquals(listOf("Key", "Door", "Bobby"), s.renderHints().single().let { listOf(it.itemName, it.locationName, it.finderName) })
    val map = SlotMap(listOf(MapRegion("Menu"), MapRegion("Cave", listOf(10, 11))), listOf(listOf(0, 1)))
    s.onAvailable(
      s.availableAsks(),
      AvailableAnswer(maps = mapOf(1 to map), regions = mapOf(1 to listOf(0)), needs = mapOf(1 to mapOf(1 to listOf(101L, 100L)))),
      maps = listOf(1),
    )
    val view = s.playerDetail(1)!!.map!!
    assertEquals(listOf(1), view.blocked)
    assertEquals(listOf(MapNeedView(1, "Key"), MapNeedView(1, "Sword")), view.needs)
    // Neither the finder (by name or alias) nor the check
    val sent = ApiJson.encodeToString(MapView.serializer(), view)
    assertFalse("Bob" in sent)
    assertFalse("Door" in sent)
  }

  @Test
  fun `the logic is asked about the slots whose items or checks changed, without the starting inventory`() {
    val s = makeState()
    s.onReceivedItems(1, json("""{"index":0,"items":[${item(100, 20, 2, 1)},${item(101, -2, 0, 1)}]}"""))
    val asked = s.availableAsks()
    assertEquals(listOf(1, 2), asked.map { it.slot })
    assertEquals(listOf(100L), asked.first { it.slot == 1 }.items)
    assertEquals(listOf(10L), asked.first { it.slot == 1 }.checked)
    s.onAvailable(asked, AvailableAnswer(mapOf(1 to 3, 2 to null)))
    assertEquals(3, s.summary("t", null).players.first { it.slot == 1 }.available)
    assertEquals(null, s.summary("t", null).players.first { it.slot == 2 }.available)
    // Nothing changed: nobody to ask
    assertEquals(emptyList(), s.availableAsks())
    // A check of slot 2: only it again; its count stays until answered
    s.onRoomUpdate(2, json("""{"checked_locations":[20]}"""))
    assertEquals(listOf(2), s.availableAsks().map { it.slot })
    assertEquals(3, s.playerDetail(1)!!.available)
    // Built again: everyone anew
    s.forgetAvailableAsks()
    assertEquals(listOf(1, 2), s.availableAsks().map { it.slot })
  }

  @Test
  fun `whether a slot's goal is in reach comes with its count, and a slot the logic doesn't say it for isn't known`() {
    val s = makeState()
    val asked = s.availableAsks()
    s.onAvailable(asked, AvailableAnswer(mapOf(1 to 3, 2 to 1), finishable = mapOf(1 to true)))
    assertEquals(true, s.summary("t", null).players.first { it.slot == 1 }.finishable)
    assertEquals(true, s.playerDetail(1)!!.finishable)
    // Its condition failed, or a logic of before: not known
    assertEquals(null, s.summary("t", null).players.first { it.slot == 2 }.finishable)
    // Asked again (a check), its goal is out of reach now: so it says, not the last answer
    s.onRoomUpdate(1, json("""{"checked_locations":[10, 11]}"""))
    s.onAvailable(s.availableAsks(), AvailableAnswer(mapOf(1 to 2), finishable = mapOf(1 to false)))
    assertEquals(false, s.summary("t", null).players.first { it.slot == 1 }.finishable)
    // An answer without it (a gateway of before) forgets it
    s.onRoomUpdate(1, json("""{"checked_locations":[10, 11, 12]}"""))
    s.onAvailable(s.availableAsks(), AvailableAnswer(mapOf(1 to 1)))
    assertEquals(null, s.playerDetail(1)!!.finishable)
  }

  @Test
  fun `a slot's count by the pack is its reachable checks, the session logic's where it doesn't judge, live while it reports`() {
    val s = makeState()
    s.connected = true
    // The session's logic: Chest B and Boss of Alice's open checks, none of Bob's
    s.onAvailable(s.availableAsks(), AvailableAnswer(mapOf(1 to 2, 2 to 0), locations = mapOf(1 to listOf(11L, 13L))))
    assertEquals(
      mapOf(1 to ("APQuest" to setOf("Chest B", "Chest C", "Boss")), 2 to ("APQuest" to setOf("Pot", "Door"))),
      s.openChecks(),
    )
    // The pack judges Chest B (not reachable) and Chest C (reachable), not Boss: that one is the session logic's
    val judged = PackCount.Live(PackJudged(setOf("Chest B", "Chest C"), setOf("Chest C")))
    var version = s.version
    s.onPackCount(1, judged)
    assertTrue(s.version > version)
    fun alice() = s.summary("t", null).players.first { it.slot == 1 }
    assertEquals(2 to true, alice().let { it.available to it.availablePack })
    s.playerDetail(1)!!.let { detail ->
      assertEquals(2, detail.available)
      assertEquals(true, detail.availablePack)
      assertEquals(listOf("Boss", "Chest C"), detail.packAvailableLocations)
      // Always the session logic's
      assertEquals(listOf("Boss", "Chest B"), detail.availableLocations)
    }
    // Bob: the session logic's alone
    assertEquals(0 to null, s.summary("t", null).players.first { it.slot == 2 }.let { it.available to it.availablePack })
    assertEquals(null, s.playerDetail(2)!!.packAvailableLocations)
    // The same answer again: nothing new for the dashboard
    version = s.version
    s.onPackCount(1, judged)
    assertEquals(version, s.version)
    // Chest C checked: only what is still open counts (the session logic's Boss)
    s.onRoomUpdate(1, json("""{"cmd":"RoomUpdate","checked_locations":[12]}"""))
    assertEquals(1, alice().available)
    assertEquals(listOf("Boss"), s.playerDetail(1)!!.packAvailableLocations)
    // Starting again, the game server not running, no answer: the last count, not live
    s.onPackCount(1, PackCount.Kept)
    assertEquals(1 to false, alice().let { it.available to it.availablePack })
    assertEquals(false, s.playerDetail(1)!!.availablePack)
    // Live again, then the tracker's connection ends: not live
    s.onPackCount(1, judged)
    assertEquals(true, alice().availablePack)
    s.connected = false
    assertEquals(false, alice().availablePack)
    s.connected = true
    s.packNotLive()
    assertEquals(false, alice().availablePack)
    // Dropped (busy, failed, no pack): the session logic's count again
    s.onPackCount(1, PackCount.Dropped)
    assertEquals(2 to null, alice().let { it.available to it.availablePack })
    assertEquals(null, s.playerDetail(1)!!.packAvailableLocations)
    assertEquals(2, s.playerDetail(1)!!.available)
  }

  @Test
  fun `a slot whose count both logics know has a choice, the pack's unless chosen, and the pack's list stays either way`() {
    val s = makeState()
    s.connected = true
    fun alice() = s.summary("t", null).players.first { it.slot == 1 }
    // The session's logic doesn't know its count yet: nothing to choose, also with the pack's count
    assertEquals(null, s.chooseAvailableBy(1, AvailableBy.OURS))
    val judged = PackCount.Live(PackJudged(setOf("Chest B", "Chest C"), setOf("Chest C")))
    s.onPackCount(1, judged)
    assertEquals(null, s.playerDetail(1)!!.availableBy)
    assertEquals(null, s.chooseAvailableBy(1, AvailableBy.OURS))
    // Both: the session's logic reaches every open check, the pack Chest C and (not judging it) Boss
    s.onAvailable(s.availableAsks(), AvailableAnswer(mapOf(1 to 3, 2 to 0), locations = mapOf(1 to listOf(11L, 12L, 13L))))
    s.playerDetail(1)!!.let { detail ->
      assertEquals(AvailableBy.PACK, detail.availableBy)
      assertEquals(2 to true, detail.available to detail.availablePack)
      assertEquals(listOf("Boss", "Chest C"), shownAvailable(detail))
      // Per viewer, never in the state's own
      assertFalse(detail.availableByChangeable)
    }
    assertEquals(2 to true, alice().let { it.available to it.availablePack })
    // Bob has no pack count, slot 9 isn't there: nothing to choose
    assertEquals(null, s.playerDetail(2)!!.availableBy)
    assertEquals(null, s.chooseAvailableBy(2, AvailableBy.OURS))
    assertEquals(null, s.chooseAvailableBy(9, AvailableBy.OURS))
    // Ours: the count and the list are the session's logic's, no pack mark; the pack's list stays (the maps)
    var version = s.version
    assertEquals(true, s.chooseAvailableBy(1, AvailableBy.OURS))
    assertTrue(s.version > version)
    assertEquals(3 to null, alice().let { it.available to it.availablePack })
    s.playerDetail(1)!!.let { detail ->
      assertEquals(AvailableBy.OURS, detail.availableBy)
      assertEquals(3 to null, detail.available to detail.availablePack)
      assertEquals(listOf("Boss", "Chest C"), detail.packAvailableLocations)
      assertEquals(listOf("Boss", "Chest B", "Chest C"), shownAvailable(detail))
      // The range route's lists as well
      assertEquals(listOf("Boss", "Chest B", "Chest C"), checksOf(detail, CheckList.AVAILABLE, ""))
      assertEquals(emptyList(), checksOf(detail, CheckList.MISSING, ""))
    }
    // The same again: nothing new for the dashboard
    version = s.version
    assertEquals(false, s.chooseAvailableBy(1, AvailableBy.OURS))
    assertEquals(version, s.version)
    // Its PopTracker goes on being heard: its count is kept, not shown
    s.onPackCount(1, PackCount.Kept)
    assertEquals(3 to null, alice().let { it.available to it.availablePack })
    // Back to the pack's: at once, as its last known count
    assertEquals(true, s.chooseAvailableBy(1, AvailableBy.PACK))
    assertEquals(2 to false, alice().let { it.available to it.availablePack })
    // The pack's count gone: nothing to choose, the choice stays for when it is back
    s.chooseAvailableBy(1, AvailableBy.OURS)
    s.onPackCount(1, PackCount.Dropped)
    assertEquals(null, s.playerDetail(1)!!.availableBy)
    assertEquals(3 to null, alice().let { it.available to it.availablePack })
    s.onPackCount(1, judged)
    assertEquals(AvailableBy.OURS, s.playerDetail(1)!!.availableBy)
    assertEquals(3 to null, alice().let { it.available to it.availablePack })
  }

  @Test
  fun `the cheats' locations available now are what the slot's count is made of, the pack's or the session logic's`() {
    val s = makeState()
    s.connected = true
    fun count(slot: Int) = s.summary("t", null).players.first { it.slot == slot }.available
    // What the cheats' list shows: the pack's where that is the count, else the session logic's
    fun listed(name: String) = s.availableNow(name)!!.let { it.pack ?: it.ours }
    // Not asked yet: neither knows
    assertEquals(AvailableNow(pack = null, ours = null, asked = false), s.availableNow("Alice"))
    // The session's logic reaches every open check of Alice's; it has no answer for Bob's game
    s.onAvailable(s.availableAsks(), AvailableAnswer(mapOf(1 to 3, 2 to null), locations = mapOf(1 to listOf(11L, 12L, 13L))))
    assertEquals(AvailableNow(pack = null, ours = listOf("Boss", "Chest B", "Chest C"), asked = true), s.availableNow("Alice"))
    assertEquals(count(1), listed("Alice")!!.size)
    assertEquals(AvailableNow(pack = null, ours = null, asked = true), s.availableNow("Bob"))
    assertEquals(null, count(2))
    // The pack judges Chest B (not reachable) and Chest C (reachable), not Boss: its list and its count, by default
    s.onPackCount(1, PackCount.Live(PackJudged(setOf("Chest B", "Chest C"), setOf("Chest C"))))
    assertEquals(listOf("Boss", "Chest C"), s.availableNow("Alice")!!.pack)
    assertEquals(listOf("Boss", "Chest C"), listed("Alice"))
    assertEquals(2, count(1))
    // The slot's choice is the session's logic: its list and its count
    s.chooseAvailableBy(1, AvailableBy.OURS)
    assertEquals(null, s.availableNow("Alice")!!.pack)
    assertEquals(listOf("Boss", "Chest B", "Chest C"), listed("Alice"))
    assertEquals(3, count(1))
    // A check leaves the list at once; the count follows when the logic is asked again (every few seconds)
    s.onRoomUpdate(1, json("""{"cmd":"RoomUpdate","checked_locations":[13]}"""))
    assertEquals(listOf("Chest B", "Chest C"), listed("Alice"))
    assertEquals(3, count(1))
    s.onAvailable(s.availableAsks(), AvailableAnswer(mapOf(1 to 2), locations = mapOf(1 to listOf(11L, 12L))))
    assertEquals(count(1), listed("Alice")!!.size)
    // Nothing reachable: an empty list
    s.onAvailable(s.logicSlots().filter { it.slot == 1 }, AvailableAnswer(mapOf(1 to 0), locations = mapOf(1 to emptyList())))
    assertEquals(emptyList(), listed("Alice"))
    assertEquals(0, count(1))
    // No such slot
    assertEquals(null, s.availableNow("Nobody"))
  }

  @Test
  fun `a slot's choice comes back with the state kept, one made since its start wins, and a state kept before reads as the pack's`() {
    fun counted(state: SessionState) = state.apply {
      connected = true
      onAvailable(availableAsks(), AvailableAnswer(mapOf(1 to 3, 2 to 2), locations = mapOf(1 to listOf(11L, 12L, 13L), 2 to listOf(20L, 21L))))
      onPackCount(1, PackCount.Live(PackJudged(setOf("Chest C"), emptySet())))
      onPackCount(2, PackCount.Live(PackJudged(setOf("Pot"), emptySet())))
    }
    val s = counted(makeState())
    assertEquals(true, s.chooseAvailableBy(1, AvailableBy.OURS))
    // Bob's chosen as it was: kept all the same
    assertEquals(false, s.chooseAvailableBy(2, AvailableBy.PACK))
    val kept = s.keptJson()
    // A history file of before has none
    assertFalse("OURS" in s.historyJson())

    val t = counted(makeState())
    assertEquals(true, t.chooseAvailableBy(2, AvailableBy.OURS))
    t.loadSaved(kept)
    t.applySaved()
    assertEquals(AvailableBy.OURS, t.playerDetail(1)!!.availableBy)
    assertEquals(3, t.summary("t", null).players.first { it.slot == 1 }.available)
    // Bob's was chosen since its start
    assertEquals(AvailableBy.OURS, t.playerDetail(2)!!.availableBy)
    // Kept again as it is now
    val u = makeState()
    u.loadSaved(t.keptJson())
    u.applySaved()
    counted(u)
    assertEquals(listOf(AvailableBy.OURS, AvailableBy.OURS), listOf(1, 2).map { u.playerDetail(it)!!.availableBy })

    // Kept by a tracker of before (no choices in it): the pack's
    val older = JsonObject(ApiJson.parseToJsonElement(kept).jsonObject - "availableBy").toString()
    val v = makeState()
    v.loadSaved(older)
    v.applySaved()
    counted(v)
    assertEquals(listOf(AvailableBy.PACK, AvailableBy.PACK), listOf(1, 2).map { v.playerDetail(it)!!.availableBy })
    assertEquals(2, v.summary("t", null).players.first { it.slot == 1 }.available)
  }

  @Test
  fun `a pack's count whose judged checks are all done, or whose pack went, is the session logic's again`() {
    val s = makeState()
    s.connected = true
    s.onAvailable(s.availableAsks(), AvailableAnswer(mapOf(1 to 2, 2 to 1), locations = mapOf(1 to listOf(11L), 2 to listOf(21L))))
    // Chest C judged not reachable, Chest B and Boss the session logic's (only Chest B)
    s.onPackCount(1, PackCount.Live(PackJudged(setOf("Chest C"), emptySet())))
    assertEquals(1 to true, s.summary("t", null).players.first { it.slot == 1 }.let { it.available to it.availablePack })
    // Chest C checked: the pack judges nothing still open
    s.onRoomUpdate(1, json("""{"cmd":"RoomUpdate","checked_locations":[12]}"""))
    assertEquals(2 to null, s.summary("t", null).players.first { it.slot == 1 }.let { it.available to it.availablePack })
    // Bob's pack is no longer in use for his game: dropped
    s.onPackCount(2, PackCount.Live(PackJudged(setOf("Pot", "Door"), setOf("Pot", "Door"))))
    assertEquals(2 to true, s.summary("t", null).players.first { it.slot == 2 }.let { it.available to it.availablePack })
    s.dropPacksOtherThan(setOf("Another Game"))
    assertEquals(1 to null, s.summary("t", null).players.first { it.slot == 2 }.let { it.available to it.availablePack })
    // A Kept or Dropped for a slot with nothing kept changes nothing
    val version = s.version
    s.onPackCount(2, PackCount.Kept)
    s.onPackCount(2, PackCount.Dropped)
    s.packNotLive()
    assertEquals(version, s.version)
  }

  @Test
  fun `a slot counts its game clients, and a tracker or text client leaving isn't one of them`() {
    val s = makeState()
    fun connections() = s.summary("t", null).players.first { it.slot == 1 }.connections
    s.onPrintJson(json("""{"type":"Join","team":0,"slot":1,"tags":["AP"]}"""))
    s.onPrintJson(json("""{"type":"Join","team":0,"slot":1,"tags":["AP","DeathLink"]}"""))
    s.onPrintJson(json("""{"type":"Join","team":0,"slot":1,"tags":["TextOnly"]}"""))
    assertEquals(2, connections())
    // MultiServer's text for a client that doesn't play ends with its tags: not a game leaving
    s.onPrintJson(json("""{"type":"Part","team":0,"slot":1,"data":[{"text":"Alice (Team #1) has stopped viewing the game. Client(0.6.8), ['TextOnly']."}]}"""))
    s.onPrintJson(json("""{"type":"Part","team":0,"slot":1,"data":[{"text":"Alice (Team #1) has stopped tracking the game. Client(0.6.8), ['Tracker']."}]}"""))
    assertEquals(2, connections())
    s.onPrintJson(json("""{"type":"Part","team":0,"slot":1,"data":[{"text":"Alice (Team #1) has left the game. Client(0.6.8), ['AP', 'DeathLink']."}]}"""))
    assertEquals(1, connections())
    assertTrue(s.summary("t", null).players.first { it.slot == 1 }.online)
    s.onPrintJson(json("""{"type":"Part","team":0,"slot":1,"data":[{"text":"Alice (Team #1) has left the game. Client(0.6.8), ['AP']."}]}"""))
    assertEquals(0, connections())
  }

  @Test
  fun `a death or trap link becomes a feed event, with its slot if the source is one`() {
    val s = makeState()
    val name = s.players[1]!!.name
    s.onBounced(json("""{"cmd":"Bounced","tags":["DeathLink"],"data":{"time":1.5,"source":"$name","cause":"$name fell\u0007 into lava"}}"""))
    s.onBounced(json("""{"cmd":"Bounced","tags":["TrapLink"],"data":{"time":2,"source":"Somebody else","trap_name":"Ice Trap"}}"""))
    // Not a link the feed shows, and one without its data
    s.onBounced(json("""{"cmd":"Bounced","tags":["RingLink"],"data":{"time":3,"source":7,"amount":1}}"""))
    s.onBounced(json("""{"cmd":"Bounced","tags":["DeathLink"]}"""))
    s.onBounced(json("""{"cmd":"Bounced","games":["Hollow Knight"],"data":{"source":"x"}}"""))
    val links = s.events.filter { it.type == EventType.LINK }
    assertEquals(listOf("DeathLink", "TrapLink"), links.map { it.link })
    assertEquals(listOf(1, null), links.map { it.slot })
    assertEquals(listOf(name, "Somebody else"), links.map { it.linkSource })
    assertEquals(listOf("$name fell into lava", "Ice Trap"), links.map { it.message })
    assertEquals(name, s.render(links[0]).playerName)
    // Counted for the slot that sent it, and for the session (also one from outside its slots)
    s.onBounced(json("""{"cmd":"Bounced","tags":["TrapLink"],"data":{"source":"$name","trap_name":"Bee Trap"}}"""))
    val summary = s.summary("t", null)
    assertEquals(1 to 1, summary.players.first { it.slot == 1 }.let { it.deaths to it.trapLinks })
    assertEquals(0 to 0, summary.players.first { it.slot == 2 }.let { it.deaths to it.trapLinks })
    assertEquals(1 to 2, summary.totals.deaths to summary.totals.trapLinks)
    assertEquals(1 to 1, s.playerDetail(1)!!.let { it.deaths to it.trapLinks })
  }

  @Test
  fun `a chat line is one line without direction controls, and cut`() {
    val s = makeState()
    // A line break that would draw a line of its own, a right-to-left override, an isolate, and very long
    val long = "x".repeat(2_000)
    s.onPrintJson(json("""{"type":"Chat","team":0,"slot":1,"message":"gg\n\nServer: restart‮ now⁦!⁩ $long"}"""))
    val chat = s.summary("t", null).events.last()
    assertEquals(EventType.CHAT, chat.type)
    val message = chat.message!!
    assertTrue(message.startsWith("gg Server: restart now! xxx"), message)
    assertEquals(MAX_CHAT, message.length)
    assertFalse(message.any { it == '\n' || it == '‮' || it == '⁦' || it.isISOControl() }, message)
    // The server's own lines too
    s.onPrintJson(json("""{"type":"ServerChat","message":"a\r\nb"}"""))
    assertEquals("a b", s.events.last().message)
  }

  @Test
  fun `an alias is one short line without direction controls, else the slot's name`() {
    val s = makeState()
    s.onRoomUpdate(1, json("""{"cmd":"RoomUpdate","players":[{"team":0,"slot":1,"alias":"Ser\nver‮${"y".repeat(100)}","name":"Alice"},
                                                    {"team":0,"slot":2,"alias":"‏\n","name":"Bob"}]}"""))
    val alice = s.players[1]!!.alias
    assertTrue(alice.startsWith("Ser veryyy"), alice)
    assertEquals(MAX_ALIAS, alice.length)
    // Nothing left: its name
    assertEquals("Bob", s.players[2]!!.alias)
    assertEquals(alice, s.summary("t", null).players.first { it.slot == 1 }.name)
  }

  @Test
  fun `a percentage is 100 only when nothing is left`() {
    assertEquals(99.9, percent(4_998, 5_000))
    assertEquals(99.9, percent(19_999, 20_000))
    assertEquals(100.0, percent(5_000, 5_000))
    assertEquals(16.7, percent(1, 6))
    assertEquals(0.0, percent(0, 0))
  }

  @Test
  fun `the gateway's events are taken in their order, each once, with their own times`() {
    val s = makeState()
    val join = """{"cmd":"PrintJSON","type":"Join","team":0,"slot":1,"tags":["AP"]}"""
    s.onServerEvent(5, 1_000, "start", "")
    s.onServerEvent(6, 2_000, "packet", join)
    s.onServerEvent(7, 3_000, "packet", """{"cmd":"PrintJSON","type":"Release","team":0,"slot":2}""")
    s.onServerEvent(8, 4_000, "packet", """{"cmd":"Bounced","tags":["DeathLink"],"data":{"source":"x","cause":"fell"}}""")
    // Heard again (the same ID, or an older one): not taken twice
    s.onServerEvent(6, 9_000, "packet", join)
    assertEquals(8, s.serverCursor)
    assertEquals(listOf(EventType.JOIN to 2_000L, EventType.RELEASE to 3_000L, EventType.LINK to 4_000L), s.events.map { it.type to it.ts })
    assertEquals(1, s.players[1]!!.online)
    assertEquals(2_000L, s.playerDetail(1)!!.sessions.single().start)
    // The game server ends: nobody is connected, the session ended then; its next start changes nothing more
    s.onServerEvent(9, 60_000, "stop", "")
    assertEquals(0, s.players[1]!!.online)
    assertEquals(60_000L, s.playerDetail(1)!!.sessions.single().end)
    s.onServerEvent(10, 70_000, "start", "")
    assertEquals(60_000L, s.playerDetail(1)!!.sessions.single().end)
    // The tracker's own connection going away doesn't say who plays
    s.onServerEvent(11, 80_000, "packet", join)
    s.onTrackerDisconnected()
    assertEquals(1, s.players[1]!!.online)
  }

  @Test
  fun `an event that can't be taken is passed over, and the ones after it are taken`() {
    val s = makeState()
    // An ItemSend without its receiver (a buggy apworld's), and a Goal without its slot
    s.onServerEvent(1, 1_000, "packet", """{"cmd":"PrintJSON","type":"ItemSend","item":${item(100, 20, 2, 1)}}""")
    s.onServerEvent(2, 2_000, "packet", """{"cmd":"PrintJSON","type":"Goal","team":0}""")
    assertEquals(2, s.serverCursor)
    s.onServerEvent(3, 3_000, "packet", """{"cmd":"PrintJSON","type":"Join","team":0,"slot":1,"tags":["AP"]}""")
    assertEquals(3, s.serverCursor)
    assertEquals(listOf(EventType.JOIN to 3_000L), s.events.map { it.type to it.ts })
    assertEquals(1, s.players[1]!!.online)
    assertFalse(20L in s.players[2]!!.checked)
  }

  @Test
  fun `a session comes back from room json and its events alone, before any connection, the same as heard live`() {
    fun join(slot: Int) = """{"cmd":"PrintJSON","type":"Join","team":0,"slot":$slot,"tags":["AP"]}"""
    fun part(slot: Int) = """{"cmd":"PrintJSON","type":"Part","team":0,"slot":$slot,"data":[{"text":"X (Team #1) has left the game. Client(0.6.8), ['AP']."}]}"""
    val events = listOf(
      "start" to "",
      "packet" to join(1), "packet" to join(1), "packet" to join(2),
      "packet" to """{"cmd":"PrintJSON","type":"ItemSend","receiving":2,"item":${item(100, 11, 1, 1)}}""",
      "packet" to """{"cmd":"PrintJSON","type":"Goal","team":0,"slot":2}""",
      "packet" to part(2), "packet" to part(1),
      "cheat" to """{"message":"Alice gave Sword to Bob","action":"item","by":"Alice","role":"administrator","slot":"Bob","value":"Sword"}""",
    )
    val room = net.eratiem.randogeddon.server.session.Room(
      "1234",
      listOf(
        net.eratiem.randogeddon.server.session.RoomSlot(1, "Alice", "APQuest", 1),
        net.eratiem.randogeddon.server.session.RoomSlot(2, "Bob", "APQuest", 1),
        net.eratiem.randogeddon.server.session.RoomSlot(3, "Link", "APQuest", 2),
      ),
    )
    val s = SessionState { 0L }
    s.prepare(room)
    events.forEachIndexed { i, (kind, payload) -> s.onServerEvent(i + 1L, (i + 1) * 1_000L, kind, payload) }
    assertEquals(listOf(1, 0), listOf(s.players[1]!!.online, s.players[2]!!.online))
    assertEquals(4_000L, s.playerDetail(2)!!.sessions.single().start)
    assertEquals(6_000L, s.players[2]!!.goalAt)
    assertEquals(5_000L, s.players[1]!!.firstCheckAt)
    assertEquals(
      listOf(EventType.JOIN, EventType.JOIN, EventType.JOIN, EventType.ITEM, EventType.GOAL, EventType.PART, EventType.PART, EventType.CHEAT),
      s.events.map { it.type },
    )
    assertEquals("Alice gave Sword to Bob" to 9_000L, s.events.last().let { it.message to it.ts })
    // The first connection finds the same seed: nothing it brought back is lost, and its own data is added
    assertFalse(s.onRoomInfo(roomInfo))
    s.onConnected(1, connected(1, listOf(10), listOf(11, 12, 13)))
    assertEquals(1, s.players[1]!!.online)
    assertEquals(8, s.events.size)
    assertEquals(4, s.summary("t", null).players[0].total)
    // A slot not in room.json, or room.json of another seed: nothing
    s.prepare(net.eratiem.randogeddon.server.session.Room("other", listOf(net.eratiem.randogeddon.server.session.RoomSlot(9, "X", "APQuest", 1))))
    assertEquals(null, s.players[9])
  }

  @Test
  fun `join and part ignore trackers`() {
    val s = makeState()
    s.onPrintJson(json("""{"type":"Join","team":0,"slot":1,"tags":["Tracker"]}"""))
    // The gateway's PopTracker of a slot, as the gateway lets it connect: neither online nor a line in the feed
    s.onPrintJson(json("""{"type":"Join","team":0,"slot":1,"tags":["PopTracker","Tracker","NoText"]}"""))
    s.onPrintJson(json("""{"type":"Part","team":0,"slot":1,"data":[{"text":"Alice (Team #1) has stopped tracking the game. Client(0.6.8), ['PopTracker', 'Tracker', 'NoText']."}]}"""))
    assertEquals(0, s.players[1]!!.online)
    assertTrue(s.events.isEmpty())
    s.onPrintJson(json("""{"type":"Join","team":0,"slot":1,"tags":["AP"]}"""))
    assertEquals(1, s.players[1]!!.online)
    s.onPrintJson(json("""{"type":"Part","team":0,"slot":1}"""))
    s.onPrintJson(json("""{"type":"Part","team":0,"slot":1}""")) // a tracker leaving: no underflow
    assertEquals(0, s.players[1]!!.online)
    assertEquals(listOf(EventType.JOIN, EventType.PART), s.events.map { it.type })
  }

  @Test
  fun `a slot's state is the first that applies, in their order`() {
    val s = makeState()
    fun status(slot: Int) = s.summary("t", null).players.first { it.slot == slot }.status
    fun print(text: String, at: Long) = s.onPrintJson(json(text), now = at)
    // Never connected, no check: not started; a check alone doesn't make it started either
    assertEquals(PlayerStatus.NOT_STARTED, status(2))
    // Connected: online; gone again with a check: idle; gone without one: not started
    print("""{"type":"Join","team":0,"slot":2,"tags":["AP"]}""", 1_000)
    assertEquals(PlayerStatus.ONLINE, status(2))
    print("""{"type":"Part","team":0,"slot":2}""", 2_000)
    assertEquals(PlayerStatus.NOT_STARTED, status(2))
    assertEquals(PlayerStatus.NOT_STARTED, status(1)) // checked 1 location, but never connected
    print("""{"type":"Join","team":0,"slot":1,"tags":["AP"]}""", 3_000)
    print("""{"type":"ItemSend","receiving":1,"item":${item(100, 11, 1, 1)}}""", 4_000)
    print("""{"type":"Part","team":0,"slot":1}""", 5_000)
    assertEquals(PlayerStatus.IDLE, status(1))
    assertEquals(4_000L, s.summary("t", null).players[0].lastCheckAt)
    // The client's status doesn't make it online any more
    s.onSetReply("_read_client_status_0_1", JsonPrimitive(ClientStatus.READY + 10))
    assertEquals(PlayerStatus.IDLE, status(1))
    // Its goal, locations left: goal
    print("""{"type":"Goal","team":0,"slot":1}""", 10_000)
    assertEquals(PlayerStatus.GOAL, status(1))
    // Released right at its goal (release mode auto) and so complete: complete, since then
    print("""{"type":"Release","team":0,"slot":1}""", 10_000)
    assertEquals(PlayerStatus.GOAL, status(1)) // the release's checks arrive after it
    for (location in listOf(12, 13)) print("""{"type":"ItemSend","receiving":2,"item":${item(100, location, 1, 0)}}""", 10_100)
    assertEquals(PlayerStatus.COMPLETE, status(1))
    assertEquals(10_100L, s.summary("t", null).players[0].completedAt)
    // Released before its goal: released, and that wins over complete
    print("""{"type":"Release","team":0,"slot":2}""", 20_000)
    s.onRoomUpdate(2, json("""{"cmd":"RoomUpdate","checked_locations":[20,21]}"""))
    assertEquals(PlayerStatus.RELEASED, status(2))
    assertEquals(20_000L, s.summary("t", null).players[1].releasedAt)
    assertEquals(2, s.summary("t", null).totals.goals)
  }

  @Test
  fun `a release by hand after the goal is released, the automatic one at it complete`() {
    val s = makeState()
    s.onPrintJson(json("""{"type":"Goal","team":0,"slot":1}"""), now = 1_000)
    s.onPrintJson(json("""{"type":"Release","team":0,"slot":1}"""), now = 1_000 + 60_000)
    s.onRoomUpdate(1, json("""{"cmd":"RoomUpdate","checked_locations":[11,12,13]}"""))
    assertEquals(PlayerStatus.RELEASED, s.summary("t", null).players[0].status)
    // A slot whose goal came from its status only (data storage, before the Goal message was heard)
    s.onSetReply("_read_client_status_0_2", JsonPrimitive(ClientStatus.GOAL))
    assertEquals(PlayerStatus.GOAL, s.summary("t", null).players[1].status)
    assertTrue(s.allDone())
  }

  @Test
  fun `items sent and links are counted for the tiles, the starting inventory isn't`() {
    val s = makeState()
    s.onReceivedItems(1, json("""{"index":0,"items":[${item(100, 20, 2, 1)},${item(101, 21, 2, 4)},${item(101, -2, 0, 1)}]}"""))
    s.onBounced(json("""{"cmd":"Bounced","tags":["DeathLink"],"data":{"source":"Alice"}}"""))
    s.onBounced(json("""{"cmd":"Bounced","tags":["DeathLink"],"data":{"source":"Bob"}}"""))
    s.onBounced(json("""{"cmd":"Bounced","tags":["TrapLink"],"data":{"source":"Bob","trap_name":"Ice Trap"}}"""))
    val totals = s.summary("t", null).totals
    assertEquals(listOf(2, 1, 1), listOf(totals.itemsSent, totals.progressionSent, totals.trapsSent))
    assertEquals(2 to 1, totals.deaths to totals.trapLinks)
  }

  @Test
  fun `a slot's progression checks and what it sent come from scouting its own locations, without totals for its players`() {
    val s = makeState()
    // Alice's world: two progression items for Bob, one for herself, a filler; Bob's: one progression item for Alice
    s.onLocationInfo(1, json("""{"cmd":"LocationInfo","locations":[${item(100, 10, 2, 1)},${item(101, 11, 2, 1)},${item(100, 12, 1, 1)},${item(102, 13, 1, 0)}]}"""))
    // Alice's own world: three progression locations (she checked one, which was for Bob: sent)
    fun own(slot: Int) = s.summary("t", null).players.first { it.slot == slot }
      .let { listOf(it.progressionChecks, it.progressionChecked, it.sent) }
    assertEquals(listOf(3, 1, 1), own(1))
    assertEquals(listOf(null, 0, null), own(2)) // Bob's world isn't scouted yet
    s.onLocationInfo(2, json("""{"cmd":"LocationInfo","locations":[${item(100, 20, 1, 1)},${item(103, 21, 2, 4)}]}"""))
    assertEquals(listOf(1, 0, 0), own(2))
    assertEquals(listOf(3, 1, 1), s.playerDetail(1)!!.let { listOf(it.progressionChecks, it.progressionChecked, it.sent) })
    // Received from a location counts, the starting inventory doesn't
    s.onReceivedItems(1, json("""{"index":0,"items":[${item(100, 12, 1, 1)},${item(100, -2, 0, 1)}]}"""))
    assertEquals(1, s.summary("t", null).players[0].progressionReceived)
    assertEquals(1, s.playerDetail(1)!!.progressionReceived)
    // The pills count every item, as the panel lists them: received (the starting inventory too), and what its own
    // locations held
    assertEquals(listOf(2, 1), s.summary("t", null).players[0].let { listOf(it.itemsReceived, it.itemsSent) })
    assertEquals(listOf(2, 1), s.playerDetail(1)!!.let { listOf(it.items.size, it.sentItems.size) })
    // A slot without locations is scouted at once
    val t = makeState()
    t.onNothingToScout(2)
    assertEquals(0, t.summary("t", null).players[1].progressionChecks)
  }

  @Test
  fun `an archive of before reads playing as online`() {
    assertEquals(PlayerStatus.ONLINE, ApiJson.decodeFromString(PlayerStatus.serializer(), "\"playing\""))
    assertEquals("\"online\"", ApiJson.encodeToString(PlayerStatus.serializer(), PlayerStatus.ONLINE))
  }

  @Test
  fun `hints are deduplicated across slots`() {
    val s = makeState()
    val hint = """{"receiving_player":1,"finding_player":2,"location":21,"item":101,"found":false,
                   "entrance":"","item_flags":1,"status":30,"class":"Hint"}"""
    s.onSetReply("_read_hints_0_1", element("[$hint]"))
    s.onSetReply("_read_hints_0_2", element("[$hint]"))
    assertEquals(1, s.renderHints().size)
    s.onSetReply("_read_hints_0_2", element("[${hint.replace("\"found\":false", "\"found\":true")}]"))
    val h = s.renderHints().single()
    assertTrue(h.found)
    assertEquals(listOf("Key", "Door", "Bobby"), listOf(h.itemName, h.locationName, h.finderName))
  }

  @Test
  fun `a hint of only the slot is a row without its location, found when checked, until a hint of Archipelago's names it`() {
    val s = makeState()
    val slotHint = s.slotHintOf("Alice", "Bob", "Key", "Door")!!
    assertEquals(SlotHint(1, 2, 101, 21), slotHint)
    assertEquals(null, s.slotHintOf("Alice", "Bob", "Key", "Nowhere"))
    s.onCheat("Ada hinted Key for Alice", CheatAction.HINT, "Ada", "administrator", "Alice", "Key", now = 5, slotHint = slotHint)
    // Its event read back changes nothing
    s.onSlotHint(slotHint)
    val row = s.renderHints().single()
    assertTrue(row.slotOnly)
    assertEquals(listOf<Any>(0L, "", ""), listOf(row.location, row.locationName, row.entrance))
    assertEquals(listOf("Key", "Bobby", "Alice"), listOf(row.itemName, row.finderName, row.receiverName))
    assertFalse(row.found)
    // Hinted by its slot alone: for the next hint of only the slot, not for one with its location
    assertEquals(mapOf("Bob" to setOf("Door")), s.slotHintedLocations())
    assertEquals(emptyMap(), s.hintedLocations())

    // Nothing sent out has its location: the hints, the feed's hint line (the cheat line names the item), the archive
    val summary = s.summary("t", null)
    val line = summary.events.single { it.type == EventType.HINT }
    assertEquals(listOf("Alice", "Key", "Bobby"), listOf(line.receiverName, line.itemName, line.finderName))
    assertEquals(null, line.location)
    assertEquals(null, line.locationName)
    assertEquals("Key", summary.events.single { it.type == EventType.CHEAT }.cheatValue)
    val sent = ApiJson.encodeToString(ArchivedSession.serializer(), ArchivedSession(summary, emptyList()))
    assertFalse("Door" in sent)
    assertFalse("21" in sent.substringAfter("\"hints\""))

    // Found once its location is checked
    s.onRoomUpdate(2, json("""{"cmd":"RoomUpdate","checked_locations":[21]}"""))
    assertTrue(s.renderHints().single().found)

    // A hint of Archipelago's for it (a full hint, a player's, a game's): the same row, with its location
    s.onSetReply("_read_hints_0_1", element(
      """[{"receiving_player":1,"finding_player":2,"location":21,"item":101,"found":true,
           "entrance":"","item_flags":1,"status":40,"class":"Hint"}]"""
    ))
    val upgraded = s.renderHints().single()
    assertFalse(upgraded.slotOnly)
    assertEquals(listOf<Any>(21L, "Door", true), listOf(upgraded.location, upgraded.locationName, upgraded.found))
  }

  @Test
  fun `a hint of only the slot comes back after a restart, from its event and from the state kept`() {
    val line = CheatLine("Ada hinted Key for Alice", CheatAction.HINT, "Ada", "administrator", "Alice", "Key", SlotHint(1, 2, 101, 21))
    val payload = ApiJson.encodeToString(CheatLine.serializer(), line)
    val s = makeState()
    s.onServerEvent(1, 1_000, "cheat", payload)
    val rows = s.renderHints()
    assertTrue(rows.single().slotOnly)
    assertEquals(listOf(EventType.CHEAT, EventType.HINT), s.events.map { it.type })

    // Its event replayed
    val t = makeState()
    t.onServerEvent(1, 1_000, "cheat", payload)
    assertEquals(rows, t.renderHints())

    // The state kept with the live snapshot, its event not taken twice
    val u = makeState()
    u.loadSaved(s.keptJson())
    u.applySaved()
    u.onServerEvent(1, 1_000, "cheat", payload)
    assertEquals(rows, u.renderHints())
    assertEquals(mapOf("Bob" to setOf("Door")), u.slotHintedLocations())
    assertEquals(listOf(EventType.CHEAT, EventType.HINT), u.events.map { it.type })
  }

  @Test
  fun `a cheat for several is one feed line with its count, from its event and straight, one of before without`() {
    val several = CheatLine(
      "Ada checked 12 locations in Alice: Grass 1, Grass 2, Grass 3, …", CheatAction.LOCATION, "Ada", "administrator", "Alice",
      "Grass 1, Grass 2, Grass 3", count = 12,
    )
    val before = """{"message":"Ada gave Key to Alice","action":"item","by":"Ada","role":"administrator","slot":"Alice","value":"Key"}"""
    val s = makeState()
    s.onServerEvent(1, 1_000, "cheat", ApiJson.encodeToString(CheatLine.serializer(), several))
    s.onServerEvent(2, 2_000, "cheat", before)
    s.onCheat("Ada gave 5 × Key, Sword to Alice", CheatAction.ITEM, "Ada", "administrator", "Alice", "5 × Key, Sword", now = 3_000, count = 6)
    val cheats = s.summary("t", null).events.filter { it.type == EventType.CHEAT }.sortedBy { it.ts }
    assertEquals(listOf(12, null, 6), cheats.map { it.cheatCount })
    assertEquals(listOf("Grass 1, Grass 2, Grass 3", "Key", "5 × Key, Sword"), cheats.map { it.cheatValue })
  }

  /** An `ItemSend` of [location] of [sender]'s world, holding an item for [receiver], as the gateway keeps it. */
  private fun send(location: Int, sender: Int = 1, receiver: Int = sender) =
    """{"cmd":"PrintJSON","type":"ItemSend","receiving":$receiver,"item":${item(100, location, sender, 1)}}"""

  /** The line a location cheat keeps before its commands: its checks, no feed line. */
  private fun dueLine(vararg checks: Pair<Int, Long>): String {
    val due = checks.map { (slot, location) -> CheckedLocation(slot, location) }
    return ApiJson.encodeToString(CheatLine.serializer(), CheatLine("", CheatAction.LOCATION, checks = due))
  }

  @Test
  fun `a location cheat's sends of the slot's own items leave it offline, from its events and straight`() {
    val line = CheatLine(
      "Ada checked Chest B, Chest C in Alice", CheatAction.LOCATION, "Ada", "administrator", "Alice",
      "Chest B, Chest C", count = 2,
    )
    val s = makeState()
    s.onServerEvent(1, 1_000, "cheat", dueLine(1 to 11L, 1 to 12L))
    s.onServerEvent(2, 2_000, "packet", send(11))
    s.onServerEvent(3, 2_000, "packet", send(12))
    s.onServerEvent(4, 3_000, "cheat", ApiJson.encodeToString(CheatLine.serializer(), line))
    val alice = s.players.getValue(1)
    assertEquals(0, alice.online)
    assertTrue(alice.sessions.isEmpty())
    // Checked as ever, but no activity of the player's
    assertTrue(alice.checked.containsAll(listOf(11L, 12L)))
    assertEquals(2_000L, alice.lastCheckAt)
    assertEquals(null, alice.lastActivity)
    // The line kept before the commands is no feed line
    assertEquals(listOf(EventType.ITEM, EventType.ITEM, EventType.CHEAT), s.events.map { it.type })
    assertEquals(0, s.summary("t", null).totals.online)

    // Straight into the state (without the events), a location checked to the slot from another world too
    val t = makeState()
    t.onCheat("", CheatAction.LOCATION, now = 1_000, checks = listOf(CheckedLocation(1, 13), CheckedLocation(2, 20)))
    t.onPrintJson(json(send(13)), now = 2_000)
    t.onPrintJson(json(send(20, sender = 2, receiver = 1)), now = 2_000)
    assertEquals(listOf(0, 0), listOf(t.players.getValue(1).online, t.players.getValue(2).online))
    assertTrue(t.events.none { it.type == EventType.CHEAT })
  }

  @Test
  fun `a real join still makes the slot online while a location cheat's sends are due`() {
    val s = makeState()
    s.onServerEvent(1, 1_000, "cheat", dueLine(1 to 11L))
    s.onServerEvent(2, 2_000, "packet", """{"cmd":"PrintJSON","type":"Join","team":0,"slot":1,"tags":["AP"]}""")
    s.onServerEvent(3, 3_000, "packet", send(11))
    val alice = s.players.getValue(1)
    assertEquals(1, alice.online)
    assertEquals(false, alice.openSession?.implicit)
    assertEquals(2_000L, alice.lastActivity)
  }

  @Test
  fun `an own item sent from a location the cheat didn't check still makes the slot online`() {
    val s = makeState()
    s.onServerEvent(1, 1_000, "cheat", dueLine(1 to 11L))
    s.onServerEvent(2, 2_000, "packet", send(12))
    val alice = s.players.getValue(1)
    assertEquals(1, alice.online)
    assertEquals(true, alice.openSession?.implicit)
    assertEquals(2_000L, alice.lastActivity)

    // A cheat's send counts once: the same location sent again is the player's
    val t = makeState()
    t.onServerEvent(1, 1_000, "cheat", dueLine(1 to 11L))
    t.onServerEvent(2, 2_000, "packet", send(11))
    assertEquals(0, t.players.getValue(1).online)
    t.onServerEvent(3, 3_000, "packet", send(11))
    assertEquals(1, t.players.getValue(1).online)

    // The game server's start: a cheat's sends not come by then never come
    val u = makeState()
    u.onServerEvent(1, 1_000, "cheat", dueLine(1 to 11L))
    u.onServerEvent(2, 2_000, "start", "")
    u.onServerEvent(3, 3_000, "packet", send(11))
    assertEquals(1, u.players.getValue(1).online)
  }

  @Test
  fun `a location cheat's due sends are kept with the live snapshot`() {
    val s = makeState()
    s.onServerEvent(1, 1_000, "cheat", dueLine(1 to 11L))
    val u = makeState()
    u.loadSaved(s.keptJson())
    u.applySaved()
    u.onServerEvent(2, 2_000, "packet", send(11))
    assertEquals(0, u.players.getValue(1).online)
    assertTrue(11L in u.players.getValue(1).checked)
  }

  @Test
  fun `a cheat line of before reads without its checks, one with them survives encoding`() {
    val before = """{"message":"Ada checked Chest B in Alice","action":"location","by":"Ada","role":"administrator",
      "slot":"Alice","value":"Chest B"}"""
    assertEquals(null, ApiJson.decodeFromString(CheatLine.serializer(), before).checks)
    val line = CheatLine("", CheatAction.LOCATION, checks = listOf(CheckedLocation(1, 11), CheckedLocation(2, 20)))
    val encoded = ApiJson.encodeToString(CheatLine.serializer(), line)
    assertEquals(line, ApiJson.decodeFromString(CheatLine.serializer(), encoded))
    // Read back as an event, the line of before is a feed line as ever and leaves nothing due
    val s = makeState()
    s.onServerEvent(1, 1_000, "cheat", before)
    s.onServerEvent(2, 2_000, "packet", send(11))
    assertEquals(1, s.players.getValue(1).online)
    assertEquals(listOf(EventType.CHEAT, EventType.ITEM), s.events.map { it.type })
  }

  @Test
  fun `the server's chat line of a hint of only the slot isn't shown, whichever event came first, other server lines are`() {
    val line = CheatLine("Ada hinted Key for Alice", CheatAction.HINT, "Ada", "administrator", "Alice", "Key", SlotHint(1, 2, 101, 21))
    val cheat = ApiJson.encodeToString(CheatLine.serializer(), line)
    // What MultiServer says to everyone, as the gateway keeps it
    fun serverChat(message: String) = """{"cmd":"PrintJSON","type":"ServerChat","data":[{"text":"[Server]: $message"}],"message":"$message"}"""
    val said = "Hint: Alice's Key is somewhere in Bobby's world."
    fun shown(s: SessionState) = s.summary("t", null).events.map { it.type to it.message }
    val chatFirst = makeState().apply {
      onServerEvent(1, 1_000, "packet", serverChat(said))
      onServerEvent(2, 2_000, "cheat", cheat)
      onServerEvent(3, 3_000, "packet", serverChat("Restart in 5 minutes"))
    }
    val cheatFirst = makeState().apply {
      onServerEvent(1, 1_000, "cheat", cheat)
      onServerEvent(2, 2_000, "packet", serverChat(said))
      onServerEvent(3, 3_000, "packet", serverChat("Restart in 5 minutes"))
    }
    assertEquals(said, chatFirst.chatLineOf(line.slotHint!!))
    for (s in listOf(chatFirst, cheatFirst)) {
      assertEquals(
        listOf(EventType.CHEAT to "Ada hinted Key for Alice", EventType.HINT to null, EventType.CHAT to "Restart in 5 minutes"),
        shown(s),
      )
      // Kept, only not shown
      assertEquals(4, s.events.size)
    }
    // A player's chat line of the same text stays
    cheatFirst.onPrintJson(json("""{"type":"Chat","team":0,"slot":1,"message":"$said"}"""))
    assertEquals(EventType.CHAT to said, shown(cheatFirst).last())
  }

  @Test
  fun `a new seed resets the state`() {
    val s = makeState()
    s.onPrintJson(json("""{"type":"Goal","team":0,"slot":1}"""))
    assertFalse(s.onRoomInfo(roomInfo))
    assertTrue(s.events.isNotEmpty())
    assertTrue(s.onRoomInfo(json(roomInfo.toString().replace("\"1234\"", "\"9999\""))))
    assertTrue(s.events.isEmpty() && s.players.isEmpty())
  }

  @Test
  fun `history survives a restart for the same seed only`() {
    val s = makeState()
    s.onPrintJson(json("""{"type":"Goal","team":0,"slot":1}"""), now = 100)
    val saved = s.historyJson()

    val t = SessionState { 0L }
    t.loadSaved(saved)
    t.onRoomInfo(roomInfo)
    t.onConnected(1, connected(1, listOf(10), listOf(11, 12, 13)))
    t.onPrintJson(json("""{"type":"Chat","team":0,"slot":1,"message":"hi"}"""), now = 200)
    t.applySaved()
    assertEquals(listOf(EventType.GOAL, EventType.CHAT), t.events.map { it.type })
    assertEquals(listOf(1L, 2L), t.events.map { it.id })
    assertEquals(100L, t.players[1]!!.lastActivity) // restored; chat is not "activity"

    val u = SessionState { 0L }
    u.loadSaved(saved)
    u.onRoomInfo(json(roomInfo.toString().replace("\"1234\"", "\"other\"")))
    u.applySaved()
    assertTrue(u.events.isEmpty()) // history of another seed is ignored
  }

  /** Alice plays two worlds, one of them locked; slot 4 is the World Locks slot holding its key. */
  private fun lockedSession(): SessionState {
    val slotInfo = """{"1":{"name":"Alice-Quest","game":"APQuest","type":1},
                       "2":{"name":"Alice-Locked","game":"APQuest","type":1},
                       "3":{"name":"Bob","game":"APQuest","type":1},
                       "4":{"name":"Locks","game":"World Locks","type":1}}"""
    fun connected(slot: Int, checked: List<Int>, missing: List<Int>) = json(
      """{"cmd":"Connected","team":0,"slot":$slot,"players":[],"slot_info":$slotInfo,
         "checked_locations":$checked,"missing_locations":$missing}"""
    )
    return SessionState { 0L }.apply {
      onRoomInfo(roomInfo)
      onConnected(1, connected(1, listOf(), listOf(10, 11)))
      onConnected(2, connected(2, listOf(), listOf(10, 11)))
      onConnected(3, connected(3, listOf(), listOf(10, 11)))
      onConnected(4, connected(4, listOf(), listOf()))
      onDataPackage(json(
        """{"data":{"games":{"APQuest":{"item_name_to_id":{"Sword":100},"location_name_to_id":{"Chest A":10,"Chest B":11}},
             "World Locks":{"item_name_to_id":{"World Key 1":7400000},"location_name_to_id":{}}}}}"""
      ))
      onSetReply("_read_slot_data_4", element("""{"locks":{"World Key 1":"Alice-Locked"}}"""))
    }
  }

  /**
   * A Lockageddon room: slot 5 is the Lockageddon slot. Alice-Locked has two keys (any one opens it), Bob (The Wind
   * Waker) one, and one key opens Carol (APQuest) and Dave (The Wind Waker) together.
   */
  private fun lockageddonSession(aliceMissing: List<Int> = emptyList()): SessionState {
    val slotInfo = """{"1":{"name":"Alice-Locked","game":"APQuest","type":1},
                       "2":{"name":"Bob","game":"The Wind Waker","type":1},
                       "3":{"name":"Carol","game":"APQuest","type":1},
                       "4":{"name":"Dave","game":"The Wind Waker","type":1},
                       "5":{"name":"Lockageddon","game":"Lockageddon","type":1}}"""
    fun connected(slot: Int) = json(
      """{"cmd":"Connected","team":0,"slot":$slot,"players":[],"slot_info":$slotInfo,
         "checked_locations":[],"missing_locations":${if (slot == 1) aliceMissing else emptyList()}}"""
    )
    return SessionState { 0L }.apply {
      onRoomInfo(roomInfo)
      (1..5).forEach { onConnected(it, connected(it)) }
      onDataPackage(json(
        """{"data":{"games":{"APQuest":{"item_name_to_id":{"Sword":100},"location_name_to_id":{"Chest A":10,"Chest B":11}},
             "The Wind Waker":{"item_name_to_id":{},"location_name_to_id":{}},
             "Lockageddon":{"item_name_to_id":{"Lockageddon Key 1":7500000,"Lockageddon Key 2":7500001,
               "Boat 3":7501002,"Lockageddon Key 4":7500003},"location_name_to_id":{}}}}}"""
      ))
      onSetReply(
        "_read_slot_data_5",
        element(
          """{"locks":{"Lockageddon Key 1":{"slots":["Alice-Locked"],"location":"Key Location 1","location_id":7600000},
                        "Lockageddon Key 2":{"slots":["Alice-Locked"],"location":"Key Location 2","location_id":7600001},
                        "Boat 3":{"slots":["Bob"],"location":"Key Location 3","location_id":7600002},
                        "Lockageddon Key 4":{"slots":["Carol","Dave"],"location":"Key Location 4","location_id":7600003}}}"""
        ),
      )
    }
  }

  @Test
  fun `a key hinted by its slot alone is a row and a lock hint without its location, and stays so after a restart`() {
    val s = lockedSession()
    val hint = s.slotHintOf("Locks", "Bob", "World Key 1", "Chest B")!!
    assertEquals(SlotHint(4, 3, 7400000, 11), hint)
    assertEquals("Hint: the key to Alice-Locked is somewhere in Bob's world.", s.chatLineOf(hint))
    assertEquals(listOf("World Key 1"), s.keysTo("Alice-Locked"))
    s.onCheat(
      "Ada hinted where the key to Alice-Locked is: in Bob", CheatAction.KEY_HINT, "Ada", "administrator", "Alice-Locked", "in Bob",
      now = 5, slotHint = hint,
    )
    val row = s.renderHints().single()
    assertTrue(row.slotOnly)
    assertEquals(listOf<Any>(0L, ""), listOf(row.location, row.locationName))
    assertEquals(listOf(s.displayItemName(7400000, 4), "Bob", "Alice-Locked"), listOf(row.itemName, row.finderName, row.receiverName))
    assertEquals(mapOf("Bob" to setOf("Chest B")), s.slotHintedLocations())
    assertEquals(emptyMap(), s.hintedLocations())
    val summary = s.summary("t", null)
    val lock = summary.players.single { it.name == "Alice-Locked" }.lock!!
    assertFalse(lock.unlocked)
    assertEquals(listOf("Bob", null, "Bob"), listOf(lock.hintSlot, lock.hintLocation, lock.hintedAt))
    assertEquals(listOf("Alice-Locked"), s.lockedSlots().map { it.first })
    // Nothing sent out has its location
    assertFalse("Chest B" in ApiJson.encodeToString(ArchivedSession.serializer(), ArchivedSession(summary, emptyList())))

    // After a restart: from the state kept with the live snapshot
    val u = lockedSession()
    u.loadSaved(s.keptJson())
    u.applySaved()
    assertEquals(s.renderHints(), u.renderHints())
    assertEquals(lock, u.summary("t", null).players.single { it.name == "Alice-Locked" }.lock)
  }

  @Test
  fun `a SyncLock's key hinted by its slot alone names both worlds, in one row`() {
    val s = lockageddonSession(aliceMissing = listOf(10, 11))
    assertEquals(listOf("Lockageddon Key 1", "Lockageddon Key 2"), s.keysTo("Alice-Locked"))
    assertEquals("Key and Boat for Carol and Dave", s.keyDisplayName("Lockageddon Key 4", "Lockageddon"))
    val hint = s.slotHintOf("Lockageddon", "Alice-Locked", "Lockageddon Key 4", "Chest A")!!
    assertEquals("Hint: the key to Carol and Dave is somewhere in Alice-Locked's world.", s.chatLineOf(hint))
    s.onCheat("Ada hinted where the key to Carol is: in Alice-Locked", CheatAction.KEY_HINT, "Ada", "administrator", "Carol", "in Alice-Locked", slotHint = hint)
    // The same key's hint again (for Dave) adds no row
    s.onCheat("Ada hinted where the key to Dave is: in Alice-Locked", CheatAction.KEY_HINT, "Ada", "administrator", "Dave", "in Alice-Locked", slotHint = hint)
    val row = s.renderHints().single()
    assertEquals(listOf("Carol and Dave", "Alice-Locked", ""), listOf(row.receiverName, row.finderName, row.locationName))
    val locks = s.summary("t", null).players.associate { it.name to it.lock!! }
    assertEquals(listOf("Alice-Locked", "Alice-Locked"), listOf(locks["Carol"]!!.hintSlot, locks["Dave"]!!.hintSlot))
    assertEquals(listOf(null, null), listOf(locks["Carol"]!!.hintLocation, locks["Dave"]!!.hintLocation))
    assertEquals(null, locks["Alice-Locked"]!!.hintSlot)

    // After a restart: the same row and locks
    val u = lockageddonSession(aliceMissing = listOf(10, 11))
    u.loadSaved(s.keptJson())
    u.applySaved()
    assertEquals(s.renderHints(), u.renderHints())
    assertEquals(locks, u.summary("t", null).players.associate { it.name to it.lock!! })
  }

  /** [finder] finds the key [item] (the [index]th the Lockageddon slot receives) at [ts]. */
  private fun SessionState.keyReceived(item: Long, finder: Int, ts: Long, index: Int) {
    onPrintJson(json("""{"type":"ItemSend","receiving":5,"item":${item(item.toInt(), 11, finder, 1)}}"""), now = ts)
    onReceivedItems(5, json("""{"index":$index,"items":[${item(item.toInt(), 11, finder, 1)}]}"""))
  }

  @Test
  fun `a Lockageddon room names its keys with the games' words and the number, and any one key opens a world`() {
    val s = lockageddonSession()
    assertEquals(setOf(5), s.lockSlots())
    val summary = s.summary("t", null, emptyMap())
    assertEquals(listOf("Alice-Locked", "Bob", "Carol", "Dave"), summary.players.map { it.name }) // no Lockageddon slot
    assertEquals(4 to 4, summary.totals.lockable to summary.totals.lockable)
    assertEquals(4, summary.totals.locked)
    // Several keys: numbered; The Wind Waker's own word; a SyncLock's key names both worlds, with the games' words
    assertEquals("Key 1 to Alice-Locked", s.displayItemName(7500000, 5))
    assertEquals("Key 2 to Alice-Locked", s.displayItemName(7500001, 5))
    assertEquals("Boat to Bob", s.displayItemName(7501002, 5))
    assertEquals("Key and Boat for Carol and Dave", s.displayItemName(7500003, 5))
    assertEquals("Sword", s.displayItemName(100, 1))
    // For the Unlock cheat: the first key of each locked world
    assertEquals(
      listOf("Alice-Locked" to "Lockageddon Key 1", "Bob" to "Boat 3", "Carol" to "Lockageddon Key 4", "Dave" to "Lockageddon Key 4"),
      s.lockedSlots().map { it.first to it.second },
    )
    assertTrue(s.lockedSlots().all { it.third == "Lockageddon" })
    // The second of Alice-Locked's keys alone opens it
    s.keyReceived(7500001, finder = 2, ts = 10, index = 0)
    val open = s.summary("t", null, emptyMap()).players
    assertTrue(open[0].lock!!.unlocked)
    assertEquals("Lockageddon Key 2", open[0].lock!!.key)
    assertEquals(listOf("Bob", "Carol", "Dave"), s.lockedSlots().map { it.first })
    // One key opens two worlds together
    s.keyReceived(7500003, finder = 2, ts = 20, index = 1)
    val after = s.summary("t", null, emptyMap())
    assertEquals(listOf(true, false, true, true), after.players.map { it.lock!!.unlocked })
    assertEquals(1, after.totals.locked)
    val unlock = after.events.last()
    assertEquals(EventType.UNLOCK, unlock.type)
    assertEquals("Carol and Dave", unlock.playerName)
    assertEquals("Key and Boat for Carol and Dave", unlock.itemName)
    assertEquals(3, unlock.slot)
  }

  @Test
  fun `a key found makes its location due once, and not again once sent, checked or after a restart`() {
    val s = lockageddonSession()
    assertEquals(emptyList(), s.handoutsDue())
    s.keyReceived(7500001, finder = 2, ts = 10, index = 0)
    s.keyReceived(7500003, finder = 2, ts = 11, index = 1)
    // The locations of the keys found (numbers, in order), for the Lockageddon slot
    assertEquals(
      listOf(SessionState.Handout("Lockageddon", 7600001), SessionState.Handout("Lockageddon", 7600003)),
      s.handoutsDue(),
    )
    // Sent: not due, until a restart that kept nothing
    s.markHandoutSent(7600001)
    assertEquals(listOf(7600003L), s.handoutsDue().map { it.location })
    // The room shows it checked (read from the room, not the console): not due either
    s.onRoomUpdate(5, json("""{"cmd":"RoomUpdate","checked_locations":[7600003]}"""))
    assertEquals(emptyList(), s.handoutsDue())

    // A restart: what was kept comes back with the baseline, the keys are received again when it reconnects
    val kept = s.keptJson()
    val again = lockageddonSession()
    again.loadSaved(kept)
    again.applySaved()
    again.keyReceived(7500001, finder = 2, ts = 10, index = 0)
    assertEquals(emptyList(), again.handoutsDue())
    // The event that wrote it down, replayed on a state that has the baseline of before it
    val before = lockageddonSession()
    before.keyReceived(7500001, finder = 2, ts = 10, index = 0)
    assertEquals(1, before.handoutsDue().size)
    before.onServerEvent(5, 20, SessionEventStore.HANDOUT, """{"location":7600001}""")
    assertEquals(emptyList(), before.handoutsDue())
    assertEquals(5L, before.serverCursor)
    // The game server started again before the room showed it checked: the command may be lost, due again
    before.onServerEvent(6, 30, SessionEventStore.START, "{}")
    assertEquals(listOf(7600001L), before.handoutsDue().map { it.location })
    // Checked by then (the tracker read the room): not again
    before.onRoomUpdate(5, json("""{"cmd":"RoomUpdate","checked_locations":[7600001]}"""))
    assertEquals(emptyList(), before.handoutsDue())
  }

  @Test
  fun `a key that lies at a key's location is a key found, with no handed-out line besides`() {
    val s = lockageddonSession().apply {
      // Key 2's location holds Lockageddon Key 4 for the lock slot itself
      onLocationInfo(5, json("""{"cmd":"LocationInfo","locations":[${item(7500003, 7600001, 5, 1)}]}"""))
      keyReceived(7500001, finder = 2, ts = 10, index = 0)
      onHandout(7600001, now = 20)
      onPrintJson(json("""{"type":"ItemSend","receiving":5,"item":${item(7500003, 7600001, 5, 1)}}"""), now = 21)
    }
    val events = s.summary("t", null, emptyMap()).events
    assertEquals(0, events.count { it.type == EventType.HANDOUT })
    assertEquals(2, events.count { it.type == EventType.UNLOCK })
  }

  @Test
  fun `the commands go out once, again when no game server took them, and not after a restart`() = kotlinx.coroutines.runBlocking {
    val sent = mutableListOf<String>()
    var running = false
    fun loop(s: SessionState) = kotlinx.coroutines.runBlocking {
      handOut(s.handoutsDue(), { line -> running.also { if (it) sent += line } }) { s.markHandoutSent(it) }
    }
    val s = lockageddonSession()
    s.keyReceived(7500001, finder = 2, ts = 10, index = 0)
    // No game server runs: nothing is taken, nothing is written down
    loop(s)
    assertEquals(emptyList(), sent)
    assertEquals(1, s.handoutsDue().size)
    // It runs: the location's number, the slot's name quoted for the console
    running = true
    loop(s)
    loop(s)
    assertEquals(listOf("""/send_location "Lockageddon" "7600001""""), sent)
    // A restart: the baseline brings back what was sent
    val again = lockageddonSession()
    again.loadSaved(s.keptJson())
    again.applySaved()
    again.keyReceived(7500001, finder = 2, ts = 10, index = 0)
    loop(again)
    assertEquals(1, sent.size)
  }

  @Test
  fun `a key's handed-out item has one feed line, its own kind, the Lockageddon slot's`() {
    fun lineSession() = lockageddonSession().apply {
      // What the scouting said lies at the location of Lockageddon Key 2: a Sword for Alice-Locked (slot 1)
      onLocationInfo(5, json("""{"cmd":"LocationInfo","locations":[${item(100, 7600001, 1, 1)}]}"""))
      keyReceived(7500001, finder = 2, ts = 10, index = 0)
    }
    val packet = """{"type":"ItemSend","receiving":1,"item":${item(100, 7600001, 5, 1)}}"""
    // The tracker's own line first (it has the item handed out), the game server's packet after: one line
    val first = lineSession()
    first.onHandout(7600001, now = 30)
    first.onPrintJson(json(packet), now = 31)
    val lines = first.summary("t", null, emptyMap()).events.filter { it.type == EventType.HANDOUT }
    val line = lines.single()
    assertEquals(
      listOf("Sword", "Alice-Locked", "Lockageddon", "Alice-Locked"),
      listOf(line.itemName, line.receiverName, line.senderName, line.playerName),
    )
    assertEquals(30L, line.ts)
    assertEquals(1, line.slot)
    assertEquals(0, first.summary("t", null, emptyMap()).events.count { it.type == EventType.ITEM })
    // The packet first, the tracker's record after: still one
    val second = lineSession()
    second.onPrintJson(json(packet), now = 31)
    second.onHandout(7600001, now = 32)
    assertEquals(1, second.summary("t", null, emptyMap()).events.count { it.type == EventType.HANDOUT })
    // The packet marks it handed out: not due
    assertEquals(emptyList(), second.handoutsDue())
    // Nothing scouted for a location and no packet: no line (the packet makes it when it comes), but it is sent
    val none = lockageddonSession()
    none.onHandout(7600002, now = 40)
    assertEquals(0, none.summary("t", null, emptyMap()).events.count { it.type == EventType.HANDOUT })
  }

  @Test
  fun `locked worlds open when their key is found`() {
    val s = lockedSession()
    val people = mapOf("Alice" to listOf("Alice-Quest", "Alice-Locked"))
    var summary = s.summary("t", null, people)
    assertEquals(listOf("Alice-Quest", "Alice-Locked", "Bob"), summary.players.map { it.name }) // no Locks slot
    assertEquals(PlayerStatus.LOCKED, summary.players[1].status)
    assertEquals(1 to 1, summary.totals.locked to summary.totals.lockable)
    assertEquals(listOf("Alice", "Bob"), summary.people.map { it.name })
    assertEquals(listOf(1, 2), summary.people[0].slots)

    // For the lock cheats: the locked slot, its key, the slot that gets it
    assertEquals(listOf(Triple("Alice-Locked", "World Key 1", "Locks")), s.lockedSlots())

    // A hint for the key says where it is
    s.onSetReply("_read_hints_0_4", element(
      """[{"receiving_player":4,"finding_player":3,"location":11,"item":7400000,"found":false,"item_flags":1}]"""
    ))
    assertEquals("Chest B (in Bob)", s.summary("t", null, people).players[1].lock!!.hintedAt)
    assertEquals("Key to Alice-Locked", s.renderHints().single().itemName)

    // Bob finds it
    s.onPrintJson(json("""{"type":"ItemSend","receiving":4,"item":${item(7400000, 11, 3, 1)}}"""), now = 70)
    s.onReceivedItems(4, json("""{"index":0,"items":[${item(7400000, 11, 3, 1)}]}"""))
    summary = s.summary("t", null, people)
    val lock = summary.players[1].lock!!
    assertTrue(lock.unlocked)
    assertEquals(emptyList(), s.lockedSlots())
    assertEquals("Bob" to 70L, lock.foundBy to lock.foundAt)
    // A player found it: not the server
    assertEquals(false, lock.byServer)
    // Open now, never connected: not started
    assertEquals(PlayerStatus.NOT_STARTED, summary.players[1].status)
    assertEquals(0, summary.totals.locked)
    val unlock = summary.events.single()
    assertEquals(EventType.UNLOCK, unlock.type)
    assertEquals(listOf("Alice-Locked", "Bob", "Key to Alice-Locked"), listOf(unlock.playerName, unlock.senderName, unlock.itemName))
    assertEquals(2, unlock.slot)
  }

  @Test
  fun `a slot still locked isn't asked or counted by its pack, a count kept of it goes, and once its key is found it is`() {
    val s = lockedSession()
    s.connected = true
    // The session's logic: Chest A for the open slots, none for the locked one
    s.onAvailable(s.availableAsks(), AvailableAnswer(mapOf(1 to 1, 2 to 0, 3 to 1), locations = mapOf(1 to listOf(10L), 3 to listOf(10L))))
    val open = "APQuest" to setOf("Chest A", "Chest B")
    assertEquals(listOf(false, true, false), listOf(1, 2, 3).map { s.stillLocked(it) })
    // Alice-Locked has a pack in use and open checks, but isn't asked (nor the World Locks slot)
    assertEquals(mapOf(1 to open, 3 to open), s.openChecks())
    assertEquals(setOf(1, 3), packAsks(finished = false, asleep = false, connected = true, s.openChecks(), setOf("APQuest")).keys)
    // A pack count kept of it (as 0.24.9 kept them): never shown, its count is the session logic's
    val both = PackCount.Live(PackJudged(setOf("Chest A", "Chest B"), setOf("Chest A", "Chest B")))
    s.onPackCount(1, both)
    s.onPackCount(2, both)
    fun of(slot: Int) = s.summary("t", null).players.first { it.slot == slot }.let { it.available to it.availablePack }
    assertEquals(0 to null, of(2))
    s.playerDetail(2)!!.let { detail ->
      assertEquals(0, detail.available)
      assertEquals(null, detail.availablePack)
      assertEquals(null, detail.packAvailableLocations)
    }
    // The open slot's stays
    assertEquals(2 to true, of(1))
    // The next round drops it, not the open slot's
    val version = s.version
    s.dropPacksOtherThan(setOf("APQuest"))
    assertTrue(s.version > version)
    assertEquals(2 to true, of(1))
    // Bob finds its key: asked and counted like any other slot
    s.onReceivedItems(4, json("""{"index":0,"items":[${item(7400000, 11, 3, 1)}]}"""))
    assertFalse(s.stillLocked(2))
    assertEquals(mapOf(1 to open, 2 to open, 3 to open), s.openChecks())
    s.onPackCount(2, both)
    assertEquals(2 to true, of(2))
    assertEquals(listOf("Chest A", "Chest B"), s.playerDetail(2)!!.packAvailableLocations)
    s.dropPacksOtherThan(setOf("APQuest"))
    assertEquals(2 to true, of(2))
  }

  /** A running PopTracker's report of [pack] with its items ([codes], each with an image of its own) as of [at]. */
  private fun itemsReport(pack: String, at: Long, vararg codes: String) = PopTrackerReport(
    PackLogicStatus.RUNNING, pack, items = codes.associateWith { PackItemState("images/$it.png", "toggle", active = true) }, itemsAt = at,
  )

  @Test
  fun `a slot's last items are a running PopTracker's, never every viewer's, kept while none runs, gone with its pack`() {
    val s = makeState()
    s.connected = true
    val version = s.version
    s.onPackItems(1, itemsReport("meadow-1", 1_000, "lamp", "rope"))
    assertEquals(itemsReport("meadow-1", 1_000, "lamp", "rope"), s.lastPackItems(1))
    assertEquals(null, s.lastPackItems(2))
    // Nothing for every viewer: no new version, nothing of them in the summary or the details
    assertEquals(version, s.version)
    assertFalse("lamp.png" in ApiJson.encodeToString(Summary.serializer(), s.summary("t", null)))
    assertFalse("lamp.png" in ApiJson.encodeToString(PlayerDetail.serializer(), s.playerDetail(1)!!))
    // PopTracker not running, running without items yet, no PopTracker at all: the last known stay
    s.onPackItems(1, PopTrackerReport(PackLogicStatus.SERVER_NOT_RUNNING))
    s.onPackItems(1, PopTrackerReport(PackLogicStatus.RUNNING, "meadow-1", reportedAt = 3_000))
    s.onPackItems(1, PopTrackerReport(PackLogicStatus.NO_POPTRACKER))
    s.packNotLive()
    s.onPackCount(1, PackCount.Dropped)
    s.dropPacksOtherThan(emptySet())
    assertEquals(1_000L, s.lastPackItems(1)?.itemsAt)
    // A newer report: its items
    s.onPackItems(1, itemsReport("meadow-1", 2_000, "lamp"))
    assertEquals(setOf("lamp") to 2_000L, s.lastPackItems(1)?.let { it.items.keys to it.itemsAt })
    // The same pack still in use: they stay; another one in use for the game, or none: they go
    s.onPackItems(2, itemsReport("meadow-1", 2_000, "rope"))
    s.dropPackItemsOtherThan(mapOf("APQuest" to "meadow-1"))
    assertEquals(setOf(1, 2), s.lastPackItems().keys)
    s.dropPackItemsOtherThan(mapOf("APQuest" to "meadow-2"))
    assertEquals(emptyMap(), s.lastPackItems())
    s.onPackItems(1, itemsReport("meadow-2", 4_000, "lamp"))
    s.dropPackItemsOtherThan(emptyMap())
    assertEquals(null, s.lastPackItems(1))
    assertEquals(version, s.version)
  }

  @Test
  fun `a slot's last items come back with the state kept, and a report heard since its start wins`() {
    val s = makeState()
    s.onPackItems(1, itemsReport("meadow-1", 1_000, "lamp"))
    s.onPackItems(2, itemsReport("meadow-1", 1_500, "rope"))
    val kept = s.keptJson()
    // A history file of before has none
    assertFalse("lamp.png" in s.historyJson())

    val t = makeState()
    t.onPackItems(2, itemsReport("meadow-1", 5_000, "rope", "lamp"))
    t.loadSaved(kept)
    t.applySaved()
    assertEquals(itemsReport("meadow-1", 1_000, "lamp"), t.lastPackItems(1))
    assertEquals(5_000L, t.lastPackItems(2)?.itemsAt)
    // Kept again as they are now
    val u = makeState()
    u.loadSaved(t.keptJson())
    u.applySaved()
    assertEquals(t.lastPackItems(), u.lastPackItems())
  }

  @Test
  fun `a slot still locked keeps no last items, one kept of it goes, and once its key is found it does`() {
    // Kept while its locks weren't known yet
    val before = SessionState { 0L }.apply {
      onRoomInfo(roomInfo)
      onConnected(2, json(
        """{"cmd":"Connected","team":0,"slot":2,"players":[],"slot_info":{"2":{"name":"Alice-Locked","game":"APQuest","type":1}},
           "checked_locations":[],"missing_locations":[10,11]}"""
      ))
      onPackItems(2, itemsReport("meadow-1", 500, "rope"))
    }
    val s = lockedSession()
    s.loadSaved(before.keptJson())
    s.applySaved()
    // Never shown, nor kept again; the next round drops it
    assertEquals(null, s.lastPackItems(2))
    assertFalse("rope.png" in s.keptJson())
    s.dropPackItemsOtherThan(mapOf("APQuest" to "meadow-1"))
    assertEquals(null, s.players[2]!!.packItems)
    // Its PopTracker's report (none is asked for it) and the World Locks slot's: not kept; the open slot's is
    s.onPackItems(1, itemsReport("meadow-1", 1_000, "lamp"))
    s.onPackItems(2, itemsReport("meadow-1", 1_000, "lamp"))
    s.onPackItems(4, itemsReport("meadow-1", 1_000, "lamp"))
    assertEquals(setOf(1), s.lastPackItems().keys)
    // Bob finds its key
    s.onReceivedItems(4, json("""{"index":0,"items":[${item(7400000, 11, 3, 1)}]}"""))
    s.onPackItems(2, itemsReport("meadow-1", 2_000, "lamp"))
    s.dropPackItemsOtherThan(mapOf("APQuest" to "meadow-1"))
    assertEquals(setOf(1, 2), s.lastPackItems().keys)
  }

  @Test
  fun `the logic gets the keys found, and every slot is asked again when another one was found`() {
    val s = lockedSession()
    // Its starting inventory isn't sent (the logic has it)
    s.onReceivedItems(4, json("""{"index":0,"items":[${item(7400000, -2, 0, 1)}]}"""))
    assertEquals(LocksFound(4, emptyList()), s.locksFound())
    val asked = s.availableAsks()
    assertEquals(listOf(1, 2, 3), asked.map { it.slot })
    s.onAvailable(
      asked, AvailableAnswer(mapOf(1 to 2, 2 to 0, 3 to 2), mismatches = mapOf(3 to "Chest B: not reachable in sphere 1")),
      locks = s.locksFound(),
    )
    assertEquals(emptyList(), s.availableAsks())
    // Bob finds Alice-Locked's key: every slot is asked again, with the key
    s.onReceivedItems(4, json("""{"index":0,"items":[${item(7400000, -2, 0, 1)},${item(7400000, 11, 3, 1)}]}"""))
    val locks = s.locksFound()
    assertEquals(LocksFound(4, listOf(7400000L)), locks)
    val again = s.availableAsks()
    assertEquals(listOf(1, 2, 3), again.map { it.slot })
    s.onAvailable(again, AvailableAnswer(mapOf(1 to 2, 2 to 2, 3 to 2)), locks = locks)
    assertEquals(emptyList(), s.availableAsks())
    assertEquals(2, s.summary("t", null).players.first { it.slot == 2 }.available)
    // A session without locks has none to send
    assertEquals(null, makeState().locksFound())
  }

  @Test
  fun `a slot whose rebuild doesn't fit its seed keeps its numbers, with the reason`() {
    val s = lockedSession()
    val asked = s.availableAsks()
    s.onAvailable(asked, AvailableAnswer(mapOf(1 to 2, 2 to 0, 3 to 1), mismatches = mapOf(3 to "Chest B: not reachable in sphere 1")))
    val bob = s.summary("t", null).players.first { it.slot == 3 }
    assertEquals(1 to "Chest B: not reachable in sphere 1", bob.available to bob.logicMismatch)
    assertEquals("Chest B: not reachable in sphere 1", s.playerDetail(3)!!.logicMismatch)
    assertEquals(null, s.summary("t", null).players.first { it.slot == 1 }.logicMismatch)
    // Asked again (a check), it fits now: no warning
    s.onRoomUpdate(3, json("""{"checked_locations":[10]}"""))
    s.onAvailable(s.availableAsks(), AvailableAnswer(mapOf(3 to 1)))
    assertEquals(null, s.playerDetail(3)!!.logicMismatch)
  }

  @Test
  fun `whoever may not read the logic's reason gets the warning without it`() {
    val s = lockedSession()
    s.onAvailable(s.availableAsks(), AvailableAnswer(mapOf(1 to 2, 2 to 0, 3 to 1), mismatches = mapOf(3 to "Chest B: not reachable")))
    val summary = s.summary("t", null)
    // An empty reason is a warning without its words; no warning stays none
    val blanked = summary.withoutLogicReasons().players
    assertEquals("" to null, blanked.first { it.slot == 3 }.logicMismatch to blanked.first { it.slot == 1 }.logicMismatch)
    assertEquals("", s.playerDetail(3)!!.withoutLogicReason().logicMismatch)
    assertEquals(null, s.playerDetail(1)!!.withoutLogicReason().logicMismatch)
    val archived = ArchivedSession(summary, listOfNotNull(s.playerDetail(3), s.playerDetail(1))).withoutLogicReasons()
    assertEquals(listOf("", null), archived.details.map { it.logicMismatch })
    assertEquals("", archived.summary.players.first { it.slot == 3 }.logicMismatch)
    // The summary itself keeps the reason, for those who may read it
    assertEquals("Chest B: not reachable", summary.players.first { it.slot == 3 }.logicMismatch)
  }

  @Test
  fun `the World Locks slots are known with the slots, and go with a new seed`() {
    val s = lockedSession()
    assertEquals(setOf(4), s.lockSlots())
    assertTrue(s.onRoomInfo(json(roomInfo.toString().replace("\"1234\"", "\"9999\""))))
    assertEquals(emptySet(), s.lockSlots())
    // From room.json, before any connection
    val t = SessionState { 0L }
    t.prepare(net.eratiem.randogeddon.server.session.Room(
      "1234", listOf(net.eratiem.randogeddon.server.session.RoomSlot(4, "Locks", WORLD_LOCKS_GAME, 1)),
    ))
    assertEquals(setOf(4), t.lockSlots())
  }

  @Test
  fun `play time and connection log`() {
    var clock = 0L
    val s = makeState { clock }
    s.onPrintJson(json("""{"type":"Join","team":0,"slot":1,"tags":["AP"]}"""), now = 1_000)
    s.onPrintJson(json("""{"type":"Part","team":0,"slot":1}"""), now = 61_000)
    // The tracker restarted and missed the next Join, but sees Alice find her own item: implicitly online
    s.onPrintJson(json("""{"type":"ItemSend","receiving":1,"item":${item(100, 11, 1, 1)}}"""), now = 100_000)
    // Collect sends Bob's items on his behalf: not a sign that Bob plays
    s.onPrintJson(json("""{"type":"ItemSend","receiving":1,"item":${item(101, 20, 2, 1)}}"""), now = 100_000)
    clock = 160_000
    val summary = s.summary("t", null)
    val alice = summary.players[0]
    assertEquals(60_000L, alice.playTimeMs)
    assertEquals(100_000L, alice.onlineSince)
    assertEquals(100_000L, alice.firstCheckAt)
    assertFalse(summary.players[1].online)
    assertEquals(listOf(false, true), s.playerDetail(1)!!.sessions.map { it.implicit })

    // Saved while online: after a restart, the open session ends at the time of the save
    val saved = s.historyJson()
    val t = SessionState { 0L }
    t.loadSaved(saved)
    t.onRoomInfo(roomInfo)
    t.onConnected(1, connected(1, listOf(10), listOf(11, 12, 13)))
    t.applySaved()
    assertEquals(60_000L + 60_000L, t.summary("t", null).players[0].playTimeMs)
  }

  @Test
  fun `a state kept while running comes back whole, and only the events after it count`() {
    val s = makeState()
    s.onServerEvent(1, 1_000, "packet", """{"cmd":"PrintJSON","type":"Join","team":0,"slot":1,"tags":["AP"]}""")
    s.onServerEvent(2, 2_000, "packet", """{"cmd":"Bounced","tags":["DeathLink"],"data":{"source":"Alice","cause":"fell"}}""")
    s.onServerEvent(3, 3_000, "packet", """{"cmd":"PrintJSON","type":"ItemSend","receiving":2,"item":${item(100, 11, 1, 1)}}""")
    val kept = s.keptJson()

    val t = makeState()
    t.loadSaved(kept)
    t.applySaved()
    // Alice is still connected (no event said she left), her death and check are known
    assertEquals(1, t.players[1]!!.online)
    assertEquals(1_000L to null, t.players[1]!!.sessions.single().let { it.start to it.end })
    assertEquals(1, t.players[1]!!.deaths)
    assertEquals(3_000L, t.players[1]!!.lastCheckAt)
    assertEquals(3L, t.serverCursor)
    // The events up to it aren't taken twice; the ones after it are
    t.onServerEvent(2, 2_000, "packet", """{"cmd":"Bounced","tags":["DeathLink"],"data":{"source":"Alice","cause":"fell"}}""")
    assertEquals(1, t.players[1]!!.deaths)
    t.onServerEvent(4, 4_000, "packet", """{"cmd":"PrintJSON","type":"Part","team":0,"slot":1}""")
    assertEquals(0, t.players[1]!!.online)
    assertEquals(1_000L to 4_000L, t.players[1]!!.sessions.single().let { it.start to it.end })
    assertEquals(s.events.map { it.type } + EventType.PART, t.events.map { it.type })
  }

  @Test
  fun `sessions split by a tracker restart are merged`() {
    var clock = 0L
    val s = makeState { clock }
    s.onPrintJson(json("""{"type":"Join","team":0,"slot":1,"tags":["AP"]}"""), now = 1_000)
    clock = 50_000
    val saved = s.historyJson() // the tracker stops here

    clock = 90_000
    val t = SessionState { clock }
    t.loadSaved(saved)
    t.onRoomInfo(roomInfo)
    t.onConnected(1, connected(1, listOf(10), listOf(11, 12, 13)))
    t.applySaved()
    // 40 s later Alice is seen playing: still the same session
    t.onPrintJson(json("""{"type":"ItemSend","receiving":1,"item":${item(100, 11, 1, 1)}}"""), now = 90_000)
    var sessions = t.playerDetail(1)!!.sessions
    assertEquals(1, sessions.size)
    assertEquals(1_000L to null, sessions[0].start to sessions[0].end)

    // The server goes away and Alice rejoins 10 minutes later: a new session
    t.onConnectionLost(now = 100_000)
    t.onPrintJson(json("""{"type":"Join","team":0,"slot":1,"tags":["AP"]}"""), now = 700_000)
    sessions = t.playerDetail(1)!!.sessions
    assertEquals(listOf(1_000L, 700_000L), sessions.map { it.start })
    // ...and a Join after "seen playing" continues that session instead of starting another
    t.onPrintJson(json("""{"type":"Part","team":0,"slot":1}"""), now = 800_000)
    t.onPrintJson(json("""{"type":"Chat","team":0,"slot":1,"message":"hi"}"""), now = 2_000_000)
    t.onPrintJson(json("""{"type":"Join","team":0,"slot":1,"tags":["AP"]}"""), now = 2_000_500)
    sessions = t.playerDetail(1)!!.sessions
    assertEquals(3, sessions.size)
    assertEquals(1, t.players[1]!!.online)
  }
}
