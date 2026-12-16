@file:JsExport

package net.eratiem.randogeddon.sharedjs

import kotlinx.serialization.KSerializer
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.Spoiler
import net.eratiem.randogeddon.shared.SpoilerFindings
import net.eratiem.randogeddon.shared.SpoilerLines
import net.eratiem.randogeddon.shared.SpoilerPaths
import net.eratiem.randogeddon.shared.SpoilerPlacements
import net.eratiem.randogeddon.shared.SpoilerSettings
import net.eratiem.randogeddon.shared.web.dashboard.hue as hueOf
import net.eratiem.randogeddon.shared.web.spoiler.Playthrough
import net.eratiem.randogeddon.shared.web.spoiler.SPOILER_LOG_PAGE
import net.eratiem.randogeddon.shared.web.spoiler.SPOILER_PATHS
import net.eratiem.randogeddon.shared.web.spoiler.SPOILER_PLACEMENTS
import net.eratiem.randogeddon.shared.web.spoiler.SPOILER_SEARCH_DELAY_MS
import net.eratiem.randogeddon.shared.web.spoiler.ShownSphere
import net.eratiem.randogeddon.shared.web.spoiler.SpoilerTab
import net.eratiem.randogeddon.shared.web.spoiler.Step
import net.eratiem.randogeddon.shared.web.spoiler.firstFindingFrom as firstFindingFromOf
import net.eratiem.randogeddon.shared.web.spoiler.label
import net.eratiem.randogeddon.shared.web.spoiler.panelSpoilerHash as panelSpoilerHashOf
import net.eratiem.randogeddon.shared.web.spoiler.searchCount as searchCountOf
import net.eratiem.randogeddon.shared.web.spoiler.slotFilters
import net.eratiem.randogeddon.shared.web.spoiler.spoilerBack as spoilerBackOf
import net.eratiem.randogeddon.shared.web.spoiler.spoilerFindings as spoilerFindingsOf
import net.eratiem.randogeddon.shared.web.spoiler.spoilerLinesPath as spoilerLinesPathOf
import net.eratiem.randogeddon.shared.web.spoiler.spoilerListPath as spoilerListPathOf
import net.eratiem.randogeddon.shared.web.spoiler.spoilerOpen as spoilerOpenOf
import net.eratiem.randogeddon.shared.web.spoiler.spoilerPath as spoilerPathOf
import net.eratiem.randogeddon.shared.web.spoiler.spoilerSearchPath as spoilerSearchPathOf
import net.eratiem.randogeddon.shared.web.spoiler.spoilerSettingsPath as spoilerSettingsPathOf
import net.eratiem.randogeddon.shared.web.spoiler.spoilerSubtitle
import net.eratiem.randogeddon.shared.web.spoiler.spoilerTabs
import net.eratiem.randogeddon.shared.web.spoiler.stepFinding as stepFindingOf

/*
 * A session's spoiler log page (`#/<id>/spoiler`, `#/manage/<id>/spoiler`): the log's head and tabs, its settings,
 * where every item lies, the playthrough, the paths and the log as text with its search. Decoded by ApiJson, worked out
 * by shared's web/spoiler/SpoilerViews.kt. Paths are the origin's (`/api/…`); colours CSS.
 */

private fun <T> decodeSpoilerAnswer(serializer: KSerializer<T>, json: String): T? =
  runCatching { ApiJson.decodeFromString(serializer, json) }.getOrNull()

private fun slotHue(slot: String?): String? = slot?.let { "var(--c-hue-${hueOf(it)})" }

/** How much the page asks for at once, and how long its searches wait (milliseconds) and what they look for. */
class SpoilerLimitsJs internal constructor() {
  val logPage: Int = SPOILER_LOG_PAGE
  val placements: Int = SPOILER_PLACEMENTS
  val paths: Int = SPOILER_PATHS
  val searchDelay: Int = SPOILER_SEARCH_DELAY_MS.toInt()
  val minQuery: Int = SpoilerFindings.MIN_QUERY
  val maxQuery: Int = SpoilerFindings.MAX_QUERY
}

fun spoilerLimits(): SpoilerLimitsJs = SpoilerLimitsJs()

/** A tab of the page: its code (`everything`, `playthrough`, `paths`, `text`) and its name. */
class SpoilerTabJs internal constructor(tab: SpoilerTab, t: TextsJs) {
  val value: String = tab.name.lowercase()
  val label: String = tab.label(t.texts)
}

