package net.eratiem.randogeddon.shared.web

import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.PackLevel
import net.eratiem.randogeddon.shared.PackLogic
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PackMapView
import net.eratiem.randogeddon.shared.PackPlace
import net.eratiem.randogeddon.shared.SlotPackMap
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.i18n.German
import net.eratiem.randogeddon.shared.i18n.Language
import net.eratiem.randogeddon.shared.i18n.texts

/**
 * A game's map from its tracker pack: a square's parts by its checks' states, which squares a filter shows, the counts,
 * the map shown first, the zoom and the squares' size on screen, what is under the pointer and what its note lists; by
 * the pack's own logic each check's state, the hidden ones, the legend, the map followed, and its status line.
 */
class PackMapTest {
  private fun place(name: String, x: Int, y: Int, vararg checks: String, size: Int = 0) =
    PackPlace(name, "Overworld", x, y, size, checks.toList())

  /** A made-up map: a village of five checks, a cave of two, a lone tree, a tower that shares the cave's first one. */
  private val map = PackMapView(
    name = "Overworld", image = "api/sessions/s/player/1/pack/maps/0", width = 2000, height = 1000, size = 20, border = 2,
    places = listOf(
      place("Village", 100, 100, "Village 1", "Village 2", "Village 3", "Village 4", "Village 5"),
      place("Cave", 400, 300, "Cave 1", "Cave 2", size = 30),
      place("Tree", 410, 300, "Tree"),
      place("Tower", 1500, 800, "Cave 1"),
    ),
  )
  private val missing = setOf("Village 1", "Village 2", "Village 3", "Cave 1", "Cave 2", "Tree")
  private val available = setOf("Village 1", "Village 2", "Cave 2")

  private fun near(expected: Float, actual: Float, message: String? = null) =
    assertTrue(abs(expected - actual) < 0.001f, "${message ?: ""} expected $expected, was $actual")

  @Test
  fun `a location is checked unless missing, and of the missing ones available or open`() {
    assertEquals(LocationState.CHECKED, locationState("Village 4", missing, available))
    assertEquals(LocationState.AVAILABLE, locationState("Village 1", missing, available))
    assertEquals(LocationState.OPEN, locationState("Village 3", missing, available))
    // Where nothing available is known, open or checked only
    assertEquals(LocationState.OPEN, locationState("Village 1", missing, emptySet()))
  }

  @Test
  fun `a place's checks are counted by state, each once`() {
    assertEquals(StateCounts(available = 2, open = 1, checked = 2), countStates(map.places[0].checks, missing, available))
    assertEquals(StateCounts(available = 1), countStates(listOf("Cave 2", "Cave 2"), missing, available))
    assertEquals(5, countStates(map.places[0].checks, missing, available).total)
  }

  @Test
  fun `a square is split in proportion, available first, then open, then checked`() {
    // Two of five available: two fifths of it in the available colour
    val parts = squareParts(StateCounts(available = 2, open = 1, checked = 2), 50f)
    assertEquals(listOf(LocationState.AVAILABLE, LocationState.OPEN, LocationState.CHECKED), parts.map { it.state })
    near(0f, parts[0].from)
    near(20f, parts[0].to)
    near(30f, parts[1].to)
    near(50f, parts[2].to)
    // Each part starts where the one before ends
    parts.zipWithNext().forEach { (a, b) -> near(a.to, b.from) }
  }

  @Test
  fun `one check, or one state, fills the square`() {
    assertEquals(listOf(SquarePart(LocationState.OPEN, 0f, 24f)), squareParts(StateCounts(open = 1), 24f))
    assertEquals(listOf(SquarePart(LocationState.CHECKED, 0f, 24f)), squareParts(StateCounts(checked = 7), 24f))
    assertEquals(emptyList(), squareParts(StateCounts(), 24f))
  }

