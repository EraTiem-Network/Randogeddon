package net.eratiem.randogeddon.shared.web.dashboard

import net.eratiem.randogeddon.shared.PlayerStatus
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.age
import net.eratiem.randogeddon.shared.i18n.duration
import net.eratiem.randogeddon.shared.i18n.number

/*
 * The dashboard's parts as the web apps show them, worked out from a session's summary: moved here from the old web
 * app's dashboard/ (Overview.kt, Players.kt, Hints.kt, Feed.kt, the dialogs) in 0.25.4 for the new web app, which
 * draws them; the old app keeps its own copy until it goes. Colours by their names in ThemeColors (`ok`, `muted`,
 * `brandStart`), icons by their names in the web apps' icon set (`FLAG`, `SIGNPOST`).
 */

/**
 * A pill (the old app's `Pill`, `TipPill` and `MismatchPill`): [text] (empty: the icon alone) in [color], after
 * [icon] and before that [mark] (a second icon that says where the number comes from); what it is as its [tip].
 * [warning]: the logic's warning, framed in the warning's colour with its sign first, its tip as wide as the window.
 */
data class PillView(
  val text: String,
  val color: String,
  val icon: String? = null,
  val tip: String? = null,
  val mark: String? = null,
  val warning: Boolean = false,
)

/** A tile of the Overview: [label], [value] ([tip]: what it means), below it [pills], or [sub] where there are none. */
data class StatTile(
  val label: String,
  val value: String,
  val sub: String,
  val color: String,
  val icon: String,
  val tip: String? = null,
  val pills: List<PillView> = emptyList(),
)

/**
 * The Overview's tiles of [s] at [now]: the slots done, online, unlocked (World Locks only), the hints (where shown),
 * the items and the links (from the first one), the play time and the session's age. [date]: a date and time as the
 * page's language writes them.
 */
