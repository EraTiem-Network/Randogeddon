package net.eratiem.randogeddon.webapp.dashboard

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import net.eratiem.randogeddon.shared.LockInfo
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.PersonSummary
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.PlayerStatus
import net.eratiem.randogeddon.shared.PlayerSummary
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.ago
import net.eratiem.randogeddon.shared.i18n.decimal
import net.eratiem.randogeddon.shared.i18n.duration
import net.eratiem.randogeddon.shared.i18n.number
import net.eratiem.randogeddon.shared.i18n.texts
import net.eratiem.randogeddon.shared.web.availableLive
import net.eratiem.randogeddon.shared.web.availablePack
import net.eratiem.randogeddon.shared.web.finishableCount
import net.eratiem.randogeddon.shared.web.mismatches
import net.eratiem.randogeddon.shared.web.running
import net.eratiem.randogeddon.shared.web.showsFinishable
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.ui.AppPopup
import net.eratiem.randogeddon.webapp.ui.Avatar
import net.eratiem.randogeddon.webapp.ui.Dot
import net.eratiem.randogeddon.webapp.ui.DrawnIcon
import net.eratiem.randogeddon.webapp.ui.GameChip
import net.eratiem.randogeddon.webapp.ui.HoverRow
import net.eratiem.randogeddon.webapp.ui.Icon
import net.eratiem.randogeddon.webapp.ui.LabeledBar
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.Panel
import net.eratiem.randogeddon.webapp.ui.Pill
import net.eratiem.randogeddon.webapp.ui.ProgressBar
import net.eratiem.randogeddon.webapp.ui.Section
import net.eratiem.randogeddon.webapp.ui.Select
import net.eratiem.randogeddon.webapp.ui.Tip
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.card
import net.eratiem.randogeddon.webapp.ui.dimmedIf
import net.eratiem.randogeddon.webapp.ui.focusRing
import net.eratiem.randogeddon.webapp.ui.hand

private enum class PeopleSort { PLAYER, PROGRESS, ACTIVITY }

@Composable
internal fun People(s: Summary, now: Long, width: Dp, onOpen: (Int) -> Unit, onOpenPerson: (String) -> Unit) {
  val p = LocalPalette.current
  val d = LocalTexts.current.dashboard
  var sort by remember { mutableStateOf(PeopleSort.PLAYER) }
  // Each person with their slots, sorted when they or the sort change (not on the clock's tick)
  val sorted = remember(s.people, s.players, sort) {
    val worlds = s.players.associateBy { it.slot }
    // By name first, so equal ones (the same progress, nothing done yet) always come in the same order
    val byName = s.people.sortedBy { it.name.lowercase() }
    val people = when (sort) {
      PeopleSort.PLAYER -> byName
      PeopleSort.PROGRESS -> byName.sortedByDescending { it.percent }
      PeopleSort.ACTIVITY -> byName.sortedByDescending { it.lastActivity ?: 0 }
    }
    // A person's slots in the same order as the people: by name, by progress or by what happened last
    people.map { person ->
      val own = person.slots.mapNotNull { worlds[it] }.sortedBy { it.name.lowercase() }
      person to when (sort) {
        PeopleSort.PLAYER -> own
        PeopleSort.PROGRESS -> own.sortedByDescending { it.percent }
        PeopleSort.ACTIVITY -> own.sortedByDescending { it.lastActivity ?: 0 }
      }
    }
  }
  Section(
    d.players, subtitle = d.playersSubtitle(s.people.size, s.players.size),
    actions = {
      Select(
        PeopleSort.entries.map {
          it to when (it) {
            PeopleSort.PLAYER -> d.sortPlayer
            PeopleSort.PROGRESS -> d.sortProgress
            PeopleSort.ACTIVITY -> d.sortActivity
          }
        },
        sort, { sort = it },
      )
    },
  ) {
    if (sorted.isEmpty()) {
      Panel(Modifier.fillMaxWidth()) { Txt(d.waitingForServer, color = p.muted, modifier = Modifier.padding(16.dp)) }
    } else {
      // As many columns as fit, each card into the shortest one: no gaps, no stretched cards, the sort's order kept
      Masonry(sorted.size, 330.dp) { i ->
        val (person, worlds) = sorted[i]
        PersonCard(person, worlds, now, s.hintSettings.pointHints, Modifier.fillMaxWidth(), onOpen, onOpenPerson)
      }
    }
  }
}