  @Test
  fun `a part is never narrower than its least while its state has a check`() {
    // One available of a hundred in 20 px: 0.2 px by its share, 2 px it gets; the others share the rest in proportion
    val parts = squareParts(StateCounts(available = 1, open = 49, checked = 50), 20f, least = 2f)
    near(2f, parts[0].to - parts[0].from, "available")
    near(18f * 49 / 99, parts[1].to - parts[1].from, "open")
    near(20f, parts.last().to)
    // Two narrow ones at once
    val two = squareParts(StateCounts(available = 1, open = 1, checked = 200), 20f, least = 2f)
    assertEquals(listOf(2f, 2f), two.take(2).map { it.to - it.from })
    near(16f, two[2].to - two[2].from)
  }

  @Test
  fun `a square too narrow for every part's least is split evenly`() {
    val parts = squareParts(StateCounts(available = 1, open = 1, checked = 98), 5f, least = 2f)
    parts.forEach { near(5f / 3, it.to - it.from, it.state.name) }
    near(5f, parts.last().to)
  }

  @Test
  fun `open hides the squares all checked, available now shows only those with an available check`() {
    val all = StateCounts(available = 0, open = 0, checked = 3)
    val open = StateCounts(open = 1, checked = 3)
    val now = StateCounts(available = 1, checked = 1)
    assertTrue(all.shownBy(LocationFilter.ALL))
    assertFalse(all.shownBy(LocationFilter.OPEN))
    assertFalse(all.shownBy(LocationFilter.AVAILABLE))
    assertTrue(open.shownBy(LocationFilter.OPEN))
    assertFalse(open.shownBy(LocationFilter.AVAILABLE))
    assertTrue(now.shownBy(LocationFilter.OPEN))
    assertTrue(now.shownBy(LocationFilter.AVAILABLE))
  }

  @Test
  fun `a map's counts take a check shared by two places once`() {
    // Village 1-5, Cave 1-2, Tree; the tower's Cave 1 again
    assertEquals(StateCounts(available = 3, open = 3, checked = 2), mapCounts(map, missing, available))
  }

  @Test
  fun `the map shown first is the first with something available, else the first`() {
    val empty = map.copy(name = "Cellar", places = listOf(place("Barrel", 5, 5, "Village 4")))
    assertEquals(1, firstMap(listOf(empty, map), missing, available))
    assertEquals(0, firstMap(listOf(map, empty), missing, available))
    assertEquals(0, firstMap(listOf(empty, empty), missing, available))
    assertEquals(0, firstMap(listOf(empty, map), missing, emptySet()))
    assertEquals(0, firstMap(emptyList(), missing, available))
  }

  @Test
  fun `the start shows the whole image in the middle of its frame, a small one enlarged`() {
    // Wide: the width decides, the rest above and below it
    assertEquals(MapView(0.5f, 0f, 50f), fitView(1000f, 600f, 2000, 1000))
    // Tall: the height decides, the rest beside it
    assertEquals(MapView(0.25f, 375f, 0f), fitView(1000f, 500f, 1000, 2000))
    // Small: enlarged to fill, not beyond the zoom's most
    assertEquals(MapView(2f, 0f, 100f), fitView(400f, 400f, 200, 100))
    near(PackMeasures.ZOOM_MOST, fitView(4000f, 4000f, 10, 10).scale)
    // Nothing known yet
    assertEquals(MapView(1f, 0f, 0f), fitView(0f, 500f, 1000, 1000))
  }

  @Test
  fun `a view stays on its frame`() {
    // Smaller than the frame: in its middle, whatever it was moved to
    assertEquals(MapView(0.5f, 0f, 50f), keepInFrame(MapView(0.5f, 300f, -80f), 1000f, 600f, 2000, 1000))
    // Larger: it covers the frame, no gap at an edge
    assertEquals(MapView(1f, 0f, -400f), keepInFrame(MapView(1f, 50f, -900f), 1000f, 600f, 2000, 1000))
    assertEquals(MapView(1f, -1000f, -200f), panBy(MapView(1f, -900f, -100f), -300f, -100f, 1000f, 600f, 2000, 1000))
  }

