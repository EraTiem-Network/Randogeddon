package net.eratiem.randogeddon.webapp.dashboard

import net.eratiem.randogeddon.shared.EventRange
import net.eratiem.randogeddon.shared.FeedKind
import net.eratiem.randogeddon.shared.feedOf
import net.eratiem.randogeddon.shared.web.pathSegment
import net.eratiem.randogeddon.webapp.api.loadRange
import net.eratiem.randogeddon.webapp.ui.RangeAnswer
import net.eratiem.randogeddon.webapp.ui.WindowedColumn
import net.eratiem.randogeddon.webapp.ui.WindowedRows
import net.eratiem.randogeddon.shared.web.feedSlot
import net.eratiem.randogeddon.webapp.ui.GameIconImages
import net.eratiem.randogeddon.webapp.ui.GameIconOnly
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import net.eratiem.randogeddon.shared.EventType
import net.eratiem.randogeddon.shared.FeedEvent
import net.eratiem.randogeddon.shared.ItemFlags
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.i18n.FeedTexts
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.number
import net.eratiem.randogeddon.webapp.app.LocalFontChange
import net.eratiem.randogeddon.webapp.app.LocalFonts
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.app.Platform
import net.eratiem.randogeddon.webapp.app.appendTemplate
import net.eratiem.randogeddon.webapp.app.clock
import net.eratiem.randogeddon.webapp.app.fill
import net.eratiem.randogeddon.webapp.app.inChange
import net.eratiem.randogeddon.webapp.ui.Divider
import net.eratiem.randogeddon.webapp.ui.Dot
import net.eratiem.randogeddon.webapp.ui.DrawnIcon
import net.eratiem.randogeddon.webapp.ui.FilterField
import net.eratiem.randogeddon.webapp.ui.Icon
import net.eratiem.randogeddon.webapp.ui.IconButton
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.Section
import net.eratiem.randogeddon.webapp.ui.Select
import net.eratiem.randogeddon.webapp.ui.Tip
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.card
import net.eratiem.randogeddon.webapp.ui.scrolling

private const val FEED_VISIBLE_KEY = "ap-feed-visible"
private const val FEED_POSITION_KEY = "ap-feed-position"
private const val FEED_PINNED_KEY = "ap-feed-pinned"
private const val FEED_FOLDED_KEY = "ap-feed-folded"
private const val FEED_AT_KEY = "ap-feed-at"

/**
 * Per viewer, remembered in the browser: the live feed is visible and on the right unless changed; pinned, it is
 * a floating window on every view, folded or not, where it was moved to.
 */
internal object FeedSettings {
  var visible: Boolean by mutableStateOf(Platform.loadSetting(FEED_VISIBLE_KEY) != "false")
    private set
  var position: FeedPosition by mutableStateOf(
    FeedPosition.entries.firstOrNull { it.name == Platform.loadSetting(FEED_POSITION_KEY) } ?: FeedPosition.RIGHT,
  )
    private set

  fun show(visible: Boolean) {
    this.visible = visible
    Platform.saveSetting(FEED_VISIBLE_KEY, visible.toString())
  }

  var pinned: Boolean by mutableStateOf(Platform.loadSetting(FEED_PINNED_KEY) == "true")
    private set
  var folded: Boolean by mutableStateOf(Platform.loadSetting(FEED_FOLDED_KEY) == "true")
    private set
  /** Where the floating window's top left corner was moved to (dp); `null`: not yet (the bottom right). */
  var floatingAt: Offset? by mutableStateOf(
    Platform.loadSetting(FEED_AT_KEY)?.split(',')?.mapNotNull { it.toFloatOrNull() }?.takeIf { it.size == 2 }?.let { Offset(it[0], it[1]) },
  )
    private set

  fun place(position: FeedPosition) {
    this.position = position
    Platform.saveSetting(FEED_POSITION_KEY, position.name)
  }

  fun pin(pinned: Boolean) {
    this.pinned = pinned
    Platform.saveSetting(FEED_PINNED_KEY, pinned.toString())
  }

