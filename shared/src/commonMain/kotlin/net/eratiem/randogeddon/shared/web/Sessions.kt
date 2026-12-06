package net.eratiem.randogeddon.shared.web

import net.eratiem.randogeddon.shared.AvailableBy
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.PlayerStatus
import net.eratiem.randogeddon.shared.PlayerSummary
import net.eratiem.randogeddon.shared.SessionEntry
import net.eratiem.randogeddon.shared.SessionStatus

/** Not finished yet. */
val SessionStatus.running: Boolean get() = this == SessionStatus.LIVE || this == SessionStatus.FINISHING

/**
 * The session the sessions' page opens by itself, of [sessions] (the ones the user sees): the user's only one, always
 * (there is nothing to pick, and the top card has no switch then); [arriving] (the first page after loading it or the
 * login), their only running one with a slot of theirs. `null`: none, the page lists them. Asked for on purpose (the
 * name on top, *All sessions*), the list shows for whoever has more than one.
 */
fun homeTarget(sessions: List<SessionEntry>, arriving: Boolean): String? {
  sessions.singleOrNull { it.myRole != null }?.let { return it.id }
  if (!arriving) return null
  return sessions.filter { it.mySlots.isNotEmpty() && it.status.running }.singleOrNull()?.id
}

/**
 * The logic's warning of [worlds] together ([PlayerSummary.logicMismatch]): `null` when every one fits; else each one
 * that doesn't by its name, one a line, with its reason where there is one; empty when none has a reason (the viewer
 * gets the warning, not why).
 */
fun mismatches(worlds: List<PlayerSummary>): String? {
  val off = worlds.filter { it.logicMismatch != null }.takeIf { it.isNotEmpty() } ?: return null
  if (off.all { it.logicMismatch.isNullOrEmpty() }) return ""
  return off.joinToString("\n") { w -> w.logicMismatch?.takeIf { it.isNotEmpty() }?.let { "${w.name}: $it" } ?: w.name }
}

/**
 * Whether [world]'s finishable pill shows: its logic said its goal is in reach with what it has
 * ([PlayerSummary.finishable], the last known while the logic doesn't run), and it is neither done nor locked. Not
 * where its logic's rebuild doesn't fit its seed ([PlayerSummary.logicMismatch]): it could be wrong there.
 */
fun showsFinishable(world: PlayerSummary): Boolean =
  world.finishable == true && !world.status.done && world.status != PlayerStatus.LOCKED && world.logicMismatch == null

/** How many of [worlds] show the finishable pill ([showsFinishable]): a person's count. */
fun finishableCount(worlds: List<PlayerSummary>): Int = worlds.count(::showsFinishable)

/**
 * Where the available count of [worlds] together comes from ([PlayerSummary.availablePack]): `true` where any of them
 * is the pack's count and its PopTracker reports now, else `false` where any is the pack's last known count, else
 * `null` (the session's logic counts them all). Their sum shows the map mark as soon as one slot's count is the pack's.
 */
fun availablePack(worlds: List<PlayerSummary>): Boolean? {
  val packs = worlds.map { it.availablePack }
  return when {
    true in packs -> true
    false in packs -> false
    else -> null
  }
}

/**
 * Whether an available count is current, not the last known: where it is the pack's ([pack] not `null`) by the pack
 * alone, since its PopTracker can run while the session's logic doesn't (absent or failed); else whether the session's
 * logic runs ([logicRunning]).
 */
fun availableLive(pack: Boolean?, logicRunning: Boolean): Boolean = pack ?: logicRunning

/**
 * The checks a slot's panel lists as available now: the pack's where its count is the pack's
 * ([PlayerDetail.packAvailableLocations], unless the slot's choice is the session's logic, [PlayerDetail.availableBy]),
 * else the session's logic's ([PlayerDetail.availableLocations]). The maps keep using the session's logic's list for
 * *Our logic*.
 */
fun shownAvailable(detail: PlayerDetail): List<String> =
  if (countsByPack(detail)) detail.packAvailableLocations.orEmpty() else detail.availableLocations

/**
 * Whether [detail]'s available checks are the pack's: the pack counts for the slot ([PlayerDetail.packAvailableLocations])
 * and its choice isn't the session's logic ([PlayerDetail.availableBy]).
 */
fun countsByPack(detail: PlayerDetail): Boolean =
  detail.packAvailableLocations != null && detail.availableBy != AvailableBy.OURS
