package net.eratiem.randogeddon.shared.web.manage

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.AvailableUnknown
import net.eratiem.randogeddon.shared.CheatAction
import net.eratiem.randogeddon.shared.CheatLogEntry
import net.eratiem.randogeddon.shared.CheatNames
import net.eratiem.randogeddon.shared.CheatPick
import net.eratiem.randogeddon.shared.CheatView
import net.eratiem.randogeddon.shared.HintDetail
import net.eratiem.randogeddon.shared.HintPick
import net.eratiem.randogeddon.shared.IncomingCheck
import net.eratiem.randogeddon.shared.LockedSlot
import net.eratiem.randogeddon.shared.MAX_CHEAT_COPIES
import net.eratiem.randogeddon.shared.MAX_CHEAT_PICKS
import net.eratiem.randogeddon.shared.i18n.English

/** The cheats' form (0.25.8, the old app's manage/AdminCheats.kt): its choices, what it shows, what it sends. */
class CheatsTest {
  private val t = English
  private val c = English.cheats

  private val view = CheatView(
    slots = listOf("Alice", "Bob"), cheatHints = true, available = true,
    locked = listOf(LockedSlot("Testplayer", "Key", "Crossroads", "Bob")),
  )

  private val names = CheatNames(
    items = listOf("Bow", "Small Key", "Bow"),
    locations = listOf("Crossroads", "Lake ", "Tower"),
    incoming = listOf(IncomingCheck("Cave", "Bob", "Bow")),
    placementsKnown = true,
    hintLocations = listOf("Tower"),
    hintItems = listOf("Bow", "Small Key"),
    slotHintItems = listOf("Small Key"),
    itemCopies = mapOf("Bow" to 1, "Small Key" to 3),
    availableLocations = listOf("Tower"),
  )

  @Test
  fun `the cheats offered follow the session, the viewer and the locked slots`() {
    assertEquals(
      listOf(
        CheatAction.ITEM, CheatAction.LOCATION, CheatAction.RELEASE, CheatAction.COLLECT, CheatAction.HINT,
        CheatAction.HINT_LOCATION, CheatAction.KEY_HINT, CheatAction.UNLOCK,
      ),
      cheatActions(view, support = false),
    )
    assertEquals(
      listOf(
        CheatAction.ITEM, CheatAction.LOCATION, CheatAction.HINT, CheatAction.HINT_LOCATION, CheatAction.KEY_HINT,
        CheatAction.UNLOCK,
      ),
      cheatActions(view, support = true),
    )
    assertEquals(
      listOf(CheatAction.ITEM, CheatAction.LOCATION, CheatAction.RELEASE, CheatAction.COLLECT),
      cheatActions(view.copy(cheatHints = false, locked = emptyList()), support = false),
    )
    assertEquals("/api/sessions/Testrun/manage/cheat", cheatPath("Testrun", support = false))
    assertEquals("/api/sessions/Testrun/support/names?slot=Alice%20HK", cheatNamesPath("Testrun", true, "Alice HK"))
  }

  @Test
  fun `another action, slot or direction starts anew`() {
    val ticked = CheatForm(slot = "Alice").withTick("Bow", true).withQuery("bo").withOnlyAvailable(true)
    assertEquals(mapOf("Bow" to 1), ticked.picks)
    // The same action keeps everything but the value
    assertSame(ticked.picks, ticked.withAction(CheatAction.ITEM).picks)
    val location = ticked.withAction(CheatAction.LOCATION)
    assertEquals(emptyMap(), location.picks)
    assertEquals("", location.query)
    assertFalse(location.onlyAvailable)
    assertEquals("Alice", location.slot)
    // A lock cheat: the slot isn't one of the locked ones
    assertNull(ticked.withAction(CheatAction.UNLOCK).slot)
    assertEquals(emptyMap(), ticked.withSlot("Bob").picks)
    assertSame(ticked, ticked.withSlot("Alice"))
    val to = location.withTick("Tower", true).withDirection(true)
    assertTrue(to.toSlot && to.incoming)
    assertEquals(emptyMap(), to.picks)
  }

