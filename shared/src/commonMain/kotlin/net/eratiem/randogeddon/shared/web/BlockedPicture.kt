package net.eratiem.randogeddon.shared.web

import kotlin.math.max
import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedItemStep
import net.eratiem.randogeddon.shared.BlockedNeed
import net.eratiem.randogeddon.shared.BlockedNote
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.BlockedStep

// The chain of a blocked check (or of an item still to come) as a picture, slots as panels (since 0.24.14): each step
// of the chain is a column of checks, the checks of one slot that stand below each other in a column sit together in
// that slot's panel, and between two columns stand the items the checks on the left wait for, each joined to the check
// that waits for it and to the checks its copies lie at. Laid out here (dp, from the top left), drawn by the web app.
// The same answer as the text chain ([blockedLines]) and the same two forms: the short one (one way) and every way.
// Since 0.24.18 a check is one box however many items lie at it: their lines all end at that box, which stands one
// column after the deepest of the boxes that wait for it, so every line runs left to right.
// Since 0.24.19 the lines are routed (`BlockedPictureLines.kt`): only level and upright pieces, a box's or an item's
// lines leaving on one stem and branching off it, the lines to one box merging into one, never through a panel, a box
// or a pill, crossing only at right angles. The tree's layout stays as it is; only the rooms between the columns grow
// where they need more tracks.

/** The picture's measures (dp). */
object PictureMeasures {
  /** A check's box: its width (every box the same), its lines' height, the room around its lines. */
  const val BOX_WIDTH = 190f
  const val BOX_LINE = 16f
  const val BOX_PADDING = 7f

  /** A slot's panel: its heading's height (the slot's name and game), the room between it and its boxes, between boxes. */
  const val PANEL_HEADER = 22f
  const val PANEL_INSET = 6f
  const val BOX_GAP = 6f

  /** A panel: as wide as a box and the room beside it. */
  const val PANEL_WIDTH = BOX_WIDTH + 2 * PANEL_INSET

  /** Between two panels of a column, and between what stands below each other in the room between columns. */
  const val PANEL_GAP = 14f
  const val ITEM_GAP = 8f

  /** An item's pill: its height, its narrowest and widest (a longer name is cut by the web app), the room at its ends. */
  const val ITEM_HEIGHT = 22f
  const val ITEM_MIN = 70f
  const val ITEM_MAX = 210f
  const val ITEM_SIDE = 9f

  /**
   * The room between a column of panels and the items beside it, on each side: where the lines run. Wide enough for
   * the words "one of" or "all of" where a box's lines part (in the web app's small type, in either language). Since
   * 0.24.19 the width of a room after the pills that needs one track or none, [LINK_TRACK] wider for each further one;
   * a room after a column of panels keeps the words' room free of tracks and is wider (`linkRoom`).
   */
  const val LINK_ROOM = 44f

  /**
   * The radius a line's corners are rounded with when drawn (since 0.24.19): at each inner point, at most half of the
   * shorter of its two pieces.
   */
  const val LINK_CORNER = 5f

  /** Between two upright tracks in a room between columns. */
  const val LINK_TRACK = 6f

  /** Between two level lanes past a column, and between a lane and a height a line is fastened at beside it. */
  const val LINK_LANE = 6f

  /** Between a lane and a panel or a pill it passes. */
  const val LINK_CLEAR = 4f

  /** A count's chip below a box or a pill ("+ 3 more"): its height. */
  const val CHIP_HEIGHT = 15f

  /** A character's width in a box or a pill, as the layout counts it (the map's own guess). */
  const val CHARACTER = 5.6f

  /**
   * A character of an item's name in its pill (semi-bold, about 11 sp): wider than [CHARACTER], so that a name is cut
   * only where it is truly longer than [ITEM_MAX] allows.
   */
  const val ITEM_CHARACTER = 6.8f

  /** The start's count badge: a digit's width, and the room around its digits (its sides and the gap before it). */
  const val BADGE_DIGIT = 6f
  const val BADGE_ROOM = 11f

  /** Around the whole picture. */
  const val MARGIN = 10f

  /** The lines' width: as they are, and of the way shown (hovered or kept). */
  const val LINE = 1.3f
  const val LINE_SHOWN = 2.2f
}

/**
 * A check of the chain as a box in column [column] (0: the first checks, which with a check asked about is that check
 * alone, [start]). [slot], [slotName], [game]: its slot (its panel's heading); [check]: its name where the answer has
 * it. How it stands as in [BlockedStep]: [state], [by] (only where it is [BlockedState.BLOCKED]; a logic of before's
 * missing word filled in), [enough], [note]. [more]: items it waits for that the answer doesn't name
 * ([BlockedStep.more]); [otherItems]: in the short form, the items of one-is-enough not drawn. [rect]: its place (with
 * its chip below it, [chip]); [panel]: its panel's index. [parents] (since 0.24.18): every item whose line ends at it
 * ([PictureItem], in their order), the items it lies at that the picture draws; [parent]: the one of them it is laid
 * out under (`-1`: none, the check asked about), the first in the answer's order of those that give it its column (the
 * deepest); the lines of the others are drawn across to it. [key]: what it is kept by ([BlockedPicture.keys]): a check
 * the answer numbers ([BlockedStep.ref]) by that number, so the same in both forms wherever it is laid out.
 */
