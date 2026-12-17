package net.eratiem.randogeddon.shared.web.manage.admin

import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.ApworldFile
import net.eratiem.randogeddon.shared.ApworldRemoval
import net.eratiem.randogeddon.shared.ApworldResult
import net.eratiem.randogeddon.shared.ApworldTry
import net.eratiem.randogeddon.shared.ApworldUpload
import net.eratiem.randogeddon.shared.ApworldUploadFile
import net.eratiem.randogeddon.shared.ArchipelagoInfo
import net.eratiem.randogeddon.shared.GAME_ICON_MAX_BYTES
import net.eratiem.randogeddon.shared.GameSource
import net.eratiem.randogeddon.shared.ReleaseInfo
import net.eratiem.randogeddon.shared.UploadedYaml
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.fileSize

/*
 * The Session-Management panel's Administrator sections, the APWorlds' card: per Archipelago release of the gateway its
 * games (bundled ones, the custom ones as their APWorld's chip), the upload in as few requests as the size allows (what
 * would replace something asked first), a try of another release's APWorld, the removal of uploaded ones; and what
 * the uploads of every card share (the pickers' limits, an upload's pills). Copied in 0.25.9 for the new web app from
 * the old web app's manage/AdminApworlds.kt and Fields.kt (and app/Platform.kt's PickLimits), which keep their own
 * copy until the old app goes. Colours are the palette's names.
 */

/** The releases and their libraries (`GET`), an upload (`POST`). */
const val ADMIN_APWORLDS_PATH = "/api/admin/apworlds"

/** A file of another release's library tried with one (`POST`). */
const val ADMIN_APWORLDS_TRY_PATH = "/api/admin/apworlds/try"

/** Uploaded files out of a release's library (`POST`). */
const val ADMIN_APWORLDS_REMOVE_PATH = "/api/admin/apworlds/remove"

/**
 * The largest file each picker reads, as the tracker and its gateway take them: an APWorld, a tracker pack, an
 * icon.
 */
const val APWORLD_PICK_BYTES = 64L * 1024 * 1024
const val TRACKER_PACK_PICK_BYTES = 64L * 1024 * 1024
const val GAME_ICON_PICK_BYTES = GAME_ICON_MAX_BYTES.toLong()

/** Several picked files go up in one request, up to this much base64 together (the tracker's limit for one). */
const val APWORLD_BATCH_BASE64 = 64 * 1024 * 1024 / 3 * 4

/** How long the pills of an upload without trouble stay (ms). */
const val UPLOAD_CLEAR_MS = 10_000

/**
 * Why a picked file was left out unread ([problem] `too-large` or `unreadable`): its name, for one too large
 * [limit].
 */
fun pickProblemText(t: Texts, file: String, problem: String, limit: Long): String =
  if (problem == "too-large") t.sessionAdmin.fileTooLarge(file, t.fileSize(limit))
  else t.sessionAdmin.fileUnreadable(file)

/**
 * The picked files, by the lengths of their base64 [sizes], in as few requests as the size allows: each part the
 * indexes of the files that go together, in their order.
 */
fun apworldParts(sizes: List<Int>): List<List<Int>> {
  val parts = mutableListOf<MutableList<Int>>()
  sizes.forEachIndexed { i, size ->
    val last = parts.lastOrNull()
    if (last != null && last.sumOf { sizes[it] } + size <= APWORLD_BATCH_BASE64) last += i
    else parts += mutableListOf(i)
  }
  return parts
}

/** [files] (their base64) for [release]'s library; [replace]: what they would replace goes. */
fun apworldUploadBody(release: String, files: List<UploadedYaml>, replace: Boolean): String = ApiJson.encodeToString(
  ApworldUpload.serializer(), ApworldUpload(release, files.map { ApworldUploadFile(it.fileName, it.content) }, replace),
)

/** [file] of another release's library tried with [release]. */
fun apworldTryBody(release: String, file: ApworldFile): String =
  ApiJson.encodeToString(ApworldTry.serializer(), ApworldTry(release, file.release, file.file))

/** The uploaded [files] (their names) out of [release]'s library. */
fun apworldRemovalBody(release: String, files: List<String>): String =
  ApiJson.encodeToString(ApworldRemoval.serializer(), ApworldRemoval(release, files))

/** What an upload or a try brought: whether it was added, and what it brings or why not. */
fun apworldLine(t: Texts, r: ApworldResult): Pair<Boolean, String> =
  if (r.error != null) false to t.apworlds.notAdded(r.file, r.error.orEmpty())
  else true to t.apworlds.brings(r.file, r.games.joinToString(", "))

/** The question before an upload replaces something: what it would replace, a line each. */
fun apworldConflictLines(t: Texts, r: ApworldResult): List<String> {
  val conflict = r.conflict ?: return emptyList()
  return listOfNotNull(
    t.apworlds.replacesFile(r.file).takeIf { conflict.sameFile },
    conflict.otherFile?.let { t.apworlds.replacesGame(r.file, conflict.game.orEmpty(), it) },
  )
}

