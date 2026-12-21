package net.eratiem.randogeddon.shared.web

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.PackItem
import net.eratiem.randogeddon.shared.PackItemNode
import net.eratiem.randogeddon.shared.PackItems
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PackNodeKind
import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.palettes

/**
 * A slot's maps as the old web app drew them, what of it isn't drawing (copied from the old app in 0.25.6): the states'
 * colours and names, the line under the frame, what the browser keeps, when the pack's logic is asked for, where a
 * note goes, how the top strip fits, where the item grid goes with the large map and its line.
 */
class MapDrawTest {
  private val t = English.dialogs

  @Test
  fun `the map's sizes go a step at a time`() {
    assertEquals(MapSize.WINDOW, MapSize.PANEL.larger())
    assertEquals(MapSize.FULL_SCREEN, MapSize.WINDOW.larger())
    assertEquals(MapSize.FULL_SCREEN, MapSize.FULL_SCREEN.larger())
    assertEquals(MapSize.WINDOW, MapSize.FULL_SCREEN.smaller())
    assertEquals(MapSize.PANEL, MapSize.PANEL.smaller())
  }

  @Test
  fun `the pack's states have their colours, the last known muted and open neutral where nothing is known`() {
    assertEquals(MapPaint("ok"), statePaint(LocationState.AVAILABLE, MapLogic.PACK, "useful"))
    assertEquals(MapPaint("trap"), statePaint(LocationState.OPEN, MapLogic.OURS, "useful"))
    assertEquals(MapPaint("key"), statePaint(LocationState.SEQUENCE_BREAK, MapLogic.PACK, "useful"))
    assertEquals(MapPaint("progression"), statePaint(LocationState.INSPECT, MapLogic.PACK, "progression"))
    assertEquals(MapPaints.OPEN_NEUTRAL, statePaint(LocationState.OPEN, MapLogic.NONE, "useful"))
    assertEquals(
      MapPaint("ok", MapPaints.LAST_KNOWN_ALPHA),
      statePaint(LocationState.AVAILABLE, MapLogic.PACK_LAST_KNOWN, "x"),
    )
    // Checked is never muted further; in a square fainter
    assertEquals(MapPaint("muted"), statePaint(LocationState.CHECKED, MapLogic.PACK_LAST_KNOWN, "x"))
    assertEquals(MapPaint("muted", MapPaints.CHECKED_ALPHA), squarePaint(LocationState.CHECKED, MapLogic.PACK, "x"))
    assertEquals(MapPaint("trap"), squarePaint(LocationState.OPEN, MapLogic.PACK, "x"))
  }

  @Test
  fun `a check to inspect is blue, the progression's where the useful colour is a green`() {
    assertEquals("useful", inspectColour(palettes(Theme.RANDOGEDDON).second))
    assertEquals("progression", inspectColour(palettes(Theme.N64).first))
  }

  @Test
  fun `the generated map's states`() {
    assertEquals(MapPaint("muted"), worldPaint(LocationState.CHECKED))
    assertEquals(MapPaint("text", 0.45f), worldPaint(LocationState.OPEN))
    assertEquals(MapPaint("ok"), worldPaint(LocationState.AVAILABLE))
    assertEquals(t.mapOpen, t.worldStateName(LocationState.OPEN))
  }

  @Test
  fun `the states' names, the notes' words, the views and the line under the frame`() {
    assertEquals(t.mapBlocked, t.stateName(LocationState.OPEN, MapLogic.PACK))
    assertEquals(t.mapBlocked, t.stateName(LocationState.OPEN, MapLogic.PACK_LAST_KNOWN))
    assertEquals(t.mapOpen, t.stateName(LocationState.OPEN, MapLogic.OURS))
    assertEquals(t.mapSequenceBreakNote, t.noteWord(LocationState.SEQUENCE_BREAK))
    assertNull(t.noteWord(LocationState.AVAILABLE))
    assertEquals(t.mapPackView, t.viewName(SlotMapView.PACK_LOGIC))
    assertEquals(t.mapMixedTip, t.viewTip(SlotMapView.MIXED))
    assertEquals(t.mapAll, t.filterName(LocationFilter.ALL))
    assertEquals(t.mapLinePackLive, t.lineText(ViewLine(ViewLineKind.PACK_LIVE)))
    assertEquals(
      t.mapNotKnown(t.mapPackWhy(PackLogicStatus.BUSY, true)),
      t.lineText(ViewLine(ViewLineKind.PACK_NOT_KNOWN, PackLogicStatus.BUSY, true)),
    )
  }

  @Test
  fun `the map's choices are read back as they are kept, the defaults kept as none`() {
    val kept = mutableMapOf<String, String?>()
    assertEquals(MapChoices(), mapChoices { kept[it] })
    val choices =
      MapChoices(SlotMapView.MIXED, follow = false, autoFit = false, items = false, compactItems = false, links = true)
    mapChoiceSettings(choices).forEach { (key, value) -> kept[key] = value }
    assertEquals(choices, mapChoices { kept[it] })
    mapChoiceSettings(MapChoices()).forEach { (key, value) -> kept[key] = value }
    assertTrue(kept.values.all { it == null })
    // The settings before the views stand for a view until one is kept
    assertEquals(SlotMapView.GENERATED, mapChoices { if (it == MapSettingKeys.OLD_SOURCE) "generated" else null }.view)
  }

