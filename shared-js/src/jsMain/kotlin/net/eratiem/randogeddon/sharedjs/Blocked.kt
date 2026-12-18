@file:JsExport

package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedItemNames
import net.eratiem.randogeddon.shared.BlockedItemStep
import net.eratiem.randogeddon.shared.BlockedNote
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.BlockedStep
import net.eratiem.randogeddon.shared.CheatRequest
import net.eratiem.randogeddon.shared.PlayerDetail
import net.eratiem.randogeddon.shared.i18n.SessionAdminTexts
import net.eratiem.randogeddon.shared.web.BlockedLine
import net.eratiem.randogeddon.shared.web.BlockedLineKind
import net.eratiem.randogeddon.shared.web.BlockedPicture
import net.eratiem.randogeddon.shared.web.MAX_BLOCKED_LINES
import net.eratiem.randogeddon.shared.web.MAX_BLOCKED_LINES_FULL
import net.eratiem.randogeddon.shared.web.MAX_PICTURE_BOXES
import net.eratiem.randogeddon.shared.web.MAX_PICTURE_BOXES_FULL
import net.eratiem.randogeddon.shared.web.PictureCheck
import net.eratiem.randogeddon.shared.web.PictureFrame
import net.eratiem.randogeddon.shared.web.PictureLineView
import net.eratiem.randogeddon.shared.web.PictureMeasures
import net.eratiem.randogeddon.shared.web.PictureSpot
import net.eratiem.randogeddon.shared.web.PictureView
import net.eratiem.randogeddon.shared.web.PictureWay
import net.eratiem.randogeddon.shared.web.arrowPath
import net.eratiem.randogeddon.shared.web.badgeWidth
import net.eratiem.randogeddon.shared.web.blockedItemLines
import net.eratiem.randogeddon.shared.web.blockedItemPicture
import net.eratiem.randogeddon.shared.web.blockedItemSummaryText
import net.eratiem.randogeddon.shared.web.blockedLines
import net.eratiem.randogeddon.shared.web.blockedPicture
import net.eratiem.randogeddon.shared.web.blockedSummaryText
import net.eratiem.randogeddon.shared.web.clickPins as clickPinsOf
import net.eratiem.randogeddon.shared.web.dashboard.itemColor
import net.eratiem.randogeddon.shared.web.keepPicture
import net.eratiem.randogeddon.shared.web.linkPath
import net.eratiem.randogeddon.shared.web.manage.BLOCKED_CHECK_NAMES_KEY
import net.eratiem.randogeddon.shared.web.manage.BLOCKED_EVERY_WAY_KEY
import net.eratiem.randogeddon.shared.web.manage.BLOCKED_FULL_ASK_MS
import net.eratiem.randogeddon.shared.web.manage.BLOCKED_FULL_KEY
import net.eratiem.randogeddon.shared.web.manage.BLOCKED_FULL_MOST_SECONDS
import net.eratiem.randogeddon.shared.web.manage.BLOCKED_STATE_ASK_MS
import net.eratiem.randogeddon.shared.web.manage.BLOCKED_TEXT_MOST
import net.eratiem.randogeddon.shared.web.manage.BLOCKED_VIEW_KEY
import net.eratiem.randogeddon.shared.web.manage.BLOCKED_WHAT_KEY
import net.eratiem.randogeddon.shared.web.manage.RELEASE_SEEN_MS
import net.eratiem.randogeddon.shared.web.manage.RELEASE_SEEN_TRIES
import net.eratiem.randogeddon.shared.web.manage.blockedDetailPath as blockedDetailPathOf
import net.eratiem.randogeddon.shared.web.manage.blockedItemPath as blockedItemPathOf
import net.eratiem.randogeddon.shared.web.manage.blockedItemsPath as blockedItemsPathOf
import net.eratiem.randogeddon.shared.web.manage.blockedLogicRunning as blockedLogicRunningOf
import net.eratiem.randogeddon.shared.web.manage.blockedMinutes as blockedMinutesOf
import net.eratiem.randogeddon.shared.web.manage.blockedPath as blockedPathOf
import net.eratiem.randogeddon.shared.web.manage.blockedReply
import net.eratiem.randogeddon.shared.web.manage.blockedSlots as blockedSlotsOf
import net.eratiem.randogeddon.shared.web.manage.releaseOutcome
import net.eratiem.randogeddon.shared.web.manage.releaseQuestion
import net.eratiem.randogeddon.shared.web.manage.releaseRequests
import net.eratiem.randogeddon.shared.web.pictureFitScale
import net.eratiem.randogeddon.shared.web.pictureStart
import net.eratiem.randogeddon.shared.web.pictureZoomed