/**
 * A person's name, with their account's ID as a tip (it tells a deleted account's name in an old session from a new
 * account of the same name); a deleted account is marked so.
 */
@Composable
internal fun PersonName(name: String, userId: String?, deleted: Boolean, size: TextUnit, color: Color? = null) {
  val p = LocalPalette.current
  val d = LocalTexts.current.dashboard
  val text = if (deleted) d.deleted(name) else name
  if (userId == null) {
    Txt(text, size = size, weight = FontWeight.Bold, color = color ?: p.text, maxLines = 1)
  } else {
    Tip(d.account(userId, deleted)) {
      Txt(text, size = size, weight = FontWeight.Bold, color = color ?: if (deleted) p.muted else p.text, maxLines = 1)
    }
  }
}

@Composable
private fun PersonCard(
  person: PersonSummary,
  worlds: List<PlayerSummary>,
  now: Long,
  hintsByPoints: Boolean,
  modifier: Modifier,
  onOpen: (Int) -> Unit,
  onOpenPerson: (String) -> Unit,
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val locked = worlds.count { it.status == PlayerStatus.LOCKED }
  val finishable = finishableCount(worlds)
  val logicRunning = LocalLogicRunning.current
  Column(modifier.card(p).padding(8.dp)) {
    // The header opens the person's overview; each world row opens that world
    HoverRow(onClick = { onOpenPerson(person.name) }, modifier = Modifier.fillMaxWidth()) {
     Row(Modifier.padding(6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
      Box {
        Avatar(person.name)
        if (person.online) {
          Box(Modifier.align(Alignment.BottomEnd).size(13.dp).clip(CircleShape).background(p.panel).padding(2.dp)) {
            Dot(p.ok, 9.dp)
          }
        }
      }
      Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        PersonName(person.name, person.userId, person.deleted, size = 16.sp)
        val played = worlds.sumOf { playTime(it, now) }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
          // Its slots and how many are done, in one
          TipPill(Icon.FLAG, "${person.goals} / ${worlds.size}", t.dashboard.tipDone, if (person.goals > 0) p.ok else p.muted)
          // Its slots whose goal is in reach with what they have (the last known while the logic doesn't run)
          if (finishable > 0) TipPill(
            Icon.FLAG_OPEN, "$finishable", if (logicRunning) t.dashboard.tipFinishable else t.dashboard.finishableLastKnown,
            if (logicRunning) p.ok else p.muted,
          )
          if (locked > 0) TipPill(Icon.LOCK, "$locked", t.dashboard.tipLocked, p.locked)
          if (played > 0) TipPill(Icon.CLOCK, t.duration(played), t.dashboard.tipPlayed, p.useful)
          ProgressPills(Progress.sum(worlds))
        }
      }
      Txt("${t.decimal(person.percent)}%", size = 18.sp, weight = FontWeight.Bold, brush = p.brand)
     }
    }
    Bars(Progress.sum(worlds), Modifier.padding(start = 6.dp, end = 6.dp, top = 4.dp, bottom = 6.dp), height = 6.dp)
    worlds.forEach { WorldRow(it, now, hintsByPoints, onOpen) }
  }
}

@Composable
internal fun statusColor(status: PlayerStatus): Color = LocalPalette.current.let { p ->
  when (status) {
    PlayerStatus.GOAL, PlayerStatus.COMPLETE -> p.ok
    PlayerStatus.RELEASED -> p.progression
    PlayerStatus.ONLINE -> p.useful
    PlayerStatus.LOCKED -> p.locked
    PlayerStatus.IDLE, PlayerStatus.NOT_STARTED -> p.muted
  }
}

