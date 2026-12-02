package net.eratiem.randogeddon.shared

import kotlinx.serialization.Serializable

// A game's icon is a picture an Administrator uploaded for a game (by its name as the sessions have it): the game's own
// image, shown where the game's initials square was. The gateway keeps them under `gameicons/` of its data directory
// (each in a file named by its hash, and `index.json`: a [GameIconIndex]); the tracker reads those files to serve them.

/** The largest icon taken, its largest and smallest edge in pixels, and the longest game name. */
const val GAME_ICON_MAX_BYTES = 4 * 1024 * 1024
const val GAME_ICON_MAX_EDGE = 2048
const val GAME_ICON_MIN_EDGE = 16
const val GAME_NAME_MAX = 200

/**
 * The edge the admin panel compacts an icon to before it is uploaded (its longer side; a smaller one stays as it is):
 * the largest chip (40 dp) on a screen of three device pixels per dp, so every view draws it scaled down, never up.
 */
const val GAME_ICON_EDGE = 128

/** A game's icon as the gateway keeps it. */
@Serializable
data class GameIcon(
  /** The game, by its name as the sessions have it. */
  val game: String,
  /** Its file in `gameicons/` (`<hash>.<ending>`), named by the gateway, never by an upload. */
  val file: String,
  /** Its media type (`image/png`), told by its first bytes. */
  val type: String,
  val width: Int,
  val height: Int,
  val size: Int,
  /** The start of its SHA-256 in hex: its version, for a browser's cache (its ETag). */
  val hash: String,
  /** When it was uploaded (epoch ms). */
  val uploadedAt: Long = 0,
)

/** `gameicons/index.json`, and the gateway's answer to every change: every icon, by game. */
@Serializable
data class GameIconIndex(val icons: List<GameIcon> = emptyList())

/** `POST /api/admin/gameicons`: game [game]'s icon (an image, base64), new or replacing the one it has. */
@Serializable
data class GameIconUpload(val game: String, val base64: String)

/** `POST /api/admin/gameicons/remove`: game [game]'s icon goes. */
@Serializable
data class GameIconRemoval(val game: String)

/** What an upload did: [icons] as they are after it, and [error] why it wasn't taken (`null`: it was). */
@Serializable
data class GameIconResult(val icons: List<GameIcon> = emptyList(), val error: String? = null)

/**
 * `GET /api/admin/gameicons`: every icon, and the games of current and past sessions that have none yet ([missing],
 * sorted); [problem]: the gateway couldn't be asked (the icons are then the tracker's own read of the files).
 */
@Serializable
data class GameIconAdminList(
  val icons: List<GameIcon> = emptyList(),
  val missing: List<String> = emptyList(),
  val problem: String? = null,
)

/** One entry of `GET /api/gameicons`: game [game] has an icon, at [image] (relative to the page; versioned by its hash). */
@Serializable
data class GameIconRef(val game: String, val image: String)

/** Where the icon with hash [hash] is served, relative to the page. */
fun gameIconPath(hash: String): String = "api/gameicons/$hash"