/*
 * The Blocked check of the Session-Management panel and support's view (0.25.8; the old app's manage/BlockedSection.kt
 * and BlockedPictureView.kt): its slots from the session's state, the lookups' paths and answers decoded by ApiJson,
 * the chain as lines of parts and its summary (shared's web/BlockedChecks.kt), the picture laid out by shared's
 * web/BlockedPicture.kt with its texts, colours, lines as SVG paths and frame (web/BlockedPictureView.kt), and the
 * release of the checks kept in it (web/manage/Blocked.kt). Sizes are dp, which are CSS pixels; colours CSS. The
 * section's texts are [BlockedTextsJs].
 */

private fun blockedCss(name: String): String = "var(${cssVariable(name)})"

private fun <T> decodeBlocked(serializer: kotlinx.serialization.KSerializer<T>, json: String): T? =
  runCatching { ApiJson.decodeFromString(serializer, json) }.getOrNull()

/** What the browser keeps the section's choices by, and how often it asks. */
class BlockedLimitsJs internal constructor() {
  val checkNamesKey: String = BLOCKED_CHECK_NAMES_KEY
  val everyWayKey: String = BLOCKED_EVERY_WAY_KEY
  val whatKey: String = BLOCKED_WHAT_KEY
  val viewKey: String = BLOCKED_VIEW_KEY
  val fullKey: String = BLOCKED_FULL_KEY
  val fullAskMs: Int = BLOCKED_FULL_ASK_MS.toInt()
  val fullMostSeconds: Int = BLOCKED_FULL_MOST_SECONDS
  val stateAskMs: Int = BLOCKED_STATE_ASK_MS.toInt()
  val textMost: Int = BLOCKED_TEXT_MOST
  val releaseSeenTries: Int = RELEASE_SEEN_TRIES
  val releaseSeenMs: Int = RELEASE_SEEN_MS.toInt()
}

fun blockedLimits(): BlockedLimitsJs = BlockedLimitsJs()

/** A slot to pick: its number, its name as the dashboard shows it, its game (its chip's initials and hue). */
class BlockedSlotJs internal constructor(val slot: Int, val name: String, val game: String, val checked: Int) {
  val initials: String = initials(game)
  val hue: String = hue(game)
}

/** [summary]'s slots with checks left. */
fun blockedSlots(summary: SummaryJs): Array<BlockedSlotJs> =
  blockedSlotsOf(summary.s).map { BlockedSlotJs(it.slot, it.name, it.game, it.checked) }.toTypedArray()

/** Whether [summary]'s logic runs. */
fun blockedLogicRunning(summary: SummaryJs): Boolean = blockedLogicRunningOf(summary.s)

/** [seconds] as minutes and seconds ("1:20"). */
fun blockedMinutes(seconds: Int): String = blockedMinutesOf(seconds)

fun blockedPath(id: String, slot: Int, location: String, checks: Boolean, full: Boolean): String =
  blockedPathOf(id, slot, location, checks, full)

fun blockedItemsPath(id: String, slot: Int): String = blockedItemsPathOf(id, slot)

fun blockedItemPath(id: String, slot: Int, item: String, checks: Boolean, full: Boolean): String =
  blockedItemPathOf(id, slot, item, checks, full)

fun blockedDetailPath(id: String, slot: Int): String = blockedDetailPathOf(id, slot)

/** `GET …/manage/blocked/items?slot=`: the names of the items the slot can be asked about; `null`: not that. */
fun decodeBlockedItems(json: String): Array<String>? =
  decodeBlocked(BlockedItemNames.serializer(), json)?.items?.toTypedArray()

/** A slot's details (`GET …/player/{slot}`) as its open checks; `null`: not that. */
fun decodeOpenChecks(json: String): Array<String>? =
  decodeBlocked(PlayerDetail.serializer(), json)?.missing?.toTypedArray()

/**
 * A piece of a chain's line; [kind] `text`, `slot` (its game's icon where it has one, and its name), `icon`, `arrow`,
 * `mark`.
 */
class BlockedPartJs internal constructor(
  val kind: String,
  val text: String,
  val color: String,
  val weight: Int,
  val game: String?,
)

/** A line of the chain: its [parts], [indent] px in, an elbow before it ([elbow]) below the check asked about. */
class BlockedLineJs internal constructor(
  val depth: Int,
  val elbow: Boolean,
  val indent: Int,
  val parts: Array<BlockedPartJs>,
)

private fun words(text: String, color: String = "muted") = BlockedPartJs("text", text, blockedCss(color), 400, null)

