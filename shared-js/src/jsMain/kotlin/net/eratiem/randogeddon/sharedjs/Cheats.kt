@file:JsExport

package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AvailableUnknown
import net.eratiem.randogeddon.shared.CheatAction
import net.eratiem.randogeddon.shared.CheatNames
import net.eratiem.randogeddon.shared.CheatRequest
import net.eratiem.randogeddon.shared.CheatView
import net.eratiem.randogeddon.shared.HintDetail
import net.eratiem.randogeddon.shared.HintPick
import net.eratiem.randogeddon.shared.MAX_CHEAT_COPIES
import net.eratiem.randogeddon.shared.MAX_CHEAT_PICKS
import net.eratiem.randogeddon.shared.i18n.CheatTexts
import net.eratiem.randogeddon.shared.web.manage.AVAILABLE_ASK_MS
import net.eratiem.randogeddon.shared.web.manage.CHEATS_ASK_MS
import net.eratiem.randogeddon.shared.web.manage.CheatForm
import net.eratiem.randogeddon.shared.web.manage.CheatFormView
import net.eratiem.randogeddon.shared.web.manage.CheatLogLine
import net.eratiem.randogeddon.shared.web.manage.HINT_DETAIL_KEY
import net.eratiem.randogeddon.shared.web.manage.HINT_PICK_KEY
import net.eratiem.randogeddon.shared.web.manage.PickRow
import net.eratiem.randogeddon.shared.web.manage.cheatFormView as cheatFormViewOf
import net.eratiem.randogeddon.shared.web.manage.cheatLog as cheatLogOf
import net.eratiem.randogeddon.shared.web.manage.cheatNamesPath as cheatNamesPathOf
import net.eratiem.randogeddon.shared.web.manage.cheatPath as cheatPathOf
import net.eratiem.randogeddon.shared.web.manage.cheatSend as cheatSendOf

/*
 * The cheats of the Session-Management panel and support's help (0.25.8; the old app's manage/AdminCheats.kt): the
 * cheats' view and a slot's names decoded by ApiJson, the form's state and every change of it, what it shows, the
 * request it sends (encoded by ApiJson) and what is said once it went, all worked out by shared's
 * web/manage/Cheats.kt. Cheats go in and out by their codes (`item`, `hint_location`), an item hint's copy and detail
 * by their names (`RANDOM`, `SLOT`) as the browser keeps them. The section's texts are [CheatTextsJs].
 */

private val CheatAction.code: String get() = name.lowercase()

private fun cheatOf(code: String): CheatAction =
  CheatAction.entries.firstOrNull { it.code == code } ?: throw IllegalArgumentException("No cheat $code")

private fun <T> decodeCheat(serializer: kotlinx.serialization.KSerializer<T>, json: String): T? =
  runCatching { ApiJson.decodeFromString(serializer, json) }.getOrNull()

/** How often the section asks, the most one cheat takes, the keys the browser keeps an item hint's choices by. */
class CheatLimitsJs internal constructor() {
  val askMs: Int = CHEATS_ASK_MS.toInt()
  val availableMs: Int = AVAILABLE_ASK_MS.toInt()
  val maxPicks: Int = MAX_CHEAT_PICKS
  val maxCopies: Int = MAX_CHEAT_COPIES
  val hintPickKey: String = HINT_PICK_KEY
  val hintDetailKey: String = HINT_DETAIL_KEY
}

fun cheatLimits(): CheatLimitsJs = CheatLimitsJs()

/** The cheats' route of session [id] (its Session-Managers', or its support's): `GET` the view, `POST` a cheat. */
fun cheatPath(id: String, support: Boolean): String = cheatPathOf(id, support)

/** [slot]'s items and open locations. */
fun cheatNamesPath(id: String, support: Boolean, slot: String): String = cheatNamesPathOf(id, support, slot)

/** `GET …/manage/cheat` (or support's): the slots to cheat for, the session's cheats so far. */
class CheatViewJs internal constructor(internal val v: CheatView) {
  /** Every check is done: nothing is left to cheat, and the section stops asking. */
  val done: Boolean = v.done
  val available: Boolean = v.available
}

