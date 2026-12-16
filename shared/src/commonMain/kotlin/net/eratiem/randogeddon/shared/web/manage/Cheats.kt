package net.eratiem.randogeddon.shared.web.manage

import net.eratiem.randogeddon.shared.CheatAction
import net.eratiem.randogeddon.shared.CheatLogEntry
import net.eratiem.randogeddon.shared.CheatNames
import net.eratiem.randogeddon.shared.CheatPick
import net.eratiem.randogeddon.shared.CheatRequest
import net.eratiem.randogeddon.shared.CheatView
import net.eratiem.randogeddon.shared.HintDetail
import net.eratiem.randogeddon.shared.HintPick
import net.eratiem.randogeddon.shared.LOCK_CHEATS
import net.eratiem.randogeddon.shared.LockedSlot
import net.eratiem.randogeddon.shared.MAX_CHEAT_COPIES
import net.eratiem.randogeddon.shared.MAX_CHEAT_PICKS
import net.eratiem.randogeddon.shared.i18n.CheatTexts
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.web.pathSegment

/*
 * The cheats of the Session-Management panel and support's help (the old app's manage/AdminCheats.kt, since 0.24.18
 * with a cheat for several items or locations, since 0.24.19 with "available"), as plain logic: what the form holds
 * and how each choice changes it ([CheatForm]), what it shows ([cheatFormView]), the request it sends and what it says
 * once that went through ([cheatSend]), and the session's cheats so far ([cheatLog]). Copied in 0.25.8 for the new web
 * app; the old app keeps its own copy until it goes. The requests and their bodies are the old app's.
 */

/** Which copy an item hint names, and what it names (only the slot, or its location too): kept in this browser. */
const val HINT_PICK_KEY = "ap-hint-pick"
const val HINT_DETAIL_KEY = "ap-hint-detail"

/** How often the section asks for the cheats again (the tracker learns a new seed's slots a moment after it runs). */
const val CHEATS_ASK_MS = 10_000L

/** How often the names are asked for again while the list has only the locations available now. */
const val AVAILABLE_ASK_MS = 5_000L

/** How many of the picks the question before a cheat for several names, the rest counted. */
const val PICKS_NAMED = 8

/** How many of the session's cheats the section lists. */
const val CHEAT_LOG_SHOWN = 15

/** How many of a logged cheat's items or locations its line names; more: a click shows all of them. */
const val CHEAT_LOG_NAMED = 3

/** The cheats with an item to pick, the hints, the ones with a location to pick. */
val WITH_ITEM = setOf(CheatAction.ITEM, CheatAction.HINT)
val HINT_CHEATS = setOf(CheatAction.HINT, CheatAction.HINT_LOCATION)
val WITH_LOCATION = setOf(CheatAction.LOCATION, CheatAction.HINT_LOCATION)

/** What support does: no release or collect. */
val SUPPORT_CHEATS = WITH_ITEM + WITH_LOCATION + LOCK_CHEATS

/** The cheats that take several items or locations at once, picked in the list with ticks. */
val SEVERAL_CHEATS = setOf(CheatAction.ITEM, CheatAction.LOCATION)

/** The cheats' route of session [id]: its Session-Managers' (and Administrators'), or its support's. */
fun cheatPath(id: String, support: Boolean): String = managePath(id, if (support) "support" else "manage/cheat")

/** [slot]'s items and open locations on the cheats' route. */
fun cheatNamesPath(id: String, support: Boolean, slot: String): String =
  "${cheatPath(id, support)}/names?slot=${slot.pathSegment()}"

/**
 * The cheats offered: hints only where the session allows them, support's only, the lock cheats while one is locked.
 */
fun cheatActions(view: CheatView, support: Boolean): List<CheatAction> = CheatAction.entries.filter {
  (view.cheatHints || it !in HINT_CHEATS) && (!support || it in SUPPORT_CHEATS) &&
    (it !in LOCK_CHEATS || view.locked.isNotEmpty()) &&
    // Unlock checks the key's location since 0.21.7: the old action isn't offered any more
    it != CheatAction.KEY_LOCATION
}

