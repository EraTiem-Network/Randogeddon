package net.eratiem.randogeddon.shared.web

import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedNeed
import net.eratiem.randogeddon.shared.BlockedNote
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.BlockedStep
import net.eratiem.randogeddon.shared.i18n.SessionAdminTexts

// What blocks a check (0.24.13), the panel's section "Blocked check": the chain the tracker answers ([BlockedStep]) as a
// flat list of lines, each with its depth, so the web app only draws them; and the summary under it (how many items the
// check is away, with which slots the next steps are). Worked out here, tested on the JVM.

/** The most lines the chain is drawn with; after them one line says it goes on ([BlockedLineKind.CUT]). */
const val MAX_BLOCKED_LINES = 300

/** What a line of the chain says. */
enum class BlockedLineKind {
  /** The check asked about, at depth 0: its name, its slot and how it stands ([BlockedLine.state]). */
  CHECK,

  /**
   * An item the check above waits for: "needs <item> → lies in <slot>" where it lies in one place, or in the short
   * form at its first place ([BlockedLine.slot] set, with the check where named); else "needs <item>" and how many
   * copies are still to come ([BlockedLine.count]; 0: where it lies isn't known), their places below it.
   * [BlockedLine.listed]: under a heading, without "needs".
   */
  NEEDS,

  /** One of the places a copy of the item above lies: its slot, and the check where named. */
  PLACE,

  /**
   * The check above waits for more than one item, or for none that can be named: what they are to it
   * ([BlockedLine.by]; with [BlockedBy.ALL] [BlockedLine.enough] says whether more is needed besides). With
   * [BlockedBy.UNCLEAR] and [BlockedBy.NEVER] the branch ends here.
   */
  HEADING,

  /** The end of a branch: its slot can reach it now ([BlockedLine.slot]). */
  REACHABLE,

  /** The end of a branch: checked already. */
  CHECKED,

  /** The end of a branch: not followed, [BlockedLine.note] says why. */
  NOT_FOLLOWED,

  /** "+ n more" ([BlockedLine.count]): items or places the answer doesn't name. */
  MORE,

  /** The short form: "+ n other items would do as well" ([BlockedLine.count]), the items of one-is-enough not followed. */
  OTHER_ITEMS,

  /** The short form: "+ n more places" ([BlockedLine.count]), the item's other copies not followed. */
  MORE_PLACES,

  /** The chain goes on beyond [MAX_BLOCKED_LINES]: the rest isn't drawn. */
  CUT,
}

/**
 * A line of the chain at [depth] (0: the check asked about). [slot] and [game]: the slot it names; [check]: the check's
 * name, where the names were asked for (always on the first line); [item] and [flags]: the item and its classification
 * (the feed's colours). [further]: its words are about a check further down the chain ("that check needs"), not the
 * one asked about.
 */
data class BlockedLine(
  val depth: Int,
  val kind: BlockedLineKind,
  val slot: String? = null,
  val game: String? = null,
  val check: String? = null,
  val item: String? = null,
  val flags: Int = 0,
  val count: Int = 0,
  val state: BlockedState? = null,
  val by: BlockedBy? = null,
  val enough: Boolean = true,
  val note: BlockedNote? = null,
  val further: Boolean = false,
  val listed: Boolean = false,
)

/** The lines being made, at most [max]; [all]: every way, else the short form ([blockedLines]); [cut]: more didn't fit. */
private class LineList(private val max: Int, val all: Boolean) {
  val lines = mutableListOf<BlockedLine>()
  var cut = false

  val full: Boolean get() = lines.size >= max

  fun add(line: BlockedLine) {
    if (full) cut = true else lines += line
  }
}

/**
 * The chain from [top], the check asked about, as lines in the order they are drawn: its own line, then what it waits
 * for, each item with where it lies and what that check waits for in turn, one level deeper each. An item that lies in
 * one place takes one line ("needs X → lies in Y"), with what that place waits for below it; one with several copies
 * still to come its places below it. At most [max] lines, then a last one saying the chain goes on.
 *
 * The short form (the default; [all] `false`) reads as a chain, one line a step: of items any one of which is enough
 * only the first is followed (the logic puts first those whose copy a slot can reach now), then one line for the others
 * ([BlockedLineKind.OTHER_ITEMS]); every item that is needed is shown; of an item's places only the first is followed
 * (they come reachable first), on the item's own line, then one line for the others ([BlockedLineKind.MORE_PLACES]).
 * [all]: the whole tree, every item and every place.
 */
