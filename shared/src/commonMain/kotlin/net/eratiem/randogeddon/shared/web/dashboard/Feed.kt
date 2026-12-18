package net.eratiem.randogeddon.shared.web.dashboard

import net.eratiem.randogeddon.shared.EventType
import net.eratiem.randogeddon.shared.FeedEvent
import net.eratiem.randogeddon.shared.FeedKind
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.feedOf
import net.eratiem.randogeddon.shared.i18n.FeedTexts
import net.eratiem.randogeddon.shared.i18n.Texts

/* The live feed's lines (the old web app's dashboard/Feed.kt and app/Texts.kt's templates). See Overview.kt. */

/** How a part of a line is written: its weight (400, 600 semibold, 700 bold), its colour's name, in italics. */
data class PartStyle(val weight: Int = 400, val color: String? = null, val italic: Boolean = false)

/** A part of a line: [text] in [style] (`null`: as the line is). */
data class TextPart(val text: String, val style: PartStyle? = null)

private val MARK = Regex("""\{(\w+)\}""")

/**
 * [template] (a text with `{name}` marks, e.g. `{sender} sent {item} to {receiver}`) in its parts: each mark as its
 * text from [parts] in its style, the words between them in [rest] (or as they are). A mark [parts] hasn't: empty.
 */
fun templateParts(
  template: String,
  parts: Map<String, Pair<String, PartStyle?>>,
  rest: PartStyle? = null,
): List<TextPart> =
  buildList {
    var at = 0
    fun words(until: Int) {
      if (until > at) add(TextPart(template.substring(at, until), rest))
    }
    MARK.findAll(template).forEach { mark ->
      words(mark.range.first)
      val (text, style) = parts[mark.groupValues[1]] ?: ("" to null)
      add(TextPart(text, style))
      at = mark.range.last + 1
    }
    words(template.length)
  }

/** [template] with its marks filled in, without styles. */
fun fillTemplate(template: String, vararg parts: Pair<String, String>): String {
  val values = parts.toMap()
  return MARK.replace(template) { values[it.groupValues[1]].orEmpty() }
}

/** The feed's filter's name. */
fun FeedKind.label(f: FeedTexts): String = when (this) {
  FeedKind.ALL -> f.allEvents
  FeedKind.PROGRESSION -> f.progression
  FeedKind.ITEMS -> f.items
  FeedKind.KEYS -> f.keysAndGoals
  FeedKind.HINTS -> f.hints
  FeedKind.LINKS -> f.links
  FeedKind.OTHER -> f.connectionsAndChat
}

/**
 * A line of the feed: its mark ([icon], or a dot where there is none) in [color], [highlight]ed (a key found, a goal)
 * on its tint; the event's text in its [parts]; below it the death's [cause] or the item's [location], if any.
 */
data class FeedLineView(
  val color: String,
  val icon: String?,
  val highlight: Boolean,
  val parts: List<TextPart>,
  val cause: String? = null,
  val location: String? = null,
)