  fun fold(folded: Boolean) {
    this.folded = folded
    Platform.saveSetting(FEED_FOLDED_KEY, folded.toString())
  }

  fun moveTo(at: Offset) {
    floatingAt = at
  }

  /** Remembers where it was moved to (once a move ends, not at each step of it). */
  fun keepPlace() {
    Platform.saveSetting(FEED_AT_KEY, floatingAt?.let { "${it.x.toInt()},${it.y.toInt()}" })
  }

  /** Back to the defaults (without a login). */
  fun reset() {
    visible = true
    position = FeedPosition.RIGHT
    pinned = false
    folded = false
    floatingAt = null
    Platform.saveSetting(FEED_VISIBLE_KEY, null)
    Platform.saveSetting(FEED_POSITION_KEY, null)
    Platform.saveSetting(FEED_PINNED_KEY, null)
    Platform.saveSetting(FEED_FOLDED_KEY, null)
    Platform.saveSetting(FEED_AT_KEY, null)
  }
}
/** The feed beside the players: a quarter of the page's column, from 440 to 640 dp. */
internal fun feedWidth(contentWidth: Dp): Dp = (contentWidth * 0.25f).coerceIn(440.dp, 640.dp)

enum class FeedPosition { RIGHT, LEFT, BELOW }

internal fun FeedPosition.label(t: Texts): String = when (this) {
  FeedPosition.RIGHT -> t.feed.placeRight
  FeedPosition.LEFT -> t.feed.placeLeft
  FeedPosition.BELOW -> t.feed.placeBelow
}
internal val WIDE = 1100.dp
internal val GAP = 16.dp
/** *Your connection* beside the tiles: with the bridge open beside the rest, or one column (folded, or not playing). */
internal val CONNECTION_WIDE = 720.dp
internal val CONNECTION_NARROW = 420.dp
/** The tiles' room beside *Your connection*: three of them (at least 160 dp each) in a row; with less, it goes above. */
internal val STATS_BESIDE = 160.dp * 3 + 12.dp * 2
/** The side feed is never shorter than this, even next to a single small person card. */
internal val MIN_SIDE_HEIGHT = 420.dp

/** How many lines an event's text has at most: a chat line can be long, and every viewer's feed shows it. */
private const val EVENT_LINES = 6

/** The filter's name. */
private fun FeedKind.label(f: FeedTexts): String = when (this) {
  FeedKind.ALL -> f.allEvents
  FeedKind.PROGRESSION -> f.progression
  FeedKind.ITEMS -> f.items
  FeedKind.KEYS -> f.keysAndGoals
  FeedKind.HINTS -> f.hints
  FeedKind.LINKS -> f.links
  FeedKind.OTHER -> f.connectionsAndChat
}

/** The live feed; [onPosition] and [onHide] `null`: without the buttons to place or hide it (a past session). */
@Composable
internal fun Feed(
  s: Summary,
  modifier: Modifier,
  position: FeedPosition,
  /** Beside players and hints: the given height is filled and the list scrolls inside. */
  fillHeight: Boolean,
  onPosition: ((FeedPosition) -> Unit)?,
  onHide: (() -> Unit)?,
  /** `null`: the live feed's. */
  title: String? = null,
  /** Pins it (a window over every view, see [FloatingFeed]) or takes the pin off; `null`: it can't be pinned here. */
  onPin: ((Boolean) -> Unit)? = null,
) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  // The position picker's height, so the buttons next to it are as tall
  var pickerHeight by remember { mutableStateOf(26.dp) }
  val density = LocalDensity.current
  Section(title ?: t.feed.title, modifier, subtitle = t.feed.newestFirst, actions = {
    if (onPin != null) Tip(if (FeedSettings.pinned) t.feed.unpin else t.feed.pin) {
      IconButton(
        { onPin(!FeedSettings.pinned) }, Icon.PIN, Modifier.size(pickerHeight),
        tint = if (FeedSettings.pinned) p.accent else null,
      )
    }
    if (onPosition != null) {
      Select(
        FeedPosition.entries.map { it to it.label(t) }, position, onPosition,
        Modifier.onSizeChanged { pickerHeight = with(density) { it.height.toDp() } },
      )
    }
    if (onHide != null) IconButton(onHide, Icon.CLOSE, Modifier.size(pickerHeight), label = t.feed.hide)
  }) {
    FeedBody(s, Modifier.fillMaxWidth().then(if (fillHeight) Modifier.weight(1f) else Modifier).card(p), position, fillHeight)
  }
}