/**
 * A row of the list with ticks: its [key] (an item, a location, or another world's location as `world\u0000location`),
 * its [label], and whether a ticked one takes a count of copies ([countable]: an item the seed doesn't place exactly
 * once for the slot).
 */
data class PickRow(val key: String, val label: String, val countable: Boolean = false)

/** Another world's location, as a row's key: the world and the location. */
fun incomingKey(world: String, location: String): String = "$world\u0000$location"

fun splitIncoming(key: String): Pair<String, String> =
  key.split('\u0000', limit = 2).let { it[0] to it.getOrElse(1) { "" } }

/** A ticked row as the request's pick: [count] copies of an item, a location once (one of another world [incoming]). */
fun cheatPick(action: CheatAction, incoming: Boolean, key: String, count: Int): CheatPick = when {
  incoming -> splitIncoming(key).let { (world, location) -> CheatPick(value = location, from = world) }
  action == CheatAction.ITEM -> CheatPick(value = key, count = count)
  else -> CheatPick(value = key)
}

/**
 * A ticked row as the cheat's log names it: "5 × Small Key", "Bow", a location, another world's as "World · Location".
 */
fun shownPick(action: CheatAction, incoming: Boolean, key: String, count: Int): String = when {
  incoming -> splitIncoming(key).let { (world, location) -> "$world · $location" }
  action == CheatAction.ITEM && count > 1 -> "$count × $key"
  else -> key
}

/** The search's words: each must be in a row's name, without regard to case. */
private val SPACES = Regex("\\s+")

/** [rows] the search [query] shows: each of its words in the row's label, without regard to case. */
fun searchedRows(rows: List<PickRow>, query: String): List<PickRow> {
  val words = query.trim().split(SPACES).filter { it.isNotEmpty() }
  return rows.filter { row -> words.all { row.label.contains(it, ignoreCase = true) } }
}

/**
 * What the cheats' form holds (the old section's state but the request under way and its outcome): the [action], the
 * [slot], one item or location for a hint ([value]), a location checked from the slot or to it ([toSlot]), the rows
 * ticked for a cheat for several ([picks], each with its count of copies, 1 for a location, in the order ticked), the
 * list's search ([query]), "available" ([onlyAvailable]), the question before two or more ([confirming]), and an item
 * hint's copy ([hintPick]) and detail ([hintDetail]), both kept in this browser. Each change is a new form.
 */
