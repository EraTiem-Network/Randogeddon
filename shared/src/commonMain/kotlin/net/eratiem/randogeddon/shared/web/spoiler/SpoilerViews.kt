package net.eratiem.randogeddon.shared.web.spoiler

import net.eratiem.randogeddon.shared.Spoiler
import net.eratiem.randogeddon.shared.SpoilerFindings
import net.eratiem.randogeddon.shared.Sphere
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.web.Route
import net.eratiem.randogeddon.shared.web.hash
import net.eratiem.randogeddon.shared.web.pathSegment

/*
 * A session's spoiler log page (`#/<id>/spoiler`, `#/manage/<id>/spoiler`): its tabs, its views' requests, the log's
 * search, the playthrough's steps, folding and filters. Copied in 0.25.7 for the new web app from the old web app's
 * dashboard/SpoilerLog.kt, SpoilerView.kt, SpoilerViews.kt and Playthrough.kt, which keep their own copy until the old
 * app goes. Paths are the origin's (`/api/…`).
 */

/** How many lines of the log are asked for at once. */
const val SPOILER_LOG_PAGE = 300

/** How many placements are asked for at once, and how many paths. */
const val SPOILER_PLACEMENTS = 100
const val SPOILER_PATHS = 50

/** How long a search waits after the last key before it asks the server. */
const val SPOILER_SEARCH_DELAY_MS = 500L

/** Where [query] occurs in [text] (ignoring case); nothing for less than [SpoilerFindings.MIN_QUERY] characters. */
fun spoilerFindings(text: String, query: String): List<Int> {
  if (query.length < SpoilerFindings.MIN_QUERY) return emptyList()
  return buildList {
    var at = text.indexOf(query, 0, ignoreCase = true)
    while (at >= 0) {
      add(at)
      at = text.indexOf(query, at + query.length, ignoreCase = true)
    }
  }
}

/** The page's tabs: the whole log, and what its later levels bring once they are worked out. */
enum class SpoilerTab { EVERYTHING, PLAYTHROUGH, PATHS, TEXT }

/** The tabs [spoiler] has: the playthrough with its spheres, the paths once its log has them. */
fun spoilerTabs(spoiler: Spoiler): List<SpoilerTab> = listOfNotNull(
  SpoilerTab.EVERYTHING,
  SpoilerTab.PLAYTHROUGH.takeIf { spoiler.spheres.isNotEmpty() },
  SpoilerTab.PATHS.takeIf { spoiler.pathsFrom != null },
  SpoilerTab.TEXT,
)

fun SpoilerTab.label(t: Texts): String = when (this) {
  SpoilerTab.EVERYTHING -> t.spoiler.tabEverything
  SpoilerTab.PLAYTHROUGH -> t.spoiler.playthrough
  SpoilerTab.PATHS -> t.spoiler.paths
  SpoilerTab.TEXT -> t.spoiler.tabText
}

/** The line under the page's title: the session, its seed and its spheres, as far as they are known. */
fun spoilerSubtitle(t: Texts, id: String, spoiler: Spoiler?): String = listOfNotNull(
  id,
  spoiler?.let { t.frame.seed(it.seedName) },
  spoiler?.takeIf { it.spheres.isNotEmpty() }?.let { t.spoiler.spheres(it.spheres.size) },
).joinToString(" · ")

/**
 * Whether the log is asked for: a finished session's at once; a running one's ([running] `true`) only after its
 * warning was answered ([confirmed]: on the page or where it was opened from); `null`: not known yet (the sessions
 * load), nothing is asked meanwhile.
 */
fun spoilerOpen(running: Boolean?, confirmed: Boolean): Boolean = running == false || confirmed

/** Where the page's back goes: the panel at the session, or its dashboard. */
fun spoilerBack(id: String, fromAdmin: Boolean): String =
  (if (fromAdmin) Route.Admin(id) else Route.Dashboard(id)).hash

/** The spoiler log of session [id] opened from the panel (back goes there). */
fun panelSpoilerHash(id: String): String = Route.Spoiler(id, fromAdmin = true).hash

private fun base(id: String): String = "/api/sessions/${id.pathSegment()}/spoiler"

/** `GET …/spoiler`: the log's outline (its seed, spheres, lines, slots). */
fun spoilerPath(id: String): String = base(id)

/** `GET …/spoiler/settings`: what the seed was made with. */
fun spoilerSettingsPath(id: String): String = "${base(id)}/settings"

/** `GET …/spoiler/log`: [count] lines from [from]. */
fun spoilerLinesPath(id: String, from: Int, count: Int): String = "${base(id)}/log?from=$from&count=$count"

/**
 * `GET …/spoiler/search`: the lines that contain [query] (trimmed, at most [SpoilerFindings.MAX_QUERY]
 * characters).
 */
fun spoilerSearchPath(id: String, query: String): String =
  "${base(id)}/search?q=${query.trim().take(SpoilerFindings.MAX_QUERY).pathSegment()}"

/**
 * `GET …/spoiler/<list>` (`placements`, `paths`): [count] rows from [from], narrowed to [slot] (`null`: every slot)
 * and to [query] (trimmed; empty: no search).
 */
fun spoilerListPath(id: String, list: String, from: Int, count: Int, slot: String?, query: String): String {
  val q = query.trim()
  return "${base(id)}/$list?from=$from&count=$count" + (slot?.let { "&slot=${it.pathSegment()}" } ?: "") +
    (if (q.isEmpty()) "" else "&q=${q.pathSegment()}")
}

/** The search's count beside its field: [text] (empty: nothing), in the failure's colour where [failed]. */
data class SearchCount(val text: String, val failed: Boolean)