fun statTiles(s: Summary, t: Texts, now: Long, date: (Long) -> String): List<StatTile> {
  val totals = s.totals
  val open = s.hints.count { !it.found }
  // The slots' states, counted from the slots (also right for an archive from before these counts)
  val states = s.players.groupingBy { it.status }.eachCount()
  fun count(status: PlayerStatus) = states[status] ?: 0
  val d = t.dashboard
  // A state's pill, its name as the tip
  fun state(status: PlayerStatus, icon: String, color: String) =
    PillView("${count(status)}", color, icon, d.status(status).replaceFirstChar { it.uppercase() })
  return buildList {
    // Done: complete, at the goal, released; with release mode auto a goal becomes complete (said only if there is one)
    val done = s.players.count { it.status.done }
    val parts = listOfNotNull(
      state(PlayerStatus.COMPLETE, "CHECK", "ok"),
      state(PlayerStatus.GOAL, "FLAG", "ok").takeIf { s.releaseMode != "auto" || count(PlayerStatus.GOAL) > 0 },
      state(PlayerStatus.RELEASED, "RELEASE", "progression").takeIf { count(PlayerStatus.RELEASED) > 0 },
    )
    add(StatTile(d.finished, "$done / ${s.players.size}", d.slotsFinished, "ok", "FLAG", pills = parts))
    val online = s.players.count { it.online }
    // A locked slot hasn't started either: it can't connect before its key turns up
    val notStarted = count(PlayerStatus.NOT_STARTED) + count(PlayerStatus.LOCKED)
    val waiting = listOfNotNull(
      state(PlayerStatus.IDLE, "PAUSE", "muted").takeIf { count(PlayerStatus.IDLE) > 0 },
      PillView(
        "$notStarted", "muted", "CIRCLE", d.status(PlayerStatus.NOT_STARTED).replaceFirstChar { it.uppercase() },
      ).takeIf { notStarted > 0 },
    )
    add(StatTile(d.slots, "$online / ${s.players.size}", d.everyoneOnline, "useful", "USER", pills = waiting))
    if (totals.lockable > 0) {
      add(StatTile(d.unlocked, "${totals.lockable - totals.locked} / ${totals.lockable}", d.slotsOpened, "key", "KEY"))
    }
    if (showHints(s)) {
      add(
        StatTile(
          d.hints, "${s.hints.size}", d.notFoundYet(open), "progression", "BULB",
          pills = listOf(PillView("$open", "warn", "SEARCH", d.tipOpen)),
        )
      )
    }
    // Items sent; an archive from before has its slots' received items only
    val sent = totals.itemsSent.takeIf { it > 0 } ?: s.players.sumOf { it.itemsReceived }
    val progression = totals.progressionSent.takeIf { totals.itemsSent > 0 }
      ?: s.players.sumOf { it.progressionReceived }
    if (sent > 0) {
      add(
        StatTile(
          d.items, t.number(sent), d.itemsOf(t.number(progression), t.number(totals.trapsSent)), "progression", "GIFT",
          pills = listOf(
            PillView(t.number(progression), "progression", "STAR", d.tipProgression),
            PillView(t.number(totals.trapsSent), "trap", "TRAP", d.tipTraps),
          ),
        )
      )
    }
    // Links from the first one on
    val links = totals.deaths + totals.trapLinks
    if (links > 0) {
      add(
        StatTile(
          d.links, t.number(links), d.linksOf(t.number(totals.deaths), t.number(totals.trapLinks)), "trap", "LINK",
          pills = listOf(
            PillView(t.number(totals.deaths), "trap", "SKULL", d.tipDeaths),
            PillView(t.number(totals.trapLinks), "warn", "TRAP", d.tipTraps),
          ),
        )
      )
    }
    add(StatTile(d.playTime, t.duration(s.players.sumOf { playTime(it, now) }), d.allSlotsTogether, "useful", "CLOCK"))
    // Its age; below the game server's running time for this seed, without the times it was stopped
    val since = s.sessionRunningSince
    val ran = t.duration(s.sessionTimeMs + if (since != null) (now - since).coerceAtLeast(0) else 0)
    val created = s.createdAt
    add(
      StatTile(
        d.session, if (created != null) t.age(now - created) else ran, d.serverTime(ran, since != null), "brandStart",
        "HOURGLASS",
        tip = created?.let { d.madeOn(date(it)) },
        // The game server's state (the icon alone), then how long it ran for this seed
        pills = listOf(
          if (since != null) PillView("", "ok", "POWER", d.serverOn) else PillView("", "muted", "POWER", d.serverOff),
          PillView(ran, "useful", "SERVER", d.tipUptime),
        ),
      )
    )
  }
}

/**
 * How many columns a grid of [count] cells has in [width]: as many of at least [minWidth] as fit ([gap] apart), at
 * least one, at most [count]. [balanced]: rows as even as possible (3 + 3 instead of 5 + 1).
 */
fun gridColumns(count: Int, width: Double, minWidth: Double, gap: Double, balanced: Boolean): Int {
  val fitting = ((width + gap) / (minWidth + gap)).toInt().coerceIn(1, count.coerceAtLeast(1))
  val rowCount = (count + fitting - 1) / fitting
  return if (balanced && rowCount > 0) (count + rowCount - 1) / rowCount else fitting
}

/** How many columns a masonry of cells at least [minWidth] wide has in [width] ([gap] apart): at least one. */
fun masonryColumns(width: Int, minWidth: Int, gap: Int): Int = ((width + gap) / (minWidth + gap)).coerceAtLeast(1)

/**
 * Where each cell of [heights] goes in a masonry of [columns]: each into the column that is shortest so far (the
 * leftmost of equal ones), as its column and its top; and how high the whole is ([gap] between the cells).
 */
fun masonry(heights: List<Double>, columns: Int, gap: Double): Pair<List<Pair<Int, Double>>, Double> {
  val tops = DoubleArray(columns.coerceAtLeast(1))
  val placed = heights.map { height ->
    val column = tops.indices.minBy { tops[it] }
    val top = tops[column]
    tops[column] += height + gap
    column to top
  }
  return placed to ((tops.maxOrNull() ?: 0.0) - gap).coerceAtLeast(0.0)
}
