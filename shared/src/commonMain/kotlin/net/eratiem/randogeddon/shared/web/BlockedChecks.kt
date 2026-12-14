package net.eratiem.randogeddon.shared.web

import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedItemStep
import net.eratiem.randogeddon.shared.BlockedNeed
import net.eratiem.randogeddon.shared.BlockedNote
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.BlockedStep
import net.eratiem.randogeddon.shared.i18n.SessionAdminTexts

// What blocks a check (0.24.13), the panel's section "Blocked check": the chain the tracker answers ([BlockedStep]) as a
// flat list of lines, each with its depth, so the web app only draws them; and the summary under it (how many items the
// check is away, with which slots the next steps are). Worked out here, tested on the JVM. Since 0.24.14 the same for
// an item asked about ([blockedItemLines]); the short form's choice of way is shared with the picture
// ([BlockedAnswer.followedNeeds], [BlockedAnswer.followedPlaces]; `BlockedPicture.kt`). Since 0.24.18 an answer has
// each check once with what it waits for, and where the chain comes to it again only a stub of it
// ([BlockedStep.again]): everything here walks the answer through [BlockedAnswer], which resolves a stub and counts
// each check once.

/** The most lines the chain is drawn with; after them one line says it goes on ([BlockedLineKind.CUT]). */
const val MAX_BLOCKED_LINES = 300

/** The most lines a chain asked for fully ([net.eratiem.randogeddon.shared.BlockedRequest.full]) is drawn with. */
const val MAX_BLOCKED_LINES_FULL = 2000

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

  /**
   * The item asked about (since 0.24.14), at depth 0: its name and classification, whose it is ([BlockedLine.slot]) and
   * how many copies of it are still to come ([BlockedLine.count]); none: all found already, or, where
   * [BlockedLine.placed] is 0, the seed has none for the slot. Its places follow ([PLACE]).
   */
  ITEM,

  /**
   * Since 0.24.18: the check above ([BlockedLine.slot], [BlockedLine.game], [BlockedLine.check] where named) stands
   * further up the chain already with what it waits for: "followed above". Nothing more below it.
   */
  AGAIN,
}

/**
 * A line of the chain at [depth] (0: the check asked about). [slot] and [game]: the slot it names; [check]: the check's
 * name, where the names were asked for (always on the first line); [item] and [flags]: the item and its classification
 * (the feed's colours). [further]: its words are about a check further down the chain ("that check needs"), not the
 * one asked about. [placed]: on the line of an item asked about ([BlockedLineKind.ITEM]), how many copies of it the
 * seed has for the slot in all.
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
  val placed: Int = 0,
)

/** [step]'s word for the items it names: a logic of before might leave it out (items named are then any of them). */
internal fun blockedBy(step: BlockedStep): BlockedBy = step.by ?: if (step.needs.isNotEmpty()) BlockedBy.ANY else BlockedBy.UNCLEAR

/**
 * What a form follows of a check's items ([needs], each with its index in the answer): every one, or in the short form
 * ([short]) of items any one of which is enough only the nearest ([nearestOf]: the fewest items to something a slot can
 * do now, as the summary counts them). [more]: items not named that are said as such; [otherItems]: in the short form,
 * the others, named or not.
 */
internal class FollowedNeeds(val needs: List<IndexedValue<BlockedNeed>>, val more: Int, val otherItems: Int, val short: Boolean)

/**
 * What a form follows of an item's places ([places], each with its index in the answer, as the answer has it: a
 * place can be a stub, [BlockedAnswer.resolve]): every one, or in the short form the nearest ([nearestOf]). [copies]:
 * how many copies are still to come in all; [left]: those not followed (not named, or left out by the short form).
 */
internal class FollowedPlaces(val places: List<IndexedValue<BlockedStep>>, val left: Int, val copies: Int)

/**
 * An answer being walked (since 0.24.18), from [tops] (the check asked about, or the places of the item asked about).
 * Where the chain comes to a check again, the answer has it as a stub ([BlockedStep.again]: its slot, check, state and
 * [BlockedStep.ref], nothing of what it waits for); [resolve] gives the step of the same ref that has the rest, found by
 * walking the whole answer once. What is worked out for a check (its way, [wayOf]) is remembered by its ref, so each
 * check counts once however often the chain comes to it, and a large answer with many stubs is walked in the time of
 * its size. An answer without refs (a logic of before) is walked as it is.
 */
