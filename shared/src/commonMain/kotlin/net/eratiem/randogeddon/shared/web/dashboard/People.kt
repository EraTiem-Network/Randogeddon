package net.eratiem.randogeddon.shared.web.dashboard

import net.eratiem.randogeddon.shared.ConnectionSession
import net.eratiem.randogeddon.shared.LockInfo
import net.eratiem.randogeddon.shared.PersonSummary
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.PlayerStatus
import net.eratiem.randogeddon.shared.PlayerSummary
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.ago
import net.eratiem.randogeddon.shared.i18n.duration
import net.eratiem.randogeddon.shared.i18n.number
import net.eratiem.randogeddon.shared.palettes
import net.eratiem.randogeddon.shared.web.availableLive
import net.eratiem.randogeddon.shared.web.availablePack
import net.eratiem.randogeddon.shared.web.finishableCount
import net.eratiem.randogeddon.shared.web.mismatches
import net.eratiem.randogeddon.shared.web.showsFinishable
import kotlin.math.round

/*
 * The people and their slots, as the dashboard's Players and the person's and the slot's panels show them (the old
 * web app's dashboard/Players.kt, PersonDialog.kt, PlayerDialog.kt and Format.kt). See Overview.kt.
 */

/** The orders of the people (and of each one's slots). */
enum class PeopleSort { PLAYER, PROGRESS, ACTIVITY }

/** Each person of [s] with their slots, both in [sort]'s order (by name first: equal ones always come alike). */
fun sortedPeople(s: Summary, sort: PeopleSort): List<Pair<PersonSummary, List<PlayerSummary>>> {
  val worlds = s.players.associateBy { it.slot }
  val byName = s.people.sortedBy { it.name.lowercase() }
  val people = when (sort) {
    PeopleSort.PLAYER -> byName
    PeopleSort.PROGRESS -> byName.sortedByDescending { it.percent }
    PeopleSort.ACTIVITY -> byName.sortedByDescending { it.lastActivity ?: 0 }
  }
  // A person's slots in the same order as the people: by name, by progress or by what happened last
  return people.map { person ->
    val own = person.slots.mapNotNull { worlds[it] }.sortedBy { it.name.lowercase() }
    person to when (sort) {
      PeopleSort.PLAYER -> own
      PeopleSort.PROGRESS -> own.sortedByDescending { it.percent }
      PeopleSort.ACTIVITY -> own.sortedByDescending { it.lastActivity ?: 0 }
    }
  }
}

/** [person]'s slots of [s], in the order of their slot numbers there. */
fun personWorlds(s: Summary, person: PersonSummary): List<PlayerSummary> =
  person.slots.mapNotNull { slot -> s.players.firstOrNull { it.slot == slot } }

/** The part of a summary whose change has [slot]'s detail loaded anew: its own numbers. */
fun Summary.slotChanges(slot: Int): PlayerSummary? = players.firstOrNull { it.slot == slot }

/** Connected time of [world] so far, including the running session. */
fun playTime(world: PlayerSummary, now: Long): Long =
  world.playTimeMs + (world.onlineSince?.let { (now - it).coerceAtLeast(0) } ?: 0)

/**
 * [checked] of [total] in percent, to a tenth as the tracker gives it: 100 only once every one is checked (at most
 * 99.9 before, where rounding would make it 100).
 */
fun percentOf(checked: Int, total: Int): Double = when {
  total <= 0 -> 0.0
  checked >= total -> 100.0
  else -> (round(1000.0 * checked / total) / 10).coerceAtMost(99.9)
}

/**
 * A slot name without its person's name in front, where the person is clear anyway: "Alice-HK" of Alice is "HK".
 * Only with a separator after the name (`-`, `_`, space, `.`); otherwise, and if nothing would be left, the full name.
 */
fun shortSlotName(slot: String, person: String?): String {
  if (person.isNullOrEmpty() || !slot.startsWith(person, ignoreCase = true)) return slot
  val rest = slot.substring(person.length)
  if (rest.firstOrNull() !in setOf('-', '_', ' ', '.')) return slot
  return rest.drop(1).trimStart('-', '_', ' ', '.').ifEmpty { slot }
}

/** How many hues a palette has for names ([hue]). */
val HUES: Int = palettes(Theme.DEFAULT).first.hues.size

