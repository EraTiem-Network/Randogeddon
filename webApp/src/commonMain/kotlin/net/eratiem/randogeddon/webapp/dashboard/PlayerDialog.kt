package net.eratiem.randogeddon.webapp.dashboard

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch
import net.eratiem.randogeddon.shared.AvailableBy
import net.eratiem.randogeddon.shared.CheckRange
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.ReceivedItemRange
import net.eratiem.randogeddon.shared.ReceivedItemView
import net.eratiem.randogeddon.shared.SentItemRange
import net.eratiem.randogeddon.shared.SentItemView
import net.eratiem.randogeddon.webapp.api.loadRange
import net.eratiem.randogeddon.webapp.ui.RangeAnswer
import net.eratiem.randogeddon.webapp.ui.WindowedColumn
import net.eratiem.randogeddon.webapp.ui.WindowedRows
import net.eratiem.randogeddon.shared.PlayerSummary
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.i18n.decimal
import net.eratiem.randogeddon.shared.i18n.duration
import net.eratiem.randogeddon.shared.i18n.number
import net.eratiem.randogeddon.shared.web.logicPollMs
import net.eratiem.randogeddon.shared.web.countsByPack
import net.eratiem.randogeddon.shared.web.itemGridWith
import net.eratiem.randogeddon.shared.web.shownAvailable
import net.eratiem.randogeddon.webapp.api.PackAnswer
import net.eratiem.randogeddon.webapp.api.SessionSource
import net.eratiem.randogeddon.webapp.api.pollWait
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.app.Platform
import net.eratiem.randogeddon.webapp.app.clock
import net.eratiem.randogeddon.webapp.ui.DialogCard
import net.eratiem.randogeddon.webapp.ui.DialogSection
import net.eratiem.randogeddon.webapp.ui.Divider
import net.eratiem.randogeddon.webapp.ui.Dot
import net.eratiem.randogeddon.webapp.ui.DrawnIcon
import net.eratiem.randogeddon.webapp.ui.FilterField
import net.eratiem.randogeddon.webapp.ui.GameChip
import net.eratiem.randogeddon.webapp.ui.Icon
import net.eratiem.randogeddon.webapp.ui.IconButton
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.PageButton
import net.eratiem.randogeddon.webapp.ui.Selectable
import net.eratiem.randogeddon.webapp.ui.Tip
import net.eratiem.randogeddon.webapp.ui.TwoColumns
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.scrolling

/** The slot panel's tabs: its checks (available, remaining), its map, its items (sent, received), its connections. */
internal enum class WorldTab(val key: String) { CHECKS("checks"), MAP("map"), TRANSPORTED("transported"), CONNECTIONS("connections") }

/**
 * One world as a dialog; see [WorldDetail]. [changed]: what of the slot, when it changes, has its detail loaded anew
 * (its [PlayerSummary]); without it, every new [version] of the session. [world]: its [PlayerSummary], for what its
 * detail doesn't say (whether it is finishable and not done).
 */
@Composable
fun PlayerDialog(
  slot: Int, version: Long, repository: SessionSource, onClose: () -> Unit, changed: Any? = version, world: PlayerSummary? = null,
) {
  Dialog(onDismissRequest = onClose, properties = DialogProperties(usePlatformDefaultWidth = false)) {
    // A dialog is its own window: its text needs its own selection
    Selectable { WorldDetail(slot, version, repository, onClose, back = false, changed = changed, world = world) }
  }
}

/** The part of a summary whose change has [slot]'s detail loaded anew: its own numbers ([PlayerSummary]). */
fun Summary.slotChanges(slot: Int): PlayerSummary? = players.firstOrNull { it.slot == slot }

/**
 * One world: its progress and time, then in tabs its checks (available now, the rest remaining), its map, its items
 * (sent, received) and its connection log; loaded again when [changed] changes while it is shown (the slot's numbers,
 * [slotChanges]: a push about another slot doesn't download this one's whole detail). [back]: shown inside another
 * view (a person), so the button goes back instead of closing. [world]: its [PlayerSummary], if at hand: the finishable
 * pill before its numbers' pills.
 */