/** The feed itself: its filters, its events a page at a time, the pages' arrows. */
@Composable
internal fun FeedBody(s: Summary, modifier: Modifier, position: FeedPosition, fillHeight: Boolean) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  // The filters are the session's: another session starts without them (its slots have other numbers)
  val session = s.sessionId
  var who by remember(session) { mutableStateOf<Int?>(null) }
  var kind by remember(session) { mutableStateOf(FeedKind.ALL) }
  var query by remember(session) { mutableStateOf("") }
  val q = query.trim()
  val base = FeedSource.watchBase ?: session?.let { "api/sessions/${it.pathSegment()}" }
  // By ranges from the server (all it keeps, filtered there as a whole), new ones on top as they come; without a
  // session's path the events of the state
  val rows = remember(base, who, kind, q) {
    base?.let { b ->
      val slots = who?.let { "&slots=$it" }.orEmpty()
      WindowedRows { from, count ->
        loadRange("$b/events?kind=${kind.key}$slots", from, count, q, EventRange.serializer()) { RangeAnswer(it.total, it.from, it.events) }
      }
    }
  }
  val filterSlots = who?.let { setOf(it) }
  LiveEvents(rows, s.events, filterSlots, kind, q)
  val events = remember(s.events, who, kind, q) { if (rows == null) feedOf(s.events, filterSlots, kind, q) else emptyList() }
  Column(modifier) {
    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
      Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Select(listOf<Pair<Int?, String>>(null to t.feed.everyone) + s.players.map { it.slot to it.name }, who, { who = it })
        Select(FeedKind.entries.map { it to it.label(t.feed) }, kind, { kind = it })
      }
      FilterField(query, { query = it.take(100) }, t.common.search, Modifier.fillMaxWidth(), clearable = true)
    }
    Divider()
    val all = who == null && kind == FeedKind.ALL && q.isEmpty()
    val nothing: @Composable () -> Unit = {
      Txt(if (all) t.feed.nothingYet else t.feed.nothingFound, color = p.muted, modifier = Modifier.padding(16.dp))
    }
    val icons = GameIconImages.paths.orEmpty()
    val iconRoom = s.players.any { it.game in icons }
    val row: @Composable (FeedEvent) -> Unit = { e ->
      FeedRow(e, feedSlot(e)?.let { slot -> s.players.firstOrNull { it.slot == slot }?.game }, iconRoom)
    }
    val listModifier = (if (fillHeight) Modifier.weight(1f) else Modifier).padding(vertical = 4.dp)
    val most = if (fillHeight) null else if (position == FeedPosition.BELOW) 520.dp else 640.dp
    when {
      rows != null -> WindowedColumn(rows, listModifier, maxHeight = most, empty = nothing, row = row)
      events.isEmpty() -> nothing()
      else -> WindowedColumn(events, listModifier, maxHeight = most, key = { it.id }, row = row)
    }
  }
}

/** Where the feed's events come from by ranges on a share link's page (its path); `null`: a session's own. */
internal object FeedSource {
  var watchBase: String? = null
}

/**
 * The events of the live state ([events], oldest first) that are newer than [rows] has, put on top of it as they
 * come: those the feed's filters ([slots], [kind], [q]) show. Before the first answer: none (it has them).
 */