/** The hue of [name] (its index in the palette's hues): the same for the same name, on every load and for everyone. */
fun hue(name: String): Int = (name.fold(7) { h, c -> h * 31 + c.code } and Int.MAX_VALUE) % HUES

/** A state's colour. */
fun statusColor(status: PlayerStatus): String = when (status) {
  PlayerStatus.GOAL, PlayerStatus.COMPLETE -> "ok"
  PlayerStatus.RELEASED -> "progression"
  PlayerStatus.ONLINE -> "useful"
  PlayerStatus.LOCKED -> "locked"
  PlayerStatus.IDLE, PlayerStatus.NOT_STARTED -> "muted"
}

/** [world]'s state as a pill; [flag]: at its goal with the goal's flag (as on the dashboard's rows). */
fun statusPill(world: PlayerSummary, t: Texts, flag: Boolean): PillView =
  PillView(
    t.dashboard.status(world.status), statusColor(world.status),
    "FLAG".takeIf { flag && world.status == PlayerStatus.GOAL },
  )

/**
 * The time beside a slot's state: since it was complete or released; since its goal and its last check; for one that
 * is idle or online, its last check. `null`: nothing to say (not started, locked, or an archive of before 0.19.11).
 */
fun stateTime(t: Texts, world: PlayerSummary, now: Long): String? {
  val lastCheck = world.lastCheckAt?.let { t.dashboard.lastCheck(t.ago(it, now)) }
  return when (world.status) {
    PlayerStatus.COMPLETE -> world.completedAt?.let { t.ago(it, now) }
    PlayerStatus.RELEASED -> world.releasedAt?.let { t.ago(it, now) }
    PlayerStatus.GOAL ->
      listOfNotNull(world.goalAt?.let { t.ago(it, now) }, lastCheck).joinToString(" · ").ifEmpty { null }
    PlayerStatus.IDLE, PlayerStatus.ONLINE -> lastCheck
    PlayerStatus.LOCKED, PlayerStatus.NOT_STARTED -> null
  }
}

/** The hints a world can buy with its points, for the bubble next to its state ("3 hints · 12 pts"); `null`: none. */
fun hintBubble(t: Texts, world: PlayerSummary, hintsByPoints: Boolean): String? {
  val points = world.hintPoints ?: return null
  if (!hintsByPoints || world.status == PlayerStatus.LOCKED) return null
  val cost = world.hintCost
  return when {
    cost == null -> t.dashboard.points(points)
    cost == 0 -> t.dashboard.hintsFree
    else -> t.dashboard.hintsForPoints(points / cost, points)
  }
}

/**
 * What a locked world's badge says (on hover or a tap): who found its key and when, or where it was hinted, or which
 * key it waits for.
 */
fun lockText(t: Texts, lock: LockInfo, now: Long): String {
  val d = t.dashboard
  return when {
    lock.unlocked -> d.unlockedBy(lock.foundBy.orEmpty()) + (lock.foundAt?.let { " · ${t.ago(it, now)}" } ?: "") +
      (if (lock.byServer) " · ${d.byServer}" else "")
    lock.hintedAt != null -> d.keyHinted(
      lock.hintLocation?.let { d.hintPlace(it, lock.hintSlot.orEmpty()) }
        // Hinted by its slot alone: the world, never a location
        ?: lock.hintSlot?.let { d.hintWorld(it) } ?: lock.hintedAt.orEmpty()
    )
    else -> d.waitingForKey(lock.key)
  }
}

/**
 * A slot's (or several slots' together) numbers: checked of its locations, and of the progression locations among
 * them (`null` until scouted); the items it received, and those its locations held (no totals: its players would learn
 * how much is still missing); its checks available now (`null`: not known), the deaths and traps it passed on; why its
 * logic's rebuild doesn't fit the seed (`null`: it fits; empty: without why; for several, one a line by name); where
 * its available count comes from ([PlayerSummary.availablePack]); [several]: more than one slot together.
 */
