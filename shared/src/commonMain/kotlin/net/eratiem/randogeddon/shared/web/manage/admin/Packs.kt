package net.eratiem.randogeddon.shared.web.manage.admin

import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.GameIcon
import net.eratiem.randogeddon.shared.GameIconRemoval
import net.eratiem.randogeddon.shared.GameIconResult
import net.eratiem.randogeddon.shared.GameIconUpload
import net.eratiem.randogeddon.shared.TrackerPackInfo
import net.eratiem.randogeddon.shared.TrackerPackResult
import net.eratiem.randogeddon.shared.TrackerPackSetting
import net.eratiem.randogeddon.shared.TrackerPackUpload
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.fileSize

/*
 * The Session-Management panel's Administrator sections, the game icons' and the tracker packs' cards: their requests
 * and bodies, what an upload said, a pack's card (its game and variant as choices, what its maps place, its item grid,
 * its notes, its use) and the settings each choice sends. Copied in 0.25.9 for the new web app from the old web app's
 * manage/AdminGameIcons.kt and AdminTrackerPacks.kt, which keep their own copy until the old app goes. Colours are the
 * palette's names.
 */

/** The icons and the games without one (`GET`), an upload (`POST`). */
const val ADMIN_GAME_ICONS_PATH = "/api/admin/gameicons"

/** An icon removed (`POST`). */
const val ADMIN_GAME_ICONS_REMOVE_PATH = "/api/admin/gameicons/remove"

/** The packs (`GET`), an upload (`POST`). */
const val ADMIN_TRACKER_PACKS_PATH = "/api/admin/trackerpacks"

/** Pack [id]: set (`PUT`), deleted (`DELETE`). Its ID has only `A-Z a-z 0-9 . _ -` (the gateway's), as it is sent. */
fun trackerPackPath(id: String): String = "$ADMIN_TRACKER_PACKS_PATH/$id"

/** Game [game]'s icon, an image as [base64]. */
fun gameIconUploadBody(game: String, base64: String): String =
  ApiJson.encodeToString(GameIconUpload.serializer(), GameIconUpload(game, base64))

fun gameIconRemovalBody(game: String): String =
  ApiJson.encodeToString(GameIconRemoval.serializer(), GameIconRemoval(game))

/** An icon's size in pixels and bytes. */
fun gameIconSized(t: Texts, icon: GameIcon): String =
  t.gameIcons.sized(icon.width, icon.height, t.fileSize(icon.size.toLong()))

/** What an upload of [game]'s icon said: taken, or why not. */
fun gameIconOutcome(t: Texts, game: String, result: GameIconResult): Pair<Boolean, String> =
  result.error?.let { false to t.gameIcons.notAdded(game, it) } ?: (true to t.gameIcons.added(game))

/** A failure's words with what the tracker or the gateway said below them (the cause, for the Administrator). */
fun withDetail(message: String, detail: String?): String =
  listOfNotNull(message, detail?.takeIf { it.isNotBlank() }).joinToString("\n")

/** A pack's zip as [base64]; [replace]: one of the same pack and version goes. */
fun trackerPackUploadBody(fileName: String, base64: String, replace: Boolean): String =
  ApiJson.encodeToString(TrackerPackUpload.serializer(), TrackerPackUpload(fileName, base64, replace))

fun trackerPackSettingBody(setting: TrackerPackSetting): String =
  ApiJson.encodeToString(TrackerPackSetting.serializer(), setting)

/** A pack's name and version, as one line. */
fun packName(t: Texts, pack: TrackerPackInfo): String = t.trackerPacks.named(pack.name, pack.version)

/** What an upload ended with: whether the pack was taken, and its pill's words (what it is, or why not). */
fun trackerPackEnded(t: Texts, r: TrackerPackResult): Pair<Boolean, String> {
  val added = r.pack
  return if (added != null) true to t.trackerPacks.added(packName(t, added))
  else false to t.trackerPacks.notAdded(r.file, r.error.orEmpty())
}

/** A line of a pack's card with an "i" after it ([tip]); [strong] and [color] (the palette's name) for its words. */
data class PackLine(val text: String, val color: String, val strong: Boolean = false, val tip: String? = null)

/**
 * One pack as its card shows it: its name and size, its [game] (the one set, else the suggested one), the games it can
 * be for (`""`: none chosen), its variants where it has several, its use (switchable once it has a game), what is
 * wrong with its game, and its lines (maps, item grid, what it places, notes).
 */
data class PackCard(
  val name: String,
  val size: String,
  val game: String?,
  val games: List<Pair<String, String>>,
  val gameTip: String?,
  /** The game is only suggested (the one it names itself for), with why. */
  val suggestedTip: String?,
  val variants: List<Pair<String, String>>,
  val inUseEnabled: Boolean,
  val warning: String?,
  val lines: List<PackLine>,
  val deleteQuestion: String,
)

fun packCard(t: Texts, pack: TrackerPackInfo, games: List<String>, release: String?): PackCard {
  val p = t.trackerPacks
  val game = pack.game ?: pack.suggestion
  val suggested = pack.game == null && pack.suggestion != null
  val locations = pack.locations
  val lines = listOfNotNull(
    PackLine(p.maps(pack.maps, pack.images), "muted"),
    // Its item grid, where it has one: how many item cells each of its layouts has
    PackLine(p.itemGrid(pack.itemsCompact, pack.itemsAll), "muted")
      .takeIf { pack.itemsCompact > 0 || pack.itemsAll > 0 },
    pack.matchedWith?.let {
      if (locations != null) {
        PackLine(p.places(pack.placed, locations), "text", strong = true, tip = p.placesTip(pack.unmatched))
      }
      else PackLine(p.notCounted, "warn")
    },
    PackLine(p.notes(pack.notes.size), "muted", tip = pack.notes.joinToString("\n")).takeIf { pack.notes.isNotEmpty() },
  )
  return PackCard(
    name = packName(t, pack),
    size = t.fileSize(pack.size),
    game = game,
    games = listOf("" to p.chooseGame) + games.map { it to it },
    gameTip = release?.let { p.gamesOf(it) },
    suggestedTip = if (suggested) p.suggestedTip(pack.gameName.orEmpty()) else null,
    variants = if (pack.variants.size > 1) pack.variants.map { it.key to it.name } else emptyList(),
    inUseEnabled = game != null,
    warning = if (game == null) pack.gameName?.let { p.notInstalled(it) } ?: p.namesNoGame else null,
    lines = lines,
    deleteQuestion = p.deleteQuestion(packName(t, pack)),
  )
}

/** Its game set to [chosen] (`""` or `null`: none): what is sent; `null`: nothing changes. */
fun packGameSetting(pack: TrackerPackInfo, chosen: String?): TrackerPackSetting? {
  val game = chosen?.ifEmpty { null }
  if (game == (pack.game ?: pack.suggestion)) return null
  return TrackerPackSetting(game, pack.variant, pack.inUse && game != null)
}

/** Its variant set to [chosen]; `null`: nothing changes. */
fun packVariantSetting(pack: TrackerPackInfo, chosen: String): TrackerPackSetting? =
  if (chosen == pack.variant) null else TrackerPackSetting(pack.game, chosen, pack.inUse)

/** Switched on or off: switching on confirms the game shown (a suggested one too). */
fun packUseSetting(pack: TrackerPackInfo, on: Boolean): TrackerPackSetting =
  TrackerPackSetting(pack.game ?: pack.suggestion, pack.variant, on)
