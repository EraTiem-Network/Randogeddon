package net.eratiem.randogeddon.shared.web

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.MapNeedView
import net.eratiem.randogeddon.shared.MapRegionView
import net.eratiem.randogeddon.shared.MapView

/** The generated map's pins: what a click does to them, what they are kept by, and the curves of the connections. */
class MapPinsTest {
  private fun region(name: String, locations: Int) = MapRegionView(name, List(locations) { "$name ${it + 1}" })

  private fun links(vararg pairs: Pair<Int, Int>) = pairs.map { listOf(it.first, it.second) }

  @Test
  fun `a click pins a panel, a click on another pins that one instead`() {
    assertEquals(setOf("region:Hall"), clickPins(emptySet(), "region:Hall", add = false))
    assertEquals(setOf("region:Yard"), clickPins(setOf("region:Hall"), "region:Yard", add = false))
    assertEquals(setOf("region:Hall"), clickPins(setOf("region:Hall", "region:Yard"), "region:Hall", add = false))
  }

  @Test
  fun `a click with Ctrl adds a panel, and takes a pinned one out again`() {
    val two = clickPins(setOf("region:Hall"), "region:Yard", add = true)
    assertEquals(setOf("region:Hall", "region:Yard"), two)
    assertEquals(setOf("region:Yard"), clickPins(two, "region:Hall", add = true))
    assertEquals(emptySet(), clickPins(setOf("region:Hall"), "region:Hall", add = true))
  }

  @Test
  fun `a click into empty space clears the pins, with Ctrl it changes nothing`() {
    assertEquals(emptySet(), clickPins(setOf("region:Hall", "region:Yard"), null, add = false))
    assertEquals(setOf("region:Hall"), clickPins(setOf("region:Hall"), null, add = true))
  }

  @Test
  fun `a press moved further than a few dp before its release is a drag, not a click`() {
    assertTrue(mapClick(MapPoint(10f, 10f), MapPoint(10f, 10f)))
    assertTrue(mapClick(MapPoint(10f, 10f), MapPoint(12f, 13f)))
    assertFalse(mapClick(MapPoint(10f, 10f), MapPoint(10f, 10f + MAP_CLICK_SLOP + 1f)))
    assertFalse(mapClick(MapPoint(10f, 10f), MapPoint(60f, 40f)))
  }

  @Test
  fun `pins are kept by name, through a new layout, and go with their region or lock panel`() {
    val regions = listOf(region("Start", 1), region("Gate", 3), region("Yard", 2), region("Shed", 1))
    val before = layoutMap(MapView(regions, links(0 to 1, 1 to 2, 0 to 3), blocked = listOf(1, 2), needs = listOf(MapNeedView(1, "Key"))))
    val keys = mapKeys(before)
    assertEquals(listOf("region:Start", "region:Gate", "region:Yard", "region:Shed", "lock:Start:Key"), keys)
    val pins = setOf("region:Gate", "lock:Start:Key")
    assertEquals(listOf(1, 4), pinnedNodes(keys, pins))
    // The gate opens: its lock panel goes, the gate stays pinned (another index, another place on the map)
    val opened = layoutMap(MapView(listOf(region("Shed", 1)) + regions.take(3), links(1 to 2, 2 to 3, 1 to 0)))
    val now = mapKeys(opened)
    val kept = keptPins(pins, now)
    assertEquals(setOf("region:Gate"), kept)
    assertEquals(listOf(2), pinnedNodes(now, kept))
    // A region gone takes its pin along
    assertEquals(emptySet(), keptPins(setOf("region:Barn"), now))
  }

  @Test
  fun `a name group is pinned by its region's name and its own`() {
    val names = List(6) { "Cave: Thing $it" } + List(6) { "Lake: Thing $it" } + List(4) { "Peak: Thing $it" }
    val layout = layoutMap(MapView(listOf(MapRegionView("Grotto", names))))
    assertEquals(listOf("region:Grotto", "group:Grotto:Cave", "group:Grotto:Lake", "group:Grotto:Peak"), mapKeys(layout))
  }

  @Test
  fun `a curve leaves and enters at the sides that face each other`() {
    val left = MapRect(0f, 0f, 100f, 60f)
    val right = MapRect(200f, 100f, 100f, 40f)
    val across = connectionCurve(left, right)
    assertEquals(4, across.size)
    assertEquals(MapPoint(100f, MapMeasures.HEADER / 2), across.first())
    assertEquals(MapPoint(200f, 100f + MapMeasures.HEADER / 2), across.last())
    assertTrue(across[1].x > 100f && across[2].x < 200f)
    // The other way: from its left side into the other's right
    val back = connectionCurve(right, left)
    assertEquals(200f, back.first().x)
    assertEquals(100f, back.last().x)
    assertTrue(back[1].x < 200f && back[2].x > 100f)
    // One below the other: out of the bottom, into the top; and back up
    val below = MapRect(20f, 200f, 100f, 40f)
    val down = connectionCurve(left, below)
    assertEquals(MapPoint(50f, 60f), down.first())
    assertEquals(MapPoint(70f, 200f), down.last())
    assertTrue(down[1].y > 60f && down[2].y < 200f)
    val up = connectionCurve(below, left)
    assertEquals(MapPoint(70f, 200f), up.first())
    assertEquals(MapPoint(50f, 60f), up.last())
  }
}