@Composable
internal fun LiveEvents(rows: WindowedRows<FeedEvent>?, events: List<FeedEvent>, slots: Set<Int>?, kind: FeedKind, q: String) {
  if (rows == null) return
  val seen = remember(rows) { longArrayOf(events.lastOrNull()?.id ?: 0L) }
  val newest = events.lastOrNull()?.id
  LaunchedEffect(rows, newest) {
    if (rows.total == null) return@LaunchedEffect
    val after = maxOf(seen[0], rows[0]?.id ?: 0L)
    seen[0] = maxOf(after, newest ?: 0L)
    rows.insert(feedOf(events.filter { it.id > after }, slots, kind, q))
  }
}

/** The floating feed's size at most, and its head's height (what is left of it folded). */
private val FLOAT_WIDTH = 440.dp
private val FLOAT_HEIGHT = 560.dp
private val FLOAT_EDGE = 8.dp

/**
 * The pinned live feed: a window over the page on every view (the dashboard too, in place of its feed beside the
 * players), at the bottom right until it is moved by its head, folded to its head and unfolded again, and back in
 * its place on the dashboard with its pin taken off. It keeps inside the window.
 */
@Composable
internal fun FloatingFeed(s: Summary, onUnpin: () -> Unit) {
  val p = LocalPalette.current
  val t = LocalTexts.current
  // Over the whole window, but only the feed's own window takes the pointer
  BoxWithConstraints(Modifier.fillMaxSize()) {
    val folded = FeedSettings.folded
    val width = minOf(FLOAT_WIDTH, maxWidth - FLOAT_EDGE * 2)
    val height = minOf(FLOAT_HEIGHT, maxHeight - FLOAT_EDGE * 2)
    var headHeight by remember { mutableStateOf(44.dp) }
    val shown = if (folded) headHeight else height
    val farthest = Offset((maxWidth - width - FLOAT_EDGE).value, (maxHeight - shown - FLOAT_EDGE).value)
    // Where its top left corner is (dp); until it is moved, the bottom right
    val at = (FeedSettings.floatingAt ?: farthest).let {
      Offset(it.x.coerceIn(FLOAT_EDGE.value, maxOf(FLOAT_EDGE.value, farthest.x)), it.y.coerceIn(FLOAT_EDGE.value, maxOf(FLOAT_EDGE.value, farthest.y)))
    }
    val current by rememberUpdatedState(at)
    val density = LocalDensity.current
    Column(
      // Its own pointer input: a click on it doesn't reach the page below
      Modifier.offset(at.x.dp, at.y.dp).width(width).then(if (folded) Modifier else Modifier.height(height)).card(p).pointerInput(Unit) {},
    ) {
      Row(
        Modifier.fillMaxWidth().onSizeChanged { headHeight = with(density) { it.height.toDp() } }
          .pointerInput(Unit) {
            detectDragGestures(onDragEnd = { FeedSettings.keepPlace() }) { change, dragged ->
              change.consume()
              FeedSettings.moveTo(Offset(current.x + dragged.x / density.density, current.y + dragged.y / density.density))
            }
          }
          .padding(start = 16.dp, end = 8.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
      ) {
        Txt(t.feed.title, size = 14.sp, weight = FontWeight.SemiBold, maxLines = 1, modifier = Modifier.weight(1f))
        Tip(if (folded) t.feed.unfold else t.feed.fold) {
          IconButton({ FeedSettings.fold(!folded) }, Icon.CHEVRON, Modifier.size(28.dp).rotate(if (folded) 180f else 0f))
        }
        Tip(t.feed.unpin) { IconButton(onUnpin, Icon.PIN, Modifier.size(28.dp), tint = p.accent) }
      }
      if (!folded) {
        Divider()
        FeedBody(s, Modifier.fillMaxWidth().weight(1f), FeedPosition.RIGHT, fillHeight = true)
      }
    }
  }
}

@Composable
internal fun FeedRow(e: FeedEvent, game: String? = null, iconRoom: Boolean = false) {
  val p = LocalPalette.current
  val (color, icon) = when (e.type) {
    EventType.ITEM, EventType.HANDOUT -> p.item(e.flags) to null
    EventType.UNLOCK -> p.key to Icon.KEY
    EventType.GOAL -> p.ok to Icon.FLAG
    EventType.HINT -> p.progression to null
    EventType.RELEASE, EventType.COLLECT -> p.progression to null
    EventType.CHEAT, EventType.LINK -> p.trap to null
    else -> p.muted to null
  }
  val highlight = e.type == EventType.UNLOCK || e.type == EventType.GOAL
  Row(
    Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 2.dp).clip(RoundedCornerShape(10.dp))
      .background(if (highlight) color.copy(alpha = 0.1f) else Color.Transparent)
      .padding(horizontal = 8.dp, vertical = 7.dp),
    horizontalArrangement = Arrangement.spacedBy(10.dp),
  ) {
    Box(Modifier.padding(top = 3.dp).size(18.dp), contentAlignment = Alignment.Center) {
      if (icon != null) DrawnIcon(icon, color, 14.dp) else Dot(color, 8.dp)
    }
    // The game's icon, where it has one ([game]: of the line's slot, [feedSlot]); its room kept where another line
    // has one ([iconRoom]), so the lines start alike
    if (game != null && GameIconImages.paths?.containsKey(game) == true) GameIconOnly(game, 18.dp)
    else if (iconRoom) Spacer(Modifier.size(18.dp))
    Column(Modifier.weight(1f)) { FeedLine(e) }
    Txt(LocalTexts.current.clock(e.ts), size = 11.5.sp, color = p.muted, maxLines = 1, modifier = Modifier.padding(top = 2.dp))
  }
}

