package net.eratiem.randogeddon.webapp.manage

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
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
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch
import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedItemStep
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.BlockedStep
import net.eratiem.randogeddon.shared.CheatNames
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.web.BlockedLine
import net.eratiem.randogeddon.shared.web.BlockedLineKind
import net.eratiem.randogeddon.shared.web.blockedItemLines
import net.eratiem.randogeddon.shared.web.blockedItemPicture
import net.eratiem.randogeddon.shared.web.blockedItemSummaryText
import net.eratiem.randogeddon.shared.web.blockedLines
import net.eratiem.randogeddon.shared.web.blockedPicture
import net.eratiem.randogeddon.shared.web.blockedSummaryText
import net.eratiem.randogeddon.webapp.api.AdminCache
import net.eratiem.randogeddon.webapp.api.Answer
import net.eratiem.randogeddon.webapp.api.load
import net.eratiem.randogeddon.webapp.api.pollWait
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.app.Platform
import net.eratiem.randogeddon.webapp.dashboard.MapSize
import net.eratiem.randogeddon.webapp.dashboard.SegmentedChoice
import net.eratiem.randogeddon.webapp.dashboard.SizeButtons
import net.eratiem.randogeddon.webapp.dashboard.percentEncoded
import net.eratiem.randogeddon.webapp.dashboard.rememberMapSize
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
import net.eratiem.randogeddon.webapp.ui.Selectable
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.Working
import net.eratiem.randogeddon.webapp.ui.card

/** Whether the chain names its checks too, remembered in this browser. */
private const val CHECK_NAMES_KEY = "ap-blocked-checks"

/** Whether the chain is drawn as the whole tree (every way) rather than the short form, remembered in this browser. */
private const val EVERY_WAY_KEY = "ap-blocked-all"

/** Whether an item is asked about rather than a check, remembered in this browser. */
private const val WHAT_KEY = "ap-blocked-what"