@Composable
fun WorldDetail(
  slot: Int, version: Long, repository: SessionSource, onClose: () -> Unit, back: Boolean, changed: Any? = version,
  world: PlayerSummary? = null,
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  var detail by remember(slot) { mutableStateOf<PlayerDetail?>(null) }
  var chosen by remember(slot) { mutableStateOf(WorldTab.CHECKS) }
  var checksQuery by remember(slot) { mutableStateOf("") }
  var itemsQuery by remember(slot) { mutableStateOf("") }
  LaunchedEffect(slot, changed) {
    repository.player(slot)?.let { detail = it }
  }
  // Looked up for every location shown: made once a detail. The maps' is the session's logic's (*Our logic*); the
  // Checks tab lists the pack's where the count is the pack's, and the rest of the remaining checks beside it
  val availableSet = remember(detail) { detail?.availableLocations?.toSet().orEmpty() }
  val missingSet = remember(detail) { detail?.missing?.toSet().orEmpty() }
  val listedAvailable = remember(detail) { detail?.let(::shownAvailable).orEmpty() }
  val listedSet = remember(listedAvailable) { listedAvailable.toSet() }
  val rest = remember(detail, listedSet) { detail?.missing?.filter { it !in listedSet }.orEmpty() }
  // The long lists by ranges from the server, searched there as a whole; asked again where shown on each change
  val base = repository.base
  fun checks(list: String) = base?.let { b ->
    WindowedRows { from, count ->
      loadRange("$b/player/$slot/checks?list=$list", from, count, checksQuery, CheckRange.serializer()) { RangeAnswer(it.total, it.from, it.checks) }
    }
  }
  val availableRows = remember(slot, base, checksQuery) { checks("available") }
  val restRows = remember(slot, base, checksQuery) { checks("missing") }
  val sentRows = remember(slot, base, itemsQuery) {
    base?.let { b ->
      WindowedRows { from, count ->
        loadRange("$b/player/$slot/items?list=sent", from, count, itemsQuery, SentItemRange.serializer()) { RangeAnswer(it.total, it.from, it.items) }
      }
    }
  }
  val receivedRows = remember(slot, base, itemsQuery) {
    base?.let { b ->
      WindowedRows { from, count ->
        loadRange("$b/player/$slot/items?list=received", from, count, itemsQuery, ReceivedItemRange.serializer()) { RangeAnswer(it.total, it.from, it.items) }
      }
    }
  }
  val firstChange = remember(slot) { changed }
  LaunchedEffect(changed) {
    if (changed != firstChange) listOfNotNull(availableRows, restRows, sentRows, receivedRows).forEach { it.refresh() }
  }
  // Which logic counts its available checks, while a change of it is on the way: shown at once, the detail's own again
  // once it is loaded anew (or the change failed)
  val scope = rememberCoroutineScope()
  var choosing by remember(slot) { mutableStateOf<AvailableBy?>(null) }
  fun chooseAvailableBy(by: AvailableBy) {
    if (choosing != null) return
    choosing = by
    scope.launch {
      if (repository.availableBy(slot, by)) {
        repository.player(slot)?.let { detail = it }
        listOfNotNull(availableRows, restRows).forEach { it.refresh() }
      }
      choosing = null
    }
  }
  // The map's size: larger than its panel it lies over the whole window, and at its largest the page is in full
  // screen. Esc leaves full screen past the page: the map stays over the window then ([rememberMapSize])
  val sizing = rememberMapSize(slot)
  val mapSize = sizing.size
  // The game's map from its tracker pack, its choice and zoom: the same in the panel and over the window. Asked for
  // once the map is shown; asked again while it couldn't be had (not when its game has none)
  val mapState = remember(slot) { SlotMapState() }
  val mapShown = chosen == WorldTab.MAP || mapSize != MapSize.PANEL
  LaunchedEffect(slot, changed, mapShown) {
    if (mapShown && (mapState.pack == null || mapState.pack == PackAnswer.Failed)) mapState.pack = repository.pack(slot)
  }
  // The pack's own logic while the game's map is shown (in the panel or over the window, one loop for both), or the
  // pack's item grid (with the pack's views, [itemGridWith]): every 3 seconds, every 15 while there is none (a pack or PopTracker
  // may come). The items' states are asked for only while the grid is shown: in the panel's Map tab, or over the
  // window unless hidden there
  val packFound = (mapState.pack as? PackAnswer.Found)?.map
  val gameMapShown = MapSource.game && packFound?.maps?.isNotEmpty() == true
  val gridShown = hasItemGrid(packFound?.items) && itemGridWith(MapSource.view, packFound?.maps?.isNotEmpty() == true) &&
    (if (mapSize == MapSize.PANEL) chosen == WorldTab.MAP else MapSource.items)
  val logicAsked = mapShown && (gameMapShown || gridShown)
  LaunchedEffect(slot, logicAsked, gridShown) {
    if (!logicAsked) return@LaunchedEffect
    while (true) {
      val logic = repository.packLogic(slot, items = gridShown)
      mapState.take(logic)
      pollWait(logicPollMs(logic))
    }
  }
  fun sizeMap(size: MapSize) = sizing.change(size)

  val d = detail
  val percent = if (d == null) 0.0 else percentOf(d.checked, d.total)
  // The map as wide as the window lets it be
  DialogCard(if (chosen == WorldTab.MAP) 1600.dp else 900.dp, header = {
    if (d != null) GameChip(d.game, size = 40.dp)
    Column(Modifier.weight(1f)) {
      Txt(d?.name ?: "…", size = 17.sp, weight = FontWeight.SemiBold)
      if (d != null) Txt(t.dialogs.slotHeading(d.game, d.checked, d.total, t.decimal(percent)), size = 12.5.sp, color = p.muted)
    }
    IconButton(onClose, if (back) Icon.BACK else Icon.CLOSE, label = if (back) t.dialogs.back else t.dialogs.close)
  }) { available ->
    val twoColumns = available >= 700.dp
    if (d == null) {
      Txt(t.dialogs.loading, color = p.muted, modifier = Modifier.padding(16.dp))
      return@DialogCard
    }
    val now = Platform.now()
    val open = d.sessions.lastOrNull()?.takeIf { it.end == null }
    val played = d.sessions.sumOf { (it.end ?: now) - it.start }
    Column(Modifier.scrolling().padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
      Bars(Progress.of(d), height = 8.dp)
      // Its numbers, and at the row's end which logic counts its available checks, for who may change that (the pack's
      // mark at the count says it to everyone else)
      val switched = (choosing ?: d.availableBy)?.takeIf { d.availableByChangeable }
      if (switched != null && twoColumns) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
          FlowRow(
            Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(4.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
          ) {
            world?.let { FinishablePill(it) }
            ProgressPills(Progress.of(d))
          }
          AvailableBySwitch(switched, ::chooseAvailableBy)
        }
      } else {
        // Narrow: after the pills, on a line of its own where they leave no room
        FlowRow(
          horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp),
          itemVerticalAlignment = Alignment.CenterVertically,
        ) {
          world?.let { FinishablePill(it) }
          ProgressPills(Progress.of(d))
          if (switched != null) AvailableBySwitch(switched, ::chooseAvailableBy)
        }
      }
      // Time facts of this world
      Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Fact(t.dialogs.played, t.duration(played))
        Fact(t.dialogs.sessions, "${d.sessions.size}")
        Fact(t.dialogs.status, if (open != null) t.dialogs.online else t.dialogs.offline, if (open != null) p.ok else p.muted)
        if (repository.pointHints) d.hintPoints?.let { Fact(t.dialogs.hintPoints, "$it") }
      }
      FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        WorldTab.entries.forEach { tab -> PageButton(t.dialogs.tab(tab.key), tab == chosen) { chosen = tab } }
      }
      // Its logic's rebuild doesn't fit its seed: above its checks and its map, the warning and why
      val mismatch = d.logicMismatch?.let { t.dashboard.mismatchBanner(it) }
      when (chosen) {
        WorldTab.CHECKS -> {
          mismatch?.let { WarningBanner(it) }
          FilterField(checksQuery, { checksQuery = it }, t.dialogs.filter, Modifier.fillMaxWidth())
          val matches = { name: String -> checksQuery.isBlank() || name.contains(checksQuery, ignoreCase = true) }
          TwoColumns(twoColumns, 16.dp, {
            // What its logic reaches now: the pack's where its count is the pack's, with the pack's mark and note (current or
            // the last known by the pack alone, muted then as the dashboard's pill)
            val shown = listedAvailable.filter(matches)
            // By the slot's choice where both logics know its count
            val byPack = countsByPack(d)
            val packLive = d.availablePack == true
            val packTip = if (packLive) t.dashboard.availablePackTip else t.dashboard.availablePackLastKnown
            val rowColor = if (byPack && !packLive) p.muted else p.ok
            val count = shownCount(checksQuery, listedAvailable.size, availableRows, shown.size)
            if (byPack) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
              DialogSection(t.dialogs.availableChecks(count))
              // The heading's space below it, so that the mark stands beside its text
              Box(Modifier.padding(bottom = 8.dp)) { Tip(packTip) { DrawnIcon(Icon.MAP, rowColor, 12.dp) } }
            } else DialogSection(t.dialogs.availableChecks(count))
            val availableRow: @Composable (String) -> Unit = { location ->
              ListRow {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                  Tip(if (byPack) packTip else t.dashboard.availableTip) { DrawnIcon(Icon.SIGNPOST, rowColor, 12.dp) }
                  Txt(location, size = 13.sp, color = rowColor)
                }
              }
            }
            when {
              d.available == null && !byPack -> Txt(t.dialogs.availableUnknown, size = 13.sp, color = p.muted)
              availableRows != null -> WindowedColumn(availableRows, empty = { Txt(t.dialogs.nothingYet, size = 13.sp, color = p.muted) }, row = availableRow)
              shown.isEmpty() -> Txt(t.dialogs.nothingYet, size = 13.sp, color = p.muted)
              else -> WindowedColumn(shown, row = availableRow)
            }
          }, {
            // The rest of its remaining checks
            val shown = rest.filter(matches)
            DialogSection(t.dialogs.remainingChecks(shownCount(checksQuery, rest.size, restRows, shown.size)))
            val restRow: @Composable (String) -> Unit = { location -> ListRow { Txt(location, size = 13.sp) } }
            when {
              d.missing.isEmpty() -> Txt(t.dialogs.allDone, size = 13.sp, color = p.ok)
              restRows != null -> WindowedColumn(restRows, empty = { Txt(t.dialogs.nothingYet, size = 13.sp, color = p.muted) }, row = restRow)
              shown.isEmpty() -> Txt(t.dialogs.nothingYet, size = 13.sp, color = p.muted)
              else -> WindowedColumn(shown, row = restRow)
            }
          })
        }
        WorldTab.MAP -> {
          mismatch?.let { WarningBanner(it) }
          SlotMap(d, missingSet, availableSet, mapState, MapSize.PANEL, ::sizeMap)
        }
        WorldTab.TRANSPORTED -> {
          FilterField(itemsQuery, { itemsQuery = it }, t.dialogs.filter, Modifier.fillMaxWidth())
          TwoColumns(twoColumns, 16.dp, {
            // What its locations held, and whom it went to
            val shown = d.sentItems.filter {
              itemsQuery.isBlank() || "${it.item} ${it.to} ${it.location}".contains(itemsQuery, ignoreCase = true)
            }
            DialogSection(t.dialogs.sentItems(shownCount(itemsQuery, d.sentItems.size, sentRows, shown.size)))
            val sentRow: @Composable (SentItemView) -> Unit = { i ->
              ListRow {
                Txt(buildAnnotatedString {
                  withStyle(SpanStyle(fontWeight = FontWeight.SemiBold, color = p.item(i.flags))) { append(i.item) }
                  withStyle(SpanStyle(color = p.muted)) { append(t.dialogs.to(i.to, i.location)) }
                }, size = 13.sp)
              }
            }
            when {
              sentRows != null -> WindowedColumn(sentRows, empty = { Txt(t.dialogs.nothingYet, size = 13.sp, color = p.muted) }, row = sentRow)
              shown.isEmpty() -> Txt(t.dialogs.nothingYet, size = 13.sp, color = p.muted)
              else -> WindowedColumn(shown, row = sentRow)
            }
          }, {
            val shown = d.items.asReversed().filter {
              itemsQuery.isBlank() || "${it.item} ${it.from} ${it.location}".contains(itemsQuery, ignoreCase = true)
            }
            DialogSection(t.dialogs.receivedItems(shownCount(itemsQuery, d.items.size, receivedRows, shown.size)))
            val receivedRow: @Composable (ReceivedItemView) -> Unit = { i ->
              ListRow {
                Txt(buildAnnotatedString {
                  withStyle(SpanStyle(fontWeight = FontWeight.SemiBold, color = p.item(i.flags))) { append(i.item) }
                  withStyle(SpanStyle(color = p.muted)) {
                    append(t.dialogs.from(i.from, i.location.takeIf { it.isNotEmpty() }))
                  }
                }, size = 13.sp)
              }
            }
            when {
              receivedRows != null -> WindowedColumn(receivedRows, empty = { Txt(t.dialogs.nothingYet, size = 13.sp, color = p.muted) }, row = receivedRow)
              shown.isEmpty() -> Txt(t.dialogs.nothingYet, size = 13.sp, color = p.muted)
              else -> WindowedColumn(shown, row = receivedRow)
            }
          })
        }
        WorldTab.CONNECTIONS -> Column {
          DialogSection(t.dialogs.connections(d.sessions.size))
          if (d.sessions.isEmpty()) Txt(t.dialogs.noClientYet, size = 13.sp, color = p.muted)
          WindowedColumn(d.sessions.asReversed()) { c ->
            ListRow {
              Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Dot(if (c.end == null) p.ok else p.muted, 7.dp)
                Txt(
                  t.dialogs.connection(c.implicit, t.clock(c.start), c.end?.let { t.clock(it) }),
                  size = 13.sp, modifier = Modifier.weight(1f),
                )
                Txt(t.duration((c.end ?: now) - c.start), size = 12.5.sp, color = p.muted)
              }
            }
          }
        }
      }
    }
  }
  // The map over the whole window (and in full screen): the slot's name above it, its own buttons take it back
  if (mapSize != MapSize.PANEL && d != null) {
    Dialog(onDismissRequest = { sizeMap(MapSize.PANEL) }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
      Selectable {
        Column(Modifier.fillMaxSize().background(p.panel).padding(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
          Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            GameChip(d.game, size = 30.dp)
            Txt(d.name, size = 15.sp, weight = FontWeight.SemiBold, maxLines = 1)
            Txt(t.dialogs.slotHeading(d.game, d.checked, d.total, t.decimal(percent)), size = 12.5.sp, color = p.muted, maxLines = 1)
          }
          d.logicMismatch?.let { WarningBanner(t.dashboard.mismatchBanner(it)) }
          SlotMap(d, missingSet, availableSet, mapState, mapSize, ::sizeMap)
        }
      }
    }
  }
}