@Composable
private fun FeedLine(e: FeedEvent) {
  val p = LocalPalette.current
  val f = LocalTexts.current.feed
  val bold = SpanStyle(fontWeight = FontWeight.SemiBold)
  val system = SpanStyle(color = p.muted, fontStyle = FontStyle.Italic)
  val item = SpanStyle(fontWeight = FontWeight.SemiBold, color = p.item(e.flags))
  val player = mapOf("player" to (e.playerName.orEmpty() to bold))
  // Bounded: a long line (a chat line, a name) ends in an ellipsis instead of filling the feed
  FeedText(buildAnnotatedString {
    when (e.type) {
      EventType.ITEM -> appendTemplate(
        if (e.sender == e.receiver) f.foundOwn else f.sent,
        mapOf(
          "sender" to (e.senderName.orEmpty() to bold),
          "item" to (e.itemName.orEmpty() to item),
          "receiver" to (e.receiverName.orEmpty() to bold),
        ),
      )

      EventType.HANDOUT -> appendTemplate(
        f.handedOut,
        mapOf(
          "item" to (e.itemName.orEmpty() to item),
          "receiver" to (e.receiverName.orEmpty() to bold),
          "slot" to ((e.playerName ?: f.aSlot) to SpanStyle(fontWeight = FontWeight.Bold, color = p.key)),
        ),
      )

      EventType.CHEAT -> {
        withStyle(SpanStyle(color = p.trap, fontWeight = FontWeight.SemiBold)) { append(f.cheat) }
        val action = e.cheatAction
        // A cheat for several items or locations (since 0.24.18): the first few named, how many in all
        val count = e.cheatCount
        val cheats = LocalTexts.current.cheats
        // Events from before 0.9.3 have only the English sentence
        append(
          if (action == null) e.message.orEmpty()
          else if (count != null) cheats.feedLineSeveral(e.cheatBy.orEmpty(), e.cheatRole, action, e.cheatSlot.orEmpty(), e.cheatValue, count)
          else cheats.feedLine(e.cheatBy.orEmpty(), e.cheatRole, action, e.cheatSlot.orEmpty(), e.cheatValue)
        )
      }

      EventType.UNLOCK -> appendTemplate(
        f.unlocked,
        mapOf(
          "sender" to (e.senderName.orEmpty() to bold),
          "slot" to ((e.playerName ?: f.aSlot) to SpanStyle(fontWeight = FontWeight.Bold, color = p.key)),
        ),
      )

      EventType.HINT -> {
        withStyle(system) { append(f.hint) }
        appendTemplate(
          // A hint that names only the slot has no location (an ordinary one always has a name, "Location 12" at least)
          if (e.locationName.isNullOrEmpty()) f.hintSomewhereLine else f.hintLine,
          mapOf(
            "receiver" to (e.receiverName.orEmpty() to bold),
            "item" to (e.itemName.orEmpty() to item),
            "location" to (e.locationName.orEmpty() to null),
            "finder" to (e.finderName.orEmpty() to bold),
          ),
        )
        if (e.found) withStyle(SpanStyle(color = p.ok, fontWeight = FontWeight.SemiBold)) { append(f.found) }
      }

      EventType.GOAL -> withStyle(SpanStyle(color = p.ok, fontWeight = FontWeight.Bold)) {
        append(fill(f.goal, "player" to e.playerName.orEmpty()))
      }

      EventType.RELEASE -> appendTemplate(f.released, player, rest = system)
      EventType.COLLECT -> appendTemplate(f.collected, player, rest = system)
      EventType.JOIN -> appendTemplate(f.joined, player, rest = system)
      EventType.PART -> appendTemplate(f.left, player, rest = system)
      EventType.CHAT -> { withStyle(bold) { append(e.playerName ?: "") }; append(": ${e.message ?: ""}") }
      EventType.COUNTDOWN -> withStyle(SpanStyle(color = p.ok, fontWeight = FontWeight.Bold)) { append(e.message ?: "") }

      EventType.LINK -> {
        withStyle(SpanStyle(color = p.trap, fontWeight = FontWeight.SemiBold)) { append("${e.link.orEmpty()}: ") }
        // Who it came from: their slot if their client names it, else what the client says
        val from = (e.playerName ?: e.linkSource ?: f.someone) to bold
        val trap = e.message
        when {
          e.link != "TrapLink" -> appendTemplate(f.died, mapOf("player" to from))
          trap.isNullOrEmpty() -> appendTemplate(f.trappedSome, mapOf("player" to from))
          else -> appendTemplate(f.trapped, mapOf("player" to from, "item" to (trap to SpanStyle(fontWeight = FontWeight.SemiBold, color = p.trap))))
        }
      }
    }
    // An item a client took with !getitem: Archipelago marks it as a cheat
    if (e.cheat && e.type != EventType.CHEAT) withStyle(SpanStyle(color = p.trap, fontWeight = FontWeight.SemiBold)) { append(f.cheatMark) }
  }, EVENT_LINES)
  // A death's cause, in its game's words
  val cause = e.message
  if (e.type == EventType.LINK && e.link == "DeathLink" && !cause.isNullOrEmpty()) Txt(cause, size = 11.5.sp, color = p.muted, maxLines = 2)
  val location = e.locationName
  if ((e.type == EventType.ITEM || e.type == EventType.UNLOCK) && !location.isNullOrEmpty()) {
    Txt(location, size = 11.5.sp, color = p.muted, maxLines = 2)
  }
}

/** The feed's text size. */
private val FEED_TEXT = 13.5.sp

/**
 * An event's [text] as [Txt] draws a styled text (the page's font, also while it changes), at most [maxLines] lines,
 * the last one ending in an ellipsis where it is cut.
 */
@Composable
private fun FeedText(text: AnnotatedString, maxLines: Int) {
  val change = LocalFontChange.current
  val fonts = LocalFonts.current
  BasicText(
    text = if (change != null) text.inChange(change, heading = false, FEED_TEXT) else text,
    style = TextStyle(
      color = LocalPalette.current.text, fontSize = FEED_TEXT * fonts.textScale, lineHeight = FEED_TEXT * 1.4f,
      fontFamily = fonts.text,
    ),
    maxLines = maxLines,
    overflow = TextOverflow.Ellipsis,
  )
}