fun blockedLines(top: BlockedStep, all: Boolean = false, max: Int = MAX_BLOCKED_LINES): List<BlockedLine> {
  val list = LineList(max, all)
  list.add(BlockedLine(0, BlockedLineKind.CHECK, slot = top.slotName, game = top.game, check = top.location, state = top.state))
  // How the asked check stands is on its own line: below it only what it waits for, or why it wasn't followed
  if (top.state == BlockedState.BLOCKED || top.state == BlockedState.UNKNOWN) list.body(top, 1, further = false)
  if (list.cut) list.lines += BlockedLine(0, BlockedLineKind.CUT)
  return list.lines
}

/** What [step] waits for (or how its branch ends), at [depth]; nothing more once the list is full. */
private fun LineList.body(step: BlockedStep, depth: Int, further: Boolean) {
  if (full) {
    cut = true
    return
  }
  when (step.state) {
    BlockedState.CHECKED -> add(BlockedLine(depth, BlockedLineKind.CHECKED, slot = step.slotName, game = step.game))
    BlockedState.REACHABLE -> add(BlockedLine(depth, BlockedLineKind.REACHABLE, slot = step.slotName, game = step.game))
    BlockedState.UNKNOWN -> add(BlockedLine(depth, BlockedLineKind.NOT_FOLLOWED, note = step.note))
    BlockedState.BLOCKED -> {
      // Without a word for them, items named are any of them (a logic of before might leave it out)
      val by = step.by ?: if (step.needs.isNotEmpty()) BlockedBy.ANY else BlockedBy.UNCLEAR
      when (by) {
        BlockedBy.UNCLEAR, BlockedBy.NEVER -> add(BlockedLine(depth, BlockedLineKind.HEADING, by = by, further = further))
        BlockedBy.ANY, BlockedBy.ALL -> {
          val enough = by == BlockedBy.ANY || step.enough
          if (!all && by == BlockedBy.ANY && step.needs.isNotEmpty()) {
            // The short form: the first of the items, any one of which is enough, and a line for the others
            need(step.needs.first(), depth, further, listed = false)
            val others = step.needs.size - 1 + step.more
            if (others > 0) add(BlockedLine(depth, BlockedLineKind.OTHER_ITEMS, count = others))
          } else if (step.needs.size == 1 && step.more == 0 && enough) {
            // One item that alone opens it: its own line, no heading
            need(step.needs.single(), depth, further, listed = false)
          } else {
            add(BlockedLine(depth, BlockedLineKind.HEADING, by = by, enough = enough, further = further))
            step.needs.forEach { need(it, depth + 1, further, listed = true) }
            if (step.more > 0) add(BlockedLine(depth + 1, BlockedLineKind.MORE, count = step.more))
          }
        }
      }
    }
  }
}

/** [need] at [depth]: where it lies, and what each of its places waits for in turn. */
private fun LineList.need(need: BlockedNeed, depth: Int, further: Boolean, listed: Boolean) {
  val places = need.at
  val copies = maxOf(need.copies, places.size)
  // One place, or the short form's first: on the item's own line
  if (places.isNotEmpty() && (copies == 1 || !all)) {
    val at = places.first()
    add(
      BlockedLine(
        depth, BlockedLineKind.NEEDS, slot = at.slotName, game = at.game, check = at.location, item = need.item,
        flags = need.flags, count = copies, further = further, listed = listed,
      ),
    )
    body(at, depth + 1, further = true)
    if (copies > 1) add(BlockedLine(depth + 1, BlockedLineKind.MORE_PLACES, count = copies - 1))
    return
  }
  add(BlockedLine(depth, BlockedLineKind.NEEDS, item = need.item, flags = need.flags, count = copies, further = further, listed = listed))
  places.forEach { at ->
    add(BlockedLine(depth + 1, BlockedLineKind.PLACE, slot = at.slotName, game = at.game, check = at.location))
    body(at, depth + 2, further = true)
  }
  if (copies > places.size) add(BlockedLine(depth + 1, BlockedLineKind.MORE, count = copies - places.size))
}