  @Test
  fun `the ticks, their copies, all shown and none`() {
    var form = CheatForm(slot = "Alice").withTick("Small Key", true).withCount("Small Key", 1).withCount("Small Key", 1)
    assertEquals(3, form.total)
    form = form.withCount("Small Key", -5)
    assertEquals(1, form.picks["Small Key"])
    form = form.withCount("Small Key", 500)
    assertEquals(MAX_CHEAT_COPIES, form.picks["Small Key"])
    // All shown: every row the search shows, the ticked ones keep their counts
    val rows = pickRows(names, CheatAction.ITEM, false, c)
    assertEquals(listOf(PickRow("Bow", "Bow", false), PickRow("Small Key", "Small Key", true)), rows)
    form = form.withAllShown(rows)
    assertEquals(mapOf("Small Key" to MAX_CHEAT_COPIES, "Bow" to 1), form.picks)
    assertEquals(emptyMap(), form.withNone().picks)
    // No more than one cheat takes
    val many = (1..MAX_CHEAT_PICKS + 5).map { PickRow("L$it", "L$it") }
    assertEquals(MAX_CHEAT_PICKS, CheatForm().withAllShown(many).picks.size)
    // Another tick takes the question back
    val asking = form.asking(true)
    assertTrue(asking.confirming)
    assertFalse(asking.withTick("Bow", false).confirming)
    assertEquals(listOf("Tower"), searchedRows(pickRows(names, CheatAction.LOCATION, false, c), " TOW ").map { it.key })
    assertEquals(2, searchedRows(rows, "").size)
  }

  @Test
  fun `names loaded again drop what is gone`() {
    val form = CheatForm(action = CheatAction.LOCATION, slot = "Alice", onlyAvailable = true)
      .withTick("Crossroads", true).withTick("Tower", true)
    val again = form.withNames(names.copy(locations = listOf("Tower"), availableLocations = null), c)
    assertEquals(mapOf("Tower" to 1), again.picks)
    assertFalse(again.onlyAvailable)
    // A hint's item that isn't to be hinted any more goes; another detail its list
    val hint = CheatForm(action = CheatAction.HINT, slot = "Alice", hintDetail = HintDetail.LOCATION).withValue("Bow")
    assertEquals("Bow", hint.withNames(names, c).value)
    assertNull(hint.withHintDetail(HintDetail.SLOT, names).value)
    assertNull(hint.withNames(names.copy(hintItems = listOf("Small Key")), c).value)
    val place = CheatForm(action = CheatAction.HINT_LOCATION, slot = "Alice").withValue("Tower")
    assertNull(place.withNames(names.copy(hintLocations = emptyList()), c).value)
    // A slot done meanwhile isn't one to pick
    assertNull(CheatForm(slot = "Alice").withView(view.copy(slots = listOf("Bob"))).slot)
    assertEquals("Testplayer", CheatForm(action = CheatAction.UNLOCK, slot = "Testplayer").withView(view).slot)
  }