class PictureBox(
  val column: Int,
  val slot: Int,
  val slotName: String,
  val game: String,
  val check: String?,
  val state: BlockedState,
  val by: BlockedBy?,
  val enough: Boolean,
  val note: BlockedNote?,
  val more: Int,
  val otherItems: Int,
  val start: Boolean,
  val rect: MapRect,
  val panel: Int,
  val parent: Int,
  val parents: List<Int>,
  val key: String,
) {
  /** A chip below its frame: "+ n more" ([more]) or "+ n other items would do" ([otherItems]). */
  val chip: Boolean get() = more > 0 || otherItems > 0

  /** A third line of words below how it stands ([thirdLine]). */
  val third: Boolean get() = thirdLine(state, by, enough, note)

  /** Its frame's height, without the chip below it. */
  val frame: Float get() = rect.height - if (chip) PictureMeasures.CHIP_HEIGHT else 0f

  /** The height its lines leave and enter it at: its frame's middle. */
  val middle: Float get() = rect.y + frame / 2
}

/** A slot's panel in a column: the boxes of [slot] that stand below each other there ([boxes], their indices). */
class PicturePanel(val column: Int, val slot: Int, val slotName: String, val game: String, val rect: MapRect, val boxes: List<Int>)

/**
 * An item a check waits for, as a pill in the room before column [column] (the column after its box's, where its
 * copies' checks laid out under it stand). [item], [flags]: its name and classification (the feed's colours);
 * [playerName]: whose it is; [own]: that is the slot of the check that waits for it (else it is named: a key of the
 * lock slot). [copies]: how many copies are still to come in all; [morePlaces]: those not drawn (not named by the
 * answer, or left out by the short form). [from]: the box that waits for it (`-1`: none, the item asked about,
 * [start]); [to]: every box a line of it ends at, the boxes its copies lie at: those laid out under it first
 * ([PictureBox.parent]), then those standing in a later column, laid out elsewhere (since 0.24.18). [rect]: its place
 * (with its chip below it); [key]: what it is kept by ([BlockedPicture.keys]).
 */
class PictureItem(
  val column: Int,
  val item: String,
  val flags: Int,
  val playerName: String,
  val own: Boolean,
  val copies: Int,
  val morePlaces: Int,
  val start: Boolean,
  val rect: MapRect,
  val from: Int,
  val to: List<Int>,
  val key: String,
) {
  /** A chip below the pill: "+ n more places". */
  val chip: Boolean get() = morePlaces > 0

  /** The height its lines leave and enter it at: the pill's middle. */
  val middle: Float get() = rect.y + PictureMeasures.ITEM_HEIGHT / 2
}

/**
 * A line: from a box to an item it waits for ([toItem] false: from the item to a box a copy lies at). Since 0.24.19
 * [points] are a polyline of level and upright pieces (at least two points, each two in a row differing in one of x
 * and y, never three in one line), left to right: from its source's right edge at its middle ([PictureBox.middle],
 * [PictureItem.middle]) to its target's left edge at its middle. Upright pieces run only in the rooms between columns,
 * level ones pass a column only where nothing stands. Every line has its whole way: lines that run together (from one
 * source, or to one box) simply have equal pieces, drawn as one line; all lines to one box end on the same last piece.
 * Drawn with their corners rounded ([PictureMeasures.LINK_CORNER]).
 */
class PictureLink(val box: Int, val item: Int, val toItem: Boolean, val points: List<MapPoint>)

/**
 * The picture laid out: its [boxes], [panels], [items] and [links] (every line: a box to each item it waits for, an
 * item to each box in its [PictureItem.to]), its size, and how many columns of checks it has. [cut]: the chain was
 * longer than the picture draws (the `max` boxes it was laid out with; a line to a box left out isn't drawn).
 */