private fun strong(text: String, color: String = "text", weight: Int = 700) =
  BlockedPartJs("text", text, blockedCss(color), weight, null)

private fun slotPart(name: String?, game: String?) =
  BlockedPartJs("slot", name.orEmpty(), blockedCss("text"), 600, game)

private fun stateColour(state: BlockedState): String = when (state) {
  BlockedState.REACHABLE -> "ok"
  BlockedState.BLOCKED -> "trap"
  BlockedState.CHECKED, BlockedState.UNKNOWN -> "muted"
}

/** How far each level of the chain is indented (px). */
private const val INDENT = 18

/** [line]'s parts as the old app's BlockedRow drew them. */
private fun lineOf(line: BlockedLine, t: SessionAdminTexts): BlockedLineJs {
  val parts = mutableListOf<BlockedPartJs>()
  when (line.kind) {
    BlockedLineKind.CHECK -> {
      parts += strong(line.check.orEmpty())
      parts += words("·")
      parts += slotPart(line.slot, line.game)
      parts += words("·")
      val state = line.state ?: BlockedState.BLOCKED
      parts += words(t.blockedState(state), stateColour(state))
    }
    BlockedLineKind.NEEDS -> {
      if (!line.listed) parts += words(t.blockedNeeds(line.further))
      parts += strong(line.item.orEmpty(), itemColor(line.flags), 600)
      if (line.slot != null) {
        parts += BlockedPartJs("arrow", "", blockedCss("muted"), 400, null)
        parts += words(t.blockedLiesIn)
        parts += slotPart(line.slot, line.game)
        line.check?.let { parts += words("· $it") }
      } else {
        parts += words(t.blockedCopies(line.count))
      }
    }
    BlockedLineKind.PLACE -> {
      parts += words(t.blockedLiesIn)
      parts += slotPart(line.slot, line.game)
      line.check?.let { parts += words("· $it") }
    }
    BlockedLineKind.HEADING -> {
      val by = line.by ?: BlockedBy.UNCLEAR
      parts += words(t.blockedHeading(by, line.enough, line.further), if (by == BlockedBy.NEVER) "trap" else "muted")
    }
    BlockedLineKind.REACHABLE -> {
      parts += BlockedPartJs("icon", "", blockedCss("ok"), 400, line.game)
      parts += words(t.blockedReachable(line.slot.orEmpty()), "ok")
      parts += BlockedPartJs("mark", "", blockedCss("ok"), 400, null)
    }
    BlockedLineKind.CHECKED -> parts += words(t.blockedState(BlockedState.CHECKED))
    BlockedLineKind.NOT_FOLLOWED ->
      parts += words(line.note?.let { t.blockedNotFollowed(it) } ?: t.blockedState(BlockedState.UNKNOWN))
    BlockedLineKind.MORE -> parts += words(t.blockedMore(line.count))
    BlockedLineKind.OTHER_ITEMS -> parts += words(t.blockedOtherItems(line.count))
    BlockedLineKind.MORE_PLACES -> parts += words(t.blockedMorePlaces(line.count))
    BlockedLineKind.CUT -> parts += words(t.blockedCut)
    BlockedLineKind.AGAIN -> parts += words(t.blockedAgain)
    BlockedLineKind.ITEM -> {
      parts += strong(line.item.orEmpty(), itemColor(line.flags))
      parts += words("·")
      parts += slotPart(line.slot, line.game)
      parts += words("·")
      parts += when {
        line.count > 0 -> words(t.blockedItemCopies(line.count), "text")
        line.placed == 0 -> words(t.blockedItemNotInSeed)
        else -> words(t.blockedItemAllFound, "ok")
      }
    }
  }
  return BlockedLineJs(
    line.depth, line.depth > 0 && line.kind != BlockedLineKind.CUT, INDENT * (line.depth - 1).coerceAtLeast(0),
    parts.toTypedArray(),
  )
}

/**
 * A lookup's chain: about a check ([step]) or an item ([isItem]). [slotName], [game]: the slot asked about; [location]:
 * the check asked about (`null`: an item).
 */
class BlockedAnswerJs internal constructor(internal val step: BlockedStep?, internal val item: BlockedItemStep?) {
  val isItem: Boolean = item != null
  val slotName: String = step?.slotName ?: item?.slotName.orEmpty()
  val game: String = step?.game ?: item?.game.orEmpty()
  val location: String? = step?.location

  /** The same chain as [other]'s. */
  fun same(other: BlockedAnswerJs?): Boolean = other != null && other.step == step && other.item == item

