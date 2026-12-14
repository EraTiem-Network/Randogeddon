package net.eratiem.randogeddon.shared

import kotlinx.serialization.Serializable
import net.eratiem.randogeddon.shared.web.shownAvailable

/*
 * The long lists' ranges (Phase 24): the server filters a list as a whole and answers the rows from `from` on, at most
 * `count` of them, with how many there are in all ([total]), so that the web app's scroll bar knows the list's length.
 */

/** `GET …/events?from&count&slots&kind&q`: the feed's events, newest first, those [from] on of the [total] that match. */
@Serializable
data class EventRange(val total: Int, val from: Int, val events: List<FeedEvent>) {
  companion object {
    const val MAX = 200
  }
}

/** `GET …/player/{slot}/checks?list=available|missing&from&count&q`: a slot's checks, as its panel lists them. */
@Serializable
data class CheckRange(val total: Int, val from: Int, val checks: List<String>)

/** `GET …/player/{slot}/items?list=sent&from&count&q`: what the slot's locations held, as listed. */
@Serializable
data class SentItemRange(val total: Int, val from: Int, val items: List<SentItemView>)

/** `GET …/player/{slot}/items?list=received&from&count&q`: what the slot received, newest first. */
@Serializable
data class ReceivedItemRange(val total: Int, val from: Int, val items: List<ReceivedItemView>)

/** The most rows a range route answers at once (the events' [EventRange.MAX] as well). */
const val RANGE_MAX = 200

/** The rows of [all] from [from] (kept within it), at most [count] (1 to [max]): where they start, and the rows. */
fun <T> rangeOf(all: List<T>, from: Int?, count: Int?, max: Int = RANGE_MAX): Pair<Int, List<T>> {
  val start = (from ?: 0).coerceIn(0, all.size)
  val n = (count ?: max).coerceIn(1, max)
  return start to all.subList(start, minOf(all.size, start + n))
}

/** The feed's filter of kinds; its [key] in the events route's `kind`. */
enum class FeedKind {
  ALL, PROGRESSION, ITEMS, KEYS, HINTS, LINKS, OTHER;

  val key: String get() = name.lowercase()

  fun takes(e: FeedEvent): Boolean = when (this) {
    ALL -> true
    PROGRESSION -> (e.type == EventType.ITEM || e.type == EventType.HANDOUT) && e.flags and ItemFlags.PROGRESSION != 0
    ITEMS -> e.type == EventType.ITEM || e.type == EventType.HANDOUT
    KEYS -> e.type in KEY_EVENTS
    HINTS -> e.type == EventType.HINT
    LINKS -> e.type == EventType.LINK
    OTHER -> e.type in OTHER_EVENTS
  }

  companion object {
    /** The kind of [key]; anything else: [ALL]. */
    fun of(key: String?): FeedKind = entries.firstOrNull { it.key == key } ?: ALL

    private val KEY_EVENTS = setOf(EventType.UNLOCK, EventType.GOAL, EventType.RELEASE, EventType.COLLECT)
    private val OTHER_EVENTS = setOf(EventType.CHAT, EventType.JOIN, EventType.PART, EventType.COUNTDOWN, EventType.CHEAT)
  }
}

/** Whether [q] is in any of the event's names or texts. */
fun FeedEvent.says(q: String): Boolean = listOfNotNull(
  playerName, senderName, receiverName, finderName, itemName, locationName, message, cheatBy, cheatSlot, cheatValue,
  link, linkSource,
).any { it.contains(q, ignoreCase = true) }

/**
 * Whether the feed shows [this] under its filters: one of [slots] takes part in it (`null`: anyone), it is of [kind],
 * and [q] (trimmed; empty: anything) is in it.
 */
fun FeedEvent.inFeed(slots: Set<Int>?, kind: FeedKind, q: String): Boolean =
  (slots == null || listOf(slot, sender, receiver, finder).any { it != null && it in slots }) &&
    kind.takes(this) && (q.isEmpty() || says(q))

/** Of [events] (oldest first, as kept), the ones the feed shows under its filters, newest first. */
fun feedOf(events: List<FeedEvent>, slots: Set<Int>?, kind: FeedKind, q: String): List<FeedEvent> =
  events.asReversed().filter { it.inFeed(slots, kind, q) }

/** The lists of a slot's checks: those available now ([shownAvailable]) and the rest of its remaining ones. */
enum class CheckList {
  AVAILABLE, MISSING;

  val key: String get() = name.lowercase()

  companion object {
    fun of(key: String?): CheckList? = entries.firstOrNull { it.key == key }
  }
}

/** The checks of [list] in [detail] as its panel lists them, those with [q] in them (trimmed; empty: all). */
fun checksOf(detail: PlayerDetail, list: CheckList, q: String): List<String> {
  val available = shownAvailable(detail)
  val listed = when (list) {
    CheckList.AVAILABLE -> available
    CheckList.MISSING -> available.toSet().let { shown -> detail.missing.filter { it !in shown } }
  }
  return if (q.isEmpty()) listed else listed.filter { it.contains(q, ignoreCase = true) }
}

/** What [detail]'s locations held, those with [q] in their item, receiver or location. */
fun sentItemsOf(detail: PlayerDetail, q: String): List<SentItemView> =
  detail.sentItems.filter { q.isEmpty() || "${it.item} ${it.to} ${it.location}".contains(q, ignoreCase = true) }

/** What [detail]'s slot received, newest first, those with [q] in their item, sender or location. */
fun receivedItemsOf(detail: PlayerDetail, q: String): List<ReceivedItemView> =
  detail.items.asReversed().filter { q.isEmpty() || "${it.item} ${it.from} ${it.location}".contains(q, ignoreCase = true) }