/** A release as its pill: its version, whether it is the one shown. */
data class ReleasePill(val version: String, val on: Boolean)

/**
 * One game, or one APWorld of the library, as a chip: [title] its games (or the file's game or name), [file] the
 * APWorld (`null`: a bundled game), coloured by where it comes from, its version and, on hover, its file, size and
 * what else is known of it.
 */
data class ApworldChip(
  val title: String,
  val file: ApworldFile?,
  val color: String,
  val version: String?,
  val tip: String?,
) {
  /** An uploaded one: it can be picked while removing. */
  val uploaded: Boolean get() = file?.source == GameSource.UPLOADED
}

/** Another release's uploaded file to try with the one shown: its line. */
data class OtherApworld(val file: ApworldFile, val line: String)

/**
 * The release shown and its games: the releases' pills, its error, its games' heading, the chips (bundled and custom
 * together, by name; narrowed to [source] `true` bundled, `false` custom, `null` all, and to [filter]), whether there
 * are uploaded ones to remove, the ones that didn't load, the other releases' uploaded files to try with it.
 */
data class ReleaseView(
  val release: ReleaseInfo,
  val pills: List<ReleasePill>,
  val heading: String,
  val chips: List<ApworldChip>,
  /** The custom games are shown and there are none. */
  val noneYet: Boolean,
  /** Its uploaded files' names: removing picks among them. */
  val uploaded: List<String>,
  val failed: List<String>,
  val others: List<OtherApworld>,
)

/** The release of [info] shown: [shown] (its version), else the newest; `null`: none. */
fun releaseView(t: Texts, info: ArchipelagoInfo, shown: String?, filter: String, source: Boolean?): ReleaseView? {
  val release = info.releases.firstOrNull { it.version == shown } ?: info.releases.firstOrNull() ?: return null
  val own = info.apworlds.filter { it.release == release.version }
  // Uploaded for another release and not in this one's library yet
  val others = info.apworlds
    .filter { f -> f.release != release.version && f.source == GameSource.UPLOADED && own.none { it.file == f.file } }
    .distinctBy { it.file }
  val q = filter.trim()
  val bundled = release.games.filter { it.source == GameSource.BUNDLED }.map { it.game }
  val custom = own.map { file -> file to release.games.filter { it.apworld == file.file }.map { it.game } }
  val chips = buildList {
    if (source != false) bundled.forEach { add(ApworldChip(it, null, "muted", null, null)) }
    if (source != true) custom.forEach { (file, games) -> add(apworldChip(t, file, games)) }
  }.filter { chip ->
    q.isEmpty() || chip.title.contains(q, ignoreCase = true) || chip.file?.file?.contains(q, ignoreCase = true) == true
  }.sortedBy { it.title.lowercase() }
  return ReleaseView(
    release,
    info.releases.map { ReleasePill(it.version, it.version == release.version) },
    t.apworlds.supportedGames(release.games.size),
    chips,
    noneYet = own.isEmpty() && source == false,
    uploaded = own.filter { it.source == GameSource.UPLOADED }.map { it.file },
    failed = release.failed.map { t.apworlds.didntLoad(it.name, it.reason) },
    others = others.map { OtherApworld(it, t.apworlds.fromRelease(it.file, it.release)) },
  )
}

/** One file of the library as a chip: its games and its version, coloured by where it comes from. */
private fun apworldChip(t: Texts, file: ApworldFile, games: List<String>): ApworldChip {
  val color = when {
    games.isEmpty() -> "trap"
    file.source == GameSource.MANUAL -> "muted"
    file.from != null -> "warn"
    else -> "key"
  }
  val tip = listOfNotNull(
    "${file.file} – ${t.fileSize(file.size)}",
    t.apworlds.noGame.takeIf { games.isEmpty() },
    file.from?.let { t.apworlds.from(it) },
    file.minimumAp?.let { t.apworlds.needsAp(it) },
  ).joinToString("\n")
  return ApworldChip(games.joinToString(", ").ifEmpty { file.game ?: file.file }, file, color, file.version, tip)
}

/** How an uploaded file stands: its turn to come, checked, waiting for the answer to replace, then how it ended. */
enum class UploadState { WAITING, CHECKING, ASKING, ADDED, SKIPPED, FAILED }

/** An upload's pill: its colour (the palette's name) and its tip while it has no words of its own ([detail]). */
fun uploadPillColor(state: UploadState): String = when (state) {
  UploadState.WAITING, UploadState.SKIPPED -> "muted"
  UploadState.CHECKING, UploadState.ASKING -> "warn"
  UploadState.ADDED -> "ok"
  UploadState.FAILED -> "trap"
}

fun uploadPillTip(t: Texts, state: UploadState, detail: String?): String = detail ?: when (state) {
  UploadState.WAITING -> t.apworlds.pillWaiting
  UploadState.ASKING -> t.apworlds.pillAsking
  else -> t.apworlds.pillChecking
}