/**
 * The count in a list's heading: all of its [all] without a [query]; with one, those found: the server's for its whole
 * list where [rows] come from it ([WindowedRows.total], known after its first answer), else the [shown] ones.
 */
private fun shownCount(query: String, all: Int, rows: WindowedRows<*>?, shown: Int): Int =
  if (query.isBlank()) all else rows?.total ?: shown

/**
 * Which logic counts the slot's available checks ([PlayerDetail.availableBy]), where both know them: its tracker pack's
 * own or the session's, for everyone who sees the slot. [value]: the one in use (the new one while its change is on the
 * way).
 */
@Composable
private fun AvailableBySwitch(value: AvailableBy, onChange: (AvailableBy) -> Unit) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
    Txt(t.dashboard.availableBy, size = 12.5.sp, color = p.muted, maxLines = 1)
    Tip(t.dashboard.availableByTip) {
      // The pack's as `true`: the way Segments takes its two choices
      Segments(
        listOf(true to t.dashboard.availableByPack, false to t.dashboard.availableByOurs), value == AvailableBy.PACK,
      ) { pack -> onChange(if (pack) AvailableBy.PACK else AvailableBy.OURS) }
    }
  }
}

@Composable
private fun ListRow(content: @Composable () -> Unit) {
  Column(Modifier.fillMaxWidth()) {
    Column(Modifier.padding(vertical = 4.dp)) { content() }
    Divider()
  }
}