data class CheatForm(
  val action: CheatAction = CheatAction.ITEM,
  val slot: String? = null,
  val value: String? = null,
  val toSlot: Boolean = false,
  val picks: Map<String, Int> = emptyMap(),
  val query: String = "",
  val onlyAvailable: Boolean = false,
  val confirming: Boolean = false,
  val hintPick: HintPick = HintPick.RANDOM,
  val hintDetail: HintDetail = HintDetail.SLOT,
) {
  /** A cheat for several ([SEVERAL_CHEATS]): its list with ticks under the line. */
  val several: Boolean get() = action in SEVERAL_CHEATS

  /** Check a location to the slot: other worlds' locations holding its items. */
  val incoming: Boolean get() = toSlot && action == CheatAction.LOCATION

  /** How many a cheat for several takes (copies counted). */
  val total: Int get() = picks.values.sum()

  /** Other picks (or none): the question before a cheat for several goes. */
  private fun picked(next: Map<String, Int>): CheatForm =
    if (next == picks) this else copy(picks = next, confirming = false)

  /**
   * Another action: a slot of the other kind (a locked one, or not) isn't picked any more; another one starts its list
   * anew; the item or location picked goes.
   */
  fun withAction(next: CheatAction): CheatForm {
    var form = this
    if ((next in LOCK_CHEATS) != (action in LOCK_CHEATS)) form = form.withSlot(null)
    if (next != action) form = form.picked(emptyMap()).copy(query = "", onlyAvailable = false)
    return form.copy(action = next, value = null)
  }

  /** Another slot (or none) starts empty: no item or location, no picks, the whole list. */
  fun withSlot(next: String?): CheatForm =
    if (next == slot) this else picked(emptyMap()).copy(slot = next, value = null, onlyAvailable = false)

  /** Check a location from the slot or to it: the other one starts its list anew. */
  fun withDirection(next: Boolean): CheatForm {
    val form = if (next != toSlot) picked(emptyMap()).copy(query = "", onlyAvailable = false) else this
    return form.copy(toSlot = next, value = null)
  }

  fun withValue(next: String?): CheatForm = copy(value = next)

  fun withQuery(next: String): CheatForm = copy(query = next)

  fun withHintPick(next: HintPick): CheatForm = copy(hintPick = next)

  /** An item hint's detail: an item not in the other list isn't picked any more. */
  fun withHintDetail(next: HintDetail, names: CheatNames?): CheatForm {
    val form = copy(hintDetail = next)
    val items = form.hintItems(names)
    return if (form.value != null && items != null && form.value !in items) form.copy(value = null) else form
  }

  /** "Available" pressed or let go. */
  fun withOnlyAvailable(next: Boolean): CheatForm = copy(onlyAvailable = next)

  /** A row ticked ([on], once) or unticked. */
  fun withTick(key: String, on: Boolean): CheatForm = picked(if (on) picks + (key to 1) else picks - key)

  /** A ticked item's copies one more or one less ([step]), from 1 to [MAX_CHEAT_COPIES]. */
  fun withCount(key: String, step: Int): CheatForm {
    val count = picks[key] ?: return this
    return picked(picks + (key to (count + step).coerceIn(1, MAX_CHEAT_COPIES)))
  }

  /** Every row the search shows ([shown]) ticked (those ticked keep their counts), as many as one cheat takes. */
  fun withAllShown(shown: List<PickRow>): CheatForm {
    val room = (MAX_CHEAT_PICKS - picks.size).coerceAtLeast(0)
    return picked(picks + shown.asSequence().filter { it.key !in picks }.take(room).map { it.key to 1 })
  }

  fun withNone(): CheatForm = picked(emptyMap())

  /** The question before two or more asked, or answered with "Cancel". */
  fun asking(on: Boolean): CheatForm = copy(confirming = on)

  /** Sent: picked anew (what was checked leaves the list as the names are loaded again). */
  fun sent(): CheatForm = picked(emptyMap())

  /** The view loaded again: a slot that isn't one to pick any more (done meanwhile, or opened) goes. */
  fun withView(view: CheatView): CheatForm {
    val pickable = if (action in LOCK_CHEATS) view.locked.map { it.slot } else view.slots
    return if (slot != null && slot !in pickable) withSlot(null) else this
  }

  /**
   * The slot's names loaded again: a pick no longer in the list (checked meanwhile) goes, one only hidden by
   * "available" stays; where the logic can't say any more, the whole list again; an item or location no longer
   * offered goes.
   */
  fun withNames(names: CheatNames, t: CheatTexts): CheatForm {
    var form = this
    if (several && picks.isNotEmpty()) {
      val keys = pickRows(names, action, toSlot, t).mapTo(HashSet()) { it.key }
      if (picks.keys.any { it !in keys }) form = form.picked(picks.filterKeys { it in keys })
    }
    if (names.availableLocations == null) form = form.copy(onlyAvailable = false)
    val v = form.value
    return when {
      v == null -> form
      action in WITH_LOCATION && v !in names.locations -> form.copy(value = null)
      action == CheatAction.HINT_LOCATION && v !in names.hintLocations -> form.copy(value = null)
      action == CheatAction.HINT && v !in form.hintItems(names).orEmpty() -> form.copy(value = null)
      else -> form
    }
  }

  /** An item hint that names only the slot: with the placements known (without them it is Archipelago's). */
  fun slotOnly(names: CheatNames?): Boolean =
    action == CheatAction.HINT && names?.placementsKnown == true && hintDetail == HintDetail.SLOT

  /** The items to hint: for only the slot, those with a copy neither checked, hinted nor slot-hinted. */
  fun hintItems(names: CheatNames?): List<String>? = if (slotOnly(names)) names?.slotHintItems else names?.hintItems
}

