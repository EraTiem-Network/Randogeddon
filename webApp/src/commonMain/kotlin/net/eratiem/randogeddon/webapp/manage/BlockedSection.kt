package net.eratiem.randogeddon.webapp.manage

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.BlockedStep
import net.eratiem.randogeddon.shared.CheatNames
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.web.BlockedLine
import net.eratiem.randogeddon.shared.web.BlockedLineKind
import net.eratiem.randogeddon.shared.web.blockedLines
import net.eratiem.randogeddon.shared.web.blockedSummaryText
import net.eratiem.randogeddon.webapp.api.AdminCache
import net.eratiem.randogeddon.webapp.api.Answer
import net.eratiem.randogeddon.webapp.api.load
import net.eratiem.randogeddon.webapp.api.pollWait
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.app.Platform
import net.eratiem.randogeddon.webapp.dashboard.percentEncoded
import net.eratiem.randogeddon.webapp.ui.Button
import net.eratiem.randogeddon.webapp.ui.Check
import net.eratiem.randogeddon.webapp.ui.Divider
import net.eratiem.randogeddon.webapp.ui.DrawnIcon
import net.eratiem.randogeddon.webapp.ui.GameIconOnly
import net.eratiem.randogeddon.webapp.ui.Icon
import net.eratiem.randogeddon.webapp.ui.InfoTip
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.NARROW
import net.eratiem.randogeddon.webapp.ui.SearchableSelect
import net.eratiem.randogeddon.webapp.ui.Section
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.Working
import net.eratiem.randogeddon.webapp.ui.card

/** Whether the chain names its checks too, remembered in this browser. */
private const val CHECK_NAMES_KEY = "ap-blocked-checks"

/** Whether the chain is drawn as the whole tree (every way) rather than the short form, remembered in this browser. */
private const val EVERY_WAY_KEY = "ap-blocked-all"

/** How often the section reads the session's slots and whether its logic runs (its dashboard's state: seldom). */
private const val ASK_STATE_MS = 15_000L

/** How far each level of the chain is indented, and its lines' size. */
private val INDENT = 18.dp
private val LINE_SIZE = 13.sp

/**
 * The running sessions whose first lookup was confirmed in this tab: a lookup tells where items lie, so it asks once
 * per session, as the spoiler log's button does, until the page is loaded anew.
 */
private object BlockedConsent {
  private val given = mutableSetOf<String>()

  fun give(id: String) {
    given += id
  }

  fun given(id: String): Boolean = id in given
}

/** A slot to pick: its number, its name as the dashboard shows it, its game, how many checks it has done. */
private data class SlotChoice(val slot: Int, val name: String, val game: String, val checked: Int)