class BlockedPicture(
  val boxes: List<PictureBox>,
  val panels: List<PicturePanel>,
  val items: List<PictureItem>,
  val links: List<PictureLink>,
  val width: Float,
  val height: Float,
  val columns: Int,
  val cut: Boolean,
) {
  /** Each box's items (the way's next steps down from it). */
  private val waits: List<List<Int>> = List(boxes.size) { mutableListOf<Int>() }.also { w ->
    items.forEachIndexed { j, item -> if (item.from >= 0 && item.from < w.size) w[item.from].add(j) }
  }

  /** Each line's index by its box, its item and its way ([PictureLink.toItem]). */
  private val linkAt: Map<Triple<Int, Int, Boolean>, Int> = links.withIndex().associate { (i, link) -> Triple(link.box, link.item, link.toItem) to i }

  /** What lies at ([x], [y]): a box or an item's pill, or nothing. */
  fun at(x: Float, y: Float): PictureSpot? {
    boxes.indexOfFirst { it.rect.contains(x, y) }.takeIf { it >= 0 }?.let { return PictureSpot(false, it) }
    return items.indexOfFirst { it.rect.contains(x, y) }.takeIf { it >= 0 }?.let { PictureSpot(true, it) }
  }

  /**
   * The way through [spot]: the boxes, items and links (their indices) from the start to it, along every line that
   * ends at it and at each of those in turn (a box many items lie at has many ways up), and everything below it (what
   * it waits for, and so on), each part once: what stands out while the pointer is on it or it is kept.
   */
  fun wayOf(spot: PictureSpot): PictureWay {
    val ways = mutableSetOf<Int>()
    val things = mutableSetOf<Int>()
    val lines = mutableSetOf<Int>()
    if ((if (spot.item) items.indices else boxes.indices).contains(spot.index)) {
      fun line(box: Int, item: Int, toItem: Boolean) {
        linkAt[Triple(box, item, toItem)]?.let { lines += it }
      }
      // Up to the start, along every line that ends at it
      val upBoxes = mutableSetOf<Int>()
      val upItems = mutableSetOf<Int>()
      val up = ArrayDeque(listOf(spot))
      while (up.isNotEmpty()) {
        val at = up.removeLast()
        if (at.item) {
          if (!upItems.add(at.index)) continue
          things += at.index
          val from = items[at.index].from
          if (from >= 0) {
            line(from, at.index, toItem = true)
            up += PictureSpot(false, from)
          }
        } else {
          if (!upBoxes.add(at.index)) continue
          ways += at.index
          for (j in boxes[at.index].parents) {
            line(at.index, j, toItem = false)
            up += PictureSpot(true, j)
          }
        }
      }
      // Down from it
      val downBoxes = mutableSetOf<Int>()
      val downItems = mutableSetOf<Int>()
      val down = ArrayDeque(listOf(spot))
      while (down.isNotEmpty()) {
        val at = down.removeLast()
        if (at.item) {
          if (!downItems.add(at.index)) continue
          things += at.index
          for (b in items[at.index].to) {
            line(b, at.index, toItem = false)
            down += PictureSpot(false, b)
          }
        } else {
          if (!downBoxes.add(at.index)) continue
          ways += at.index
          for (j in waits[at.index]) {
            line(at.index, j, toItem = true)
            down += PictureSpot(true, j)
          }
        }
      }
    }
    return PictureWay(ways, things, lines)
  }

  /** A key per box and item that stays the same when the same answer is laid out in the other form (for the pins). */
  val keys: Map<PictureSpot, String> = buildMap {
    boxes.forEachIndexed { i, box -> put(PictureSpot(false, i), box.key) }
    items.forEachIndexed { i, item -> put(PictureSpot(true, i), item.key) }
  }

  /**
   * The checks a release takes (since 0.24.17) of what is kept ([kept]: keys, [keys]): those of the kept boxes that have
   * a name and aren't checked already (reachable, blocked and unknown ones are taken), each once (in an answer of a
   * logic of before, or as a check not followed, the same check of the same slot can stand in several boxes), in the
   * picture's order. Kept items count for nothing.
   */
  fun toRelease(kept: Set<String>): List<PictureCheck> =
    boxes.filter { it.key in kept && it.state != BlockedState.CHECKED }
      .mapNotNull { box -> box.check?.let { PictureCheck(box.slot, box.slotName, it) } }
      .distinct()

  /**
   * What [box]'s items are to it where its lines part (it waits for two items or more drawn): one of them is enough
   * ([BlockedBy.ANY], "one of") or all are needed ([BlockedBy.ALL], "all of"); `null`: no such point.
   */
  fun fork(box: Int): BlockedBy? {
    val by = boxes.getOrNull(box)?.by ?: return null
    return by.takeIf { (it == BlockedBy.ANY || it == BlockedBy.ALL) && waits[box].size >= 2 }
  }
}

/**
 * A check a release takes ([BlockedPicture.toRelease]): its slot ([slot], its number; [slotName], its name as the
 * dashboard shows it) and its name ([check]).
 */
data class PictureCheck(val slot: Int, val slotName: String, val check: String)

/** A box ([item] false) or an item's pill, by its index. */
data class PictureSpot(val item: Boolean, val index: Int)

/** A way's parts, by their indices. */
class PictureWay(val boxes: Set<Int>, val items: Set<Int>, val links: Set<Int>)

/** The most boxes a picture draws; a longer chain is [BlockedPicture.cut]. */
const val MAX_PICTURE_BOXES = 150

/** The most boxes the picture of a chain asked for fully ([net.eratiem.randogeddon.shared.BlockedRequest.full]) draws. */
const val MAX_PICTURE_BOXES_FULL = 1000

/**
 * The picture of what blocks the check [top]: [all] every way, else the short form (the same way [blockedLines] takes,
 * the nearest as the summary counts it: of one-is-enough the item with the fewest items to something a slot can do now,
 * of an item's copies the place with the fewest; of equal ones, or where none leads anywhere, the first). At most [max]
 * boxes ([MAX_PICTURE_BOXES], or [MAX_PICTURE_BOXES_FULL] for a chain asked for fully).
 *
 * Since 0.24.18 one box a check: where an item lies at a check that the picture has a box for already (the answer's
 * stub of it, [BlockedStep.again], or the same check reached on another way), the item's line runs to that box. A box
 * stands one column after the deepest of the boxes that wait for it (through an item), so every line runs left to
 * right; it is laid out under the item that gives it that column ([PictureBox.parent]) and the lines of the others
 * are drawn across to it. In the short form a check stands where the form comes to it first, though the answer may have
 * its full step in a branch the form doesn't follow. A stub the answer has no full step for is a box of its state
 * alone; a check not followed (no [BlockedStep.ref]) is a box of its own wherever it comes.
 */