/**
 * The list's rows for [action]: its items, its open locations, or other worlds' locations holding its items ([toSlot]).
 */
fun pickRows(names: CheatNames, action: CheatAction, toSlot: Boolean, t: CheatTexts): List<PickRow> = when {
  action == CheatAction.ITEM -> names.items.map { PickRow(it, it, countable = names.itemCopies[it] != 1) }
  toSlot -> names.incoming.map {
    PickRow(incomingKey(it.world, it.location), t.incoming(it.item, it.location, it.world))
  }
  else -> names.locations.map { PickRow(it, it) }
}.distinctBy { it.key }

/** How a section stands before its form: loading, every check done, no slots; or the form. */
enum class CheatStage { LOADING, DONE, NO_SLOTS, FORM }

/**
 * What the form shows ([cheatFormView]): the [actions] offered, the [slots] to pick (a lock cheat's: the locked ones)
 * with the picker's [slotPlaceholder]; which pickers stand on the line ([direction], [detail], [copy], [needsValue]
 * with its [choices] and [valuePlaceholder]); the button ([button], [ready]; [asks]: it asks once more first) and the
 * question under the line ([question], `null`: none); the list with ticks of a cheat for several ([several]): its line
 * ([picked]), "available" ([switchable], [availableKnown], [narrowed], [availableTip]), the rows the search shows
 * ([rows]) or the note instead ([note]); where the locked slot's key lies ([keyLine], [keyKnown]); [notice]: the cheats
 * only while the game server runs.
 */
class CheatFormView(
  val stage: CheatStage,
  val notice: String?,
  val actions: List<CheatAction>,
  val slots: List<String>,
  val slotPlaceholder: String,
  val several: Boolean,
  val direction: Boolean,
  val detail: Boolean,
  val copy: Boolean,
  val needsValue: Boolean,
  val choices: List<String>,
  val valuePlaceholder: String,
  val ready: Boolean,
  val total: Int,
  val button: String,
  val asks: Boolean,
  val question: String?,
  val questionYes: String,
  val picked: String,
  val switchable: Boolean,
  val availableKnown: Boolean,
  val narrowed: Boolean,
  val availableTip: String,
  /** The rows the search shows (and "available" leaves): what "all shown" ticks. */
  val rows: List<PickRow>,
  val note: String?,
  val keyLine: String?,
  val keyKnown: Boolean,
)

/** The locked slot picked, for a lock cheat; `null`: none, or another cheat. */
fun cheatLock(form: CheatForm, view: CheatView?): LockedSlot? =
  view?.locked?.firstOrNull { it.slot == form.slot }?.takeIf { form.action in LOCK_CHEATS }

/** Whether the item or key hint names only the slot (the detail as shown; without it, Archipelago's hint). */
private fun slotOnlyHint(form: CheatForm, view: CheatView?, names: CheatNames?): Boolean =
  form.slotOnly(names) || keySlotOnly(form, view)

private fun keySlotOnly(form: CheatForm, view: CheatView?): Boolean =
  form.action == CheatAction.KEY_HINT && cheatLock(form, view)?.keyLocation != null &&
    form.hintDetail == HintDetail.SLOT

/**
 * What the form [form] shows of [view] (`null`: not had yet) with the slot's [names] (`null`: not had yet, or no slot),
 * for [support] or a Session-Manager; [playthrough]: an item hint can name the next copy; [busy]: a cheat is sent.
 */