/** One step: whose item, the item, the slot and check it lies at (none in sphere 0), checked; slots' hues as CSS. */
class SpoilerStepJs internal constructor(s: Step) {
  val item: String = s.item
  val itemSlot: String? = s.itemSlot
  val itemHue: String? = slotHue(s.itemSlot)
  val location: String? = s.location
  val locationSlot: String? = s.locationSlot
  val locationHue: String? = slotHue(s.locationSlot)
  val checked: Boolean = s.checked
}

/** A pill of a sphere's heading: its text in its colour (CSS). */
class SpherePillJs internal constructor(val text: String, val color: String)

/** A sphere as the slot and the search leave it. */
class ShownSphereJs internal constructor(s: ShownSphere) {
  val number: Int = s.number
  val title: String = s.title
  val pills: Array<SpherePillJs> = s.pills.map { SpherePillJs(it.text, "var(${cssVariable(it.color)})") }.toTypedArray()
  val steps: Array<SpoilerStepJs> = s.steps.map(::SpoilerStepJs).toTypedArray()
}

/** The playthrough, worked out once: its slots, and the spheres a slot and a search leave. */
class PlaythroughJs internal constructor(private val p: Playthrough) {
  val slots: Array<String> = p.slots.toTypedArray()
  fun shown(t: TextsJs, slot: String?, query: String): Array<ShownSphereJs> =
    p.shown(t.texts, slot, query).map(::ShownSphereJs).toTypedArray()
  fun nothing(t: TextsJs, slot: String?, query: String): String = p.nothing(t.texts, slot, query)
}

/** `GET /api/sessions/{id}/spoiler`: what the page has of the log at once. */
class SpoilerJs internal constructor(internal val s: Spoiler) {
  val seedName: String = s.seedName
  /** The log's lines in all (its text's tab). */
  val lines: Int = s.lines
  /** The playthrough couldn't be made the shortest (a warning above it). */
  val unreduced: Boolean = s.unreduced
  /** The slots, for the lists' filters. */
  val slots: Array<String> = s.slots.toTypedArray()
  /** How many placements: none, no list. */
  val placements: Int = s.placements
  fun tabs(t: TextsJs): Array<SpoilerTabJs> = spoilerTabs(s).map { SpoilerTabJs(it, t) }.toTypedArray()
  fun playthrough(): PlaythroughJs = PlaythroughJs(Playthrough(s.spheres))
}

fun decodeSpoiler(json: String): SpoilerJs? = decodeSpoilerAnswer(Spoiler.serializer(), json)?.let(::SpoilerJs)

/** The page's line under its title: the session, and once had the seed and how many spheres. */
fun spoilerSubtitleLine(t: TextsJs, id: String, spoiler: SpoilerJs?): String = spoilerSubtitle(t.texts, id, spoiler?.s)

/** An option: its name and what it is set to (`–` for nothing). */
class SpoilerOptionJs internal constructor(val name: String, value: String) {
  val value: String = value.ifEmpty { "–" }
}

/** A slot's options, folded under its name and game. */
class SpoilerSlotJs internal constructor(
  val number: Int,
  val name: String,
  val game: String,
  val hue: String,
  val options: Array<SpoilerOptionJs>,
)

/** What a world wrote into the log besides, as it wrote it; [more]: the text tab has more of it. */
class SpoilerSectionJs internal constructor(val title: String, val text: String, val more: Boolean)

/** `GET …/spoiler/settings`: what the seed was made with. */
class SpoilerSettingsJs internal constructor(s: SpoilerSettings) {
  val general: Array<SpoilerOptionJs> = s.general.map { SpoilerOptionJs(it.name, it.value) }.toTypedArray()
  val slots: Array<SpoilerSlotJs> = s.slots.map { slot ->
    SpoilerSlotJs(
      slot.number, slot.name, slot.game.orEmpty(), slotHue(slot.name)!!,
      slot.options.map { SpoilerOptionJs(it.name, it.value) }.toTypedArray(),
    )
  }.toTypedArray()
  val sections: Array<SpoilerSectionJs> =
    s.sections.map { SpoilerSectionJs(it.title, it.lines.joinToString("\n"), it.more) }.toTypedArray()
  /** Nothing to show: no section at all. */
  val empty: Boolean = s.general.isEmpty() && s.slots.isEmpty() && s.sections.isEmpty()
}

fun decodeSpoilerSettings(json: String): SpoilerSettingsJs? =
  decodeSpoilerAnswer(SpoilerSettings.serializer(), json)?.let(::SpoilerSettingsJs)

/** A range of the log's lines: [rows] from [from] of [total]. */
class SpoilerLinesJs internal constructor(val total: Int, val from: Int, val rows: Array<String>)