fun decodeCheatView(json: String): CheatViewJs? = decodeCheat(CheatView.serializer(), json)?.let(::CheatViewJs)

/** `GET …/names?slot=`: the slot's items and open locations (the Blocked check takes its open ones too). */
class CheatNamesJs internal constructor(internal val n: CheatNames) {
  val locations: Array<String> = n.locations.toTypedArray()
}

fun decodeCheatNames(json: String): CheatNamesJs? = decodeCheat(CheatNames.serializer(), json)?.let(::CheatNamesJs)

/** The game server as the cheats follow it ([state]'s status and seed): another one loads them again. */
fun cheatServerKey(state: GameServerStateJs?): String =
  state?.let { "${it.s.status}\u0000${it.s.seed.orEmpty()}" }.orEmpty()

/**
 * The form's state: each change makes a new one. [count] a ticked row's copies (0: not ticked); [pickCount] how many
 * rows are ticked.
 */
class CheatFormJs internal constructor(internal val f: CheatForm) {
  val action: String = f.action.code
  val slot: String? = f.slot
  val value: String? = f.value
  val toSlot: Boolean = f.toSlot
  val query: String = f.query
  val onlyAvailable: Boolean = f.onlyAvailable
  val confirming: Boolean = f.confirming
  /** `RANDOM` or `NEXT`, as the browser keeps it. */
  val hintPick: String = f.hintPick.name
  /** `SLOT` or `LOCATION`, as the browser keeps it. */
  val hintDetail: String = f.hintDetail.name
  val pickCount: Int = f.picks.size

  fun count(key: String): Int = f.picks[key] ?: 0

  fun withAction(code: String): CheatFormJs = CheatFormJs(f.withAction(cheatOf(code)))
  fun withSlot(slot: String?): CheatFormJs = CheatFormJs(f.withSlot(slot))
  fun withDirection(toSlot: Boolean): CheatFormJs = CheatFormJs(f.withDirection(toSlot))
  fun withValue(value: String?): CheatFormJs = CheatFormJs(f.withValue(value))
  fun withQuery(query: String): CheatFormJs = CheatFormJs(f.withQuery(query))
  fun withHintPick(name: String): CheatFormJs =
    CheatFormJs(f.withHintPick(HintPick.entries.firstOrNull { it.name == name } ?: HintPick.RANDOM))
  fun withHintDetail(name: String, names: CheatNamesJs?): CheatFormJs =
    CheatFormJs(f.withHintDetail(HintDetail.entries.firstOrNull { it.name == name } ?: HintDetail.SLOT, names?.n))
  fun withOnlyAvailable(on: Boolean): CheatFormJs = CheatFormJs(f.withOnlyAvailable(on))
  fun withTick(key: String, on: Boolean): CheatFormJs = CheatFormJs(f.withTick(key, on))
  fun withCount(key: String, step: Int): CheatFormJs = CheatFormJs(f.withCount(key, step))
  /** Every row [shown]'s search shows ticked. */
  fun withAllShown(shown: CheatFormViewJs): CheatFormJs = CheatFormJs(f.withAllShown(shown.v.rows))
  fun withNone(): CheatFormJs = CheatFormJs(f.withNone())
  fun asking(on: Boolean): CheatFormJs = CheatFormJs(f.asking(on))
  fun sent(): CheatFormJs = CheatFormJs(f.sent())
  fun withView(view: CheatViewJs): CheatFormJs = CheatFormJs(f.withView(view.v))
  fun withNames(names: CheatNamesJs, t: TextsJs): CheatFormJs = CheatFormJs(f.withNames(names.n, t.texts.cheats))

  /** The same state as [other] (a change that changes nothing). */
  fun same(other: CheatFormJs?): Boolean = other != null && other.f == f
}

/** A new form with an item hint's copy and detail as the browser keeps them (by their names; none: the defaults). */
fun cheatForm(hintPick: String?, hintDetail: String?): CheatFormJs = CheatFormJs(
  CheatForm(
    hintPick = HintPick.entries.firstOrNull { it.name == hintPick } ?: HintPick.RANDOM,
    hintDetail = HintDetail.entries.firstOrNull { it.name == hintDetail } ?: HintDetail.SLOT,
  ),
)