  /** Its picture: [all] every way, else the short form; [fully]: asked fully, more boxes. */
  fun picture(t: TextsJs, all: Boolean, fully: Boolean): BlockedPictureJs {
    val most = if (fully) MAX_PICTURE_BOXES_FULL else MAX_PICTURE_BOXES
    val laid = step?.let { blockedPicture(it, all, most) } ?: blockedItemPicture(item!!, all, most)
    return BlockedPictureJs(laid, t.texts.sessionAdmin)
  }

  /** Its text chain: [all] every way; [fully]: asked fully, more lines. */
  fun lines(t: TextsJs, all: Boolean, fully: Boolean): Array<BlockedLineJs> {
    val most = if (fully) MAX_BLOCKED_LINES_FULL else MAX_BLOCKED_LINES
    val lines = step?.let { blockedLines(it, all, most) } ?: blockedItemLines(item!!, all, most)
    return lines.map { lineOf(it, t.texts.sessionAdmin) }.toTypedArray()
  }

  /** The sentence under it. */
  fun summary(t: TextsJs): String =
    step?.let { blockedSummaryText(it, t.texts.sessionAdmin) } ?: blockedItemSummaryText(item!!, t.texts.sessionAdmin)
}

/**
 * A lookup's answer: the chain ([answer]), or a lookup resolved fully that the tracker still works out ([working]: for
 * [seconds] of at most [most]).
 */
class BlockedReplyJs internal constructor(
  val answer: BlockedAnswerJs?,
  val working: Boolean,
  val seconds: Int,
  val most: Int,
)

/** [json] as the answer of a lookup about an item ([item]) or a check; `null`: neither. */
fun decodeBlockedReply(json: String, item: Boolean): BlockedReplyJs? = blockedReply(json, item)?.let { r ->
  val w = r.working
  if (w != null) BlockedReplyJs(null, true, w.seconds, w.most)
  else BlockedReplyJs(BlockedAnswerJs(r.step, r.item), false, 0, 0)
}

// The picture

/** The picture's measures (px), as the page draws it. */
class PictureMeasuresJs internal constructor() {
  val boxWidth: Double = PictureMeasures.BOX_WIDTH.toDouble()
  val boxLine: Double = PictureMeasures.BOX_LINE.toDouble()
  val boxPadding: Double = PictureMeasures.BOX_PADDING.toDouble()
  val panelHeader: Double = PictureMeasures.PANEL_HEADER.toDouble()
  val itemHeight: Double = PictureMeasures.ITEM_HEIGHT.toDouble()
  val itemSide: Double = PictureMeasures.ITEM_SIDE.toDouble()
  val line: Double = PictureMeasures.LINE.toDouble()
  val lineShown: Double = PictureMeasures.LINE_SHOWN.toDouble()
  val dimmed: Double = PictureFrame.DIMMED.toDouble()
  val headingSide: Double = PictureFrame.HEADING_SIDE.toDouble()
  val icon: Double = PictureFrame.ICON.toDouble()
  val iconGap: Double = PictureFrame.ICON_GAP.toDouble()
  val badge: Double = PictureFrame.BADGE.toDouble()
  val badgeSide: Double = PictureFrame.BADGE_SIDE.toDouble()
  val wordsPad: Double = PictureFrame.WORDS_PAD.toDouble()
}

fun pictureMeasures(): PictureMeasuresJs = PictureMeasuresJs()

/** A text of the picture: its words, colour (CSS), size (px) and weight; at most [width] px wide, cut with "…". */
class PictureTextJs internal constructor(
  val text: String,
  val color: String,
  val size: Double,
  val weight: Int,
  val width: Double,
)

/** A slot's panel: its place, its slot's name and game, its boxes (indices). */
class PicturePanelJs internal constructor(
  val x: Double,
  val y: Double,
  val width: Double,
  val height: Double,
  val slotName: String,
  val game: String,
  val boxes: Array<Int>,
)

/**
 * A check's box: its frame's place ([height] without the chip below it), its line's height ([middle]), its ground
 * ([reach]: reachable now, green), its edge ([edge], [edgeWidth], [dashed]: not worked out), a check mark ([checked]),
 * its lines of words and its chip ([chip], `null`: none, below the frame).
 */
class PictureBoxJs internal constructor(
  val x: Double,
  val y: Double,
  val width: Double,
  val height: Double,
  val middle: Double,
  val reach: Boolean,
  val edge: String,
  val edgeWidth: Double,
  val dashed: Boolean,
  val checked: Boolean,
  val lines: Array<PictureTextJs>,
  val chip: PictureTextJs?,
)

