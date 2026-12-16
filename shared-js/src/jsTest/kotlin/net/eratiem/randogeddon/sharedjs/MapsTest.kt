package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.i18n.German
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** A slot's maps as the new web app takes them from the library (0.25.6): decoded, coloured, laid out, kept. */
class MapsTest {
  private val en = texts("en")

  private val detail = assertNotNull(
    decodePlayerDetail(
      """{"slot": 1, "name": "Alice", "game": "Hollow Knight", "items": [], "checked": 1, "total": 5,
        "missing": ["Stag", "Chest", "Grub", "Geo"], "availableLocations": ["Stag"],
        "packAvailableLocations": ["Stag", "Chest"],
        "sentItems": [{"item": "Mothwing Cloak", "to": "Bob", "location": "Cloak", "flags": 1}],
        "map": {"regions": [{"name": "Menu", "locations": []}, {"name": "Greenpath", "locations": ["Stag", "Cloak"]},
          {"name": "Peak", "locations": ["Chest"]}], "links": [[0, 1], [1, 2]], "blocked": [2],
          "needs": [{"region": 2, "item": "Crystal Heart"}]}}""",
    ),
  )

  private val pack = assertNotNull(
    decodePackMap(
      """{"pack": "Test pack", "maps": [
        {"name": "World", "image": "api/sessions/Testrun/player/1/pack/maps/0", "width": 200, "height": 100,
         "size": 10, "border": 1, "places": [
          {"name": "", "area": "Greenpath/Stag", "x": 20, "y": 20, "size": 10, "checks": ["Stag", "Cloak"]},
          {"name": "Chest", "area": "Peak", "x": 150, "y": 60, "size": 10, "checks": ["Chest"]}]},
        {"name": "Kingdom", "size": 10, "places": [
          {"name": "Grub", "x": 5, "y": 5, "size": 10, "checks": ["Grub"]}]}],
        "unplaced": ["Geo"],
        "items": {"compact": {"kind": "GRID", "rows": [[0, 1, -1]]},
          "items": [{"code": "dash", "name": "Mothwing Cloak", "type": "toggle"},
            {"code": "geo", "name": "Geo", "type": "consumable", "max": 9}],
          "sheets": [{"file": "api/sessions/Testrun/player/1/pack/items/0", "width": 64, "height": 32}],
          "sprites": {}}}""",
    ),
  )

  private val running = assertNotNull(
    decodePackLogic(
      """{"status": "RUNNING", "levels": {"Chest": "SEQUENCE_BREAK", "Grub": "INSPECT"}, "map": "Kingdom",
        "items": {"geo": {"count": 3}}, "itemsAt": 5000}""",
    ),
  )

  @Test
  fun `the pack's map is decoded with its paths from the origin`() {
    assertEquals("Test pack", pack.pack)
    assertTrue(pack.hasMaps)
    assertContentEquals(arrayOf("/api/sessions/Testrun/player/1/pack/items/0"), assertNotNull(pack.items).sheets)
    assertNull(decodePackMap("not json"))
    assertNull(decodePackLogic("{}"))
  }

  @Test
  fun `the pack's logic says what it is and how soon it is asked for again`() {
    assertTrue(running.running)
    assertTrue(running.seen)
    assertEquals("Kingdom", running.map)
    assertEquals(5000.0, running.itemsAt)
    assertEquals(1, running.items?.count)
    assertEquals(3000.0, logicPollMs(running))
    assertEquals(15000.0, logicPollMs(null))
    val busy = assertNotNull(decodePackLogic("""{"status": "BUSY"}"""))
    assertFalse(busy.seen)
    // A failed answer keeps the running one for a few seconds
    assertEquals(running, keptLogic(busy, running, 1000.0, 2000.0))
    assertEquals(busy, keptLogic(busy, running, 1000.0, 20_000.0))
    assertEquals(11_000.0, keptUntil(busy, running, 1000.0))
    assertNull(keptUntil(running, running, 1000.0))
  }

  @Test
  fun `the views by our logic colour the squares and list the checks`() {
    val view = assertNotNull(packView(detail, pack, "MIXED", null, null, false, en, "useful"))
    assertEquals("OURS", view.logic)
    assertEquals(English.dialogs.mapLineMixed, view.line)
    assertEquals(0, view.first)
    assertContentEquals(arrayOf("World (1)", "Kingdom"), view.labels)
    val world = view.map(0)
    assertEquals("/api/sessions/Testrun/player/1/pack/maps/0", world.image)
    assertEquals(2, world.places.size)
    assertContentEquals(
      arrayOf(English.dialogs.mapChecked, English.dialogs.mapOpen, English.dialogs.mapAvailable),
      world.legend.map { it.name }.toTypedArray(),
    )
    assertContentEquals(arrayOf(1, 1, 1), world.legend.map { it.count }.toTypedArray())
    assertEquals("var(--c-ok)", world.legend[2].paint.css)
    // The first place: one available, one checked; its note says what the checked one held
    val note = world.note(0, short = true)
    assertEquals("Greenpath", note.area)
    assertEquals("Stag", note.name)
    assertEquals(English.dialogs.mapFound("Mothwing Cloak", "Bob"), note.checks.first { it.checked }.found)
    assertContentEquals(arrayOf("AVAILABLE", "CHECKED"), world.parts(0, 20.0).map { it.state }.toTypedArray())
    assertEquals("Stag", world.places[0].name)
    assertTrue(world.places[0].shownBy("AVAILABLE"))
    assertFalse(world.places[1].shownBy("AVAILABLE"))
    assertContentEquals(arrayOf(0), world.listed("AVAILABLE"))
    assertEquals(0, world.placeAt(20.0, 20.0, 1.0, "ALL"))
    assertNull(world.placeAt(100.0, 20.0, 1.0, "ALL"))
    assertEquals(1, view.unplaced.size)
    assertEquals(English.dialogs.mapUnplaced(1, 0), view.unplacedLine)
  }

