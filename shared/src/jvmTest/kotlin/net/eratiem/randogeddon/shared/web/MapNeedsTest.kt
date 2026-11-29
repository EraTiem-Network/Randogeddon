package net.eratiem.randogeddon.shared.web

import kotlin.test.Test
import kotlin.test.assertEquals
import net.eratiem.randogeddon.shared.MapNeedView
import net.eratiem.randogeddon.shared.MapRegionView
import net.eratiem.randogeddon.shared.MapView
import net.eratiem.randogeddon.shared.i18n.GermanDialogs
import net.eratiem.randogeddon.shared.i18n.EnglishDialogs

class MapNeedsTest {
  private val map = MapView(
    regions = listOf(MapRegionView("Start"), MapRegionView("Cave"), MapRegionView("Sky")),
    blocked = listOf(1, 2),
    needs = listOf(
      MapNeedView(2, "Wing", "Samus", "Chozo Statue"),
      MapNeedView(1, "Sword", "Link"),
      MapNeedView(1, "Torch"),
    ),
  )

  @Test
  fun `each blocked region lists its items in the map's order with a source that is never blank`() {
    assertEquals(
      listOf(
        MapNeedGroup("Cave", listOf(MapNeedLine("Sword", "from Link, check unknown"), MapNeedLine("Torch", "source unknown"))),
        MapNeedGroup("Sky", listOf(MapNeedLine("Wing", "from Samus, Chozo Statue"))),
      ),
      mapNeedGroups(map, EnglishDialogs),
    )
  }

  @Test
  fun `the german lines say the same`() {
    assertEquals("Quelle unbekannt", mapNeedGroups(map, GermanDialogs)[0].items[1].source)
  }

  @Test
  fun `a region the map does not have is left out and no needs give no groups`() {
    assertEquals(emptyList(), mapNeedGroups(MapView(regions = map.regions, needs = listOf(MapNeedView(9, "X"))), EnglishDialogs))
    assertEquals(emptyList(), mapNeedGroups(MapView(), EnglishDialogs))
  }
}