internal fun statusLabel(t: Texts, world: PlayerSummary): String = t.dashboard.status(world.status)

/**
 * The time beside a slot's state: since it was complete or released; since its goal and its last check; for one that
 * is idle or online, its last check. `null`: nothing to say (not started, locked, or an archive of before 0.19.11).
 */
internal fun stateTime(t: Texts, world: PlayerSummary, now: Long): String? {
  val lastCheck = world.lastCheckAt?.let { t.dashboard.lastCheck(t.ago(it, now)) }
  return when (world.status) {
    PlayerStatus.COMPLETE -> world.completedAt?.let { t.ago(it, now) }
    PlayerStatus.RELEASED -> world.releasedAt?.let { t.ago(it, now) }
    PlayerStatus.GOAL -> listOfNotNull(world.goalAt?.let { t.ago(it, now) }, lastCheck).joinToString(" · ").ifEmpty { null }
    PlayerStatus.IDLE, PlayerStatus.ONLINE -> lastCheck
    PlayerStatus.LOCKED, PlayerStatus.NOT_STARTED -> null
  }
}

/**
 * For worlds that start locked, under the game icon, as wide and down to the end of the world's texts: a key once it
 * was found, a lock until then (so the status pill leaves out "locked"). What it
 * means (who found the key, where it was hinted, which key it waits for) shows on hover, or on tap on a phone.
 */
@Composable
private fun LockBadge(lock: LockInfo, now: Long, modifier: Modifier = Modifier) {
  val t = LocalTexts.current
  val p = LocalPalette.current
  val color = if (lock.unlocked) p.key else p.locked
  val interaction = remember { MutableInteractionSource() }
  val hovered by interaction.collectIsHoveredAsState()
  var tapped by remember { mutableStateOf(false) }
  Box(
    modifier.width(34.dp).heightIn(min = 18.dp).focusRing(RoundedCornerShape(8.dp), gap = 1.dp).clip(RoundedCornerShape(8.dp))
      .background(color.copy(alpha = 0.18f))
      .hoverable(interaction)
      // Its own click: a tap (or Enter) shows the text instead of opening the world
      .hand().clickable(interactionSource = interaction, indication = null, role = Role.Button) { tapped = !tapped },
    contentAlignment = Alignment.Center,
  ) {
    DrawnIcon(if (lock.unlocked) Icon.KEY else Icon.LOCK, color, 11.dp)
    if (hovered || tapped) {
      AppPopup(offset = IntOffset(0, with(LocalDensity.current) { 22.dp.roundToPx() }), onDismissRequest = { tapped = false }) {
        Txt(
          when {
            lock.unlocked -> t.dashboard.unlockedBy(lock.foundBy.orEmpty()) + (lock.foundAt?.let { " · ${t.ago(it, now)}" } ?: "") +
              (if (lock.byServer) " · ${t.dashboard.byServer}" else "")
            lock.hintedAt != null -> t.dashboard.keyHinted(
              lock.hintLocation?.let { t.dashboard.hintPlace(it, lock.hintSlot.orEmpty()) }
                // Hinted by its slot alone: the world, never a location
                ?: lock.hintSlot?.let { t.dashboard.hintWorld(it) } ?: lock.hintedAt.orEmpty()
            )
            else -> t.dashboard.waitingForKey(lock.key)
          },
          size = 12.sp, maxLines = 3,
          modifier = Modifier.widthIn(max = 260.dp).card(p, RoundedCornerShape(10.dp)).padding(horizontal = 10.dp, vertical = 6.dp),
        )
      }
    }
  }
}

/** The hints a world can buy with its points, for the bubble next to its status ("3 hints · 12 pts"). */
private fun hintBubble(t: Texts, world: PlayerSummary, hintsByPoints: Boolean): String? {
  val points = world.hintPoints ?: return null
  if (!hintsByPoints || world.status == PlayerStatus.LOCKED) return null
  val cost = world.hintCost
  return when {
    cost == null -> t.dashboard.points(points)
    cost == 0 -> t.dashboard.hintsFree
    else -> t.dashboard.hintsForPoints(points / cost, points)
  }
}