  @Test
  fun `a zoom keeps the point under the pointer where it is`() {
    val start = MapView(1f, -500f, -200f)
    val zoomed = zoomAt(start, 2f, 300f, 100f, 1000f, 600f, 2000, 1000)
    // The image's pixel under (300, 100) before is under it after
    near((300f - start.x) / start.scale, (300f - zoomed.x) / zoomed.scale)
    near((100f - start.y) / start.scale, (100f - zoomed.y) / zoomed.scale)
    // Out to the whole image: back in the middle
    assertEquals(MapView(0.5f, 0f, 50f), zoomAt(start, 0.5f, 300f, 100f, 1000f, 600f, 2000, 1000))
  }

  @Test
  fun `the zoom goes a step at a time, within its bounds`() {
    near(1.25f, zoomIn(1f))
    near(PackMeasures.ZOOM_MOST, zoomIn(3.9f))
    near(6f, zoomIn(6f, mostZoom(6f)))
    near(0.8f, zoomOut(1f, 0.1f))
    near(0.5f, zoomOut(0.55f, 0.5f))
    near(0.3f, zoomOut(0.3f, 0.5f))
    // The least: the whole image in view, not above its own size, not below the floor
    near(0.25f, leastZoom(0.25f))
    near(1f, leastZoom(3f))
    near(PackMeasures.ZOOM_LEAST, leastZoom(0.001f))
    near(PackMeasures.ZOOM_MOST, mostZoom(1f))
    near(8f, mostZoom(8f))
    // The wheel: a step an event at most, down smaller, within the bounds
    near(1.25f, wheelZoom(1f, -1f, 0.5f, 4f))
    near(0.8f, wheelZoom(1f, 100f, 0.5f, 4f))
    near(1f, wheelZoom(1f, 0f, 0.5f, 4f))
    near(0.5f, wheelZoom(0.55f, 3f, 0.5f, 4f))
    near(4f, wheelZoom(3.9f, -3f, 0.5f, 4f))
  }

  @Test
  fun `the panel's frame is as tall as the image at its width, within its bounds`() {
    near(400f, panelFrameHeight(800f, 2000, 1000))
    near(PackMeasures.FRAME_MOST, panelFrameHeight(800f, 1000, 2000))
    near(PackMeasures.FRAME_LEAST, panelFrameHeight(800f, 4000, 500))
    near(PackMeasures.FRAME_MOST, panelFrameHeight(800f, 0, 0))
  }

  @Test
  fun `a square keeps its size relative to the image, but never below its least on screen`() {
    near(20f, squareEdge(map.places[0], map, 1f))
    // Its own size, where it gives one
    near(60f, squareEdge(map.places[1], map, 2f))
    near(PackMeasures.SQUARE_LEAST, squareEdge(map.places[0], map, 0.1f))
    near(1f, squareBorder(map, 0.5f))
  }

  @Test
  fun `the place under the pointer is the one on top, of those shown, its border counted`() {
    // The cave (30 at 400,300) and the tree (20 at 410,300) overlap: the tree is drawn after it
    assertEquals(2, placeAt(map, 405f, 300f, 1f))
    assertEquals(1, placeAt(map, 388f, 300f, 1f))
    // The village's border (2) around its square (20): 12 from its centre is still on it, 13 isn't
    assertEquals(0, placeAt(map, 112f, 100f, 1f))
    assertNull(placeAt(map, 113f, 100f, 1f))
    // A hidden square isn't hit: the one below it is
    assertEquals(1, placeAt(map, 405f, 300f, 1f) { it != 2 })
    // Scaled: the village at a tenth is at 10,10 and has its least size
    assertEquals(0, placeAt(map, 14f, 10f, 0.1f))
    assertNull(placeAt(map, 50f, 50f, 1f))
  }

  @Test
  fun `a note lists a dozen checks at the most and counts the rest`() {
    val checks = List(15) { "Chest ${it + 1}" }
    val (shown, more) = noteChecks(checks)
    assertEquals(12, shown.size)
    assertEquals(3, more)
    assertEquals(checks.take(3) to 0, noteChecks(checks.take(3)))
  }

  /** The pack's logic for the made-up map: the village's third check a sequence break, the tree hidden, the cave's first to inspect. */
  private val pack = PackStates(
    levels = mapOf(
      "Village 1" to PackLevel.REACHABLE, "Village 2" to PackLevel.NOT_REACHABLE, "Village 3" to PackLevel.SEQUENCE_BREAK,
      "Village 4" to PackLevel.NOT_REACHABLE, "Cave 1" to PackLevel.INSPECT, "Tree" to PackLevel.REACHABLE,
    ),
    hidden = setOf("Tree", "Village 4"),
  )