/**
 * An item's pill: its place, its classification's colour, the item asked about ([start], stronger, with its count of
 * copies [copies]), its [name] and whose it is ([owner], `null`: its waiting check's own slot), its chip below.
 */
class PictureItemJs internal constructor(
  val x: Double,
  val y: Double,
  val width: Double,
  val color: String,
  val start: Boolean,
  val name: PictureTextJs,
  val owner: PictureTextJs?,
  val copies: String?,
  val chip: PictureTextJs?,
)

/** "one of" or "all of" beside box [box], where its lines part: its left [x] and its ground's [bottom]. */
class PictureWordsJs internal constructor(val box: Int, val x: Double, val bottom: Double, val text: PictureTextJs)

/** A box ([item] false) or an item's pill, by its index. */
class PictureSpotJs(val item: Boolean, val index: Int) {
  internal val spot: PictureSpot get() = PictureSpot(item, index)
}

/** What a way shows: its boxes, items and lines (indices); [hot]: what is hovered or kept, with an edge round it. */
class PictureWayJs internal constructor(
  internal val way: PictureWay?,
  val boxes: Array<Int>,
  val items: Array<Int>,
  val hotBoxes: Array<Int>,
  val hotItems: Array<Int>,
) {
  /** A way is shown: what isn't on it is dimmed. */
  val any: Boolean = way != null
}

/** The lines as SVG paths: the quiet ones and the way's, each with its arrow heads. */
class PicturePathsJs internal constructor(
  val quiet: String,
  val shown: String,
  val quietHeads: String,
  val shownHeads: String,
)

/** Where the picture lies in its frame: [scale] px a dp of it, its top left [x], [y] px in the frame. */
class PictureViewJs(val scale: Double, val x: Double, val y: Double) {
  internal val v: PictureView get() = PictureView(scale.toFloat(), x.toFloat(), y.toFloat())

  fun same(other: PictureViewJs?): Boolean = other != null && other.scale == scale && other.x == x && other.y == y
}

private fun PictureView.js() = PictureViewJs(scale.toDouble(), x.toDouble(), y.toDouble())

/** The view shown first and the frame's height (px). */
class PictureStartJs internal constructor(val view: PictureViewJs, val height: Double)

/** A check a release takes: its slot (number, name as shown) and its name. */
class PictureCheckJs internal constructor(internal val c: PictureCheck) {
  val slot: Int = c.slot
  val slotName: String = c.slotName
  val check: String = c.check
}

/** A box's colour of how it stands (as the text chain has them). */
private fun pictureState(state: BlockedState): String = blockedCss(stateColour(state))

/** The picture of a lookup's answer as the page draws it; see shared's `BlockedPicture`. */
class BlockedPictureJs internal constructor(internal val p: BlockedPicture, t: SessionAdminTexts) {
  private val lines = PictureLineView(p)
  private val linkPaths: Array<String?> = arrayOfNulls(p.links.size)
  val width: Double = p.width.toDouble()
  val height: Double = p.height.toDouble()
  /** The answer was longer than the picture draws. */
  val cut: Boolean = p.cut

  val panels: Array<PicturePanelJs> = p.panels.map {
    PicturePanelJs(
      it.rect.x.toDouble(), it.rect.y.toDouble(), it.rect.width.toDouble(), it.rect.height.toDouble(), it.slotName,
      it.game, it.boxes.toTypedArray(),
    )
  }.toTypedArray()

  val boxes: Array<PictureBoxJs> = p.boxes.map { box ->
    val m = PictureMeasures
    val inBox = (m.BOX_WIDTH - 2 * m.BOX_PADDING).toDouble()
    val checked = box.state == BlockedState.CHECKED
    val name = PictureTextJs(
      box.check ?: t.blockedSomeCheck, blockedCss(if (box.check == null || checked) "muted" else "text"), 11.5, 600,
      inBox - if (checked) PictureFrame.MARK_ROOM else 0f,
    )
    val note = box.note
    val third = when {
      !box.third -> null
      note != null -> PictureTextJs(t.blockedBoxNote(note), blockedCss("muted"), 11.0, 400, inBox)
      box.by == BlockedBy.UNCLEAR -> PictureTextJs(t.blockedBoxUnclear, blockedCss("muted"), 11.0, 400, inBox)
      box.by == BlockedBy.NEVER -> PictureTextJs(t.blockedBoxNever, blockedCss("trap"), 11.0, 400, inBox)
      else -> PictureTextJs(t.blockedBoxMoreBesides, blockedCss("muted"), 11.0, 400, inBox)
    }
    val state = PictureTextJs(t.blockedState(box.state), pictureState(box.state), 11.0, 400, inBox)
    val reach = box.state == BlockedState.REACHABLE
    val (edge, edgeWidth) = when {
      box.start -> "accent" to 2.0
      reach -> "ok" to 1.4
      box.state == BlockedState.CHECKED || box.state == BlockedState.UNKNOWN -> "muted" to 1.2
      else -> "border" to 1.2
    }
    val chip = when {
      box.more > 0 -> t.blockedMore(box.more)
      box.otherItems > 0 -> t.blockedOtherItems(box.otherItems)
      else -> null
    }?.let { PictureTextJs(it, blockedCss("muted"), 10.0, 400, m.BOX_WIDTH.toDouble()) }
    PictureBoxJs(
      box.rect.x.toDouble(), box.rect.y.toDouble(), box.rect.width.toDouble(), box.frame.toDouble(),
      box.middle.toDouble(), reach, blockedCss(edge), edgeWidth,
      box.state == BlockedState.UNKNOWN, checked, listOfNotNull(name, state, third).toTypedArray(), chip,
    )
  }.toTypedArray()