fun cheatFormView(
  t: Texts,
  form: CheatForm,
  view: CheatView?,
  names: CheatNames?,
  support: Boolean,
  playthrough: Boolean,
  busy: Boolean,
): CheatFormView {
  val c = t.cheats
  val stage = when {
    view == null -> CheatStage.LOADING
    view.done -> CheatStage.DONE
    view.slots.isEmpty() -> CheatStage.NO_SLOTS
    else -> CheatStage.FORM
  }
  val action = form.action
  val lock = cheatLock(form, view)
  val several = form.several
  val slots = if (action in LOCK_CHEATS) view?.locked.orEmpty().map { it.slot } else view?.slots.orEmpty()
  val total = form.total
  val ready = view?.available == true && form.slot != null && !busy &&
    (if (several) form.picks.isNotEmpty() && !form.confirming
    else form.value != null || (action !in WITH_ITEM && action !in WITH_LOCATION)) &&
    (action != CheatAction.KEY_HINT || lock?.keyLocation != null)
  // A hint names one place: only locations not hinted yet, and items with a copy neither checked nor hinted
  val choices = when (action) {
    CheatAction.HINT -> form.hintItems(names)
    CheatAction.HINT_LOCATION -> names?.hintLocations
    in WITH_ITEM -> names?.items
    in WITH_LOCATION -> names?.locations
    else -> null
  }
  val valuePlaceholder = when {
    form.slot == null -> c.pickSlotFirst
    choices == null -> "…"
    choices.isEmpty() -> if (action in WITH_ITEM) c.noItems else c.noLocations
    action in WITH_ITEM -> c.item
    else -> c.location
  }
  val button = when {
    busy -> c.sending
    several && total >= 2 -> c.sendSeveral(action, total)
    support -> c.send
    else -> c.cheat
  }
  // The question before two or more, naming the first ones as the log will
  val slot = form.slot
  val question = if (several && form.confirming && slot != null && form.picks.isNotEmpty()) {
    val asked = form.picks.toList()
    val named = asked.take(PICKS_NAMED)
      .joinToString(", ") { (key, count) -> shownPick(action, form.incoming, key, count) } +
      if (asked.size > PICKS_NAMED) " " + c.more(asked.size - PICKS_NAMED) else ""
    c.confirmSeveral(action, slot, total, named, support)
  } else null
  // The list with ticks: check a location from the slot has "available", only its locations the logic reaches now
  val all = names?.let { pickRows(it, action, form.toSlot, c) }
  val switchable = action == CheatAction.LOCATION && !form.toSlot
  val reachable = names?.availableLocations?.takeIf { switchable }
  val narrowed = form.onlyAvailable && reachable != null
  val listed = if (!narrowed) all else reachable.orEmpty().toSet().let { set -> all?.filter { it.key in set } }
  val shown = searchedRows(listed.orEmpty(), form.query)
  val note = when {
    form.slot == null -> c.pickSlotFirst
    all == null -> "…"
    form.incoming && names?.placementsKnown != true -> c.noPlacements
    all.isEmpty() -> if (form.incoming) c.noIncoming else if (action == CheatAction.ITEM) c.noItems else c.noLocations
    listed.isNullOrEmpty() -> c.noneAvailable
    shown.isEmpty() -> t.common.nothingFound
    else -> null
  }
  val known = names?.availableLocations != null
  return CheatFormView(
    stage = stage,
    notice = if (stage == CheatStage.FORM && view?.available != true) c.onlyWhileRunning else null,
    actions = view?.let { cheatActions(it, support) }.orEmpty(),
    slots = slots,
    slotPlaceholder = if (slots.isEmpty()) c.noLocked else c.slot,
    several = several,
    direction = action == CheatAction.LOCATION,
    detail = (action == CheatAction.HINT && names?.placementsKnown == true) ||
      (action == CheatAction.KEY_HINT && lock?.keyLocation != null),
    copy = action == CheatAction.HINT && names?.placementsKnown == true && playthrough,
    needsValue = (action in WITH_ITEM || action in WITH_LOCATION) && !several,
    choices = choices.orEmpty(),
    valuePlaceholder = valuePlaceholder,
    ready = ready,
    total = total,
    button = button,
    asks = several && total >= 2,
    question = question,
    questionYes = c.sendSeveral(action, total),
    picked = c.picked(form.picks.size),
    switchable = switchable,
    availableKnown = known,
    narrowed = narrowed,
    availableTip = if (known || names == null) c.availableTip else c.availableUnknown(names?.availableUnknown),
    rows = shown,
    note = note,
    keyLine = lock?.let { l ->
      val at = l.keyLocation
      val world = l.keyWorld
      if (at != null && world != null) c.keyAt(at, world) else c.keyUnknown
    },
    keyKnown = lock?.keyLocation != null,
  )
}

