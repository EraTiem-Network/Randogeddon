package net.eratiem.randogeddon.shared.web

import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.PackMapView
import net.eratiem.randogeddon.shared.PackPlace
import net.eratiem.randogeddon.shared.SlotPackMap

/**
 * A game's map from its tracker pack: a square's parts by its checks' states, which squares a filter shows, the counts,
 * the map shown first, the zoom and the squares' size on screen, what is under the pointer and what its note lists.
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
  fun `the start fits the view's width, never above its own size`() {
    near(0.5f, fitScale(1000f, 2000))
    near(1f, fitScale(3000f, 2000))
    near(1f, fitScale(1000f, null))
    near(1f, fitScale(0f, 2000))
  }

  @Test
  fun `the zoom goes a step at a time, within its bounds`() {
    near(1.25f, zoomIn(1f))
    near(PackMeasures.ZOOM_MOST, zoomIn(3.9f))
    near(0.8f, zoomOut(1f, 0.1f))
    near(0.5f, zoomOut(0.55f, 0.5f))
    // Below its least already (the start's fit of a wide view): it stays
    near(0.3f, zoomOut(0.3f, 0.5f))
    // The least: the whole image in view, at most its own size, not below the floor
    near(0.25f, leastZoom(1000f, 250f, 2000, 1000))
    near(0.5f, leastZoom(1000f, 600f, 2000, 1000))
    near(1f, leastZoom(5000f, 5000f, 2000, 1000))
    near(PackMeasures.ZOOM_LEAST, leastZoom(10f, 10f, 20000, 20000))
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