fun decodeSpoilerLines(json: String): SpoilerLinesJs? =
  decodeSpoilerAnswer(SpoilerLines.serializer(), json)?.let {
    SpoilerLinesJs(it.total, it.from, it.lines.toTypedArray())
  }

/** The log's search: the lines found (their numbers from 0), [more] beyond them. */
class SpoilerFindingsJs internal constructor(internal val f: SpoilerFindings) {
  val lines: Array<Int> = f.lines.toTypedArray()
  val more: Boolean = f.more
}

fun decodeSpoilerFindings(json: String): SpoilerFindingsJs? =
  decodeSpoilerAnswer(SpoilerFindings.serializer(), json)?.let(::SpoilerFindingsJs)

/** A range of the placements: each one as a step (whose item, the item, the slot and check it lies at). */
class SpoilerPlacementsJs internal constructor(val total: Int, val from: Int, val rows: Array<SpoilerStepJs>)

fun decodeSpoilerPlacements(json: String): SpoilerPlacementsJs? =
  decodeSpoilerAnswer(SpoilerPlacements.serializer(), json)?.let { p ->
    SpoilerPlacementsJs(
      p.total, p.from,
      p.placements.map { SpoilerStepJs(Step(it.item, it.receiver, it.location, it.finder, it.checked)) }.toTypedArray(),
    )
  }

/** The way to a check: its slot (in its hue), the check, the regions from the start to it. */
class SpoilerPathJs internal constructor(val location: String, val slot: String, val regions: Array<String>) {
  val hue: String = slotHue(slot)!!
}

class SpoilerPathsJs internal constructor(val total: Int, val from: Int, val rows: Array<SpoilerPathJs>)

fun decodeSpoilerPaths(json: String): SpoilerPathsJs? =
  decodeSpoilerAnswer(SpoilerPaths.serializer(), json)?.let { p ->
    SpoilerPathsJs(
      p.total, p.from, p.paths.map { SpoilerPathJs(it.location, it.slot, it.regions.toTypedArray()) }.toTypedArray(),
    )
  }

/** The page's requests under session [id]. */
fun spoilerPath(id: String): String = spoilerPathOf(id)

fun spoilerSettingsPath(id: String): String = spoilerSettingsPathOf(id)

fun spoilerLinesPath(id: String, from: Int, count: Int): String = spoilerLinesPathOf(id, from, count)

fun spoilerSearchPath(id: String, query: String): String = spoilerSearchPathOf(id, query)

/** A list's range ([list] `placements` or `paths`), narrowed to [slot] (`null`: every one) and [query]. */
fun spoilerListPath(id: String, list: String, from: Int, count: Int, slot: String?, query: String): String =
  spoilerListPathOf(id, list, from, count, slot, query)

/** Where the page's back goes: the panel ([fromAdmin]) or the session's dashboard. */
fun spoilerBack(id: String, fromAdmin: Boolean): String = spoilerBackOf(id, fromAdmin)

/** The log opened from the panel (back goes there). */
fun panelSpoilerHash(id: String): String = panelSpoilerHashOf(id)

/** The log is asked for: the session is finished ([running] `false`), or its warning was answered ([confirmed]). */
fun spoilerOpen(running: Boolean?, confirmed: Boolean): Boolean = spoilerOpenOf(running, confirmed)

/** Where [query] is in [text], any case; nothing below two characters. */
fun spoilerFindings(text: String, query: String): Array<Int> = spoilerFindingsOf(text, query).toTypedArray()

/** The search's count beside its field; `null`: the query is too short. */
class SearchCountJs internal constructor(val text: String, val failed: Boolean)

fun spoilerSearchCount(
  t: TextsJs,
  query: String,
  findings: SpoilerFindingsJs?,
  current: Int,
  searching: Boolean,
  problem: String?,
): SearchCountJs? =
  searchCountOf(t.texts, query, findings?.f, current, searching, problem)?.let { SearchCountJs(it.text, it.failed) }

/** The finding shown first: from the line shown on. */
fun firstFindingFrom(lines: Array<Int>, firstShown: Int): Int = firstFindingFromOf(lines.toList(), firstShown)

/** The finding [by] away from [current] of [count], round at the ends. */
fun stepFinding(current: Int, by: Int, count: Int): Int = stepFindingOf(current, by, count)

/** A slot filter's choices: every slot (value empty), then each one. */
fun spoilerSlotFilters(t: TextsJs, slots: Array<String>): Array<OptionJs> =
  slotFilters(slots.toList(), t.texts.spoiler.everySlot).map { OptionJs(it.first.orEmpty(), it.second) }.toTypedArray()