  @Test
  fun `by the pack's logic a check is checked whatever it says, hidden not shown, else by its level or ours`() {
    // Checked, also where the pack calls it not reachable or hides it
    assertEquals(LocationState.CHECKED, checkState("Village 4", missing, available, pack))
    assertEquals(LocationState.CHECKED, checkState("Village 5", missing, available, pack))
    assertNull(checkState("Tree", missing, available, pack))
    assertEquals(LocationState.AVAILABLE, checkState("Village 1", missing, available, pack))
    // Available by ours, not reachable by the pack's: the pack's
    assertEquals(LocationState.OPEN, checkState("Village 2", missing, available, pack))
    assertEquals(LocationState.SEQUENCE_BREAK, checkState("Village 3", missing, available, pack))
    assertEquals(LocationState.INSPECT, checkState("Cave 1", missing, available, pack))
    // No level of the pack's: ours (available now, else open)
    assertEquals(LocationState.AVAILABLE, checkState("Cave 2", missing, available, pack))
    assertEquals(LocationState.OPEN, checkState("Cave 2", missing, emptySet(), pack))
    // Our logic: the pack's says nothing, nothing is hidden
    assertEquals(LocationState.OPEN, checkState("Tree", missing, available, null))
    assertEquals(LocationState.AVAILABLE, checkState("Village 2", missing, available, null))
  }

  @Test
  fun `the pack's logic is used only while it runs`() {
    assertNull(packStates(null))
    assertNull(packStates(PackLogic(PackLogicStatus.STARTING)))
    val running = PackLogic(PackLogicStatus.RUNNING, mapOf("Tree" to PackLevel.INSPECT), listOf("Cave 1"), "Overworld", 5L)
    assertEquals(PackStates(mapOf("Tree" to PackLevel.INSPECT), setOf("Cave 1")), packStates(running))
  }

  @Test
  fun `by the pack's logic a place's checks are counted in five states, the hidden ones not at all`() {
    // Village: 1 reachable, 2 not reachable, 3 sequence break, 4 and 5 checked
    assertEquals(
      StateCounts(available = 1, open = 1, checked = 2, sequenceBreak = 1),
      countStates(map.places[0].checks, missing, available, pack),
    )
    assertEquals(StateCounts(available = 1, inspect = 1), countStates(map.places[1].checks, missing, available, pack))
    assertEquals(StateCounts(), countStates(map.places[2].checks, missing, available, pack))
    // The map: the tree hidden, the tower's Cave 1 once
    assertEquals(StateCounts(available = 2, open = 1, checked = 2, sequenceBreak = 1, inspect = 1), mapCounts(map, missing, available, pack))
    assertEquals(listOf("Village 1", "Village 2"), shownChecks(listOf("Tree", "Village 1", "Village 2"), missing, available, pack))
    assertEquals(listOf("Tree", "Village 1"), shownChecks(listOf("Tree", "Village 1"), missing, available, null))
  }

  @Test
  fun `a square of five states is split reachable, sequence break, inspect, not reachable, checked`() {
    val parts = squareParts(StateCounts(available = 1, open = 1, checked = 1, sequenceBreak = 1, inspect = 1), 50f)
    assertEquals(PART_ORDER, parts.map { it.state })
    assertEquals(
      listOf(LocationState.AVAILABLE, LocationState.SEQUENCE_BREAK, LocationState.INSPECT, LocationState.OPEN, LocationState.CHECKED),
      parts.map { it.state },
    )
    parts.forEach { near(10f, it.to - it.from, it.state.name) }
    // The least for each state with a check: a sequence break of a hundred
    val thin = squareParts(StateCounts(sequenceBreak = 1, checked = 99), 20f, least = 2f)
    near(2f, thin[0].to - thin[0].from)
    near(20f, thin.last().to)
  }

