package net.eratiem.randogeddon.shared.web

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertSame
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.PackLevel
import net.eratiem.randogeddon.shared.PackLogic
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.i18n.German
import net.eratiem.randogeddon.shared.i18n.Language
import net.eratiem.randogeddon.shared.i18n.texts

/**
 * A slot's Map tab in three views: the view kept in the browser (and the settings before it), how each view colours
 * the checks (the pack's view never by the session's logic, its last known muted, nothing known only checked and open),
 * PopTracker's running answer kept over a failed one, and the line under the frame.
 */
class PackMapViewsTest {
  private val missing = setOf("Chest 1", "Chest 2", "Chest 3", "Chest 4")
  private val ours = setOf("Chest 1", "Chest 2")
  private val packAvailable = setOf("Chest 2", "Chest 3")

  /** PopTracker's states now: Chest 1 not reachable, Chest 2 a sequence break; Chest 3 and 4 have no level of the pack's. */
  private val running = PackLogic(
    PackLogicStatus.RUNNING,
    mapOf("Chest 1" to PackLevel.NOT_REACHABLE, "Chest 2" to PackLevel.SEQUENCE_BREAK),
  )

  @Test
  fun `the view kept is shown, the pack's logic by default`() {
    assertEquals(SlotMapView.PACK_LOGIC, storedMapView(null, null, null))
    assertEquals(SlotMapView.GENERATED, storedMapView("generated", null, null))
    assertEquals(SlotMapView.MIXED, storedMapView("mixed", null, null))
    // Something this version doesn't know: the default
    assertEquals(SlotMapView.PACK_LOGIC, storedMapView("hidden", null, null))
    // Each view is kept as it is read back; the default isn't kept at all
    for (view in SlotMapView.entries) assertEquals(view, storedMapView(mapViewSetting(view), null, null), view.name)
    assertNull(mapViewSetting(SlotMapView.PACK_LOGIC))
  }

  @Test
  fun `without a view kept, the settings before the views stand for it, and once one is kept they don't`() {
    assertEquals(SlotMapView.GENERATED, storedMapView(null, "generated", null))
    assertEquals(SlotMapView.GENERATED, storedMapView(null, "generated", "ours"))
    assertEquals(SlotMapView.MIXED, storedMapView(null, null, "ours"))
    assertEquals(SlotMapView.PACK_LOGIC, storedMapView(null, null, "pack"))
    assertEquals(SlotMapView.MIXED, storedMapView("mixed", "generated", null))
    assertEquals(SlotMapView.GENERATED, storedMapView("generated", null, "ours"))
  }

  @Test
  fun `the pack's item grid shows with the mixed and the pack's view, with the generated map only where the pack has no map`() {
    assertTrue(itemGridWith(SlotMapView.MIXED, packMaps = true))
    assertTrue(itemGridWith(SlotMapView.PACK_LOGIC, packMaps = true))
    assertFalse(itemGridWith(SlotMapView.GENERATED, packMaps = true))
    // No views to choose: the generated map alone, whatever view is kept in the browser
    for (view in SlotMapView.entries) assertTrue(itemGridWith(view, packMaps = false))
  }

  @Test
  fun `the generated and the mixed view are coloured by the session's logic, whatever the pack's says`() {
    for (view in listOf(SlotMapView.GENERATED, SlotMapView.MIXED)) {
      assertEquals(MapColouring(MapLogic.OURS, ours), mapColouring(view, ours, packAvailable, running), view.name)
      assertEquals(MapColouring(MapLogic.OURS, ours), mapColouring(view, ours, null, null), view.name)
    }
  }

  @Test
  fun `the pack's view shows PopTracker's states while it runs, a check without a level by the pack's list`() {
    val c = mapColouring(SlotMapView.PACK_LOGIC, ours, packAvailable, running)
    assertEquals(MapLogic.PACK, c.logic)
    assertFalse(c.logic.muted)
    // Available by ours, not reachable by the pack's
    assertEquals(LocationState.OPEN, checkState("Chest 1", missing, c.available, c.pack))
    assertEquals(LocationState.SEQUENCE_BREAK, checkState("Chest 2", missing, c.available, c.pack))
    // No level: the pack's list says (it counts such a check by the session's logic itself)
    assertEquals(LocationState.AVAILABLE, checkState("Chest 3", missing, c.available, c.pack))
    assertEquals(LocationState.OPEN, checkState("Chest 4", missing, c.available, c.pack))
    assertEquals(LocationState.CHECKED, checkState("Chest 5", missing, c.available, c.pack))
  }

  @Test
  fun `while PopTracker doesn't run the pack's view shows its last known checks muted, never the session's`() {
    // Every answer but a running one, and none at all
    val answers: List<PackLogic?> = PackLogicStatus.entries.filter { it != PackLogicStatus.RUNNING }.map { PackLogic(it) } + listOf(null)
    for (logic in answers) {
      val c = mapColouring(SlotMapView.PACK_LOGIC, ours, packAvailable, logic)
      assertEquals(MapColouring(MapLogic.PACK_LAST_KNOWN, packAvailable), c, "${logic?.status}")
      assertTrue(c.logic.muted)
      assertTrue(c.logic.packs)
    }
    val c = mapColouring(SlotMapView.PACK_LOGIC, ours, packAvailable, PackLogic(PackLogicStatus.SERVER_NOT_RUNNING))
    // Chest 1 is available by ours alone: not reachable here
    assertEquals(LocationState.OPEN, checkState("Chest 1", missing, c.available, c.pack))
    assertEquals(LocationState.AVAILABLE, checkState("Chest 2", missing, c.available, c.pack))
    assertEquals(LocationState.AVAILABLE, checkState("Chest 3", missing, c.available, c.pack))
    assertEquals(LocationState.CHECKED, checkState("Chest 5", missing, c.available, c.pack))
    // No sequence breaks, nothing to inspect, nothing hidden
    assertEquals(StateCounts(available = 2, open = 2, checked = 1), countStates(missing + "Chest 5", missing, c.available, c.pack))
  }