/**
 * What blocks a check of running session [id], for its Session-Managers, its support ([support]: their routes for the
 * slot's open checks) and Administrators: pick a slot (one with checks left) and one of its open checks, and the
 * session's logic tells which items it waits for, where they lie and what those wait for in turn, drawn from the
 * shared lines ([blockedLines]) with the summary under it. The checks' names along the chain only with the tick
 * (remembered in this browser). The session's first lookup asks first ([BlockedConsent]). Only while its logic runs.
 * The short form reads as a chain; the second tick ("every way", remembered too) draws the whole tree from the same
 * answer.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun BlockedSection(id: String, cache: AdminCache, support: Boolean = false) {
  val p = LocalPalette.current
  val t = LocalTexts.current.sessionAdmin
  val scope = rememberCoroutineScope()
  var slots by remember(id) { mutableStateOf<List<SlotChoice>?>(null) }
  var logicRunning by remember(id) { mutableStateOf(false) }
  var slot by remember(id) { mutableStateOf<Int?>(null) }
  var locations by remember(id) { mutableStateOf<List<String>?>(null) }
  var location by remember(id) { mutableStateOf<String?>(null) }
  var withNames by remember { mutableStateOf(Platform.loadSetting(CHECK_NAMES_KEY) == "true") }
  // Drawn again from the answer at hand when it changes, without asking again
  var everyWay by remember { mutableStateOf(Platform.loadSetting(EVERY_WAY_KEY) == "true") }
  var asking by remember(id) { mutableStateOf(false) }
  var confirming by remember(id) { mutableStateOf(false) }
  var result by remember(id) { mutableStateOf<BlockedStep?>(null) }
  var problem by remember(id) { mutableStateOf<String?>(null) }

  // The slots with checks left and whether the logic runs, from the session's state (as the logic's section reads it)
  LaunchedEffect(id) {
    while (true) {
      load("api/sessions/$id/state", Summary.serializer())?.let { s ->
        slots = s.players.filter { it.checked < it.total }.map { SlotChoice(it.slot, it.name, it.game, it.checked) }
        logicRunning = s.logic?.status == LogicStatus.RUNNING
      }
      pollWait(ASK_STATE_MS)
    }
  }
  val picked = slots?.firstOrNull { it.slot == slot }
  // A slot done meanwhile isn't one to pick any more
  LaunchedEffect(slots) { if (slot != null && slots != null && picked == null) slot = null }
  // Another slot starts without a check
  LaunchedEffect(slot) {
    locations = null
    location = null
  }
  // The slot's open checks, as the cheats get them (by its name); again when it checked something. Where its name isn't
  // the one the game server knows (an alias), from its details by its number
  LaunchedEffect(slot, picked?.checked) {
    val choice = picked ?: return@LaunchedEffect
    val names = if (support) "api/sessions/$id/support/names" else "api/sessions/$id/manage/cheat/names"
    val open = load("$names?slot=${choice.name.percentEncoded()}", CheatNames.serializer())?.locations
      ?: load("api/sessions/$id/player/${choice.slot}", PlayerDetail.serializer())?.missing
    locations = open
    if (location != null && open?.contains(location) != true) location = null
  }

  fun lookUp() {
    val s = slot ?: return
    val l = location ?: return
    asking = true
    problem = null
    result = null
    scope.launch {
      val answer = cache.repository(id).blocked(s, l, withNames)
      // Only for the check still picked: another one picked meanwhile shows nothing of this one
      if (slot == s && location == l) {
        when (answer) {
          is Answer.Ok -> result = answer.value
          is Answer.Failed -> problem = answer.message
        }
      }
      asking = false
    }
  }
  // Another slot or check: the chain (or the failure) of the one before goes
  LaunchedEffect(slot, location) {
    result = null
    problem = null
  }

  Section(t.blockedSection, subtitle = t.blockedSectionSubtitle, actions = { InfoTip(t.blockedTip) }) {
    Column(Modifier.fillMaxWidth().card(p).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
      val ready = slot != null && location != null && !asking && !confirming && logicRunning
      val forSlot: @Composable (Modifier) -> Unit = { modifier ->
        SearchableSelect(
          slots.orEmpty().map { Triple<Int?, String, String>(it.slot, it.name, it.game) }, slot, { slot = it },
          modifier, placeholder = if (slots == null) "…" else t.blockedSlot, minHeight = CONTROL_HEIGHT,
        )
      }
      val forCheck: @Composable (Modifier) -> Unit = { modifier ->
        val open = locations
        SearchableSelect(
          open.orEmpty().map { Triple<String?, String, String>(it, it, "") }, location, { location = it },
          modifier, chip = false, minHeight = CONTROL_HEIGHT,
          placeholder = when {
            slot == null -> t.blockedPickSlotFirst
            open == null -> "…"
            open.isEmpty() -> t.blockedNoChecks
            else -> t.blockedCheck
          },
        )
      }
      val tick: @Composable () -> Unit = {
        // Side by side; on a phone one below the other where they don't fit
        FlowRow(
          horizontalArrangement = Arrangement.spacedBy(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp),
          itemVerticalAlignment = Alignment.CenterVertically,
        ) {
          Check(t.blockedWithNames, withNames, tip = t.blockedWithNamesTip) {
            withNames = it
            Platform.saveSetting(CHECK_NAMES_KEY, if (it) "true" else null)
          }
          Check(t.blockedEveryWay, everyWay, tip = t.blockedEveryWayTip) {
            everyWay = it
            Platform.saveSetting(EVERY_WAY_KEY, if (it) "true" else null)
          }
        }
      }
      // The first lookup of the session asks first
      val ask: @Composable () -> Unit = {
        Button(t.blockedAsk, enabled = ready) { if (BlockedConsent.given(id)) lookUp() else confirming = true }
      }
      BoxWithConstraints(Modifier.fillMaxWidth()) {
        if (maxWidth < NARROW) {
          // A phone: one below the other, each as wide as the card
          Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            forSlot(Modifier.fillMaxWidth())
            forCheck(Modifier.fillMaxWidth())
            tick()
            ask()
          }
        } else {
          // The pickers on one line, the tick and the button on the next (as the mockup has them)
          Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
              Txt(t.blockedSlot, size = 13.sp, color = p.muted)
              forSlot(Modifier.width(220.dp))
              Txt(t.blockedCheck, size = 13.sp, color = p.muted)
              forCheck(Modifier.weight(1f))
            }
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
              tick()
              Spacer(Modifier.weight(1f))
              ask()
            }
          }
        }
      }
      if (slots != null && !logicRunning) Txt(t.blockedNotRunning, size = 12.5.sp, color = p.muted)
      if (confirming) {
        Confirm(
          t.blockedConfirm, t.showIt, danger = true,
          onYes = { confirming = false; BlockedConsent.give(id); lookUp() }, onCancel = { confirming = false },
        )
      }
      if (asking) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
          Working(p.accent)
          Txt(t.blockedAsking, size = 12.5.sp, color = p.muted)
        }
      }
      problem?.let { Txt(it, size = 12.5.sp, color = p.trap) }
      result?.let { top ->
        Divider()
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
          blockedLines(top, all = everyWay).forEach { BlockedRow(it) }
        }
        Txt(blockedSummaryText(top, t), size = 13.sp, weight = FontWeight.SemiBold)
      }
    }
  }
}

/** One line of the chain, indented by its depth, with an [Elbow] on the levels below the check asked about. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun BlockedRow(line: BlockedLine) {
  val p = LocalPalette.current
  val t = LocalTexts.current.sessionAdmin
  Row(Modifier.padding(start = INDENT * (line.depth - 1).coerceAtLeast(0)), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
    if (line.depth > 0 && line.kind != BlockedLineKind.CUT) Elbow(p.muted)
    FlowRow(
      Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(5.dp), verticalArrangement = Arrangement.spacedBy(2.dp),
      itemVerticalAlignment = Alignment.CenterVertically,
    ) {
      when (line.kind) {
        BlockedLineKind.CHECK -> {
          Txt(line.check.orEmpty(), size = LINE_SIZE, weight = FontWeight.Bold)
          Words("·")
          SlotName(line.slot, line.game)
          Words("·")
          val state = line.state ?: BlockedState.BLOCKED
          Words(
            t.blockedState(state),
            when (state) {
              BlockedState.REACHABLE -> p.ok
              BlockedState.BLOCKED -> p.trap
              BlockedState.CHECKED, BlockedState.UNKNOWN -> p.muted
            },
          )
        }
        BlockedLineKind.NEEDS -> {
          if (!line.listed) Words(t.blockedNeeds(line.further))
          // In its classification's colour, as the feed has it
          Txt(line.item.orEmpty(), size = LINE_SIZE, weight = FontWeight.SemiBold, color = p.item(line.flags))
          if (line.slot != null) {
            Arrow(p.muted)
            Words(t.blockedLiesIn)
            SlotName(line.slot, line.game)
            line.check?.let { Words("· $it") }
          } else {
            Words(t.blockedCopies(line.count))
          }
        }
        BlockedLineKind.PLACE -> {
          Words(t.blockedLiesIn)
          SlotName(line.slot, line.game)
          line.check?.let { Words("· $it") }
        }
        BlockedLineKind.HEADING -> {
          val by = line.by ?: BlockedBy.UNCLEAR
          Words(t.blockedHeading(by, line.enough, line.further), if (by == BlockedBy.NEVER) p.trap else p.muted)
        }
        BlockedLineKind.REACHABLE -> {
          GameIconOnly(line.game, size = 14.dp)
          Words(t.blockedReachable(line.slot.orEmpty()), p.ok)
          DrawnIcon(Icon.CHECK, p.ok, 14.dp)
        }
        BlockedLineKind.CHECKED -> Words(t.blockedState(BlockedState.CHECKED))
        BlockedLineKind.NOT_FOLLOWED -> Words(line.note?.let { t.blockedNotFollowed(it) } ?: t.blockedState(BlockedState.UNKNOWN))
        BlockedLineKind.MORE -> Words(t.blockedMore(line.count))
        BlockedLineKind.OTHER_ITEMS -> Words(t.blockedOtherItems(line.count))
        BlockedLineKind.MORE_PLACES -> Words(t.blockedMorePlaces(line.count))
        BlockedLineKind.CUT -> Words(t.blockedCut)
      }
    }
  }
}

/** The chain's words between its names, muted unless [color] says otherwise. */
@Composable
private fun Words(text: String, color: Color = LocalPalette.current.muted) {
  Txt(text, size = LINE_SIZE, color = color)
}

/**
 * The branch mark before a line below the check asked about: a small elbow, down from the line above and across to
 * the line's words (drawn: the app's font has no box-drawing characters).
 */
@Composable
private fun Elbow(color: Color) {
  Canvas(Modifier.size(width = 10.dp, height = 18.dp)) {
    val stroke = 1.5.dp.toPx()
    val x = stroke
    val y = size.height * .6f
    drawLine(color, Offset(x, 0f), Offset(x, y), stroke, StrokeCap.Round)
    drawLine(color, Offset(x, y), Offset(size.width, y), stroke, StrokeCap.Round)
  }
}

/** "Lies in" points on: the chevron turned to the right (the app's font has no arrows), as the spoiler's paths have it. */
@Composable
private fun Arrow(color: Color) {
  Box(Modifier.size(12.dp).rotate(-90f)) { DrawnIcon(Icon.CHEVRON, color, 12.dp) }
}

/** A slot of the chain: its game's small icon where it has one, and its name. */
@Composable
private fun SlotName(name: String?, game: String?) {
  GameIconOnly(game, size = 14.dp)
  Txt(name.orEmpty(), size = LINE_SIZE, weight = FontWeight.SemiBold)
}