  @Test
  fun `the pack's logic is asked for while the game's map or the grid shows`() {
    assertTrue(gridShown(true, SlotMapView.PACK_LOGIC, true, MapSize.PANEL, mapTab = true, itemsChosen = false))
    assertFalse(gridShown(true, SlotMapView.PACK_LOGIC, true, MapSize.WINDOW, mapTab = true, itemsChosen = false))
    // Not with the generated map, unless the pack has no maps
    assertFalse(gridShown(true, SlotMapView.GENERATED, true, MapSize.PANEL, mapTab = true, itemsChosen = true))
    assertTrue(gridShown(true, SlotMapView.GENERATED, false, MapSize.PANEL, mapTab = true, itemsChosen = true))
    assertTrue(logicAsked(true, SlotMapView.MIXED, packMaps = true, gridShown = false))
    assertFalse(logicAsked(true, SlotMapView.GENERATED, packMaps = true, gridShown = false))
    assertTrue(logicAsked(true, SlotMapView.GENERATED, packMaps = false, gridShown = true))
    assertFalse(logicAsked(false, SlotMapView.PACK_LOGIC, packMaps = true, gridShown = true))
  }

  @Test
  fun `a note goes below and right of the pointer, kept inside`() {
    assertEquals(MapPoint(24f, 34f), notePlace(10f, 20f, 100f, 50f, 400f, 300f))
    // Too far right: left of the edge; too low: above the pointer
    assertEquals(MapPoint(300f, 236f), notePlace(390f, 290f, 100f, 40f, 400f, 300f))
    // Room neither below nor above: as low as it fits
    assertEquals(MapPoint(24f, 0f), notePlace(10f, 20f, 100f, 400f, 400f, 300f))
  }

  @Test
  fun `the top strip has the chips where they fit, else a dropdown`() {
    assertEquals(StripFit(chips = true, oneLine = true), stripFit(500f, 200f, 80f, 150f))
    assertEquals(StripFit(chips = true, oneLine = false), stripFit(400f, 200f, 80f, 150f))
    val dropdown = stripFit(400f, 500f, 80f, 150f)
    assertFalse(dropdown.chips)
    assertTrue(dropdown.oneLine)
    assertEquals(162f, dropdown.dropdownWidth)
    assertEquals(122f, dropdown.dropdownLabel)
    val below = stripFit(300f, 500f, 80f, 150f)
    assertFalse(below.oneLine)
    assertEquals(220f, below.dropdownWidth)
    assertTrue(viewTabsNarrow(300f, 70f, 360f))
    assertFalse(viewTabsNarrow(250f, 70f, 360f))
  }

  /** A grid [columns] cells of 32 wide (each with its gaps 42). */
  private fun grid(columns: Int) = PackItems(
    compact = PackItemNode(PackNodeKind.GRID, rows = listOf(List(columns) { 0 })),
    items = listOf(PackItem("a")),
  )

  @Test
  fun `the item grid goes beside the large map where it is wide and the layout large enough there`() {
    assertTrue(hasItemGrid(grid(4)))
    assertFalse(hasItemGrid(PackItems()))
    // Four cells: 168 at 1.25 is 210, with its room 236; at least 260
    assertEquals(260f, itemsColumnWidth(grid(4), compact = true, width = 1000f))
    assertEquals(200f, itemsColumnWidth(grid(4), compact = true, width = 500f))
    assertTrue(itemsBesideMap(grid(4), compact = true, width = 1000f, height = 600f))
    assertFalse(itemsBesideMap(grid(4), compact = true, width = 600f, height = 1000f))
    // Twenty cells don't fit at 0.75 into 40 % of 1000
    assertFalse(itemsBesideMap(grid(20), compact = true, width = 1000f, height = 600f))
  }

  @Test
  fun `the item grid's line says why nothing is known, or when it was`() {
    val now = 1_000_000L
    assertNull(English.itemsLine(itemsLive = true, itemsKnown = true, itemsAt = now, answered = true, null, now))
    assertNull(English.itemsLine(false, false, null, answered = false, status = null, now = now))
    assertEquals(
      English.dialogs.itemsLastKnown("5m ago"),
      English.itemsLine(false, itemsKnown = true, itemsAt = now - 300_000, answered = true, status = null, now = now),
    )
    assertEquals(
      English.dialogs.itemsStarting,
      English.itemsLine(false, false, null, true, PackLogicStatus.STARTING, now),
    )
    assertEquals(
      English.dialogs.mapPackLogic(PackLogicStatus.BUSY),
      English.itemsLine(false, false, null, true, PackLogicStatus.BUSY, now),
    )
    assertEquals(English.dialogs.itemsNotKnown, English.itemsLine(false, false, null, true, null, now))
  }
}