  val items: Array<PictureItemJs> = p.items.map { item ->
    val m = PictureMeasures
    val colour = blockedCss(itemColor(item.flags))
    // The pill's inner width less the badge's room, as the layout counts them
    val room = item.rect.width - 2 * m.ITEM_SIDE - if (item.start) badgeWidth(item.copies) else 0f
    val owner =
      if (item.own) null else PictureTextJs(" · ${item.playerName}", blockedCss("muted"), 10.5, 400, room / 2.0)
    PictureItemJs(
      item.rect.x.toDouble(), item.rect.y.toDouble(), item.rect.width.toDouble(), colour, item.start,
      PictureTextJs(item.item, colour, 11.0, 600, room.toDouble()), owner,
      if (item.start) item.copies.toString() else null,
      if (item.chip) {
        PictureTextJs(
          t.blockedMorePlaces(item.morePlaces), blockedCss("muted"), 10.0, 400,
          (item.rect.width + m.LINK_ROOM / 2).toDouble(),
        )
      } else null,
    )
  }.toTypedArray()

  val words: Array<PictureWordsJs> = p.boxes.indices.mapNotNull { b ->
    val by = p.fork(b)
    val room = lines.words[b]
    if (by == null || room <= 0f) return@mapNotNull null
    val box = p.boxes[b]
    PictureWordsJs(
      b, (box.rect.right + PictureFrame.WORDS_AT).toDouble(), (box.middle - PictureFrame.WORDS_ABOVE).toDouble(),
      PictureTextJs(
        if (by == BlockedBy.ANY) t.blockedOneOf else t.blockedAllOf, blockedCss("muted"), 9.5, 500, room.toDouble(),
      ),
    )
  }.toTypedArray()

  /** What lies at ([x], [y]) of the picture: a box or an item's pill; `null`: nothing. */
  fun at(x: Double, y: Double): PictureSpotJs? =
    p.at(x.toFloat(), y.toFloat())?.let { PictureSpotJs(it.item, it.index) }

  /** The pins after a click at ([x], [y]) of the picture (empty space: none), [add] with Ctrl or Command. */
  fun clickPins(pins: Array<String>, x: Double, y: Double, add: Boolean): Array<String> {
    val spot = p.at(x.toFloat(), y.toFloat())
    return clickPinsOf(pins.toSet(), spot?.let { p.keys[it] }, add).toTypedArray()
  }

  /** The way shown: the kept boxes' and pills' ([pins]) and the [hovered] one's together; none: nothing dimmed. */
  fun way(pins: Array<String>, hovered: PictureSpotJs?): PictureWayJs {
    val kept = pins.toSet()
    val hot = p.keys.filterValues { it in kept }.keys + listOfNotNull(hovered?.spot)
    val way = if (hot.isEmpty()) null else hot.map { p.wayOf(it) }.let { ways ->
      PictureWay(
        ways.flatMap { it.boxes }.toSet(), ways.flatMap { it.items }.toSet(), ways.flatMap { it.links }.toSet(),
      )
    }
    return PictureWayJs(
      way, way?.boxes.orEmpty().toTypedArray(), way?.items.orEmpty().toTypedArray(),
      hot.filter { !it.item }.map { it.index }.toTypedArray(), hot.filter { it.item }.map { it.index }.toTypedArray(),
    )
  }

  private fun link(i: Int): String =
    linkPaths[i] ?: linkPath(p.links[i].points, lines.radii[i]).also { linkPaths[i] = it }