/**
 * The log search's count of [findings] for [query] (`null`: not answered yet; [searching] while it is asked),
 * [current] the one shown; [problem]: why the search failed. `null`: the query is too short to search.
 */
fun searchCount(
  t: Texts,
  query: String,
  findings: SpoilerFindings?,
  current: Int,
  searching: Boolean,
  problem: String?,
): SearchCount? {
  if (query.trim().length < SpoilerFindings.MIN_QUERY) return null
  return when {
    problem != null -> SearchCount(problem, true)
    findings == null -> SearchCount(if (searching) "…" else "", false)
    findings.lines.isEmpty() -> SearchCount(t.spoiler.none, true)
    else -> SearchCount("${current + 1} / ${findings.lines.size}${if (findings.more) "+" else ""}", false)
  }
}

/** The finding to show first: the first one from the line shown on, so a search doesn't jump back to the top. */
fun firstFindingFrom(lines: List<Int>, firstShown: Int): Int = lines.indexOfFirst { it >= firstShown }.coerceAtLeast(0)

/** The finding [by] away from [current] of [count], round at the ends. */
fun stepFinding(current: Int, by: Int, count: Int): Int = if (count <= 0) 0 else (current + by).mod(count)

/** A slot filter's choices: every slot ([all], `null`), then each of [slots] by its name. */
fun slotFilters(slots: List<String>, all: String): List<Pair<String?, String>> =
  listOf<Pair<String?, String>>(null to all) + slots.map { it to it }

// The playthrough

/**
 * One step of a sphere: an item for [itemSlot], found at [location] in [locationSlot] (none for sphere 0); [checked]:
 * that location is checked already.
 */
data class Step(
  val item: String,
  val itemSlot: String?,
  val location: String?,
  val locationSlot: String?,
  val checked: Boolean = false,
)

/** "Name (Slot)" into its parts; the slot is the last parenthesis, since names can have their own. */
private fun named(text: String): Pair<String, String?> {
  val t = text.trim()
  val open = t.lastIndexOf(" (")
  if (!t.endsWith(")") || open < 0) return t to null
  return t.substring(0, open) to t.substring(open + 2, t.length - 1)
}

/** "Location (Slot): Item (Slot)", or just "Item (Slot)" in sphere 0. Locations may contain "): " themselves. */
fun step(entry: String): Step {
  val split = entry.lastIndexOf("): ")
  if (split < 0) {
    val (item, slot) = named(entry)
    return Step(item, slot, null, null)
  }
  val (location, locationSlot) = named(entry.substring(0, split + 1))
  val (item, itemSlot) = named(entry.substring(split + 3))
  return Step(item, itemSlot, location, locationSlot)
}

/** What the search looks through in a step: its item, check and slots, in small letters, a line each. */
private fun searchable(step: Step): String =
  listOfNotNull(step.item, step.location, step.itemSlot, step.locationSlot).joinToString("\n").lowercase()

/** A pill of a sphere's heading: its [text] in [color] (a colour's name). */
data class SpherePill(val text: String, val color: String)

/** A sphere as the slot and the search leave it: its [title], its pills, and its [steps] (each with its place). */
data class ShownSphere(val number: Int, val title: String, val pills: List<SpherePill>, val steps: List<Step>)

/**
 * A spoiler log's playthrough: its spheres' steps worked out once, each step's text for the search too, the slots in
 * it (by name, any case); [shown] narrows it to a slot and a search.
 */
class Playthrough(spheres: List<Sphere>) {
  private val numbers: List<Int> = spheres.map { it.number }
  private val steps: Map<Int, List<Step>> = spheres.associate { sphere ->
    sphere.number to sphere.entries.mapIndexed { i, entry ->
      step(entry).copy(checked = sphere.checked.getOrNull(i) == true)
    }
  }
  private val texts: Map<Int, List<String>> = steps.mapValues { (_, list) -> list.map(::searchable) }

  /** Every slot of its steps, by name (any case). */
  val slots: List<String> =
    steps.values.flatten().flatMap { listOfNotNull(it.itemSlot, it.locationSlot) }.distinct()
      .sortedBy { it.lowercase() }

  /**
   * The spheres with a step for [slot] (`null`: any) whose item, check or slots contain [query] (trimmed, any case;
   * empty: any), each with its heading's pills: how many of its checks are done (once one is; sphere 0 has none) and
   * how many steps it shows.
   */
  fun shown(t: Texts, slot: String?, query: String): List<ShownSphere> {
    val needle = query.trim().lowercase()
    return numbers.mapNotNull { number ->
      val text = texts.getValue(number)
      val list = steps.getValue(number).filterIndexed { i, step ->
        (slot == null || step.itemSlot == slot || step.locationSlot == slot) && (needle.isEmpty() || needle in text[i])
      }
      if (list.isEmpty()) return@mapNotNull null
      val withLocation = list.count { it.location != null }
      val done = list.count { it.checked }
      val pills = listOfNotNull(
        SpherePill(t.spoiler.checked(done, withLocation), if (done == withLocation) "ok" else "useful")
          .takeIf { withLocation > 0 && done > 0 },
        SpherePill(t.spoiler.steps(list.size), "muted"),
      )
      ShownSphere(number, if (number == 0) t.spoiler.sphereZero else t.spoiler.sphere(number), pills, list)
    }
  }

  /** What the playthrough says where the slot and the search leave nothing. */
  fun nothing(t: Texts, slot: String?, query: String): String =
    if (query.trim().isNotEmpty()) t.spoiler.nothingMatches(query.trim()) else t.spoiler.nothingFor(slot.orEmpty())
}
