package net.eratiem.randogeddon.shared.web

import kotlin.math.max
import kotlin.math.roundToInt
import net.eratiem.randogeddon.shared.GAME_ICON_EDGE
import net.eratiem.randogeddon.shared.GameIconRef

/** A game's initials, as its chip shows them without an icon: the first letters of its first two words ("HK"), else its first two. */
fun gameInitials(game: String): String = game.split(' ', '-', ':').filter { it.isNotBlank() }.let { words ->
  if (words.size >= 2) "${words[0][0]}${words[1][0]}" else game.trim().take(2)
}.uppercase()

/** Where each game's icon is ([GameIconRef.image]), by game; a game not in it has none (its chip shows its initials). */
fun gameIcons(refs: List<GameIconRef>): Map<String, String> = refs.associate { it.game to it.image }

/**
 * The size an icon of [width] by [height] pixels is compacted to before it is uploaded: its longer side [edge] (and the
 * other in proportion, at least 1); one no larger stays as it is.
 */
fun compactSize(width: Int, height: Int, edge: Int = GAME_ICON_EDGE): Pair<Int, Int> {
  val longer = max(width, height)
  if (longer <= edge) return width to height
  val scale = edge.toDouble() / longer
  return max(1, (width * scale).roundToInt()) to max(1, (height * scale).roundToInt())
}

/**
 * The slot whose game a feed line shows the icon of: the event's own (a goal, a release, a chat), else the one in whose
 * world the item was found, else the hint's finder; `null`: none (the server's line, 0).
 */
fun feedSlot(e: net.eratiem.randogeddon.shared.FeedEvent): Int? = (e.slot ?: e.sender ?: e.finder)?.takeIf { it > 0 }