internal class BlockedAnswer(tops: List<BlockedStep>) {
  /** Each ref's step with what it waits for. */
  private val steps = HashMap<Int, BlockedStep>()

  /** Each ref's way, once worked out (`null` among them: none). */
  private val ways = HashMap<Int, Way?>()

  /** The refs whose way is being worked out: one that leads back to itself (not in a sound answer) counts as no way. */
  private val working = HashSet<Int>()

  init {
    tops.forEach { index(it) }
  }

  private fun index(step: BlockedStep) {
    val ref = step.ref
    if (ref != null && !step.again) steps.getOrPut(ref) { step }
    for (need in step.needs) for (at in need.at) index(at)
  }

  /** [place] itself; where it is a stub, the step of its ref with what it waits for (the stub where the answer has none). */
  fun resolve(place: BlockedStep): BlockedStep = if (place.again) place.ref?.let { steps[it] } ?: place else place

  /**
   * [step]'s ([resolve]d) word for its items ([blockedBy]); `null` where it isn't blocked, or is a stub the answer has
   * no full step for (it is drawn by its state alone).
   */
  fun byOf(step: BlockedStep): BlockedBy? = if (step.state == BlockedState.BLOCKED && !step.again) blockedBy(step) else null

  /** What the text chain and the picture follow of [step]'s ([resolve]d) items, by [by] ([byOf]); [all]: every way. */
  fun followedNeeds(step: BlockedStep, by: BlockedBy, all: Boolean): FollowedNeeds =
    if (!all && by == BlockedBy.ANY && step.needs.isNotEmpty()) {
      val i = nearestOf(step.needs.map { needWay(it) })
      FollowedNeeds(listOf(IndexedValue(i, step.needs[i])), 0, step.needs.size - 1 + step.more, short = true)
    } else {
      FollowedNeeds(step.needs.withIndex().toList(), step.more, 0, short = false)
    }

  /** What the text chain and the picture follow of [need]'s places; [all]: every way. */
  fun followedPlaces(need: BlockedNeed, all: Boolean): FollowedPlaces {
    val copies = maxOf(need.copies, need.at.size)
    val places = if (!all && need.at.isNotEmpty()) {
      val i = nearestOf(need.at.map { wayOf(it) })
      listOf(IndexedValue(i, need.at[i]))
    } else {
      need.at.withIndex().toList()
    }
    return FollowedPlaces(places, copies - places.size, copies)
  }

  /**
   * [place]'s shortest way ([resolve]d; remembered by its ref); `null`: none known (never reached, several ways, not
   * followed, an item with no place, a stub without its full step).
   */
  fun wayOf(place: BlockedStep): Way? {
    val step = resolve(place)
    val ref = step.ref ?: return stepWay(step)
    if (ways.containsKey(ref)) return ways[ref]
    if (!working.add(ref)) return null
    val way = stepWay(step)
    working.remove(ref)
    ways[ref] = way
    return way
  }

  private fun stepWay(step: BlockedStep): Way? = when (step.state) {
    BlockedState.CHECKED, BlockedState.REACHABLE -> Way(0, true)
    BlockedState.UNKNOWN -> null
    BlockedState.BLOCKED -> {
      when (byOf(step)) {
        null, BlockedBy.UNCLEAR, BlockedBy.NEVER -> null
        // The nearest of the items; one not named might be nearer
        BlockedBy.ANY -> nearest(step.needs.mapNotNull { needWay(it) })?.let { it.copy(exact = it.exact && step.more == 0) }
        // Every one of them, and at least one item for each not named; more besides: at least that many. A check that
        // several of them come to counts on each way through it (a large answer can sum past an Int: held at its most)
        BlockedBy.ALL -> {
          val each = step.needs.map { needWay(it) }
          if (each.any { it == null }) null
          else Way(held(each.sumOf { it!!.items.toLong() } + step.more), each.all { it!!.exact } && step.more == 0 && step.enough)
        }
      }
    }
  }