fun blockedPicture(top: BlockedStep, all: Boolean = false, max: Int = MAX_PICTURE_BOXES): BlockedPicture =
  checkPicture(top, all, max, lines = true)

/**
 * The picture of where the item [top] still lies and what blocks those checks, starting at the item's pill; at most
 * [max] boxes. One box a check, as [blockedPicture].
 */
fun blockedItemPicture(top: BlockedItemStep, all: Boolean = false, max: Int = MAX_PICTURE_BOXES): BlockedPicture =
  itemPicture(top, all, max, lines = true)

/** [blockedPicture]'s tree without its lines (none, every room as narrow as without tracks): for the tests. */
internal fun blockedTree(top: BlockedStep, all: Boolean = false, max: Int = MAX_PICTURE_BOXES): BlockedPicture =
  checkPicture(top, all, max, lines = false)

/** [blockedItemPicture]'s tree without its lines: for the tests. */
internal fun blockedItemTree(top: BlockedItemStep, all: Boolean = false, max: Int = MAX_PICTURE_BOXES): BlockedPicture =
  itemPicture(top, all, max, lines = false)

private fun checkPicture(top: BlockedStep, all: Boolean, max: Int, lines: Boolean): BlockedPicture {
  val draft = Draft(BlockedAnswer(listOf(top)), all, max)
  draft.box(top, start = true, key = "c")
  draft.arrange(fromItem = false)
  return PictureLayout(draft, fromItem = false).picture(lines)
}

private fun itemPicture(top: BlockedItemStep, all: Boolean, max: Int, lines: Boolean): BlockedPicture {
  val draft = Draft(BlockedAnswer(top.need.at), all, max)
  draft.pill(top.need, from = -1, key = "i", waiting = null)
  draft.arrange(fromItem = true)
  return PictureLayout(draft, fromItem = true).picture(lines)
}

/**
 * Whether a box has a third line of words: why it wasn't followed ([note]), or where it is blocked that no single item
 * opens it, that it is never reached, or that all of its items and more besides are needed.
 */
private fun thirdLine(state: BlockedState, by: BlockedBy?, enough: Boolean, note: BlockedNote?): Boolean = when (state) {
  BlockedState.UNKNOWN -> note != null
  BlockedState.BLOCKED -> by == BlockedBy.UNCLEAR || by == BlockedBy.NEVER || (by == BlockedBy.ALL && !enough)
  BlockedState.CHECKED, BlockedState.REACHABLE -> false
}

/** The room the start's count badge of [copies] takes in its pill (dp), before the pill's end. */
fun badgeWidth(copies: Int): Float = copies.toString().length * PictureMeasures.BADGE_DIGIT + PictureMeasures.BADGE_ROOM

/** The room whose it is takes after an item's name (" · name", in smaller type: [PictureMeasures.CHARACTER] a character). */
fun ownerWidth(playerName: String): Float = (playerName.length + 3) * PictureMeasures.CHARACTER

/**
 * A pill's width: its label as the layout counts it: the item's name ([PictureMeasures.ITEM_CHARACTER] a character),
 * whose it is where that isn't the waiting check's slot ([ownerWidth]), the start's count of copies ([badgeWidth]);
 * within [PictureMeasures.ITEM_MIN] and [PictureMeasures.ITEM_MAX].
 */
internal fun itemWidth(item: String, playerName: String, own: Boolean, start: Boolean, copies: Int): Float {
  val label = item.length * PictureMeasures.ITEM_CHARACTER + (if (own) 0f else ownerWidth(playerName)) + if (start) badgeWidth(copies) else 0f
  return (label + 2 * PictureMeasures.ITEM_SIDE).coerceIn(PictureMeasures.ITEM_MIN, PictureMeasures.ITEM_MAX)
}

/**
 * A check of the picture being made: [step] (a stub resolved); what it waits for that is drawn ([pills]); its [column]
 * and the item it is laid out under ([parent], `-1`: none), once arranged ([Draft.arrange]).
 */
private class BoxDraft(
  val step: BlockedStep,
  val start: Boolean,
  val key: String,
  val by: BlockedBy?,
  val more: Int,
  val otherItems: Int,
) {
  val pills = mutableListOf<Int>()
  var column = 0
  var parent = -1
  val chip: Boolean = more > 0 || otherItems > 0

  /** Its frame's height: its lines and the room around them. */
  val frame: Float = 2 * PictureMeasures.BOX_PADDING +
    (if (thirdLine(step.state, by, step.enough, step.note)) 3 else 2) * PictureMeasures.BOX_LINE
  val height: Float = frame + if (chip) PictureMeasures.CHIP_HEIGHT else 0f
}

/**
 * An item of the picture being made: [need], waited for by the box [from]; every box a line of it ends at ([to]: its
 * copies' boxes that are drawn; once arranged, those laid out under it first, [under]); its [column] once arranged.
 */