  @Test
  fun `by the pack's logic open shows what isn't checked, available now only what is reachable`() {
    val breakOnly = StateCounts(sequenceBreak = 1, checked = 2)
    val inspectOnly = StateCounts(inspect = 1)
    assertTrue(breakOnly.shownBy(LocationFilter.OPEN))
    assertFalse(breakOnly.shownBy(LocationFilter.AVAILABLE))
    assertTrue(inspectOnly.shownBy(LocationFilter.OPEN))
    assertFalse(inspectOnly.shownBy(LocationFilter.AVAILABLE))
    assertTrue(StateCounts(available = 1, inspect = 3).shownBy(LocationFilter.AVAILABLE))
    assertFalse(StateCounts(checked = 4).shownBy(LocationFilter.OPEN))
  }

  @Test
  fun `a place whose checks the pack all hides isn't shown, under any filter`() {
    assertFalse(placeShown(map.places[2], LocationFilter.ALL, missing, available, pack))
    assertTrue(placeShown(map.places[2], LocationFilter.ALL, missing, available, null))
    assertTrue(placeShown(map.places[1], LocationFilter.AVAILABLE, missing, available, pack))
    // The tower's one check is to inspect: open, not available now
    assertTrue(placeShown(map.places[3], LocationFilter.OPEN, missing, available, pack))
    assertFalse(placeShown(map.places[3], LocationFilter.AVAILABLE, missing, available, pack))
  }

  @Test
  fun `the legend lists ours as before, the pack's states only where the map has one, checked and reachable always`() {
    assertEquals(listOf(LocationState.CHECKED, LocationState.OPEN, LocationState.AVAILABLE), legendStates(StateCounts(), pack = false))
    assertEquals(listOf(LocationState.CHECKED, LocationState.AVAILABLE), legendStates(StateCounts(), pack = true))
    assertEquals(
      listOf(LocationState.CHECKED, LocationState.OPEN, LocationState.INSPECT, LocationState.SEQUENCE_BREAK, LocationState.AVAILABLE),
      legendStates(StateCounts(open = 1, sequenceBreak = 2, inspect = 3), pack = true),
    )
  }

  @Test
  fun `the map shown first is the first with something reachable by the pack's logic`() {
    val cellar = map.copy(name = "Cellar", places = listOf(place("Barrel", 5, 5, "Village 2")))
    // Available by ours, not reachable by the pack's
    assertEquals(0, firstMap(listOf(cellar, map), missing, available))
    assertEquals(1, firstMap(listOf(cellar, map), missing, available, pack))
  }

  @Test
  fun `a place without a name is called by its area's last part`() {
    assertEquals(PlaceTitle("Overworld", "Village"), placeTitle(place("Village", 0, 0, "Village 1")))
    assertEquals(PlaceTitle("Overworld", "Lake"), placeTitle(PackPlace("", "Overworld/Lake", 0, 0, 0, listOf("Lake"))))
    assertEquals(PlaceTitle("", "Lake"), placeTitle(PackPlace("", "Lake", 0, 0, 0, listOf("Lake"))))
    assertEquals(PlaceTitle("Overworld/Hills", "Lake"), placeTitle(PackPlace("", "Overworld/Hills/Lake", 0, 0, 0, listOf("Lake"))))
    assertEquals(PlaceTitle("", ""), placeTitle(PackPlace("", "", 0, 0, 0, listOf("Lake"))))
  }

  @Test
  fun `following shows the map the pack moves on to, and keeps one picked by hand until then`() {
    // The pack's first map: shown
    assertEquals(Followed("Cave", "Cave"), followMap(null, "Cave", on = true, shown = "Overworld"))
    // Picked by hand while the pack stays: it stays
    assertEquals(Followed("Overworld", "Cave"), followMap("Cave", "Cave", on = true, shown = "Overworld"))
    // The pack says none: the map shown stays
    assertEquals(Followed("Overworld", "Cave"), followMap("Cave", null, on = true, shown = "Overworld"))
    // It moves on: shown
    assertEquals(Followed("Tower", "Tower"), followMap("Cave", "Tower", on = true, shown = "Overworld"))
    // Off: the map shown stays, nothing followed; on again, the pack's map now
    assertEquals(Followed("Overworld", null), followMap("Cave", "Tower", on = false, shown = "Overworld"))
    assertEquals(Followed("Tower", "Tower"), followMap(null, "Tower", on = true, shown = "Overworld"))
  }