  @Test
  fun `the pack's view colours by its logic, the last known, or nothing`() {
    val live = assertNotNull(packView(detail, pack, "PACK_LOGIC", running, "RUNNING", true, en, "progression"))
    assertEquals("PACK", live.logic)
    assertEquals(English.dialogs.mapLinePackLive, live.line)
    val states = live.map(1).note(0, short = true).checks.map { it.state }
    assertEquals(listOf("INSPECT"), states)
    assertEquals(English.dialogs.mapInspectNote, live.map(1).note(0, short = true).checks[0].word)
    assertEquals("var(--c-progression)", live.map(1).legend.first { it.name == English.dialogs.mapInspect }.paint.css)
    val lastKnown = assertNotNull(packView(detail, pack, "PACK_LOGIC", null, "BUSY", true, en, "useful"))
    assertEquals("PACK_LAST_KNOWN", lastKnown.logic)
    assertEquals("color-mix(in srgb, var(--c-ok) 45%, transparent)", lastKnown.map(0).legend[2].paint.css)
    val none = assertNotNull(decodePackMap("""{"pack": "None"}"""))
    assertNull(packView(detail, none, "MIXED", null, null, false, en, ""))
  }

  @Test
  fun `the frame's view zooms and pans inside the frame`() {
    val fit = fitView(400.0, 200.0, 200, 100)
    assertEquals(2.0, fit.scale)
    assertTrue(fit.same(FrameViewJs(2.0, 0.0, 0.0)))
    val zoomed = zoomAt(fit, 4.0, 0.0, 0.0, 400.0, 200.0, 200, 100)
    assertEquals(4.0, zoomed.scale)
    assertEquals(0.0, zoomed.x)
    // Not past the image's edge
    assertEquals(0.0, panBy(zoomed, 50.0, 0.0, 400.0, 200.0, 200, 100).x)
    assertEquals(-50.0, panBy(zoomed, -50.0, 0.0, 400.0, 200.0, 200, 100).x)
    assertTrue(zoomIn(1.0, 4.0) > 1.0)
    assertEquals(240.0, panelFrameHeight(400.0, 400, 100))
  }

  @Test
  fun `the generated map lays out its regions with their states and notes`() {
    val world = assertNotNull(worldMap(detail, en))
    assertTrue(world.width > 0.0)
    val green = world.nodes.indexOfFirst { it.name == "Greenpath" }
    assertTrue(green >= 0)
    assertContentEquals(arrayOf("AVAILABLE", "CHECKED"), world.nodes[green].states)
    assertEquals("1/2", world.nodes[green].count)
    assertTrue(world.nodes.any { it.lock })
    assertTrue(world.legend.last().lock)
    assertEquals(English.dialogs.mapFound("Mothwing Cloak", "Bob"), world.note(green, 1).detail)
    assertEquals(English.dialogs.mapRegion(1, 2), world.note(green, null).detail)
    val pins = world.clickPins(emptyArray(), green, add = false)
    assertContentEquals(arrayOf(green), world.pinned(pins))
    assertTrue(mapClick(0.0, 0.0, 3.0, 0.0))
    assertFalse(mapClick(0.0, 0.0, 10.0, 0.0))
  }

  @Test
  fun `the item grid has its cells and their notes`() {
    val items = assertNotNull(pack.items)
    val root = assertNotNull(items.root(compact = true))
    assertEquals("GRID", root.kind)
    assertEquals(2, root.cells.size)
    assertNull(items.cell(0, null))
    val geo = assertNotNull(items.note(1, running.items, en))
    assertEquals("Geo", geo.name)
    assertEquals(English.dialogs.itemCount(3, 9), geo.count)
  }

  @Test
  fun `the map's choices and settings go both ways`() {
    val kept = mutableMapOf<String, String?>()
    mapChoiceSettings("GENERATED", follow = false, autoFit = true, items = true, compactItems = true, links = true)
      .forEach { kept[it.key] = it.value }
    val choices = mapChoices { kept[it] }
    assertEquals("GENERATED", choices.view)
    assertFalse(choices.follow)
    assertTrue(choices.links)
    assertEquals("WINDOW", mapSizeLarger("PANEL"))
    assertEquals("PANEL", mapSizeSmaller("WINDOW"))
    assertTrue(itemGridWith("MIXED", packMaps = true))
    assertEquals("progression", mapInspectColour("n64", "dark"))
    assertEquals("useful", mapInspectColour("randogeddon", "light"))
    assertEquals(3, mapViews(en).size)
    assertEquals(German.dialogs.mapAll, mapFilters(texts("de"))[0].label)
    assertEquals(English.dialogs.mapPackWhy(null, true), en.dialogs.mapPackWhy(null, true))
    assertEquals("#1fff1f", packCssColour(0xFF1FFF1F))
    assertEquals("rgba(255, 255, 255, 0.149)", packCssColour(0x26FFFFFF))
  }
}