  @Test
  fun `without the pack's list nothing is available, only checked and open`() {
    val c = mapColouring(SlotMapView.PACK_LOGIC, ours, null, PackLogic(PackLogicStatus.SLOT_LOCKED))
    assertEquals(MapColouring(MapLogic.NONE, emptySet()), c)
    assertFalse(c.logic.muted)
    assertFalse(c.logic.packs)
    assertEquals(StateCounts(open = 4, checked = 1), countStates(missing + "Chest 5", missing, c.available, c.pack))
    assertEquals(MapLogic.NONE, mapColouring(SlotMapView.PACK_LOGIC, ours, null, null).logic)
    // The first map shown is the first then: nothing is available on any
    assertEquals(0, firstMap(emptyList(), missing, c.available, c.pack))
  }

  @Test
  fun `one failed answer between two running ones doesn't change the map, a longer gap does`() {
    val failed = PackLogic(PackLogicStatus.FAILED)
    // Running now: shown, nothing kept
    assertSame(running, keptLogic(running, running, 1_000, 1_000))
    assertNull(keptUntil(running, running, 1_000))
    // A failure (or no answer at all) 3 s later: the running answer stays
    assertSame(running, keptLogic(failed, running, 1_000, 4_000))
    assertSame(running, keptLogic(null, running, 1_000, 4_000))
    assertEquals(1_000 + KEEP_RUNNING_MS, keptUntil(failed, running, 1_000))
    assertEquals(1_000 + KEEP_RUNNING_MS, keptUntil(null, running, 1_000))
    // Its time is up: the last answer
    assertSame(failed, keptLogic(failed, running, 1_000, 1_000 + KEEP_RUNNING_MS))
    assertNull(keptLogic(null, running, 1_000, 20_000))
    // Nothing ran yet: nothing kept
    assertSame(failed, keptLogic(failed, null, 0, 4_000))
    assertNull(keptUntil(failed, null, 0))
    // A running answer kept is the pack's live states on the map
    val kept = keptLogic(failed, running, 1_000, 4_000)
    assertEquals(MapLogic.PACK, mapColouring(SlotMapView.PACK_LOGIC, ours, packAvailable, kept).logic)
  }

  @Test
  fun `the line under the frame says what the view is, and on the pack's view whether it is live and why not`() {
    val live = PackLogicStatus.RUNNING
    val asleep = PackLogicStatus.SERVER_NOT_RUNNING
    assertEquals(ViewLine(ViewLineKind.GENERATED), viewLine(SlotMapView.GENERATED, MapLogic.OURS, asleep, true))
    assertEquals(ViewLine(ViewLineKind.MIXED), viewLine(SlotMapView.MIXED, MapLogic.OURS, live, true))
    assertEquals(ViewLine(ViewLineKind.PACK_LIVE), viewLine(SlotMapView.PACK_LOGIC, MapLogic.PACK, live, true))
    // A running answer kept over a failed one: still live
    assertEquals(ViewLine(ViewLineKind.PACK_LIVE), viewLine(SlotMapView.PACK_LOGIC, MapLogic.PACK, PackLogicStatus.FAILED, true))
    assertEquals(
      ViewLine(ViewLineKind.PACK_LAST_KNOWN, asleep, true),
      viewLine(SlotMapView.PACK_LOGIC, MapLogic.PACK_LAST_KNOWN, asleep, true),
    )
    // Before the first answer, and after a failed one
    assertEquals(
      ViewLine(ViewLineKind.PACK_LAST_KNOWN, null, false),
      viewLine(SlotMapView.PACK_LOGIC, MapLogic.PACK_LAST_KNOWN, null, false),
    )
    assertEquals(ViewLine(ViewLineKind.PACK_NOT_KNOWN, null, true), viewLine(SlotMapView.PACK_LOGIC, MapLogic.NONE, null, true))
    assertEquals(
      ViewLine(ViewLineKind.PACK_NOT_KNOWN, PackLogicStatus.STARTING, true),
      viewLine(SlotMapView.PACK_LOGIC, MapLogic.NONE, PackLogicStatus.STARTING, true),
    )
    assertEquals(ViewLine(ViewLineKind.SLOT_LOCKED), viewLine(SlotMapView.PACK_LOGIC, MapLogic.NONE, PackLogicStatus.SLOT_LOCKED, true))
  }

  @Test
  fun `the line says why in every language, each reason its own`() {
    assertEquals(
      "As the pack last saw it: the game server isn't running",
      English.dialogs.mapLastKnown(English.dialogs.mapPackWhy(PackLogicStatus.SERVER_NOT_RUNNING, true)),
    )
    assertEquals(
      "So, wie das Pack es zuletzt sah: der Spielserver läuft nicht",
      German.dialogs.mapLastKnown(German.dialogs.mapPackWhy(PackLogicStatus.SERVER_NOT_RUNNING, true)),
    )
    assertEquals("This slot is still locked: nothing is available until its key is found", English.dialogs.mapSlotLocked)
    for (language in Language.entries) {
      val dialogs = texts(language).dialogs
      val reasons = PackLogicStatus.entries.map { dialogs.mapPackWhy(it, true) } +
        dialogs.mapPackWhy(null, true) + dialogs.mapPackWhy(null, false)
      assertEquals(reasons.size, reasons.toSet().size, language.label)
      val views = listOf(dialogs.mapGenerated, dialogs.mapMixed, dialogs.mapPackView)
      assertEquals(3, views.toSet().size, language.label)
    }
  }
}