data class Progress(
  val checked: Int,
  val total: Int,
  val progressionChecked: Int,
  val progressionChecks: Int?,
  val received: Int,
  val sent: Int,
  val available: Int? = null,
  val deaths: Int = 0,
  val trapLinks: Int = 0,
  val logicMismatch: String? = null,
  val availablePack: Boolean? = null,
  val several: Boolean = false,
) {
  companion object {
    fun of(w: PlayerSummary) = Progress(
      w.checked, w.total, w.progressionChecked, w.progressionChecks, w.itemsReceived, w.itemsSent, w.available,
      w.deaths, w.trapLinks, w.logicMismatch, w.availablePack,
    )

    fun of(d: PlayerDetail) = Progress(
      d.checked, d.total, d.progressionChecked, d.progressionChecks, d.items.size, d.sentItems.size, d.available,
      d.deaths, d.trapLinks, d.logicMismatch, d.availablePack,
    )

    /** Summed over [worlds]; what is known only once for each of them (a slot not scouted yet). */
    fun sum(worlds: List<PlayerSummary>): Progress {
      fun known(of: (PlayerSummary) -> Int?) =
        worlds.map(of).takeIf { all -> all.none { it == null } }?.sumOf { it ?: 0 }
      return Progress(
        worlds.sumOf { it.checked }, worlds.sumOf { it.total }, worlds.sumOf { it.progressionChecked },
        known { it.progressionChecks }, worlds.sumOf { it.itemsReceived }, worlds.sumOf { it.itemsSent },
        // Those of its slots that are known (a slot the logic has no answer for adds none)
        worlds.mapNotNull { it.available }.takeIf { it.isNotEmpty() }?.sum(),
        worlds.sumOf { it.deaths }, worlds.sumOf { it.trapLinks },
        mismatches(worlds), availablePack(worlds), several = worlds.size > 1,
      )
    }
  }
}

/**
 * The two bars: the locations checked in its own world ([checks] of 1, its [checksValue]), and those of them that hold
 * a progression item ([progression] `null`: not known yet, no bar).
 */
data class BarsView(val checks: Double, val checksValue: String, val progression: Double?, val progressionValue: String)

fun bars(progress: Progress, t: Texts): BarsView {
  fun fraction(part: Int, whole: Int) = if (whole > 0) part.toDouble() / whole else 0.0
  val checks = progress.progressionChecks
  return BarsView(
    fraction(progress.checked, progress.total), "${t.number(progress.checked)} / ${t.number(progress.total)}",
    checks?.let { fraction(progress.progressionChecked, it) },
    if (checks == null) "…" else "${t.number(progress.progressionChecked)} / ${t.number(checks)}",
  )
}

/**
 * The items received, and those its locations held, as pills: counts only. Then the checks available now (once the
 * logic counted them), greyed out with the last known count while it doesn't run ([logicRunning]); in the warning's
 * colour, with a warning sign and the reason as its tip, where the logic's rebuild doesn't fit the seed. A count from
 * the slot's tracker pack has a folded map before its signpost. The deaths and traps it passed on, from the first one.
 */
fun progressPills(progress: Progress, t: Texts, logicRunning: Boolean): List<PillView> = buildList {
  val d = t.dashboard
  add(PillView(t.number(progress.received), "progression", "RECEIVED", d.tipReceived))
  add(PillView(t.number(progress.sent), "useful", "SENT", d.tipSent))
  progress.available?.let { available ->
    val pack = progress.availablePack
    val live = availableLive(pack, logicRunning)
    val mismatch = progress.logicMismatch
    when {
      // Several slots' reasons, by name: the pack's sentence would speak of one count
      mismatch != null -> add(
        PillView(
          t.number(available), "warn", "SIGNPOST",
          if (pack != null && !progress.several) d.availableMismatchPack(mismatch) else d.availableMismatch(mismatch),
          mark = "MAP".takeIf { pack != null }, warning = true,
        )
      )
      pack == null -> add(
        PillView(
          t.number(available), if (live) "ok" else "muted", "SIGNPOST",
          if (live) d.availableTip else d.availableLastKnown,
        )
      )
      else -> {
        val tip = when {
          progress.several -> d.availablePackSome
          live -> d.availablePackTip
          else -> d.availablePackLastKnown
        }
        add(PillView(t.number(available), if (live) "ok" else "muted", "SIGNPOST", tip, mark = "MAP"))
      }
    }
  }
  if (progress.deaths > 0) add(PillView(t.number(progress.deaths), "trap", "SKULL", d.tipDeaths))
  if (progress.trapLinks > 0) add(PillView(t.number(progress.trapLinks), "warn", "TRAP", d.tipTraps))
}