/** One world of a person: game, progress, status; a locked one says what opens it. */
@Composable
private fun WorldRow(world: PlayerSummary, now: Long, hintsByPoints: Boolean, onOpen: (Int) -> Unit) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val locked = world.status == PlayerStatus.LOCKED
  HoverRow(onClick = { onOpen(world.slot) }, modifier = Modifier.fillMaxWidth().padding(top = 6.dp)) {
    // Its own height (one taken from the content's measured minimum cut off its last lines when its pills wrapped)
    Row(Modifier.padding(6.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
      Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Box(Modifier.dimmedIf(locked)) { GameChip(world.game, dimmed = locked) }
        world.lock?.let { LockBadge(it, now, Modifier.height(36.dp)) }
      }
      Column(Modifier.weight(1f)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
          Txt(world.game, size = 14.sp, weight = FontWeight.SemiBold, maxLines = 1,
            modifier = Modifier.weight(1f).dimmedIf(locked))
          hintBubble(t, world, hintsByPoints)?.let { Pill(it, p.progression) }
          FinishablePill(world)
          // Locked: the badge under the game icon says it
          if (!locked) Pill(
            statusLabel(t, world), statusColor(world.status),
            icon = if (world.status == PlayerStatus.GOAL) Icon.FLAG else null,
          )
        }
        Row(Modifier.fillMaxWidth()) {
          Txt(t.dashboard.slot(shortSlotName(world.name, world.person)), size = 11.5.sp, color = p.muted, maxLines = 1, modifier = Modifier.weight(1f))
          stateTime(t, world, now)?.let { Txt(it, size = 11.5.sp, maxLines = 1, color = p.muted) }
          // More than one game client on it (played together, or a second device)
          if (world.connections > 1) Txt(t.dashboard.connections(world.connections), size = 11.5.sp, maxLines = 1, color = p.ok)
        }
        val progress = Progress.of(world)
        val played = playTime(world, now)
        FlowRow(
          Modifier.padding(top = 5.dp), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
          ProgressPills(progress)
          if (played > 0) TipPill(Icon.CLOCK, t.duration(played), t.dashboard.tipPlayed, p.useful)
        }
        Spacer(Modifier.height(6.dp))
        Bars(progress, dimmed = locked)
      }
    }
  }
}

/**
 * A slot's (or several slots' together) numbers: checked of its locations, and of the progression locations among
 * them (`null` until scouted); the items it received, and those its locations held (as its panel lists them; no
 * totals: its players would learn how much is still missing).
 */