  /** The lines with [way] shown: its own in the accent, the rest quiet; one arrow head at each far end. */
  fun paths(way: PictureWayJs?): PicturePathsJs {
    val on = way?.way?.links.orEmpty()
    val quiet = StringBuilder()
    val shown = StringBuilder()
    // Each far end (all lines to one box or pill end at one point): whether a line of the way ends there
    val heads = LinkedHashMap<net.eratiem.randogeddon.shared.web.MapPoint, Boolean>()
    p.links.forEachIndexed { i, l ->
      if (l.points.size < 2) return@forEachIndexed
      val shownLine = i in on
      (if (shownLine) shown else quiet).append(link(i))
      val tip = l.points.last()
      heads[tip] = shownLine || heads[tip] == true
    }
    val quietHeads = StringBuilder()
    val shownHeads = StringBuilder()
    for ((tip, lit) in heads) (if (lit) shownHeads else quietHeads).append(arrowPath(tip))
    return PicturePathsJs(quiet.toString(), shown.toString(), quietHeads.toString(), shownHeads.toString())
  }

  /** The checks a release takes of those kept ([pins]). */
  fun toRelease(pins: Array<String>): Array<PictureCheckJs> =
    p.toRelease(pins.toSet()).map(::PictureCheckJs).toTypedArray()

  /** The view shown first in a frame [frameWidth] wide, and the frame's height; [given]: the height it has. */
  fun start(frameWidth: Double, given: Double?): PictureStartJs =
    pictureStart(p, frameWidth.toFloat(), given?.toFloat()).let { PictureStartJs(it.view.js(), it.height.toDouble()) }

  /** [view] kept on a frame; [centred]: a smaller picture in its middle (the frame over the window). */
  fun keep(view: PictureViewJs, frameWidth: Double, frameHeight: Double, centred: Boolean): PictureViewJs =
    keepPicture(view.v, frameWidth.toFloat(), frameHeight.toFloat(), p.width, p.height, centred).js()

  /** [view] zoomed to [scale] at ([atX], [atY]) of the frame, kept on it. */
  fun zoomed(
    view: PictureViewJs,
    scale: Double,
    atX: Double,
    atY: Double,
    frameWidth: Double,
    frameHeight: Double,
    centred: Boolean,
  ): PictureViewJs = pictureZoomed(
    view.v, scale.toFloat(), atX.toFloat(), atY.toFloat(), frameWidth.toFloat(), frameHeight.toFloat(), p.width,
    p.height, centred,
  ).js()

  /** The scale that shows it whole in the frame, no larger than its own size. */
  fun fit(frameWidth: Double, frameHeight: Double): Double =
    pictureFitScale(frameWidth.toFloat(), frameHeight.toFloat(), p.width, p.height).toDouble()
}

/** A part of a release: the cheat's request ([body], JSON) and how many checks it takes ([size]). */
class ReleasePartJs internal constructor(val body: String, val size: Int)

/** The release of [checks]: one cheat a part. */
fun releaseParts(checks: Array<PictureCheckJs>): Array<ReleasePartJs> = releaseRequests(checks.map { it.c }).map {
  ReleasePartJs(ApiJson.encodeToString(CheatRequest.serializer(), it), it.picks.size)
}.toTypedArray()

/** The question before a release of [checks] by [support] or a Session-Manager. */
fun blockedReleaseQuestion(t: TextsJs, checks: Array<PictureCheckJs>, support: Boolean): String =
  releaseQuestion(t.texts.sessionAdmin, checks.map { it.c }, support)

/** How a release went: [done] of [total] released, then [refused]'s words (`null`: none); [ok]: all of them went. */
class ReleaseOutcomeJs internal constructor(val ok: Boolean, val text: String)

fun blockedReleaseOutcome(t: TextsJs, done: Int, total: Int, refused: String?): ReleaseOutcomeJs =
  releaseOutcome(t.texts.sessionAdmin, done, total, refused).let { (ok, text) -> ReleaseOutcomeJs(ok, text) }

/**
 * The Blocked check's words (shared's `SessionAdminTexts`, its `blocked…` members) by the same names; how a check
 * stands by its code (`REACHABLE`), why it wasn't followed by its code (`DEPTH`), what its items are by theirs (`ANY`).
 */