/**
 * Before a slot's state, while its goal is in reach with what it has now ([showsFinishable]): the goal's flag, hollow,
 * what it means as its tip; greyed out, the last known, while the logic doesn't run. `null`: not shown.
 */
fun finishablePill(world: PlayerSummary, t: Texts, logicRunning: Boolean): PillView? {
  if (!showsFinishable(world)) return null
  val d = t.dashboard
  return PillView(
    "", if (logicRunning) "ok" else "muted", "FLAG_OPEN", if (logicRunning) d.finishableTip else d.finishableLastKnown,
  )
}

/**
 * A person's card's pills: their slots and how many are done, those whose goal is in reach, those locked, the time
 * played, then their slots' numbers together ([progressPills]).
 */
fun personPills(
  person: PersonSummary,
  worlds: List<PlayerSummary>,
  t: Texts,
  now: Long,
  logicRunning: Boolean,
): List<PillView> =
  buildList {
    val d = t.dashboard
    val locked = worlds.count { it.status == PlayerStatus.LOCKED }
    val finishable = finishableCount(worlds)
    val played = worlds.sumOf { playTime(it, now) }
    add(PillView("${person.goals} / ${worlds.size}", if (person.goals > 0) "ok" else "muted", "FLAG", d.tipDone))
    if (finishable > 0) add(
      PillView(
        "$finishable", if (logicRunning) "ok" else "muted", "FLAG_OPEN",
        if (logicRunning) d.tipFinishable else d.finishableLastKnown,
      )
    )
    if (locked > 0) add(PillView("$locked", "locked", "LOCK", d.tipLocked))
    if (played > 0) add(PillView(t.duration(played), "useful", "CLOCK", d.tipPlayed))
    addAll(progressPills(Progress.sum(worlds), t, logicRunning))
  }

/** A slot's row's pills: its numbers ([progressPills]), then the time played. */
fun worldPills(world: PlayerSummary, t: Texts, now: Long, logicRunning: Boolean): List<PillView> = buildList {
  addAll(progressPills(Progress.of(world), t, logicRunning))
  val played = playTime(world, now)
  if (played > 0) add(PillView(t.duration(played), "useful", "CLOCK", t.dashboard.tipPlayed))
}

/** A fact in a panel's row of them: [label] above [value] (in [color]). */
data class FactView(val label: String, val value: String, val color: String = "text")

/**
 * The person's panel's facts: played, slots at their goal, locked, and the hint points where point hints are in
 * play.
 */
fun personFacts(s: Summary, person: PersonSummary, worlds: List<PlayerSummary>, t: Texts, now: Long): List<FactView> =
  listOfNotNull(
    FactView(t.dialogs.played, t.duration(worlds.sumOf { playTime(it, now) })),
    FactView(t.dialogs.goals, "${person.goals} / ${worlds.size}", if (person.goals > 0) "ok" else "text"),
    FactView(t.dialogs.locked, "${worlds.count { it.status == PlayerStatus.LOCKED }}"),
    FactView(t.dialogs.hintPoints, "${worlds.sumOf { it.hintPoints ?: 0 }}").takeIf { s.hintSettings.pointHints },
  )

/** The slot's panel's facts: played, its connections, online or not, and its hint points ([pointHints]: in play). */
fun playerFacts(d: PlayerDetail, t: Texts, now: Long, pointHints: Boolean): List<FactView> {
  val open = d.sessions.lastOrNull()?.takeIf { it.end == null }
  val played = d.sessions.sumOf { (it.end ?: now) - it.start }
  return listOfNotNull(
    FactView(t.dialogs.played, t.duration(played)),
    FactView(t.dialogs.sessions, "${d.sessions.size}"),
    FactView(
      t.dialogs.status, if (open != null) t.dialogs.online else t.dialogs.offline, if (open != null) "ok" else "muted",
    ),
    d.hintPoints?.takeIf { pointHints }?.let { FactView(t.dialogs.hintPoints, "$it") },
  )
}

/** A connection of a game client in a log: when ([clock]: a time as the language writes it), and how long. */
fun connectionLine(c: ConnectionSession, t: Texts, clock: (Long) -> String): String =
  t.dialogs.connection(c.implicit, clock(c.start), c.end?.let(clock))

/** How long [c] lasted, or has lasted until [now]. */
fun connectionTime(c: ConnectionSession, t: Texts, now: Long): String = t.duration((c.end ?: now) - c.start)