internal data class Progress(
  val checked: Int,
  val total: Int,
  val progressionChecked: Int,
  val progressionChecks: Int?,
  val received: Int,
  val sent: Int,
  /** Its checks available now (the session's logic counts them); `null`: not known. */
  val available: Int? = null,
  /** The deaths and traps it passed on (DeathLink, TrapLink). */
  val deaths: Int = 0,
  val trapLinks: Int = 0,
  /**
   * Why its logic's rebuild doesn't fit the seed (its available checks may be wrong); for several slots together, each
   * one that doesn't by its name, one a line. `null`: they fit; empty: they don't, without why (only Session-Managers,
   * Support and Administrators get the reason).
   */
  val logicMismatch: String? = null,
  /**
   * Where [available] comes from ([PlayerSummary.availablePack]): `null` the session's logic, `true` the tracker pack's
   * while its PopTracker reports, `false` the pack's last known count; for several slots together, [availablePack].
   */
  val availablePack: Boolean? = null,
  /** Several slots together ([sum] of more than one): the pack's mark then says that some of them are counted so. */
  val several: Boolean = false,
) {
  companion object {
    fun of(w: PlayerSummary) =
      Progress(
        w.checked, w.total, w.progressionChecked, w.progressionChecks, w.itemsReceived, w.itemsSent, w.available, w.deaths, w.trapLinks,
        w.logicMismatch, w.availablePack,
      )

    fun of(d: PlayerDetail) =
      Progress(
        d.checked, d.total, d.progressionChecked, d.progressionChecks, d.items.size, d.sentItems.size, d.available, d.deaths, d.trapLinks,
        d.logicMismatch, d.availablePack,
      )

    /** Summed over [worlds]; what is known only once for each of them (a slot not scouted yet). */
    fun sum(worlds: List<PlayerSummary>): Progress {
      fun known(of: (PlayerSummary) -> Int?) = worlds.map(of).takeIf { all -> all.none { it == null } }?.sumOf { it ?: 0 }
      return Progress(
        worlds.sumOf { it.checked }, worlds.sumOf { it.total }, worlds.sumOf { it.progressionChecked }, known { it.progressionChecks },
        worlds.sumOf { it.itemsReceived }, worlds.sumOf { it.itemsSent },
        // Those of its slots that are known (a slot the logic has no answer for adds none)
        worlds.mapNotNull { it.available }.takeIf { it.isNotEmpty() }?.sum(),
        worlds.sumOf { it.deaths }, worlds.sumOf { it.trapLinks },
        mismatches(worlds), availablePack(worlds), several = worlds.size > 1,
      )
    }
  }
}

/** The two bars: the locations checked in its own world, and those of them that hold a progression item. */
@Composable
internal fun Bars(progress: Progress, modifier: Modifier = Modifier, height: Dp = 5.dp, dimmed: Boolean = false) {
  val t = LocalTexts.current
  fun fraction(part: Int, whole: Int) = if (whole > 0) part.toFloat() / whole else 0f
  Column(modifier, verticalArrangement = Arrangement.spacedBy(3.dp)) {
    LabeledBar(
      t.dashboard.checksBar, fraction(progress.checked, progress.total),
      "${t.number(progress.checked)} / ${t.number(progress.total)}", height = height, dimmed = dimmed, icon = Icon.CHECK,
    )
    val checks = progress.progressionChecks
    LabeledBar(
      t.dashboard.progressionChecksBar, checks?.let { fraction(progress.progressionChecked, it) },
      if (checks == null) "…" else "${t.number(progress.progressionChecked)} / ${t.number(checks)}", height = height,
      dimmed = dimmed, icon = Icon.STAR,
    )
  }
}

/** Whether the session's logic runs now: the available checks are current, else the last known ones. */
internal val LocalLogicRunning = staticCompositionLocalOf { true }

/** [content] with the logic's state of [s] ([LocalLogicRunning]). */
@Composable
internal fun WithLogic(s: Summary?, content: @Composable () -> Unit) =
  CompositionLocalProvider(LocalLogicRunning provides (s?.logic?.status == LogicStatus.RUNNING), content = content)

/** A pill of an icon and a number, what it is as its tooltip ([tip], best one word). */
@Composable
internal fun TipPill(icon: Icon, text: String, tip: String, color: Color) = Tip(tip) { Pill(text, color, icon) }

/**
 * Before a slot's state, while its goal is in reach with what it has now ([showsFinishable]): the goal's flag, hollow,
 * what it means as its tip. Greyed out, the last known, while the logic doesn't run (as the available pill).
 */
@Composable
internal fun FinishablePill(world: PlayerSummary) {
  if (!showsFinishable(world)) return
  val p = LocalPalette.current
  val d = LocalTexts.current.dashboard
  val running = LocalLogicRunning.current
  Tip(if (running) d.finishableTip else d.finishableLastKnown) { Pill("", if (running) p.ok else p.muted, Icon.FLAG_OPEN) }
}