/** A row of the list with ticks; [countable]: a ticked one has its copies. */
class PickRowJs internal constructor(r: PickRow) {
  val key: String = r.key
  val label: String = r.label
  val countable: Boolean = r.countable
}

/** What the form shows; see shared's `CheatFormView`. [stage] `loading`, `done`, `no_slots` or `form`. */
class CheatFormViewJs internal constructor(internal val v: CheatFormView, t: CheatTexts, action: CheatAction) {
  val stage: String = v.stage.name.lowercase()
  val notice: String? = v.notice
  /** The cheats offered, by their codes, with their names. */
  val actions: Array<OptionJs> = v.actions.map { OptionJs(it.code, t.action(it)) }.toTypedArray()
  /** The tip of the cheat picked. */
  val actionTip: String = t.tip(action)
  val slots: Array<String> = v.slots.toTypedArray()
  val slotPlaceholder: String = v.slotPlaceholder
  val several: Boolean = v.several
  val direction: Boolean = v.direction
  val detail: Boolean = v.detail
  val copy: Boolean = v.copy
  val needsValue: Boolean = v.needsValue
  val choices: Array<String> = v.choices.toTypedArray()
  val valuePlaceholder: String = v.valuePlaceholder
  val ready: Boolean = v.ready
  val total: Int = v.total
  val button: String = v.button
  val asks: Boolean = v.asks
  val question: String? = v.question
  val questionYes: String = v.questionYes
  val picked: String = v.picked
  val switchable: Boolean = v.switchable
  val availableKnown: Boolean = v.availableKnown
  val narrowed: Boolean = v.narrowed
  val availableTip: String = v.availableTip
  val rows: Array<PickRowJs> = v.rows.map(::PickRowJs).toTypedArray()
  val note: String? = v.note
  val keyLine: String? = v.keyLine
  val keyKnown: Boolean = v.keyKnown
}

/**
 * What [form] shows of [view] (`null`: not had yet) with the slot's [names] (`null`: not had yet); [support]: support's
 * help; [playthrough]: an item hint can name the next copy; [busy]: a cheat is sent.
 */
fun cheatFormView(
  t: TextsJs,
  form: CheatFormJs,
  view: CheatViewJs?,
  names: CheatNamesJs?,
  support: Boolean,
  playthrough: Boolean,
  busy: Boolean,
): CheatFormViewJs = CheatFormViewJs(
  cheatFormViewOf(t.texts, form.f, view?.v, names?.n, support, playthrough, busy), t.texts.cheats, form.f.action,
)

/** A cheat to send: the request's [body] (JSON), and what is said once it went through ([done]). */
class CheatSendJs internal constructor(val body: String, val done: String)

/** The cheat [form] sends now; `null`: none. */
fun cheatSend(
  t: TextsJs,
  form: CheatFormJs,
  view: CheatViewJs?,
  names: CheatNamesJs?,
  playthrough: Boolean,
): CheatSendJs? =
  cheatSendOf(t.texts.cheats, form.f, view?.v, names?.n, playthrough)?.let {
    CheatSendJs(ApiJson.encodeToString(CheatRequest.serializer(), it.request), it.done)
  }

/** A logged cheat; see shared's `CheatLogLine`. */
class CheatLogLineJs internal constructor(l: CheatLogLine) {
  val text: String = l.text
  val several: Boolean = l.several
  val more: Boolean = l.more
  val values: Array<String> = l.values.toTypedArray()
  val key: String = l.key
}

/** The session's latest cheats, in [t]'s words and clock. */
fun cheatLog(t: TextsJs, view: CheatViewJs): Array<CheatLogLineJs> =
  cheatLogOf(t.texts.cheats, view.v.log) { t.clock(it.toDouble()) }.map(::CheatLogLineJs).toTypedArray()

/**
 * The cheats' words (shared's `CheatTexts`), member by member by the same names; a cheat by its code (`item`), why the
 * logic can't say what is available by its code (`not_running`; `null`: nothing said).
 */