private class PillDraft(
  val need: BlockedNeed,
  val start: Boolean,
  var from: Int,
  val own: Boolean,
  val key: String,
  val copies: Int,
) {
  val to = mutableListOf<Int>()
  var under: List<Int> = emptyList()
  var column = 0
  var morePlaces = 0
  val height: Float get() = PictureMeasures.ITEM_HEIGHT + if (morePlaces > 0) PictureMeasures.CHIP_HEIGHT else 0f
}

/**
 * The picture's boxes and items, worked out in two passes. First the drawn graph: the form's steps of [answer] ([all]:
 * every way; else the short form, [BlockedAnswer.followedNeeds] and [BlockedAnswer.followedPlaces]) in the chain's
 * order, a stub resolved, each check with a ref one box ([box], [pill]); at most [most] boxes ([cut]: the rest left
 * out, whole branches from the end, never a pill without a box). Then [arrange]: each box's column by the longest way,
 * the item it is laid out under, and the boxes and items put in the chain's order of the tree laid out.
 */
private class Draft(private val answer: BlockedAnswer, private val all: Boolean, private val most: Int) {
  val boxes = mutableListOf<BoxDraft>()
  val pills = mutableListOf<PillDraft>()
  var cut = false

  /** The box of each check with a ref that has one. */
  private val byRef = HashMap<Int, Int>()

  /**
   * The boxes whose items are being drawn: a check that would lead back to one of them (not in a sound answer: the
   * logic marks that as a loop) is a box of its own without items, so the graph never runs in a circle.
   */
  private val open = HashSet<Int>()

  /** The boxes in the order they were done, each after every box it waits for: backwards, each before those. */
  private val done = mutableListOf<Int>()

  /** The box drawn already that [place] stands as; `null`: none, or one whose items are being drawn. */
  private fun drawn(place: BlockedStep): Int? = answer.resolve(place).ref?.let { byRef[it] }?.takeIf { it !in open }

  /**
   * [place] as a box (resolved, [BlockedAnswer.resolve]) with what it waits for, or the box its check has already;
   * [key]: its key where it has no ref; `null`: no room left.
   */
  fun box(place: BlockedStep, start: Boolean, key: String): Int? {
    if (cut) return null
    drawn(place)?.let { return it }
    if (boxes.size >= most) {
      cut = true
      return null
    }
    val step = answer.resolve(place)
    val ref = step.ref
    // A check leading back to a box being drawn: a box of its own without items
    val first = ref != null && ref !in byRef
    val by = if (ref == null || first) answer.byOf(step) else null
    val followed = if (by == BlockedBy.ANY || by == BlockedBy.ALL) answer.followedNeeds(step, by, all) else null
    val i = boxes.size
    boxes += BoxDraft(step, start, if (first) "r$ref" else key, by, followed?.more ?: 0, followed?.otherItems ?: 0)
    if (first) byRef[ref!!] = i
    open += i
    // Keys by the answer's indices (and a check's by its ref): the same in both forms
    for ((n, need) in followed?.needs.orEmpty()) boxes[i].pills += pill(need, i, "${boxes[i].key}/$n", step.slotName) ?: break
    open -= i
    done += i
    return i
  }

  /**
   * [need] as a pill, waited for by the box [from] (whose slot is [waiting]; `null`: the item asked about), and its
   * places, the same slot's together, each a box of its own or its check's box drawn already; `null`: no room left
   * (never a pill without a box).
   */
  fun pill(need: BlockedNeed, from: Int, key: String, waiting: String?): Int? {
    val followed = answer.followedPlaces(need, all)
    // The same slot's copies together, in the order of their slots' first copy; otherwise the answer's order
    val places = followed.places.groupBy { it.value.slot }.values.flatten()
    if (cut || (places.isNotEmpty() && boxes.size >= most && drawn(places.first().value) == null)) {
      cut = true
      return null
    }
    val j = pills.size
    pills += PillDraft(need, from < 0, from, waiting == null || need.playerName == waiting, key, followed.copies)
    for ((p, place) in places) pills[j].to += box(place, start = false, key = "$key@$p") ?: break
    pills[j].morePlaces = followed.copies - pills[j].to.size
    return j
  }