/**
 * The items received, and those its locations held, as pills: counts only. Then the checks available now (once
 * the logic counted them), greyed out with the last known count while it doesn't run; in the warning's colour, with a
 * warning sign and the reason as its tip, where the logic's rebuild doesn't fit the seed (the count may be wrong). A
 * count from the slot's tracker pack ([Progress.availablePack]) has a folded map before its signpost, current or the
 * last known by the pack alone. The deaths and traps it passed on, from the first one.
 */
@Composable
internal fun ProgressPills(progress: Progress) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  val d = t.dashboard
  TipPill(Icon.RECEIVED, t.number(progress.received), d.tipReceived, p.progression)
  TipPill(Icon.SENT, t.number(progress.sent), d.tipSent, p.useful)
  progress.available?.let { available ->
    val pack = progress.availablePack
    val live = availableLive(pack, LocalLogicRunning.current)
    val mismatch = progress.logicMismatch
    when {
      // Several slots' reasons, by name: the pack's sentence would speak of one count
      mismatch != null -> MismatchPill(
        t.number(available), if (pack != null && !progress.several) d.availableMismatchPack(mismatch) else d.availableMismatch(mismatch),
        pack = pack != null,
      )
      pack == null -> TipPill(Icon.SIGNPOST, t.number(available), if (live) d.availableTip else d.availableLastKnown, if (live) p.ok else p.muted)
      else -> {
        val tip = when {
          progress.several -> d.availablePackSome
          live -> d.availablePackTip
          else -> d.availablePackLastKnown
        }
        Tip(tip) { Pill(t.number(available), if (live) p.ok else p.muted, Icon.SIGNPOST, mark = Icon.MAP) }
      }
    }
  }
  if (progress.deaths > 0) TipPill(Icon.SKULL, t.number(progress.deaths), d.tipDeaths, p.trap)
  if (progress.trapLinks > 0) TipPill(Icon.TRAP, t.number(progress.trapLinks), d.tipTraps, p.warn)
}

/**
 * The available pill of a slot whose logic's rebuild doesn't fit its seed: framed in the warning's colour, a warning
 * sign before the signpost, what it means and why as its tip ([tip], wide: the logic's reason can be long). [pack]: the
 * count comes from the slot's tracker pack, the folded map before the signpost too.
 */
@Composable
private fun MismatchPill(text: String, tip: String, pack: Boolean) {
  val p = LocalPalette.current
  Tip(tip, wide = true) {
    Row(
      Modifier.clip(CircleShape).background(p.warn.copy(alpha = 0.22f)).border(1.dp, p.warn, CircleShape)
        .padding(horizontal = 9.dp, vertical = 3.dp),
      verticalAlignment = Alignment.CenterVertically,
      horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
      DrawnIcon(Icon.TRAP, p.warn, 11.dp)
      if (pack) DrawnIcon(Icon.MAP, p.warn, 11.dp)
      DrawnIcon(Icon.SIGNPOST, p.warn, 11.dp)
      Txt(text, size = 11.5.sp, color = p.warn, weight = FontWeight.SemiBold, maxLines = 1)
    }
  }
}

/**
 * A warning nobody overlooks, in the warning's colour with its sign: [text] (several lines if need be), e.g. that a
 * slot's available checks and its map may be wrong, above them.
 */
@Composable
internal fun WarningBanner(text: String, modifier: Modifier = Modifier) {
  val p = LocalPalette.current
  val shape = RoundedCornerShape(12.dp)
  Row(
    modifier.fillMaxWidth().clip(shape).background(p.warn.copy(alpha = 0.18f)).border(1.dp, p.warn, shape)
      .padding(horizontal = 14.dp, vertical = 10.dp),
    horizontalArrangement = Arrangement.spacedBy(10.dp),
  ) {
    DrawnIcon(Icon.TRAP, p.warn, 18.dp)
    Txt(text, size = 13.sp, modifier = Modifier.weight(1f))
  }
}

/** Connected time of [world] so far, including the running session. */
fun playTime(world: PlayerSummary, now: Long): Long =
  world.playTimeMs + (world.onlineSince?.let { (now - it).coerceAtLeast(0) } ?: 0)