  /** [need]'s way: the item itself, and the nearest of its places; a copy not named might be nearer. */
  fun needWay(need: BlockedNeed): Way? =
    nearest(need.at.mapNotNull { wayOf(it) })?.let { Way(held(it.items + 1L), it.exact && need.copies <= need.at.size) }

  /** [count] as an Int, at most [Int.MAX_VALUE]. */
  private fun held(count: Long): Int = count.coerceAtMost(Int.MAX_VALUE.toLong()).toInt()

  /**
   * The slots whose checks the short form ends at that can be reached now, from [place], each once, in the chain's
   * order: the way it draws (of one-is-enough items the nearest, of an item's places the nearest; every item that is
   * needed), so the summary never names a nearer way than the one shown. Each check is followed once.
   */
  fun nextOf(place: BlockedStep): List<String> = mutableListOf<String>().also { reachable(place, it, HashSet()) }.distinct()

  /** [need]'s places the short form follows, as [nextOf]. */
  fun nextOf(need: BlockedNeed): List<String> = mutableListOf<String>().also { reachable(need, it, HashSet()) }.distinct()

  private fun reachable(place: BlockedStep, into: MutableList<String>, seen: MutableSet<Int>) {
    val step = resolve(place)
    val ref = step.ref
    if (ref != null && !seen.add(ref)) return
    when (step.state) {
      BlockedState.REACHABLE -> into += step.slotName
      BlockedState.BLOCKED -> {
        val by = byOf(step)
        if (by == BlockedBy.ANY || by == BlockedBy.ALL) {
          followedNeeds(step, by, all = false).needs.forEach { (_, need) -> reachable(need, into, seen) }
        }
      }
      BlockedState.CHECKED, BlockedState.UNKNOWN -> Unit
    }
  }

  private fun reachable(need: BlockedNeed, into: MutableList<String>, seen: MutableSet<Int>) {
    followedPlaces(need, all = false).places.forEach { (_, at) -> reachable(at, into, seen) }
  }
}

/**
 * The index of the nearest of [ways] (as [nearest] picks: the fewest items, an exact count before an "at least" one;
 * of equal ones the first in the answer's order); the first where none leads to anything that can be done now.
 */
private fun nearestOf(ways: List<Way?>): Int {
  var best = -1
  ways.forEachIndexed { i, way ->
    val held = ways.getOrNull(best)
    if (way != null && (held == null || way.items < held.items || (way.items == held.items && way.exact && !held.exact))) best = i
  }
  return best.coerceAtLeast(0)
}

/**
 * The lines being made of [answer], at most [max]; [all]: every way, else the short form ([blockedLines]); [cut]: more
 * didn't fit; [written]: the refs of the checks written out with what they wait for.
 */