  /**
   * The second pass ([fromItem]: it starts at the item asked about). Each box's column by the longest way: one after
   * the deepest of the boxes that wait for it (the check asked about, and those only the item asked about leads to, in
   * column 0); each item in the room before the column after its box's. Each box laid out under the first item (in the
   * answer's order) whose room is its column, so that every line runs left to right. Then the boxes and items
   * renumbered in the chain's order of the tree laid out (each box before its items, each item before the boxes under
   * it), and each item's boxes with those under it first.
   */
  fun arrange(fromItem: Boolean) {
    val column = IntArray(boxes.size)
    for (b in done.asReversed()) for (j in boxes[b].pills) for (t in pills[j].to) column[t] = max(column[t], column[b] + 1)
    boxes.forEachIndexed { b, box -> box.column = column[b] }
    for (pill in pills) pill.column = if (pill.from >= 0) column[pill.from] + 1 else 0
    pills.forEachIndexed { j, pill ->
      for (t in pill.to) if (boxes[t].parent < 0 && !boxes[t].start && pill.column == column[t]) boxes[t].parent = j
    }
    // The chain's order of the tree laid out
    val boxOrder = ArrayList<Int>(boxes.size)
    val pillOrder = ArrayList<Int>(pills.size)
    if (fromItem) {
      if (pills.isNotEmpty()) walkPill(0, boxOrder, pillOrder)
    } else if (boxes.isNotEmpty()) {
      walkBox(0, boxOrder, pillOrder)
    }
    val boxAt = IntArray(boxes.size)
    boxOrder.forEachIndexed { n, b -> boxAt[b] = n }
    val pillAt = IntArray(pills.size)
    pillOrder.forEachIndexed { n, j -> pillAt[j] = n }
    val oldBoxes = boxes.toList()
    val oldPills = pills.toList()
    boxes.clear()
    boxOrder.mapTo(boxes) { oldBoxes[it] }
    pills.clear()
    pillOrder.mapTo(pills) { oldPills[it] }
    for (box in boxes) {
      val mine = box.pills.map { pillAt[it] }
      box.pills.clear()
      box.pills += mine
      if (box.parent >= 0) box.parent = pillAt[box.parent]
    }
    pills.forEachIndexed { j, pill ->
      if (pill.from >= 0) pill.from = boxAt[pill.from]
      val to = pill.to.map { boxAt[it] }
      pill.under = to.filter { boxes[it].parent == j }
      pill.to.clear()
      pill.to += pill.under
      pill.to += to.filter { boxes[it].parent != j }
    }
  }

  private fun walkBox(b: Int, boxOrder: MutableList<Int>, pillOrder: MutableList<Int>) {
    boxOrder += b
    for (j in boxes[b].pills) walkPill(j, boxOrder, pillOrder)
  }

  private fun walkPill(j: Int, boxOrder: MutableList<Int>, pillOrder: MutableList<Int>) {
    pillOrder += j
    for (t in pills[j].to) if (boxes[t].parent == j) walkBox(t, boxOrder, pillOrder)
  }
}

/**
 * [draft] laid out ([fromItem]: it starts at the item asked about). Each box's column is a layer, each room of items
 * between columns another; a box's and an item's subtree is laid out on its own (what it waits for stacked below each
 * other, each as high as the subtrees before it allow in every layer they share, then it at their middle) and the
 * subtrees put together the same way, from the leaves to the start (as a tidy tree): so a box stands at the height of
 * what it waits for, an item at the height of its copies' checks, and nothing overlaps. A panel's boxes stand
 * directly below each other; where the subtrees pull two of them apart, they are two panels, and it is laid out again.
 * The tree is that of [Draft.arrange]: an item's subtree holds the boxes laid out under it ([PillDraft.under]); its
 * lines to the others ([PillDraft.to]) are drawn across, without a say in the layout. Since 0.24.19 the lines are
 * routed from the heights alone ([PictureLines]); the rooms between the columns are as wide as their tracks need, and
 * where a lane runs above the margin everything moves down together.
 */
private class PictureLayout(private val draft: Draft, private val fromItem: Boolean) {
  private val boxes = draft.boxes
  private val pills = draft.pills
  private val y = FloatArray(boxes.size)
  private val py = FloatArray(pills.size)
  private val panel = IntArray(boxes.size)
  private val first = BooleanArray(boxes.size)
  private val last = BooleanArray(boxes.size)

  /** The panels: each a run of boxes. */
  private val runs = mutableListOf<List<Int>>()

  /** Boxes that start a panel of their own, though the box before them is of the same slot (they came apart). */
  private val breaks = mutableSetOf<Int>()

  /** What is laid out together: its parts, and per layer where it starts and ends and what is first and last there. */
  private class Block {
    val parts = mutableListOf<PictureSpot>()
    val top = LinkedHashMap<Int, Float>()
    val bottom = LinkedHashMap<Int, Float>()
    val upper = LinkedHashMap<Int, PictureSpot>()
    val lower = LinkedHashMap<Int, PictureSpot>()
  }

  /**
   * The panels: the check asked about alone; then among what each box (or the item asked about) waits for, the boxes
   * of one slot that follow each other, unless they came apart ([breaks]).
   */
  private fun group() {
    runs.clear()
    fun runsOf(children: List<Int>) {
      var run = mutableListOf<Int>()
      for (b in children) {
        if (run.isNotEmpty() && (boxes[b].step.slot != boxes[run.last()].step.slot || b in breaks)) {
          runs += run
          run = mutableListOf()
        }
        run += b
      }
      if (run.isNotEmpty()) runs += run
    }
    if (fromItem) runsOf(pills.firstOrNull()?.under.orEmpty()) else if (boxes.isNotEmpty()) runs += listOf(0)
    boxes.forEach { box -> runsOf(box.pills.flatMap { pills[it].under }) }
    runs.forEachIndexed { k, run ->
      run.forEach { b ->
        panel[b] = k
        first[b] = b == run.first()
        last[b] = b == run.last()
      }
    }
  }

