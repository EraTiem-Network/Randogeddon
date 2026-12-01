package net.eratiem.randogeddon.shared.web

import net.eratiem.randogeddon.shared.MapView
import net.eratiem.randogeddon.shared.i18n.DialogTexts

/** One blocked region of a map and the items of which one opens it, each with its source line (always one). */
data class MapNeedGroup(val region: String, val items: List<MapNeedLine>)

/** An [item] that opens a region; [source]: where it is (slot, check where known) or that it is unknown. */
data class MapNeedLine(val item: String, val source: String)

/**
 * What the map says about its blocked regions: each with the items that open it and where they are, in the map's
 * order. The source is the server's: it names the slot only once the item is hinted, so a missing one says *unknown*;
 * a slot without its check says so.
 */
fun mapNeedGroups(map: MapView, t: DialogTexts): List<MapNeedGroup> =
  map.needs.groupBy { it.region }.entries.sortedBy { it.key }.mapNotNull { (region, needs) ->
    val name = map.regions.getOrNull(region)?.name ?: return@mapNotNull null
    MapNeedGroup(
      name,
      needs.map { need ->
        MapNeedLine(
          need.item,
          when {
            need.source.isEmpty() -> t.mapNeedUnknown
            need.location.isEmpty() -> t.mapNeedFromSlot(need.source)
            else -> t.mapNeedFrom(need.source, need.location)
          },
        )
      },
    )
  }