private class LineList(private val max: Int, val all: Boolean, val answer: BlockedAnswer) {
  val lines = mutableListOf<BlockedLine>()
  var cut = false
  val written = HashSet<Int>()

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
 * The short form (the default; [all] `false`) reads as a chain, one line a step, along the nearest way as the summary
 * counts it ([blockedSummary]): of items any one of which is enough only the nearest is followed (the fewest items to
 * something a slot can do now, an exact count before an "at least" one; of equal ones, or where none leads to anything
 * that can be done now, the first in the answer's order), then one line for the others ([BlockedLineKind.OTHER_ITEMS]);
 * every item that is needed is shown; of an item's places only the nearest is followed, on the item's own line, then
 * one line for the others ([BlockedLineKind.MORE_PLACES]). [all]: the whole tree, every item and every place.
 *
 * Since 0.24.18 a check stands with what it waits for once: at the first place the form drawn comes to it (in the
 * short form that can be where the answer has a stub of it, its full step lying in a branch the short form doesn't
 * follow). Where the chain comes to it again, its line as any place's and below it one line saying it is followed
 * above ([BlockedLineKind.AGAIN]); a check that waits for nothing to follow (reachable, checked, not followed, no single
 * item named) takes its one line again instead. [max]: [MAX_BLOCKED_LINES], or [MAX_BLOCKED_LINES_FULL] for a chain
 * asked for fully.
 */
fun blockedLines(top: BlockedStep, all: Boolean = false, max: Int = MAX_BLOCKED_LINES): List<BlockedLine> {
  val list = LineList(max, all, BlockedAnswer(listOf(top)))
  list.add(BlockedLine(0, BlockedLineKind.CHECK, slot = top.slotName, game = top.game, check = top.location, state = top.state))
  // How the asked check stands is on its own line: below it only what it waits for, or why it wasn't followed
  if (top.state == BlockedState.BLOCKED || top.state == BlockedState.UNKNOWN) list.body(top, 1, further = false)
  if (list.cut) list.lines += BlockedLine(0, BlockedLineKind.CUT)
  return list.lines
}

/**
 * What [place] waits for (or how its branch ends), at [depth]; a stub resolved, a check written out before followed
 * by a line saying so; nothing more once the list is full.
 */
private fun LineList.body(place: BlockedStep, depth: Int, further: Boolean) {
  if (full) {
    cut = true
    return
  }
  val step = answer.resolve(place)
  val ref = step.ref
  when (step.state) {
    BlockedState.CHECKED -> add(BlockedLine(depth, BlockedLineKind.CHECKED, slot = step.slotName, game = step.game))
    BlockedState.REACHABLE -> add(BlockedLine(depth, BlockedLineKind.REACHABLE, slot = step.slotName, game = step.game))
    BlockedState.UNKNOWN -> add(BlockedLine(depth, BlockedLineKind.NOT_FOLLOWED, note = step.note))
    BlockedState.BLOCKED -> {
      // A stub the answer has no full step for: its line above says all there is
      val by = answer.byOf(step) ?: return
      when (by) {
        BlockedBy.UNCLEAR, BlockedBy.NEVER -> add(BlockedLine(depth, BlockedLineKind.HEADING, by = by, further = further))
        BlockedBy.ANY, BlockedBy.ALL -> {
          if (ref != null && !written.add(ref)) {
            add(BlockedLine(depth, BlockedLineKind.AGAIN, slot = place.slotName, game = place.game, check = place.location))
            return
          }
          val enough = by == BlockedBy.ANY || step.enough
          val followed = answer.followedNeeds(step, by, all)
          if (followed.short) {
            // The short form: the first of the items, any one of which is enough, and a line for the others
            need(followed.needs.single().value, depth, further, listed = false)
            if (followed.otherItems > 0) add(BlockedLine(depth, BlockedLineKind.OTHER_ITEMS, count = followed.otherItems))
          } else if (step.needs.size == 1 && step.more == 0 && enough) {
            // One item that alone opens it: its own line, no heading
            need(step.needs.single(), depth, further, listed = false)
          } else {
            add(BlockedLine(depth, BlockedLineKind.HEADING, by = by, enough = enough, further = further))
            followed.needs.forEach { need(it.value, depth + 1, further, listed = true) }
            if (followed.more > 0) add(BlockedLine(depth + 1, BlockedLineKind.MORE, count = followed.more))
          }
        }
      }
    }
  }
}

/** [need] at [depth]: where it lies, and what each of its places waits for in turn. */
private fun LineList.need(need: BlockedNeed, depth: Int, further: Boolean, listed: Boolean) {
  val followed = answer.followedPlaces(need, all)
  val copies = followed.copies
  // One place, or the short form's first: on the item's own line
  if (followed.places.isNotEmpty() && (copies == 1 || !all)) {
    val at = followed.places.first().value
    add(
      BlockedLine(
        depth, BlockedLineKind.NEEDS, slot = at.slotName, game = at.game, check = at.location, item = need.item,
        flags = need.flags, count = copies, further = further, listed = listed,
      ),
    )
    body(at, depth + 1, further = true)
    if (followed.left > 0) add(BlockedLine(depth + 1, BlockedLineKind.MORE_PLACES, count = followed.left))
    return
  }
  add(BlockedLine(depth, BlockedLineKind.NEEDS, item = need.item, flags = need.flags, count = copies, further = further, listed = listed))
  places(followed, depth + 1)
}

/** The [followed] places of an item, each at [depth] with what it waits for below it, then a line for the rest. */
private fun LineList.places(followed: FollowedPlaces, depth: Int) {
  followed.places.forEach { (_, at) ->
    add(BlockedLine(depth, BlockedLineKind.PLACE, slot = at.slotName, game = at.game, check = at.location))
    body(at, depth + 1, further = true)
  }
  if (followed.left > 0) {
    // The short form's other copies; every way: those the answer doesn't name
    val kind = if (!all && followed.places.isNotEmpty()) BlockedLineKind.MORE_PLACES else BlockedLineKind.MORE
    add(BlockedLine(depth, kind, count = followed.left))
  }
}

/**
 * The chain from an item asked about ([top]): its own line ([BlockedLineKind.ITEM]), then each place a copy of it still
 * lies at with what that check waits for in turn, as an item's places in [blockedLines] (the short form: the first
 * place, with a line for the others). At most [max] lines, then a last one saying the chain goes on. A check the chain
 * comes to again as in [blockedLines].
 */
fun blockedItemLines(top: BlockedItemStep, all: Boolean = false, max: Int = MAX_BLOCKED_LINES): List<BlockedLine> {
  val need = top.need
  val list = LineList(max, all, BlockedAnswer(need.at))
  val followed = list.answer.followedPlaces(need, all)
  list.add(
    BlockedLine(
      0, BlockedLineKind.ITEM, slot = top.slotName, game = top.game, item = need.item, flags = need.flags,
      count = followed.copies, placed = top.placed,
    ),
  )
  list.places(followed, 1)
  if (list.cut) list.lines += BlockedLine(0, BlockedLineKind.CUT)
  return list.lines
}

/**
 * The summary under the chain: how [top] stands; [items]: how many items it is away at the least, by the shortest way
 * to something a slot can do now (`null`: no such way is known); [exact]: nothing unknown lies on that way (else it is
 * about that many); [next]: the slots that can collect something now at the ends of the way the short form draws
 * ([blockedLines]; every item that is needed, each to its nearest place), each once, in the chain's order.
 */
data class BlockedSummary(val state: BlockedState, val items: Int?, val exact: Boolean, val next: List<String>)

/** [top]'s summary ([BlockedSummary]); through stubs, each check counted once ([BlockedAnswer]). */
fun blockedSummary(top: BlockedStep): BlockedSummary {
  val answer = BlockedAnswer(listOf(top))
  val way = answer.wayOf(top)
  return BlockedSummary(top.state, way?.items, way?.exact ?: false, answer.nextOf(top))
}

/** The shortest way from a check to what a slot can do now: [items] on it; [exact]: nothing unknown on it. */
internal data class Way(val items: Int, val exact: Boolean)

/** The shortest of [ways], an exact one before one that isn't of the same length; `null`: none. */
private fun nearest(ways: List<Way>): Way? = ways.minWithOrNull(compareBy<Way> { it.items }.thenBy { !it.exact })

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
      "$away ${nextText(summary.next, t)}"
    }
  }
}