class BlockedTextsJs internal constructor(private val t: SessionAdminTexts) {
  val blockedSection: String = t.blockedSection
  val blockedSectionSubtitle: String = t.blockedSectionSubtitle
  val blockedTip: String = t.blockedTip
  val blockedSlot: String = t.blockedSlot
  val blockedCheck: String = t.blockedCheck
  val blockedPickSlotFirst: String = t.blockedPickSlotFirst
  val blockedNoChecks: String = t.blockedNoChecks
  val blockedWithNames: String = t.blockedWithNames
  val blockedWithNamesTip: String = t.blockedWithNamesTip
  val blockedAsk: String = t.blockedAsk
  val blockedConfirm: String = t.blockedConfirm
  val blockedAsking: String = t.blockedAsking
  val blockedNotRunning: String = t.blockedNotRunning
  fun blockedState(state: String): String = t.blockedState(BlockedState.valueOf(state))
  fun blockedNeeds(further: Boolean): String = t.blockedNeeds(further)
  val blockedLiesIn: String = t.blockedLiesIn
  fun blockedCopies(n: Int): String = t.blockedCopies(n)
  fun blockedHeading(by: String, enough: Boolean, further: Boolean): String =
    t.blockedHeading(BlockedBy.valueOf(by), enough, further)
  fun blockedReachable(slot: String): String = t.blockedReachable(slot)
  fun blockedNotFollowed(note: String): String = t.blockedNotFollowed(BlockedNote.valueOf(note))
  fun blockedMore(n: Int): String = t.blockedMore(n)
  fun blockedOtherItems(n: Int): String = t.blockedOtherItems(n)
  fun blockedMorePlaces(n: Int): String = t.blockedMorePlaces(n)
  val blockedEveryWay: String = t.blockedEveryWay
  val blockedEveryWayTip: String = t.blockedEveryWayTip
  val blockedCut: String = t.blockedCut
  fun blockedAway(check: String, items: Int, exact: Boolean): String = t.blockedAway(check, items, exact)
  fun blockedNoWay(check: String): String = t.blockedNoWay(check)
  fun blockedReachableNow(check: String, slot: String): String = t.blockedReachableNow(check, slot)
  fun blockedCheckedAlready(check: String): String = t.blockedCheckedAlready(check)
  fun blockedNext(slots: String, several: Boolean): String = t.blockedNext(slots, several)
  val blockedNothingNow: String = t.blockedNothingNow
  val blockedAnd: String = t.blockedAnd
  val blockedItem: String = t.blockedItem
  val blockedPickItem: String = t.blockedPickItem
  val blockedNoItems: String = t.blockedNoItems
  val blockedAskItem: String = t.blockedAskItem
  fun blockedItemCopies(n: Int): String = t.blockedItemCopies(n)
  val blockedItemAllFound: String = t.blockedItemAllFound
  val blockedItemNotInSeed: String = t.blockedItemNotInSeed
  fun blockedItemAway(item: String, items: Int, exact: Boolean): String = t.blockedItemAway(item, items, exact)
  fun blockedItemNotPlaced(item: String, slot: String): String = t.blockedItemNotPlaced(item, slot)
  fun blockedItemFoundAll(item: String, slot: String): String = t.blockedItemFoundAll(item, slot)
  val blockedPicture: String = t.blockedPicture
  val blockedText: String = t.blockedText
  val blockedPictureTip: String = t.blockedPictureTip
  val blockedFit: String = t.blockedFit
  val blockedOneOf: String = t.blockedOneOf
  val blockedAllOf: String = t.blockedAllOf
  val blockedSomeCheck: String = t.blockedSomeCheck
  fun blockedBoxNote(note: String): String = t.blockedBoxNote(BlockedNote.valueOf(note))
  val blockedBoxUnclear: String = t.blockedBoxUnclear
  val blockedBoxNever: String = t.blockedBoxNever
  val blockedBoxMoreBesides: String = t.blockedBoxMoreBesides
  fun blockedRelease(n: Int): String = t.blockedRelease(n)
  val blockedReleasing: String = t.blockedReleasing
  fun blockedReleaseConfirm(n: Int, checks: String, support: Boolean): String =
    t.blockedReleaseConfirm(n, checks, support)
  fun blockedReleaseMore(n: Int): String = t.blockedReleaseMore(n)
  val blockedReleaseYes: String = t.blockedReleaseYes
  fun blockedReleased(n: Int): String = t.blockedReleased(n)
  fun blockedReleaseRefused(n: Int, message: String): String = t.blockedReleaseRefused(n, message)
  val blockedFull: String = t.blockedFull
  val blockedFullTip: String = t.blockedFullTip
  fun blockedAskingFully(ran: String, most: String): String = t.blockedAskingFully(ran, most)
  val blockedAgain: String = t.blockedAgain
}

/** The Blocked check's words in [t]'s language. */
fun blockedTexts(t: TextsJs): BlockedTextsJs = BlockedTextsJs(t.texts.sessionAdmin)