/** Whether the answer is drawn as text rather than as the picture, remembered in this browser. */
private const val VIEW_KEY = "ap-blocked-view"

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
 *
 * Since 0.24.14 a switch (Check | Item, remembered) asks about one of the slot's items instead: where its copies still
 * to come lie and what blocks those checks ([blockedItemLines]). The answer is drawn as a picture first
 * ([BlockedPictureView]: slots as panels, the way of what is hovered or kept standing out) or as the text chain
 * (Picture | Text, remembered); the kept ways go with a new answer and stay when only the form changes.
 *
 * Since 0.24.16 the picture has the map's sizes, by the map's two buttons ([SizeButtons], [rememberMapSize]): in its
 * frame in the card, or in a dialog over the whole window (and in full screen) filling all the height its heading (the
 * slot and the check, or the item's own line), the note that the answer was cut and the summary leave it; its frame in
 * the card stays empty meanwhile. Back in the card when the dialog is dismissed, the answer goes or the text is chosen.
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
  var byItem by remember { mutableStateOf(Platform.loadSetting(WHAT_KEY) == "item") }
  var items by remember(id) { mutableStateOf<List<String>?>(null) }
  var item by remember(id) { mutableStateOf<String?>(null) }
  var withNames by remember { mutableStateOf(Platform.loadSetting(CHECK_NAMES_KEY) == "true") }
  // Drawn again from the answer at hand when it changes, without asking again
  var everyWay by remember { mutableStateOf(Platform.loadSetting(EVERY_WAY_KEY) == "true") }
  var asText by remember { mutableStateOf(Platform.loadSetting(VIEW_KEY) == "text") }
  var asking by remember(id) { mutableStateOf(false) }
  var confirming by remember(id) { mutableStateOf(false) }
  var result by remember(id) { mutableStateOf<BlockedStep?>(null) }
  var itemResult by remember(id) { mutableStateOf<BlockedItemStep?>(null) }
  // The ways kept in the picture, by their keys: the same in both forms
  var pins by remember(id) { mutableStateOf(emptySet<String>()) }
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
  // Another slot starts without a check or an item
  LaunchedEffect(slot) {
    locations = null
    location = null
    item = null
  }
  // The slot's items, while an item is asked about: again for another slot
  LaunchedEffect(slot, byItem) {
    items = null
    val s = slot ?: return@LaunchedEffect
    if (!byItem) return@LaunchedEffect
    when (val answer = cache.repository(id).blockedItems(s)) {
      is Answer.Ok -> {
        items = answer.value.items
        if (item != null && item !in answer.value.items) item = null
      }
      is Answer.Failed -> {
        items = emptyList()
        problem = answer.message
      }
    }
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
    val l = location
    val i = item
    if (if (byItem) i == null else l == null) return
    asking = true
    problem = null
    result = null
    itemResult = null
    if (i != null && byItem) {
      scope.launch {
        val answer = cache.repository(id).blockedItem(s, i, withNames)
        // Only for the item still picked: another one picked meanwhile shows nothing of this one
        if (slot == s && byItem && item == i) {
          when (answer) {
            is Answer.Ok -> {
              itemResult = answer.value
              pins = emptySet()
            }
            is Answer.Failed -> problem = answer.message
          }
        }
        asking = false
      }
      return
    }
    if (l == null) return
    scope.launch {
      val answer = cache.repository(id).blocked(s, l, withNames)
      // Only for the check still picked: another one picked meanwhile shows nothing of this one
      if (slot == s && !byItem && location == l) {
        when (answer) {
          is Answer.Ok -> {
            result = answer.value
            pins = emptySet()
          }
          is Answer.Failed -> problem = answer.message
        }
      }
      asking = false
    }
  }
  // Another slot, question, check or item: the chain (or the failure) of the one before goes
  LaunchedEffect(slot, byItem, location, item) {
    result = null
    itemResult = null
    problem = null
  }
  // The picture of the answer at hand, in the form chosen
  val picture = remember(result, itemResult, everyWay) {
    result?.let { blockedPicture(it, everyWay) } ?: itemResult?.let { blockedItemPicture(it, everyWay) }
  }
  // The picture's size, as the map's: its place in the card, over the whole window, or in full screen (left when the
  // section goes)
  val sizing = rememberMapSize(id)
  // Back in the card when the answer goes or another comes (another slot, check or item, a new lookup) or the text is
  // chosen; not when only its form changes (every way)
  LaunchedEffect(result, itemResult, asText) { sizing.change(MapSize.PANEL) }

  Section(t.blockedSection, subtitle = t.blockedSectionSubtitle, actions = { InfoTip(t.blockedTip) }) {
    Column(Modifier.fillMaxWidth().card(p).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
      val ready = slot != null && (if (byItem) item != null else location != null) && !asking && !confirming && logicRunning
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
      val forItem: @Composable (Modifier) -> Unit = { modifier ->
        val names = items
        SearchableSelect(
          names.orEmpty().map { Triple<String?, String, String>(it, it, "") }, item, { item = it },
          modifier, chip = false, minHeight = CONTROL_HEIGHT,
          placeholder = when {
            slot == null -> t.blockedPickSlotFirst
            names == null -> "…"
            names.isEmpty() -> t.blockedNoItems
            else -> t.blockedPickItem
          },
        )
      }
      // A check or an item: as the map's filter has its choices
      val what: @Composable () -> Unit = {
        SegmentedChoice(listOf(false to t.blockedCheck, true to t.blockedItem), byItem, {
          byItem = it
          Platform.saveSetting(WHAT_KEY, if (it) "item" else null)
        }, small = true)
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
        Button(if (byItem) t.blockedAskItem else t.blockedAsk, enabled = ready) {
          if (BlockedConsent.given(id)) lookUp() else confirming = true
        }
      }
      BoxWithConstraints(Modifier.fillMaxWidth()) {
        if (maxWidth < NARROW) {
          // A phone: one below the other, each as wide as the card
          Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            forSlot(Modifier.fillMaxWidth())
            what()
            if (byItem) forItem(Modifier.fillMaxWidth()) else forCheck(Modifier.fillMaxWidth())
            tick()
            ask()
          }
        } else {
          // The slot and the switch on one line, the check or the item on the next, the ticks and the button on the
          // last (as the mockup has them)
          Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
              Txt(t.blockedSlot, size = 13.sp, color = p.muted)
              forSlot(Modifier.width(220.dp))
              what()
            }
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
              Txt(if (byItem) t.blockedItem else t.blockedCheck, size = 13.sp, color = p.muted)
              if (byItem) forItem(Modifier.weight(1f)) else forCheck(Modifier.weight(1f))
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
      // The answer at hand: its lines and its summary in the words of a check's or an item's
      val checkAnswer = result
      val itemAnswer = itemResult
      val answered = when {
        checkAnswer != null -> blockedLines(checkAnswer, all = everyWay) to blockedSummaryText(checkAnswer, t)
        itemAnswer != null -> blockedItemLines(itemAnswer, all = everyWay) to blockedItemSummaryText(itemAnswer, t)
        else -> null
      }
      if (picture != null && answered != null) {
        val (lines, summary) = answered
        Divider()
        // The picture first, or the text chain; at the line's end the picture's sizes, as the map has them
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
          SegmentedChoice(listOf(false to t.blockedPicture, true to t.blockedText), asText, {
            asText = it
            Platform.saveSetting(VIEW_KEY, if (it) "text" else null)
          }, small = true)
          if (!asText) {
            InfoTip(t.blockedPictureTip)
            Spacer(Modifier.weight(1f))
            SizeButtons(sizing.size, sizing::change)
          }
        }
        if (asText) {
          Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { lines.forEach { BlockedRow(it) } }
        } else {
          // An item's own line above its picture (the picture starts at its pill)
          if (itemAnswer != null) lines.firstOrNull()?.let { BlockedRow(it) }
          // Over the window its frame stays here empty, so the card keeps its height
          BlockedPictureView(picture, pins, away = sizing.size != MapSize.PANEL) { pins = it }
          if (picture.cut) Txt(t.blockedCut, size = 12.5.sp, color = p.muted)
          // Over the whole window (and in full screen): what was asked about above it, its own buttons take it back
          if (sizing.size != MapSize.PANEL) {
            Dialog(onDismissRequest = { sizing.change(MapSize.PANEL) }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
              Selectable {
                Column(Modifier.fillMaxSize().background(p.panel).padding(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                  Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (checkAnswer != null) {
                      // The slot, then the check on one line, cut where it doesn't fit
                      Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                        SlotName(checkAnswer.slotName, checkAnswer.game)
                        Words("·")
                        Txt(checkAnswer.location.orEmpty(), size = LINE_SIZE, weight = FontWeight.Bold, maxLines = 1, modifier = Modifier.weight(1f))
                      }
                    } else {
                      // The item's own line, as above the picture in the card
                      Box(Modifier.weight(1f)) { lines.firstOrNull()?.let { BlockedRow(it) } }
                    }
                    InfoTip(t.blockedPictureTip)
                    SizeButtons(sizing.size, sizing::change)
                  }
                  Box(Modifier.weight(1f).fillMaxWidth()) { BlockedPictureView(picture, pins, fill = true) { pins = it } }
                  if (picture.cut) Txt(t.blockedCut, size = 12.5.sp, color = p.muted)
                  Txt(summary, size = 13.sp, weight = FontWeight.SemiBold)
                }
              }
            }
          }
        }
        Txt(summary, size = 13.sp, weight = FontWeight.SemiBold)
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
        BlockedLineKind.ITEM -> {
          // The item asked about in its classification's colour, whose it is, how many copies are still to come
          Txt(line.item.orEmpty(), size = LINE_SIZE, weight = FontWeight.Bold, color = p.item(line.flags))
          Words("·")
          SlotName(line.slot, line.game)
          Words("·")
          when {
            line.count > 0 -> Words(t.blockedItemCopies(line.count), p.text)
            line.placed == 0 -> Words(t.blockedItemNotInSeed)
            else -> Words(t.blockedItemAllFound, p.ok)
          }
        }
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