  private fun layer(s: PictureSpot) = if (s.item) 2 * pills[s.index].column else 2 * boxes[s.index].column + 1

  /** Where [s] starts and ends in its layer: a box with its panel's heading above it where it is the first, its foot. */
  private fun topOf(s: PictureSpot) =
    if (s.item) py[s.index] else y[s.index] - if (first[s.index]) PictureMeasures.PANEL_HEADER + PictureMeasures.PANEL_INSET else 0f

  private fun bottomOf(s: PictureSpot) =
    if (s.item) py[s.index] + pills[s.index].height
    else y[s.index] + boxes[s.index].height + if (last[s.index]) PictureMeasures.PANEL_INSET else 0f

  private fun middleOf(s: PictureSpot) =
    if (s.item) py[s.index] + PictureMeasures.ITEM_HEIGHT / 2 else y[s.index] + boxes[s.index].frame / 2

  /** Between [above] and [below], next to each other in a layer. */
  private fun gap(above: PictureSpot, below: PictureSpot) = when {
    above.item -> PictureMeasures.ITEM_GAP
    panel[above.index] == panel[below.index] -> PictureMeasures.BOX_GAP
    else -> PictureMeasures.PANEL_GAP
  }

  private fun move(s: PictureSpot, by: Float) {
    if (s.item) py[s.index] += by else y[s.index] += by
  }

  /** [blocks] below each other in their order, each as high as the ones before allow in every layer they share. */
  private fun stack(blocks: List<Block>): Block {
    val all = Block()
    for (block in blocks) {
      var shift: Float? = null
      for ((layer, top) in block.top) {
        val above = all.bottom[layer] ?: continue
        val least = above + gap(all.lower.getValue(layer), block.upper.getValue(layer)) - top
        shift = shift?.let { max(it, least) } ?: least
      }
      val by = shift ?: 0f
      block.parts.forEach { move(it, by) }
      for ((layer, top) in block.top) if (layer !in all.top) {
        all.top[layer] = top + by
        all.upper[layer] = block.upper.getValue(layer)
      }
      for ((layer, bottom) in block.bottom) {
        all.bottom[layer] = bottom + by
        all.lower[layer] = block.lower.getValue(layer)
      }
      all.parts += block.parts
    }
    return all
  }

  /** [s] (laid out already) into [block], in a layer of its own there. */
  private fun join(block: Block, s: PictureSpot): Block {
    val layer = layer(s)
    block.parts += s
    block.top[layer] = topOf(s)
    block.bottom[layer] = bottomOf(s)
    block.upper[layer] = s
    block.lower[layer] = s
    return block
  }

  /** The middle of [children]'s first and last: where the one they belong to stands. */
  private fun middleOver(children: List<PictureSpot>): Float? =
    if (children.isEmpty()) null else (middleOf(children.first()) + middleOf(children.last())) / 2

  private fun boxBlock(b: Int): Block {
    val pillsOf = boxes[b].pills
    val block = stack(pillsOf.map { pillBlock(it) })
    y[b] = (middleOver(pillsOf.map { PictureSpot(true, it) }) ?: (boxes[b].frame / 2)) - boxes[b].frame / 2
    return join(block, PictureSpot(false, b))
  }

  private fun pillBlock(j: Int): Block {
    val boxesOf = pills[j].under
    val block = stack(boxesOf.map { boxBlock(it) })
    py[j] = (middleOver(boxesOf.map { PictureSpot(false, it) }) ?: (PictureMeasures.ITEM_HEIGHT / 2)) - PictureMeasures.ITEM_HEIGHT / 2
    return join(block, PictureSpot(true, j))
  }

  /** Each box's and item's height, the whole moved to the top margin. */
  private fun heights() {
    while (true) {
      group()
      y.fill(0f)
      py.fill(0f)
      val whole = when {
        fromItem && pills.isNotEmpty() -> pillBlock(0)
        boxes.isNotEmpty() -> boxBlock(0)
        else -> return
      }
      // A panel's boxes that came apart are two panels from there
      var apart = false
      for (run in runs) for (k in 1 until run.size) {
        if (y[run[k]] - (y[run[k - 1]] + boxes[run[k - 1]].height) > PictureMeasures.BOX_GAP + 0.01f) {
          breaks += run[k]
          apart = true
        }
      }
      if (apart) continue
      val by = PictureMeasures.MARGIN - (whole.top.values.minOrNull() ?: 0f)
      whole.parts.forEach { move(it, by) }
      return
    }
  }

  /** The lines' ways ([PictureLines]) from the boxes', items' and panels' heights as they stand now. */
  private fun route(steps: Int): PictureLines = PictureLines(
    boxes.mapIndexed { b, box -> LineBox(box.column, y[b] + box.frame / 2, box.pills.toList()) },
    pills.mapIndexed { j, pill ->
      LinePill(pill.column, py[j] + PictureMeasures.ITEM_HEIGHT / 2, py[j], py[j] + pill.height, pill.to.toList())
    },
    runs.map { run ->
      val bottom = y[run.last()] + boxes[run.last()].height + PictureMeasures.PANEL_INSET
      LinePanel(boxes[run.first()].column, y[run.first()] - PictureMeasures.PANEL_HEADER - PictureMeasures.PANEL_INSET, bottom)
    },
    steps,
  )