  @Test
  fun `the form shows what its action needs`() {
    val loading = cheatFormView(t, CheatForm(), null, null, support = false, playthrough = true, busy = false)
    assertEquals(CheatStage.LOADING, loading.stage)
    assertEquals(CheatStage.DONE, cheatFormView(t, CheatForm(), view.copy(done = true), null, false, true, false).stage)
    assertEquals(CheatStage.NO_SLOTS, cheatFormView(t, CheatForm(), CheatView(), null, false, true, false).stage)
    val stopped = cheatFormView(t, CheatForm(), view.copy(available = false), null, false, true, false)
    assertEquals(c.onlyWhileRunning, stopped.notice)
    val none = cheatFormView(t, CheatForm(), view, null, false, true, false)
    assertNull(none.notice)
    assertTrue(none.several)
    assertEquals(c.pickSlotFirst, none.note)
    assertFalse(none.ready)
    assertEquals("Cheat", none.button)
    assertEquals("Send", cheatFormView(t, CheatForm(), view, null, true, true, false).button)

    // Several items: the count of copies on the button, a question before two or more
    val two = CheatForm(slot = "Alice").withTick("Small Key", true).withCount("Small Key", 1)
    val shown = cheatFormView(t, two, view, names, false, true, false)
    assertTrue(shown.ready && shown.asks)
    assertEquals("Give 2 items", shown.button)
    assertEquals("1 picked", shown.picked)
    assertNull(shown.question)
    val asked = cheatFormView(t, two.asking(true), view, names, false, true, false)
    assertFalse(asked.ready)
    assertEquals(
      "Give 2 items to Alice: 2 × Small Key? One cheat, logged with your name and shown in the live feed.",
      asked.question,
    )
    assertEquals("Sending…", cheatFormView(t, two, view, names, false, true, true).button)

    // Check a location: "available" narrows the list; the search inside it
    val location = CheatForm(action = CheatAction.LOCATION, slot = "Alice")
    assertEquals(3, cheatFormView(t, location, view, names, false, true, false).rows.size)
    val narrowed = cheatFormView(t, location.withOnlyAvailable(true), view, names, false, true, false)
    assertTrue(narrowed.switchable && narrowed.narrowed && narrowed.availableKnown)
    assertEquals(listOf("Tower"), narrowed.rows.map { it.key })
    val nothing = cheatFormView(
      t, location.withOnlyAvailable(true), view, names.copy(availableLocations = emptyList()), false, true, false,
    )
    assertEquals(c.noneAvailable, nothing.note)
    val unknown = cheatFormView(
      t, location, view, names.copy(availableLocations = null, availableUnknown = AvailableUnknown.NOT_YET),
      false, true, false,
    )
    assertFalse(unknown.availableKnown)
    assertEquals(c.availableUnknown(AvailableUnknown.NOT_YET), unknown.availableTip)
    assertEquals(
      t.common.nothingFound,
      cheatFormView(t, location.withQuery("zzz"), view, names, false, true, false).note,
    )
    // To the slot: other worlds' locations, as the picker names them
    val incoming = cheatFormView(t, location.withDirection(true), view, names, false, true, false)
    assertEquals(listOf("Bow · Cave (in Bob)"), incoming.rows.map { it.label })
    assertEquals(
      c.noPlacements,
      cheatFormView(
        t, location.withDirection(true), view, names.copy(placementsKnown = false, incoming = emptyList()),
        false, true, false,
      ).note,
    )

    // An item hint: its detail and copy with the placements, its own list
    val hint = cheatFormView(t, CheatForm(action = CheatAction.HINT, slot = "Alice"), view, names, false, true, false)
    assertTrue(hint.detail && hint.copy && hint.needsValue)
    assertEquals(listOf("Small Key"), hint.choices)
    assertEquals(c.item, hint.valuePlaceholder)
    assertFalse(hint.ready)
    val hintNoPlacements = CheatForm(action = CheatAction.HINT, slot = "Alice")
    assertFalse(cheatFormView(t, hintNoPlacements, view, names, false, false, false).copy)

    // A lock cheat: the locked slots, where the key lies
    val unlock =
      cheatFormView(t, CheatForm(action = CheatAction.UNLOCK, slot = "Testplayer"), view, names, false, true, false)
    assertEquals(listOf("Testplayer"), unlock.slots)
    assertEquals("Its key is at Crossroads (in Bob)", unlock.keyLine)
    assertTrue(unlock.keyKnown && unlock.ready)
    assertFalse(unlock.needsValue)
    // Release and collect need nothing more
    val release = CheatForm(action = CheatAction.RELEASE, slot = "Bob")
    assertTrue(cheatFormView(t, release, view, null, false, true, false).ready)
  }