class CheatTextsJs internal constructor(private val t: CheatTexts) {
  fun action(action: String): String = t.action(cheatOf(action))
  fun tip(action: String): String = t.tip(cheatOf(action))
  val support: String = t.support
  val cheats: String = t.cheats
  fun subtitle(support: Boolean): String = t.subtitle(support)
  val supportTip: String = t.supportTip
  val cheatsTip: String = t.cheatsTip
  val everyCheckDone: String = t.everyCheckDone
  val noSlots: String = t.noSlots
  val onlyWhileRunning: String = t.onlyWhileRunning
  val slot: String = t.slot
  val pickSlotFirst: String = t.pickSlotFirst
  val noItems: String = t.noItems
  val noLocations: String = t.noLocations
  val item: String = t.item
  val location: String = t.location
  val sending: String = t.sending
  val send: String = t.send
  val cheat: String = t.cheat
  val fromSlot: String = t.fromSlot
  val toSlot: String = t.toSlot
  val randomCopy: String = t.randomCopy
  val nextCopy: String = t.nextCopy
  val copyTip: String = t.copyTip
  val onlySlot: String = t.onlySlot
  val slotAndLocation: String = t.slotAndLocation
  val detailTip: String = t.detailTip
  val onlySlotMeaning: String = t.onlySlotMeaning
  val slotAndLocationMeaning: String = t.slotAndLocationMeaning
  fun incoming(item: String, location: String, world: String): String = t.incoming(item, location, world)
  val noIncoming: String = t.noIncoming
  val noPlacements: String = t.noPlacements
  val noLocked: String = t.noLocked
  fun keyAt(location: String, world: String): String = t.keyAt(location, world)
  fun locationIn(location: String, world: String): String = t.locationIn(location, world)
  val keyUnknown: String = t.keyUnknown
  fun done(action: String, slot: String, value: String?): String = t.done(cheatOf(action), slot, value)
  fun doneSlotOnly(slot: String, item: String): String = t.doneSlotOnly(slot, item)
  fun doneKeySlotOnly(slot: String): String = t.doneKeySlotOnly(slot)
  fun logTitle(support: Boolean): String = t.logTitle(support)
  fun logLine(time: String, by: String, action: String, slot: String, value: String?): String =
    t.logLine(time, by, cheatOf(action), slot, value)
  fun feedLine(by: String, role: String?, action: String, slot: String, value: String?): String =
    t.feedLine(by, role, cheatOf(action), slot, value)
  fun picked(n: Int): String = t.picked(n)
  val allShown: String = t.allShown
  val none: String = t.none
  fun sendSeveral(action: String, n: Int): String = t.sendSeveral(cheatOf(action), n)
  fun more(n: Int): String = t.more(n)
  fun confirmSeveral(action: String, slot: String, n: Int, named: String, support: Boolean): String =
    t.confirmSeveral(cheatOf(action), slot, n, named, support)
  fun doneSeveral(action: String, slot: String, n: Int, toSlot: Boolean): String =
    t.doneSeveral(cheatOf(action), slot, n, toSlot)
  fun logLineSeveral(time: String, by: String, action: String, slot: String, value: String?, n: Int): String =
    t.logLineSeveral(time, by, cheatOf(action), slot, value, n)
  fun feedLineSeveral(by: String, role: String?, action: String, slot: String, value: String?, n: Int): String =
    t.feedLineSeveral(by, role, cheatOf(action), slot, value, n)
  fun showAll(n: Int): String = t.showAll(n)
  val hideAll: String = t.hideAll
  val available: String = t.available
  val availableTip: String = t.availableTip
  fun availableUnknown(why: String?): String =
    t.availableUnknown(why?.let { code -> AvailableUnknown.entries.firstOrNull { it.name.lowercase() == code } })
  val noneAvailable: String = t.noneAvailable
}

/** The cheats' words in [t]'s language. */
fun cheatTexts(t: TextsJs): CheatTextsJs = CheatTextsJs(t.texts.cheats)