  /** The picture laid out; [lines]: with its lines (else none, every room as without tracks: the tree alone). */
  fun picture(lines: Boolean): BlockedPicture {
    heights()
    val columns = (boxes.maxOfOrNull { it.column } ?: -1) + 1
    val rooms = (pills.maxOfOrNull { it.column } ?: -1) + 1
    val steps = max(columns, rooms)
    val roomWidth = FloatArray(steps)
    for (pill in pills) {
      val width = itemWidth(pill.need.item, pill.need.playerName, pill.own, pill.start, pill.copies)
      roomWidth[pill.column] = max(roomWidth[pill.column], width)
    }
    // The lines' ways, from the heights alone; where a lane runs above the margin, everything moves down together and
    // they are found again
    val routed = if (lines) route(steps) else null
    val above = routed?.top?.let { PictureMeasures.MARGIN - it } ?: 0f
    if (above > 0.01f) {
      for (b in y.indices) y[b] += above
      for (j in py.indices) py[j] += above
    }
    val found = if (above > 0.01f) route(steps) else routed
    // Across: the room of items before each column (as wide as its widest item), then the column's panels; each room
    // between them (room 2c - 1 before the items of step c, room 2c after them) as wide as its tracks need
    val roomLeft = FloatArray(max(2 * steps - 1, 0))
    val itemLeft = FloatArray(steps)
    val panelLeft = FloatArray(steps)
    var x = PictureMeasures.MARGIN
    for (c in 0 until steps) {
      if (roomWidth[c] > 0f) {
        // Items after a column: the room after its panels (none before the item asked about)
        if (c > 0) {
          roomLeft[2 * c - 1] = x
          x += if (found != null) linkRoom(2 * c - 1, found.tracks(2 * c - 1)) else PictureMeasures.LINK_ROOM
        }
        itemLeft[c] = x
        x += roomWidth[c]
      }
      if (c < columns) {
        if (roomWidth[c] > 0f) {
          roomLeft[2 * c] = x
          x += if (found != null) linkRoom(2 * c, found.tracks(2 * c)) else PictureMeasures.LINK_ROOM
        }
        panelLeft[c] = x
        x += PictureMeasures.PANEL_WIDTH
      }
    }
    val boxRects = boxes.mapIndexed { b, box ->
      MapRect(panelLeft[box.column] + PictureMeasures.PANEL_INSET, y[b], PictureMeasures.BOX_WIDTH, box.height)
    }
    val itemRects = pills.mapIndexed { j, pill -> MapRect(itemLeft[pill.column], py[j], roomWidth[pill.column], pill.height) }
    // Every item whose line ends at a box, in the items' order
    val parents = List(boxes.size) { mutableListOf<Int>() }
    pills.forEachIndexed { j, pill -> for (b in pill.to) parents[b].add(j) }
    val pictureBoxes = boxes.mapIndexed { b, box ->
      val step = box.step
      PictureBox(
        box.column, step.slot, step.slotName, step.game, step.location, step.state, box.by, step.enough, step.note,
        box.more, box.otherItems, box.start, boxRects[b], panel[b], box.parent, parents[b].toList(), box.key,
      )
    }
    val pictureItems = pills.mapIndexed { j, pill ->
      val need = pill.need
      PictureItem(
        pill.column, need.item, need.flags, need.playerName, pill.own, pill.copies, pill.morePlaces, pill.start,
        itemRects[j], pill.from, pill.to.toList(), pill.key,
      )
    }
    val panels = runs.map { run ->
      val head = boxes[run.first()]
      val top = y[run.first()] - PictureMeasures.PANEL_HEADER - PictureMeasures.PANEL_INSET
      val bottom = boxRects[run.last()].bottom + PictureMeasures.PANEL_INSET
      PicturePanel(
        head.column, head.step.slot, head.step.slotName, head.step.game,
        MapRect(panelLeft[head.column], top, PictureMeasures.PANEL_WIDTH, bottom - top), run,
      )
    }
    // The lines: from each box to the items it waits for, from each item to the boxes of its copies (those laid out
    // under it, and those laid out elsewhere: in its room's column or a later one, so left to right), each along its
    // way through the rooms, from its source's right edge to its target's left edge
    val links = found?.routes.orEmpty().map { r ->
      val box = pictureBoxes[r.box]
      val item = pictureItems[r.item]
      val start = if (r.toItem) MapPoint(box.rect.right, box.middle) else MapPoint(item.rect.right, item.middle)
      val end = if (r.toItem) MapPoint(item.rect.x, item.middle) else MapPoint(box.rect.x, box.middle)
      PictureLink(r.box, r.item, r.toItem, linePoints(r, start, end) { room, track -> trackX(room, roomLeft[room], track) })
    }
    val bottom = max((boxRects + itemRects).maxOfOrNull { it.bottom } ?: 0f, found?.bottom ?: 0f)
    return BlockedPicture(pictureBoxes, panels, pictureItems, links, x + PictureMeasures.MARGIN, bottom + PictureMeasures.MARGIN, columns, draft.cut)
  }
}