  @Test
  fun `the logic's line is kept after an answer that can say something, and says why the pack's logic isn't there`() {
    assertFalse(keepsLogicLine(PackLogicStatus.NO_POPTRACKER))
    assertFalse(keepsLogicLine(PackLogicStatus.NO_PACK))
    assertFalse(keepsLogicLine(PackLogicStatus.SERVER_NOT_RUNNING))
    assertTrue(keepsLogicLine(PackLogicStatus.RUNNING))
    assertTrue(keepsLogicLine(PackLogicStatus.BUSY))
    assertEquals(PackLogicStatus.STARTING, logicLine(PackLogicStatus.STARTING, packChosen = false))
    assertEquals(PackLogicStatus.FAILED, logicLine(PackLogicStatus.FAILED, packChosen = true))
    assertEquals(PackLogicStatus.GATEWAY_UNAVAILABLE, logicLine(PackLogicStatus.GATEWAY_UNAVAILABLE, packChosen = true))
    assertEquals(PackLogicStatus.RUNNING, logicLine(PackLogicStatus.RUNNING, packChosen = true))
    assertNull(logicLine(PackLogicStatus.RUNNING, packChosen = false))
    assertNull(logicLine(PackLogicStatus.SERVER_NOT_RUNNING, packChosen = true))
    assertNull(logicLine(null, packChosen = true))
  }

  @Test
  fun `a slot still locked says so on its map's line, in every language`() {
    assertTrue(keepsLogicLine(PackLogicStatus.SLOT_LOCKED))
    assertEquals(PackLogicStatus.SLOT_LOCKED, logicLine(PackLogicStatus.SLOT_LOCKED, packChosen = true))
    assertEquals(PackLogicStatus.SLOT_LOCKED, logicLine(PackLogicStatus.SLOT_LOCKED, packChosen = false))
    assertEquals(
      "This slot is still locked: the pack's own logic starts once its key is found",
      English.dialogs.mapPackLogic(PackLogicStatus.SLOT_LOCKED),
    )
    assertEquals(
      "Dieser Slot ist noch gesperrt: Die eigene Logik des Packs startet, sobald sein Schlüssel gefunden ist",
      German.dialogs.mapPackLogic(PackLogicStatus.SLOT_LOCKED),
    )
    // Each status has its own line in each language
    for (language in Language.entries) {
      val lines = PackLogicStatus.entries.map { texts(language).dialogs.mapPackLogic(it) }
      assertEquals(lines.size, lines.toSet().size, language.label)
    }
  }

  @Test
  fun `the logic is asked for every 3 seconds, every 15 where none can come soon`() {
    assertEquals(15_000L, logicPollMs(null))
    assertEquals(15_000L, logicPollMs(PackLogic(PackLogicStatus.NO_POPTRACKER)))
    assertEquals(3_000L, logicPollMs(PackLogic(PackLogicStatus.SERVER_NOT_RUNNING)))
    assertEquals(3_000L, logicPollMs(PackLogic(PackLogicStatus.RUNNING)))
  }

  @Test
  fun `the pack's logic reads without what it may leave out`() {
    val read = ApiJson.decodeFromString(PackLogic.serializer(), """{"status":"BUSY"}""")
    assertEquals(PackLogic(PackLogicStatus.BUSY), read)
    assertNull(packStates(read))
  }

  @Test
  fun `a slot's pack map reads without what it may leave out`() {
    val json = """{"pack":"A Pack","maps":[{"name":"Overworld","size":16,"places":[{"name":"Chest","x":5,"y":6,"size":16,"checks":["Chest"]}]}]}"""
    val read = ApiJson.decodeFromString(SlotPackMap.serializer(), json)
    assertNull(read.maps.single().image)
    assertEquals(0, read.maps.single().border)
    assertEquals("", read.maps.single().places.single().area)
    assertEquals(emptyList(), read.unplaced)
  }
}