/** A cheat to send: its [request], and what the section says once it went through ([done]). */
class CheatSend(val request: CheatRequest, val done: String)

/**
 * The cheat the form sends now (`null`: none to send): a cheat for several, its picks as one request in the order
 * ticked (one is said as the single cheat is, several by their count); else the single one, an item or key hint with
 * the detail as shown (without the placements, Archipelago's hint, with the location) and its copy only with the
 * playthrough ([playthrough]).
 */
fun cheatSend(t: CheatTexts, form: CheatForm, view: CheatView?, names: CheatNames?, playthrough: Boolean): CheatSend? {
  val slot = form.slot ?: return null
  val action = form.action
  if (form.several) {
    if (form.picks.isEmpty()) return null
    val incoming = form.incoming
    val asked = form.picks.toList()
    val request =
      CheatRequest(action, slot, picks = asked.map { (key, count) -> cheatPick(action, incoming, key, count) })
    val done = asked.singleOrNull()?.let { (key, count) ->
      if (incoming) splitIncoming(key).let { (world, location) -> t.done(action, world, location) }
      else t.done(action, slot, shownPick(action, false, key, count))
    } ?: t.doneSeveral(action, slot, form.total, incoming)
    return CheatSend(request, done)
  }
  val slotOnly = form.slotOnly(names)
  val keyOnly = keySlotOnly(form, view)
  val request = CheatRequest(
    action, slot, form.value, null, if (playthrough) form.hintPick else HintPick.RANDOM,
    detail = if (slotOnlyHint(form, view, names)) HintDetail.SLOT else HintDetail.LOCATION,
  )
  val lock = cheatLock(form, view)
  val done = when {
    slotOnly -> t.doneSlotOnly(slot, form.value.orEmpty())
    keyOnly -> t.doneKeySlotOnly(slot)
    // A key's location as the log says it: "Location (in World)"
    else -> t.done(
      action, slot,
      if (action in LOCK_CHEATS) lock?.keyLocation?.let { at -> lock.keyWorld?.let { t.locationIn(at, it) } ?: at }
      else form.value,
    )
  }
  return CheatSend(request, done)
}

/**
 * A logged cheat's line ([text]); a cheat for several ([several]) with more than [CHEAT_LOG_NAMED] of them ([more])
 * opens below it to show all of them ([values]), kept open by its [key] (its time and who did it).
 */
class CheatLogLine(val text: String, val several: Boolean, val more: Boolean, val values: List<String>, val key: String)

/** The session's latest cheats ([CHEAT_LOG_SHOWN]) as lines, the time by [clock]. */
fun cheatLog(t: CheatTexts, log: List<CheatLogEntry>, clock: (Long) -> String): List<CheatLogLine> =
  log.take(CHEAT_LOG_SHOWN).map { entry ->
    val key = "${entry.ts}\u0000${entry.admin}"
    if (entry.count > 1) {
      CheatLogLine(
        t.logLineSeveral(clock(entry.ts), entry.admin, entry.action, entry.slot, entry.value, entry.count),
        several = true, more = entry.values.size > CHEAT_LOG_NAMED, values = entry.values, key = key,
      )
    } else {
      CheatLogLine(
        t.logLine(clock(entry.ts), entry.admin, entry.action, entry.slot, entry.value),
        several = false, more = false, values = emptyList(), key = key,
      )
    }
  }