/** The feed's line of [e], in [t]'s words. */
fun feedLine(e: FeedEvent, t: Texts): FeedLineView {
  val f = t.feed
  val (color, icon) = when (e.type) {
    EventType.ITEM, EventType.HANDOUT -> itemColor(e.flags) to null
    EventType.UNLOCK -> "key" to "KEY"
    EventType.GOAL -> "ok" to "FLAG"
    EventType.HINT -> "progression" to null
    EventType.RELEASE, EventType.COLLECT -> "progression" to null
    EventType.CHEAT, EventType.LINK -> "trap" to null
    else -> "muted" to null
  }
  val bold = PartStyle(600)
  val system = PartStyle(color = "muted", italic = true)
  val item = PartStyle(600, itemColor(e.flags))
  val player = mapOf("player" to (e.playerName.orEmpty() to bold))
  val parts = buildList {
    when (e.type) {
      EventType.ITEM -> addAll(
        templateParts(
          if (e.sender == e.receiver) f.foundOwn else f.sent,
          mapOf(
            "sender" to (e.senderName.orEmpty() to bold),
            "item" to (e.itemName.orEmpty() to item),
            "receiver" to (e.receiverName.orEmpty() to bold),
          ),
        )
      )

      EventType.HANDOUT -> addAll(
        templateParts(
          f.handedOut,
          mapOf(
            "item" to (e.itemName.orEmpty() to item),
            "receiver" to (e.receiverName.orEmpty() to bold),
            "slot" to ((e.playerName ?: f.aSlot) to PartStyle(700, "key")),
          ),
        )
      )

      EventType.CHEAT -> {
        add(TextPart(f.cheat, PartStyle(600, "trap")))
        val action = e.cheatAction
        // A cheat for several items or locations (since 0.24.18): the first few named, how many in all
        val count = e.cheatCount
        // Events from before 0.9.3 have only the English sentence
        add(
          TextPart(
            if (action == null) e.message.orEmpty()
            else if (count != null) {
              t.cheats.feedLineSeveral(
                e.cheatBy.orEmpty(), e.cheatRole, action, e.cheatSlot.orEmpty(), e.cheatValue, count,
              )
            } else t.cheats.feedLine(e.cheatBy.orEmpty(), e.cheatRole, action, e.cheatSlot.orEmpty(), e.cheatValue)
          )
        )
      }

      EventType.UNLOCK -> addAll(
        templateParts(
          f.unlocked,
          mapOf(
            "sender" to (e.senderName.orEmpty() to bold),
            "slot" to ((e.playerName ?: f.aSlot) to PartStyle(700, "key")),
          ),
        )
      )

      EventType.HINT -> {
        add(TextPart(f.hint, system))
        addAll(
          templateParts(
            // A hint that names only the slot has no location (an ordinary one always has a name)
            if (e.locationName.isNullOrEmpty()) f.hintSomewhereLine else f.hintLine,
            mapOf(
              "receiver" to (e.receiverName.orEmpty() to bold),
              "item" to (e.itemName.orEmpty() to item),
              "location" to (e.locationName.orEmpty() to null),
              "finder" to (e.finderName.orEmpty() to bold),
            ),
          )
        )
        if (e.found) add(TextPart(f.found, PartStyle(600, "ok")))
      }

      EventType.GOAL -> add(TextPart(fillTemplate(f.goal, "player" to e.playerName.orEmpty()), PartStyle(700, "ok")))
      EventType.RELEASE -> addAll(templateParts(f.released, player, rest = system))
      EventType.COLLECT -> addAll(templateParts(f.collected, player, rest = system))
      EventType.JOIN -> addAll(templateParts(f.joined, player, rest = system))
      EventType.PART -> addAll(templateParts(f.left, player, rest = system))
      EventType.CHAT -> {
        add(TextPart(e.playerName ?: "", bold))
        add(TextPart(": ${e.message ?: ""}"))
      }
      EventType.COUNTDOWN -> add(TextPart(e.message ?: "", PartStyle(700, "ok")))

      EventType.LINK -> {
        add(TextPart("${e.link.orEmpty()}: ", PartStyle(600, "trap")))
        // Who it came from: their slot if their client names it, else what the client says
        val from = (e.playerName ?: e.linkSource ?: f.someone) to bold
        val trap = e.message
        when {
          e.link != "TrapLink" -> addAll(templateParts(f.died, mapOf("player" to from)))
          trap.isNullOrEmpty() -> addAll(templateParts(f.trappedSome, mapOf("player" to from)))
          else -> addAll(templateParts(f.trapped, mapOf("player" to from, "item" to (trap to PartStyle(600, "trap")))))
        }
      }
    }
    // An item a client took with !getitem: Archipelago marks it as a cheat
    if (e.cheat && e.type != EventType.CHEAT) add(TextPart(f.cheatMark, PartStyle(600, "trap")))
  }
  // A death's cause, in its game's words; where an item (or a key) was found
  val cause = e.message?.takeIf { e.type == EventType.LINK && e.link == "DeathLink" && it.isNotEmpty() }
  val location = e.locationName?.takeIf { (e.type == EventType.ITEM || e.type == EventType.UNLOCK) && it.isNotEmpty() }
  return FeedLineView(color, icon, e.type == EventType.UNLOCK || e.type == EventType.GOAL, parts, cause, location)
}

/**
 * The events of [s] newer than [after] (an event's ID) that the feed's filters ([slots], [kind], [q]) show, newest
 * first: what came in live on top of a list loaded by ranges.
 */
fun liveEvents(s: Summary, after: Long, slots: Set<Int>?, kind: FeedKind, q: String): List<FeedEvent> =
  feedOf(s.events.filter { it.id > after }, slots, kind, q)

/** The newest event of [s], its ID; `null`: none yet. */
fun newestEvent(s: Summary): Long? = s.events.lastOrNull()?.id