  @Test
  fun `what is sent, and what is said once it went`() {
    // Several picks: one request, in the order ticked
    val items = CheatForm(slot = "Alice").withTick("Small Key", true).withCount("Small Key", 4).withTick("Bow", true)
    val several = assertNotNull(cheatSend(c, items, view, names, true))
    assertEquals(listOf(CheatPick("Small Key", count = 5), CheatPick("Bow")), several.request.picks)
    assertEquals("Done: gave 6 items to Alice", several.done)
    val oneForm = CheatForm(slot = "Alice").withTick("Small Key", true).withCount("Small Key", 1)
    val one = assertNotNull(cheatSend(c, oneForm, view, names, true))
    assertEquals("Done: gave 2 × Small Key to Alice", one.done)
    val incoming = CheatForm(action = CheatAction.LOCATION, slot = "Alice", toSlot = true)
      .withTick(incomingKey("Bob", "Cave"), true)
    val sent = assertNotNull(cheatSend(c, incoming, view, names, true))
    assertEquals(listOf(CheatPick("Cave", from = "Bob")), sent.request.picks)
    assertEquals("Done: checked Cave in Bob", sent.done)
    assertNull(cheatSend(c, CheatForm(slot = "Alice"), view, names, true))
    assertNull(cheatSend(c, CheatForm(), view, names, true))

    // An item hint naming only the slot; its copy only with the playthrough
    val hint = CheatForm(action = CheatAction.HINT, slot = "Alice", hintPick = HintPick.NEXT).withValue("Small Key")
    val slotOnly = assertNotNull(cheatSend(c, hint, view, names, true))
    assertEquals(HintDetail.SLOT, slotOnly.request.detail)
    assertEquals(HintPick.NEXT, slotOnly.request.pick)
    assertEquals("Small Key", slotOnly.request.value)
    assertEquals("Done: hinted Small Key for Alice, without its location", slotOnly.done)
    assertEquals(HintPick.RANDOM, cheatSend(c, hint, view, names, false)?.request?.pick)
    val placed = hint.withHintDetail(HintDetail.LOCATION, names).withValue("Bow")
    val withPlace = assertNotNull(cheatSend(c, placed, view, names, true))
    assertEquals(HintDetail.LOCATION, withPlace.request.detail)
    assertEquals("Done: hinted Bow for Alice", withPlace.done)
    // Without the placements: Archipelago's hint, with the location
    assertEquals(
      HintDetail.LOCATION,
      cheatSend(c, hint, view, names.copy(placementsKnown = false), true)?.request?.detail,
    )

    // The lock cheats: the key's location as the log says it
    val unlock =
      assertNotNull(cheatSend(c, CheatForm(action = CheatAction.UNLOCK, slot = "Testplayer"), view, null, true))
    assertEquals("Done: unlocked Testplayer (its key at Crossroads (in Bob))", unlock.done)
    val key =
      assertNotNull(cheatSend(c, CheatForm(action = CheatAction.KEY_HINT, slot = "Testplayer"), view, null, true))
    assertEquals(HintDetail.SLOT, key.request.detail)
    assertEquals("Done: hinted which world holds the key to Testplayer, without its location", key.done)
    assertEquals(
      "Done: released Bob",
      cheatSend(c, CheatForm(action = CheatAction.RELEASE, slot = "Bob"), view, null, true)?.done,
    )
  }

  @Test
  fun `the session's cheats, a cheat for several opening to all of them`() {
    val log = listOf(
      CheatLogEntry(2, "Bob", CheatAction.LOCATION, "Alice", "A, B, C", count = 4, values = listOf("A", "B", "C", "D")),
      CheatLogEntry(1, "Alice", CheatAction.ITEM, "Bob", "Bow"),
    ) + (3L..20L).map { CheatLogEntry(it, "Alice", CheatAction.RELEASE, "Bob") }
    val lines = cheatLog(c, log, clock = { "t$it" })
    assertEquals(CHEAT_LOG_SHOWN, lines.size)
    assertEquals("t2 · Bob: checked locations in Alice: A, B, C (4 in all)", lines[0].text)
    assertTrue(lines[0].several && lines[0].more)
    assertEquals(4, lines[0].values.size)
    assertEquals("t1 · Alice: gave Bow to Bob", lines[1].text)
    assertFalse(lines[1].several || lines[1].more)
    assertEquals("2\u0000Bob", lines[0].key)
  }
}