/** The summary's second sentence: with which slots the next steps are ([next]), or that nothing can be done now. */
private fun nextText(next: List<String>, t: SessionAdminTexts): String =
  if (next.isEmpty()) t.blockedNothingNow else t.blockedNext(namesList(next, t.blockedAnd), several = next.size > 1)

/**
 * The sentence under the chain from an item asked about ([top]), in [t]'s words: that the seed has none of it for the
 * slot, or that every copy is found already; else how many items away the nearest copy still to come is (by the
 * shortest way to something a slot can do now; 0: a slot can collect it now) and with which slots the next steps are.
 */
fun blockedItemSummaryText(top: BlockedItemStep, t: SessionAdminTexts): String {
  val need = top.need
  val copies = maxOf(need.copies, need.at.size)
  return when {
    copies == 0 && top.placed == 0 -> t.blockedItemNotPlaced(need.item, top.slotName)
    copies == 0 -> t.blockedItemFoundAll(need.item, top.slotName)
    else -> {
      // The nearest of its places (the one the short form draws); a copy not named might be nearer
      val answer = BlockedAnswer(need.at)
      val way = nearest(need.at.mapNotNull { answer.wayOf(it) })
      val away = way?.let { t.blockedItemAway(need.item, it.items, it.exact && copies <= need.at.size) } ?: t.blockedNoWay(need.item)
      "$away ${nextText(answer.nextOf(need), t)}"
    }
  }
}