/**
 * The summary under the chain: how [top] stands; [items]: how many items it is away at the least, by the shortest way
 * to something a slot can do now (`null`: no such way is known); [exact]: nothing unknown lies on that way (else it is
 * about that many); [next]: the slots that can collect something of the chain now, each once, in the chain's order.
 */
data class BlockedSummary(val state: BlockedState, val items: Int?, val exact: Boolean, val next: List<String>)

/** [top]'s summary ([BlockedSummary]). */
fun blockedSummary(top: BlockedStep): BlockedSummary {
  val way = wayOf(top)
  val next = mutableListOf<String>()
  reachable(top, next)
  return BlockedSummary(top.state, way?.items, way?.exact ?: false, next.distinct())
}

/** The shortest way from a check to what a slot can do now: [items] on it; [exact]: nothing unknown on it. */
private data class Way(val items: Int, val exact: Boolean)

/** [step]'s shortest way; `null`: none known (never reached, several ways, not followed, an item with no place). */
private fun wayOf(step: BlockedStep): Way? = when (step.state) {
  BlockedState.CHECKED, BlockedState.REACHABLE -> Way(0, true)
  BlockedState.UNKNOWN -> null
  BlockedState.BLOCKED -> {
    val by = step.by ?: if (step.needs.isNotEmpty()) BlockedBy.ANY else BlockedBy.UNCLEAR
    when (by) {
      BlockedBy.UNCLEAR, BlockedBy.NEVER -> null
      // The nearest of the items; one not named might be nearer
      BlockedBy.ANY -> nearest(step.needs.mapNotNull { needWay(it) })?.let { it.copy(exact = it.exact && step.more == 0) }
      // Every one of them, and at least one item for each not named; more besides: at least that many
      BlockedBy.ALL -> {
        val ways = step.needs.map { needWay(it) }
        if (ways.any { it == null }) null
        else Way(ways.sumOf { it!!.items } + step.more, ways.all { it!!.exact } && step.more == 0 && step.enough)
      }
    }
  }
}

/** [need]'s way: the item itself, and the nearest of its places; a copy not named might be nearer. */
private fun needWay(need: BlockedNeed): Way? =
  nearest(need.at.mapNotNull { wayOf(it) })?.let { Way(it.items + 1, it.exact && need.copies <= need.at.size) }

/** The shortest of [ways], an exact one before one that isn't of the same length; `null`: none. */
private fun nearest(ways: List<Way>): Way? = ways.minWithOrNull(compareBy<Way> { it.items }.thenBy { !it.exact })

/** The slots of the chain's checks that can be reached now, into [into] in the chain's order. */
private fun reachable(step: BlockedStep, into: MutableList<String>) {
  if (step.state == BlockedState.REACHABLE) into += step.slotName
  step.needs.forEach { need -> need.at.forEach { reachable(it, into) } }
}

/** [names] as prose with [and]: `A`, `A and B`, `A, B and C`. */
fun namesList(names: List<String>, and: String): String = when (names.size) {
  0 -> ""
  1 -> names.single()
  else -> names.dropLast(1).joinToString(", ") + " $and " + names.last()
}

/** The sentence under the chain from [top] ([blockedSummary]) in [t]'s words. */
fun blockedSummaryText(top: BlockedStep, t: SessionAdminTexts): String {
  val summary = blockedSummary(top)
  val check = top.location ?: top.slotName
  return when (top.state) {
    BlockedState.CHECKED -> t.blockedCheckedAlready(check)
    BlockedState.REACHABLE -> t.blockedReachableNow(check, top.slotName)
    BlockedState.BLOCKED, BlockedState.UNKNOWN -> {
      val away = summary.items?.let { t.blockedAway(check, it, summary.exact) } ?: t.blockedNoWay(check)
      val next = if (summary.next.isEmpty()) t.blockedNothingNow
      else t.blockedNext(namesList(summary.next, t.blockedAnd), several = summary.next.size > 1)
      "$away $next"
    }
  }
}
