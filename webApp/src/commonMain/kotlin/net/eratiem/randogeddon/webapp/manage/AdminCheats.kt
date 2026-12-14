package net.eratiem.randogeddon.webapp.manage

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.CheatAction
import net.eratiem.randogeddon.shared.CheatNames
import net.eratiem.randogeddon.shared.CheatPick
import net.eratiem.randogeddon.shared.CheatRequest
import net.eratiem.randogeddon.shared.CheatView
import net.eratiem.randogeddon.shared.GameServerState
import net.eratiem.randogeddon.shared.HintDetail
import net.eratiem.randogeddon.shared.HintPick
import net.eratiem.randogeddon.shared.LOCK_CHEATS
import net.eratiem.randogeddon.shared.MAX_CHEAT_COPIES
import net.eratiem.randogeddon.shared.MAX_CHEAT_PICKS
import net.eratiem.randogeddon.webapp.api.AdminCache
import net.eratiem.randogeddon.webapp.api.Answer
import net.eratiem.randogeddon.webapp.api.call
import net.eratiem.randogeddon.webapp.api.pollWait
import net.eratiem.randogeddon.webapp.app.LocalTexts
import net.eratiem.randogeddon.webapp.app.Platform
import net.eratiem.randogeddon.webapp.app.clock
import net.eratiem.randogeddon.webapp.dashboard.SpoilerConsent
import net.eratiem.randogeddon.webapp.dashboard.percentEncoded
import net.eratiem.randogeddon.webapp.ui.Button
import net.eratiem.randogeddon.webapp.ui.Check
import net.eratiem.randogeddon.webapp.ui.Divider
import net.eratiem.randogeddon.webapp.ui.FilterField
import net.eratiem.randogeddon.webapp.ui.InfoTip
import net.eratiem.randogeddon.webapp.ui.LocalPalette
import net.eratiem.randogeddon.webapp.ui.NARROW
import net.eratiem.randogeddon.webapp.ui.SearchableSelect
import net.eratiem.randogeddon.webapp.ui.Section
import net.eratiem.randogeddon.webapp.ui.Select
import net.eratiem.randogeddon.webapp.ui.SmallButton
import net.eratiem.randogeddon.webapp.ui.Tip
import net.eratiem.randogeddon.webapp.ui.Txt
import net.eratiem.randogeddon.webapp.ui.WindowedColumn
import net.eratiem.randogeddon.webapp.ui.card
import net.eratiem.randogeddon.webapp.ui.focusRing
import net.eratiem.randogeddon.webapp.ui.hand

/** The pickers are as tall as the button next to them (the blocked check's section's too). */
internal val CONTROL_HEIGHT = 34.dp

/** Which copy an item hint names, remembered in this browser. */
private const val HINT_PICK_KEY = "ap-hint-pick"

/** What an item hint names (only the slot, or its location too), remembered in this browser. */
private const val HINT_DETAIL_KEY = "ap-hint-detail"

private val WITH_ITEM = setOf(CheatAction.ITEM, CheatAction.HINT)
private val HINTS = setOf(CheatAction.HINT, CheatAction.HINT_LOCATION)
private val WITH_LOCATION = setOf(CheatAction.LOCATION, CheatAction.HINT_LOCATION)

/** What support does: no release or collect. */
private val SUPPORT_ACTIONS = WITH_ITEM + WITH_LOCATION + LOCK_CHEATS

/** The cheats that take several items or locations at once, picked in the list with ticks. */
private val SEVERAL = setOf(CheatAction.ITEM, CheatAction.LOCATION)

/** A row of the list with ticks, ticked or not, with its copies' stepper or without: one height, so nothing moves. */
private val PICK_ROW_HEIGHT = 28.dp

/** The list with ticks: about eight rows high. */
private val PICK_LIST_HEIGHT = 230.dp

/**
 * The room kept free at the end of each row of the list with ticks: the windowed list's scroll bar takes the mouse in
 * the last 14 dp of its width (its grip strip, `GRIP` in `ui/Windowed.kt`), so the copies' "+" stays left of that.
 */
private val PICK_BAR_ROOM = 16.dp

/** How many of the picks the question before a cheat for several names, the rest counted. */
private const val PICKS_NAMED = 8

/** How many of a cheat's items or locations its logged [net.eratiem.randogeddon.shared.CheatLogEntry.value] names. */
private const val LOG_NAMED = 3

/**
 * How often the names are loaded again while the list has only the locations available now: the tracker asks the logic
 * every few seconds about each slot whose items or checks changed.
 */
private const val AVAILABLE_EVERY_MS = 5_000L

/** The search's words: each must be in a row's name, without regard to case. */
private val SPACES = Regex("\\s+")

/**
 * A row of the list with ticks: its [key] (an item, a location, or another world's location as `world\u0000location`),
 * its [label], and whether a ticked one takes a count of copies ([countable]: an item the seed doesn't place exactly
 * once for the slot).
 */
private data class PickRow(val key: String, val label: String, val countable: Boolean = false)

/**
 * A small button that stays pressed: filled in the accent colour while [on], as the supported games' source filters
 * are, faint while off (as [SmallButton]); grey and not pressable while not [enabled]. Space or Enter from the keyboard
 * turns it too.
 */
@Composable
private fun SwitchChip(text: String, on: Boolean, enabled: Boolean, onChange: (Boolean) -> Unit) {
  val p = LocalPalette.current
  Txt(
    text, size = 12.sp, weight = FontWeight.SemiBold, maxLines = 1,
    color = when {
      !enabled -> p.muted
      on -> p.onBrand
      else -> p.accent
    },
    modifier = Modifier.focusRing(CircleShape).clip(CircleShape)
      .background(
        when {
          !enabled -> p.muted.copy(alpha = 0.12f)
          on -> p.accent
          else -> p.accent.copy(alpha = 0.1f)
        },
      )
      .then(if (enabled) Modifier.hand().toggleable(on, role = Role.Switch) { onChange(it) } else Modifier)
      .padding(horizontal = 10.dp, vertical = 4.dp),
  )
}

/** Another world's location, as a row's key: the world and the location. */
private fun incomingKey(world: String, location: String) = "$world\u0000$location"

private fun splitIncoming(key: String): Pair<String, String> =
  key.split('\u0000', limit = 2).let { it[0] to it.getOrElse(1) { "" } }

/** A ticked row as the request's pick: [count] copies of an item, a location once (one of another world [incoming]). */
private fun pickOf(action: CheatAction, incoming: Boolean, key: String, count: Int): CheatPick = when {
  incoming -> splitIncoming(key).let { (world, location) -> CheatPick(value = location, from = world) }
  action == CheatAction.ITEM -> CheatPick(value = key, count = count)
  else -> CheatPick(value = key)
}

/** A ticked row as the cheat's log names it: "5 × Small Key", "Bow", a location, another world's as "World · Location". */
private fun shownPick(action: CheatAction, incoming: Boolean, key: String, count: Int): String = when {
  incoming -> splitIncoming(key).let { (world, location) -> "$world · $location" }
  action == CheatAction.ITEM && count > 1 -> "$count × $key"
  else -> key
}

/**
 * Cheats: give an item, check a location, release or collect for a slot, and free hints if the session allows them.
 * Every cheat is logged with the name of who did it and shown in the live feed; the latest ones are listed here. Loaded
 * again whenever the game server changes ([server]: started, stopped, another seed). Kept in [cache]. [support]: the
 * session's support helps (items, checks and hints, no release or collect).
 *
 * Since 0.24.18 "give an item" and "check a location" (from the slot and to it) take several at once: under the line a
 * list with ticks (a search by words, "n picked", "all shown", "none"; a windowed list, [WindowedColumn], about eight
 * rows high) takes the place of the item's or location's dropdown. A ticked item has a count of copies (1 to
 * [MAX_CHEAT_COPIES]) unless the seed places exactly one copy of it for the slot ([CheatNames.itemCopies]). Picks stay
 * while the search changes; one that leaves the list (checked meanwhile, another slot or action) is dropped. The button
 * says how many it takes (copies counted); two or more are asked about once more ([Confirm]: the first ones named),
 * one goes at once. Either way it is one request ([CheatRequest.picks]), one cheat logged and shown in the live feed
 * once; afterwards the picks are cleared. A logged cheat for several says how many and names the first few; a click
 * on it shows all of them below it.
 *
 * Since 0.24.19 the list of "check a location" from the slot has a switch "available": pressed, it lists only the
 * slot's locations the logic reaches now ([CheatNames.availableLocations], as the slot's count of available checks on
 * the dashboard counts them; loaded again every few seconds while pressed); the search and "all shown" work inside
 * those, picks it hides stay picked and counted. Not pressable where the logic can't say, its tip says why
 * ([CheatNames.availableUnknown]); off again with another slot, action or direction.
 */
@Composable
fun CheatSection(
  id: String,
  server: GameServerState?,
  cache: AdminCache,
  support: Boolean = false,
  /** Support: their spoiler log (while it runs too). */
  onSpoiler: (() -> Unit)? = null,
  /** The spoiler log has its playthrough: an item hint can name the next copy in it (else only one by chance). */
  playthrough: Boolean = true,
  /** The session runs: [onSpoiler] asks first, as the Session-Manager's button does (a finished one opens at once). */
  spoilerAsks: Boolean = true,
) {
  val path = if (support) "api/sessions/$id/support" else "api/sessions/$id/manage/cheat"
  val p = LocalPalette.current
  val t = LocalTexts.current
  val scope = rememberCoroutineScope()
  // The last one loaded at once, loaded again behind
  val view = cache.cheats[id]
  var action by remember { mutableStateOf(CheatAction.ITEM) }
  var slot by remember { mutableStateOf<String?>(null) }
  var names by remember { mutableStateOf<CheatNames?>(null) }
  var value by remember { mutableStateOf<String?>(null) }
  // Check a location to the slot: one of another world's (value its location, from that world)
  var toSlot by remember { mutableStateOf(false) }
  var from by remember { mutableStateOf<String?>(null) }
  var outcome by remember { mutableStateOf<Pair<Boolean, String>?>(null) }
  // Why the list couldn't be loaded (apart from the last cheat's outcome, which it doesn't replace)
  var loadProblem by remember { mutableStateOf<String?>(null) }
  var hintPick by remember { mutableStateOf(HintPick.entries.firstOrNull { it.name == Platform.loadSetting(HINT_PICK_KEY) } ?: HintPick.RANDOM) }
  // Only the slot unless chosen otherwise
  var hintDetail by remember {
    mutableStateOf(HintDetail.entries.firstOrNull { it.name == Platform.loadSetting(HINT_DETAIL_KEY) } ?: HintDetail.SLOT)
  }
  // An item hint that names only the slot: with the placements known (without them the toggle isn't shown, and the
  // hint is Archipelago's, which names the location)
  fun slotOnly(n: CheatNames?) =
    action == CheatAction.HINT && n?.placementsKnown == true && hintDetail == HintDetail.SLOT
  // The items to hint: for only the slot, those with a copy neither checked, hinted nor slot-hinted
  fun hintItems(n: CheatNames?) = if (slotOnly(n)) n?.slotHintItems else n?.hintItems
  var busy by remember { mutableStateOf(false) }
  // The spoiler log of a running session, asked once more
  var askingSpoiler by remember { mutableStateOf(false) }
  // A cheat for several ([SEVERAL]): the rows ticked by their keys, each with its count of copies (1 for a location), in
  // the order ticked; the list's search; the question before two or more
  var picks by remember { mutableStateOf<Map<String, Int>>(emptyMap()) }
  var query by remember { mutableStateOf("") }
  var confirming by remember { mutableStateOf(false) }
  // Check a location from the slot: only its locations the logic reaches now ([CheatNames.availableLocations]); off
  // again with another slot, action or direction, and where the logic can't say
  var onlyAvailable by remember { mutableStateOf(false) }
  // The logged cheats for several whose items or locations are all shown, by their time and who did them
  var openEntries by remember { mutableStateOf(emptySet<String>()) }
  // The list's rows for the action at hand: its items, its open locations, or other worlds' locations holding its items
  fun rows(n: CheatNames?): List<PickRow>? = when {
    n == null -> null
    action == CheatAction.ITEM -> n.items.map { PickRow(it, it, countable = n.itemCopies[it] != 1) }
    toSlot -> n.incoming.map { PickRow(incomingKey(it.world, it.location), t.cheats.incoming(it.item, it.location, it.world)) }
    else -> n.locations.map { PickRow(it, it) }
  }?.distinctBy { it.key }

  fun load() = scope.launch {
    when (val answer = call("GET", path, null, CheatView.serializer())) {
      is Answer.Ok -> { cache.cheats[id] = answer.value; loadProblem = null }
      is Answer.Failed -> loadProblem = answer.message
    }
  }
  // Also every 10 s: the tracker learns a new seed's slots a moment after the game server runs. Once every check is
  // done there is nothing left to cheat, and nothing to ask about
  LaunchedEffect(server?.status, server?.seed) {
    while (true) {
      load().join()
      if (cache.cheats[id]?.done == true) break
      pollWait(10_000)
    }
  }
  // Another session, or a slot opened meanwhile: the slot may not be one to pick any more
  val pickable = if (action in LOCK_CHEATS) view?.locked?.map { it.slot } else view?.slots
  LaunchedEffect(pickable) { if (slot != null && pickable?.contains(slot) == false) slot = null }
  // The slot's items and open locations, for the second picker; another slot starts empty
  LaunchedEffect(slot) {
    names = null
    value = null
    from = null
    picks = emptyMap()
    onlyAvailable = false
  }
  // Another pick, or none: the question before a cheat for several goes
  LaunchedEffect(picks) { confirming = false }
  // The slot's names, loaded again
  suspend fun loadNames(s: String) {
    val answer = call("GET", "$path/names?slot=${s.percentEncoded()}", null, CheatNames.serializer())
    if (answer is Answer.Ok && s == slot) {
      names = answer.value
      // A pick no longer in the list (checked meanwhile) is dropped; one only hidden by "available" stays
      if (action in SEVERAL && picks.isNotEmpty()) {
        val keys = rows(answer.value).orEmpty().mapTo(HashSet()) { it.key }
        if (picks.keys.any { it !in keys }) picks = picks.filterKeys { it in keys }
      }
      // The logic can't say any more: the whole list again
      if (answer.value.availableLocations == null) onlyAvailable = false
      if (toSlot && action == CheatAction.LOCATION) {
        if (answer.value.incoming.none { it.location == value && it.world == from }) { value = null; from = null }
      } else if (action in WITH_LOCATION && value != null && value !in answer.value.locations) value = null
      else if (action == CheatAction.HINT_LOCATION && value != null && value !in answer.value.hintLocations) value = null
      else if (action == CheatAction.HINT && value != null && value !in hintItems(answer.value).orEmpty()) value = null
    }
  }
  // Loaded again with the view (after each cheat, and every 10 s): a location checked meanwhile drops out
  LaunchedEffect(slot, view) { slot?.let { loadNames(it) } }
  // While only the available locations are listed: at once and every few seconds, as the logic is asked anew about what
  // changed (a check, an item received)
  LaunchedEffect(slot, onlyAvailable) {
    val s = slot ?: return@LaunchedEffect
    while (onlyAvailable) {
      loadNames(s)
      pollWait(AVAILABLE_EVERY_MS)
    }
  }

  val current = view
  Section(
    if (support) t.cheats.support else t.cheats.cheats,
    subtitle = t.cheats.subtitle(support),
    actions = {
      InfoTip(if (support) t.cheats.supportTip else t.cheats.cheatsTip)
      onSpoiler?.let { open -> SmallButton(t.finish.spoilerLog, { if (spoilerAsks) askingSpoiler = true else open() }) }
    },
  ) {
    Column(Modifier.fillMaxWidth().card(p).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
      if (askingSpoiler && onSpoiler != null) {
        Confirm(
          t.sessionAdmin.confirmSpoiler, t.sessionAdmin.showIt, danger = true,
          // Confirmed: the spoiler page doesn't ask again in this tab
          onYes = { askingSpoiler = false; SpoilerConsent.give(id); onSpoiler() }, onCancel = { askingSpoiler = false },
        )
      }
      loadProblem?.let { Txt(it, size = 12.5.sp, color = p.trap) }
      when {
        current == null -> Txt("…", color = p.muted)
        // Once every check is done there is nothing to cheat either
        current.done -> Txt(t.cheats.everyCheckDone, size = 13.sp, color = p.muted)
        current.slots.isEmpty() -> Txt(t.cheats.noSlots, size = 13.sp, color = p.muted)
        else -> {
          if (!current.available) Txt(t.cheats.onlyWhileRunning, size = 12.5.sp, color = p.muted)
          // The lock cheats while a slot is locked
          val actions = CheatAction.entries.filter {
            (current.cheatHints || it !in HINTS) && (!support || it in SUPPORT_ACTIONS) && (it !in LOCK_CHEATS || current.locked.isNotEmpty()) &&
              // Unlock checks the key's location since 0.21.7: the old action isn't offered any more
              it != CheatAction.KEY_LOCATION
          }
          val lock = current.locked.firstOrNull { it.slot == slot }.takeIf { action in LOCK_CHEATS }
          // A cheat for several: at least one picked, and not while its question is asked
          val several = action in SEVERAL
          val ready = current.available && slot != null && !busy &&
            (if (several) picks.isNotEmpty() && !confirming else value != null || (action !in WITH_ITEM && action !in WITH_LOCATION)) &&
            (action != CheatAction.KEY_HINT || lock?.keyLocation != null)
          val incoming = toSlot && action == CheatAction.LOCATION
          // A hint names one place: only locations not hinted yet, and items with a copy neither checked nor hinted
          val choices = when (action) {
            CheatAction.HINT -> hintItems(names)
            CheatAction.HINT_LOCATION -> names?.hintLocations
            in WITH_ITEM -> names?.items
            in WITH_LOCATION -> names?.locations
            else -> null
          }
          val what: @Composable (Modifier) -> Unit = { modifier ->
            Tip(t.cheats.tip(action)) {
              SearchableSelect(
                actions.map { Triple(it, t.cheats.action(it), "") }, action,
                {
                  if ((it in LOCK_CHEATS) != (action in LOCK_CHEATS)) slot = null
                  if (it != action) { picks = emptyMap(); query = ""; onlyAvailable = false }
                  action = it; value = null; from = null
                },
                modifier, chip = false, minHeight = CONTROL_HEIGHT,
              )
            }
          }
          val forSlot: @Composable (Modifier) -> Unit = { modifier ->
            // A lock cheat: the locked slots only
            val slots = if (action in LOCK_CHEATS) current.locked.map { it.slot } else current.slots
            SearchableSelect(
              slots.map { Triple<String?, String, String>(it, it, "") }, slot, { slot = it },
              modifier, chip = false, placeholder = if (slots.isEmpty()) t.cheats.noLocked else t.cheats.slot, minHeight = CONTROL_HEIGHT,
            )
          }
          // Check a location: from the slot (its own) or to it (another world's, holding the slot's item)
          val direction: @Composable (Modifier) -> Unit = { modifier ->
            Select(
              listOf(false to t.cheats.fromSlot, true to t.cheats.toSlot), toSlot,
              {
                if (it != toSlot) { picks = emptyMap(); query = ""; onlyAvailable = false }
                toSlot = it; value = null; from = null
              },
              modifier, minHeight = CONTROL_HEIGHT,
            )
          }
          // An item hint: which of its copies (with the placements known), remembered in this browser
          val copy: @Composable (Modifier) -> Unit = { modifier ->
            Tip(t.cheats.copyTip) {
              Select(
                listOf(HintPick.RANDOM to t.cheats.randomCopy, HintPick.NEXT to t.cheats.nextCopy), hintPick,
                { hintPick = it; Platform.saveSetting(HINT_PICK_KEY, it.name) }, modifier, minHeight = CONTROL_HEIGHT,
              )
            }
          }
          // An item hint: only the slot, or its location too (with the placements known), remembered in this browser
          val detail: @Composable (Modifier) -> Unit = { modifier ->
            val meanings = listOf(
              t.cheats.onlySlot to t.cheats.onlySlotMeaning, t.cheats.slotAndLocation to t.cheats.slotAndLocationMeaning,
            )
            Tip(t.cheats.detailTip, options = meanings) {
              Select(
                listOf(HintDetail.SLOT to t.cheats.onlySlot, HintDetail.LOCATION to t.cheats.slotAndLocation), hintDetail,
                {
                  hintDetail = it
                  Platform.saveSetting(HINT_DETAIL_KEY, it.name)
                  // An item not in the other list isn't picked any more
                  if (value != null && hintItems(names)?.contains(value) == false) value = null
                },
                modifier, minHeight = CONTROL_HEIGHT,
              )
            }
          }
          // A key hint: likewise, while the spoiler log says where its key is (refused without, never a location revealed)
          val keySlotOnly = action == CheatAction.KEY_HINT && lock?.keyLocation != null && hintDetail == HintDetail.SLOT
          val picksDetail = (action == CheatAction.HINT && names?.placementsKnown == true) ||
            (action == CheatAction.KEY_HINT && lock?.keyLocation != null)
          val slotOnlyHint = slotOnly(names)
          val picksCopy = action == CheatAction.HINT && names?.placementsKnown == true && playthrough
          // The dropdown for one item or location: the hints (a cheat for several has its list below the line)
          val needsValue = (action in WITH_ITEM || action in WITH_LOCATION) && !several
          val which: @Composable (Modifier) -> Unit = { modifier ->
            if (incoming) {
              // Another world's location holding one of the slot's items: picked as "world\u0000location"
              val options = names?.incoming.orEmpty()
              SearchableSelect(
                options.map { Triple<String?, String, String>("${it.world}\u0000${it.location}", t.cheats.incoming(it.item, it.location, it.world), "") },
                from?.let { w -> value?.let { "$w\u0000$it" } },
                { key -> val (w, l) = key?.split('\u0000', limit = 2).orEmpty().let { it.getOrNull(0) to it.getOrNull(1) }; from = w; value = l },
                modifier, chip = false, minHeight = CONTROL_HEIGHT,
                placeholder = when {
                  slot == null -> t.cheats.pickSlotFirst
                  names == null -> "…"
                  names?.placementsKnown != true -> t.cheats.noPlacements
                  options.isEmpty() -> t.cheats.noIncoming
                  else -> t.cheats.location
                },
              )
            } else SearchableSelect(
              choices.orEmpty().map { Triple<String?, String, String>(it, it, "") }, value, { value = it },
              modifier, chip = false, minHeight = CONTROL_HEIGHT,
              placeholder = when {
                slot == null -> t.cheats.pickSlotFirst
                choices == null -> "…"
                choices.isEmpty() -> if (action in WITH_ITEM) t.cheats.noItems else t.cheats.noLocations
                action in WITH_ITEM -> t.cheats.item
                else -> t.cheats.location
              },
            )
          }
          // A cheat for several: how many it takes (copies counted)
          val total = picks.values.sum()
          // The picks as one request, in the order ticked; one is said as the single cheat is, several by their count
          fun sendPicks() {
            val s = slot ?: return
            val act = action
            val toOthers = incoming
            val asked = picks.toList()
            val n = total
            confirming = false
            busy = true
            outcome = null
            scope.launch {
              val request = CheatRequest(act, s, picks = asked.map { (key, count) -> pickOf(act, toOthers, key, count) })
              val body = ApiJson.encodeToString(CheatRequest.serializer(), request)
              outcome = when (val answer = call("POST", path, body) { }) {
                is Answer.Ok -> true to (
                  asked.singleOrNull()?.let { (key, count) ->
                    if (toOthers) splitIncoming(key).let { (world, location) -> t.cheats.done(act, world, location) }
                    else t.cheats.done(act, s, shownPick(act, false, key, count))
                  } ?: t.cheats.doneSeveral(act, s, n, toOthers)
                )
                is Answer.Failed -> false to answer.message
              }
              // Picked anew: what was checked leaves the list as the names are loaded again (with the view)
              picks = emptyMap()
              busy = false
              load()
            }
          }
          // Two or more asked about once more, naming the first ones as the log will
          val question: @Composable () -> Unit = {
            val s = slot
            if (several && confirming && s != null && picks.isNotEmpty()) {
              val asked = picks.toList()
              val named = asked.take(PICKS_NAMED).joinToString(", ") { (key, count) -> shownPick(action, incoming, key, count) } +
                if (asked.size > PICKS_NAMED) " " + t.cheats.more(asked.size - PICKS_NAMED) else ""
              Confirm(
                t.cheats.confirmSeveral(action, s, total, named, support), t.cheats.sendSeveral(action, total), danger = !support,
                onYes = { sendPicks() }, onCancel = { confirming = false },
              )
            }
          }
          // The list with ticks of a cheat for several: its search and buttons over the rows ([narrow]: one below the
          // other), as wide as the card
          val pickList: @Composable (Boolean) -> Unit = { narrow ->
            val all = remember(names, action, toSlot, t) { rows(names) }
            // Check a location from the slot: "available" lists only its locations the logic reaches now
            val switchable = action == CheatAction.LOCATION && !toSlot
            val reachable = names?.availableLocations?.takeIf { switchable }
            val narrowed = onlyAvailable && reachable != null
            val listed = remember(all, reachable, narrowed) {
              if (!narrowed) all else reachable.orEmpty().toSet().let { set -> all?.filter { it.key in set } }
            }
            val shown = remember(listed, query) {
              val words = query.trim().split(SPACES).filter { it.isNotEmpty() }
              listed.orEmpty().filter { row -> words.all { row.label.contains(it, ignoreCase = true) } }
            }
            val shape = RoundedCornerShape(10.dp)
            Column(
              Modifier.fillMaxWidth().clip(shape).border(1.dp, p.border, shape).padding(8.dp),
              verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
              val search: @Composable (Modifier) -> Unit = { modifier ->
                FilterField(query, { query = it }, t.common.search, modifier, minHeight = CONTROL_HEIGHT, clearable = true)
              }
              val buttons: @Composable () -> Unit = {
                Txt(t.cheats.picked(picks.size), size = 12.sp, color = p.muted, maxLines = 1)
                // Only the locations available now: pressed while on; where the logic can't say, why (not pressable)
                if (switchable) {
                  val known = names?.availableLocations != null
                  Tip(if (known || names == null) t.cheats.availableTip else t.cheats.availableUnknown(names?.availableUnknown)) {
                    SwitchChip(t.cheats.available, on = narrowed, enabled = known) { onlyAvailable = it }
                  }
                }
                // Every row the search shows ticked (those ticked keep their counts), as many as one cheat takes
                SmallButton(t.cheats.allShown, {
                  val room = (MAX_CHEAT_PICKS - picks.size).coerceAtLeast(0)
                  picks = picks + shown.asSequence().filter { it.key !in picks }.take(room).map { it.key to 1 }
                })
                SmallButton(t.cheats.none, { picks = emptyMap() })
              }
              if (narrow) {
                search(Modifier.fillMaxWidth())
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) { buttons() }
              } else {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                  search(Modifier.weight(1f))
                  buttons()
                }
              }
              Divider()
              val note: String? = when {
                slot == null -> t.cheats.pickSlotFirst
                all == null -> "…"
                incoming && names?.placementsKnown != true -> t.cheats.noPlacements
                all.isEmpty() -> if (incoming) t.cheats.noIncoming else if (action == CheatAction.ITEM) t.cheats.noItems else t.cheats.noLocations
                listed.isNullOrEmpty() -> t.cheats.noneAvailable
                shown.isEmpty() -> t.common.nothingFound
                else -> null
              }
              if (note != null) Txt(note, size = 12.5.sp, color = p.muted)
              else WindowedColumn(shown, Modifier.fillMaxWidth(), maxHeight = PICK_LIST_HEIGHT, key = { it.key }) { row ->
                val count = picks[row.key]
                // Clear of the scroll bar, and as high ticked as unticked
                Row(
                  Modifier.fillMaxWidth().heightIn(min = PICK_ROW_HEIGHT).padding(end = PICK_BAR_ROOM),
                  verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                  Box(Modifier.weight(1f)) {
                    // No more than one cheat takes
                    Check(row.label, count != null, enabled = count != null || picks.size < MAX_CHEAT_PICKS) { on ->
                      picks = if (on) picks + (row.key to 1) else picks - row.key
                    }
                  }
                  // A ticked item given more than once: its copies
                  if (count != null && row.countable) {
                    SmallButton("-", { picks = picks + (row.key to (count - 1).coerceAtLeast(1)) })
                    Txt(count.toString(), size = 12.5.sp, weight = FontWeight.SemiBold, maxLines = 1)
                    SmallButton("+", { picks = picks + (row.key to (count + 1).coerceAtMost(MAX_CHEAT_COPIES)) })
                  }
                }
              }
            }
          }
          val send: @Composable () -> Unit = {
            if (several) {
              // Today's label for none or one; two or more: what it does and how many
              Button(
                if (busy) t.cheats.sending else if (total >= 2) t.cheats.sendSeveral(action, total) else if (support) t.cheats.send else t.cheats.cheat,
                enabled = ready, danger = !support,
              ) { if (total >= 2) confirming = true else sendPicks() }
            } else Button(if (busy) t.cheats.sending else if (support) t.cheats.send else t.cheats.cheat, enabled = ready, danger = !support) {
              busy = true
              outcome = null
              scope.launch {
                val world = from.takeIf { incoming }
                // The toggle as shown; without it (no placements) the hint is Archipelago's, with the location
                val request = CheatRequest(
                  action, slot!!, value, world, if (playthrough) hintPick else HintPick.RANDOM,
                  detail = if (slotOnlyHint || keySlotOnly) HintDetail.SLOT else HintDetail.LOCATION,
                )
                val body = ApiJson.encodeToString(CheatRequest.serializer(), request)
                outcome = when (val answer = call("POST", path, body) { }) {
                  // Only the slot: said without a location
                  is Answer.Ok -> if (slotOnlyHint) true to t.cheats.doneSlotOnly(slot.orEmpty(), value.orEmpty())
                  else if (keySlotOnly) true to t.cheats.doneKeySlotOnly(slot.orEmpty())
                  // A key's location as the log says it: "Location (in World)"
                  else true to t.cheats.done(
                    action, world ?: slot.orEmpty(),
                    if (action in LOCK_CHEATS) lock?.keyLocation?.let { at -> lock.keyWorld?.let { t.cheats.locationIn(at, it) } ?: at } else value,
                  )
                  is Answer.Failed -> false to answer.message
                }
                busy = false
                load()
              }
            }
          }
          BoxWithConstraints(Modifier.fillMaxWidth()) {
            if (maxWidth < NARROW) {
              // A phone: what, the slot, the item or location (or the list with ticks) one below the other, each as wide
              // as the card
              Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                what(Modifier.fillMaxWidth())
                if (action == CheatAction.LOCATION) direction(Modifier.fillMaxWidth())
                if (picksDetail) detail(Modifier.fillMaxWidth())
                if (picksCopy) copy(Modifier.fillMaxWidth())
                forSlot(Modifier.fillMaxWidth())
                if (needsValue) which(Modifier.fillMaxWidth())
                if (several) pickList(true)
                send()
                question()
              }
            } else {
              // One line: what, for which slot, which item or location, and the button; all as tall as the button. A
              // cheat for several: its question and its list with ticks under the line
              Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                  what(Modifier.width(170.dp))
                  if (action == CheatAction.LOCATION) direction(Modifier.width(140.dp))
                  if (picksDetail) detail(Modifier)
                  if (picksCopy) copy(Modifier)
                  forSlot(Modifier.width(200.dp))
                  if (needsValue) which(Modifier.weight(1f)) else Spacer(Modifier.weight(1f))
                  send()
                }
                question()
                if (several) pickList(false)
              }
            }
          }
          // Where the picked locked slot's key lies, for checking or hinting that location
          if (action in LOCK_CHEATS && lock != null) {
            val location = lock.keyLocation
            val world = lock.keyWorld
            Txt(
              if (location != null && world != null) t.cheats.keyAt(location, world) else t.cheats.keyUnknown,
              size = 12.5.sp, color = if (location != null) p.muted else p.trap,
            )
          }
          outcome?.let { (ok, text) -> Txt(text, size = 12.5.sp, color = if (ok) p.ok else p.trap) }
          if (current.log.isNotEmpty()) {
            Divider()
            Txt(t.cheats.logTitle(support), size = 12.5.sp, weight = FontWeight.SemiBold)
            current.log.take(15).forEach { entry ->
              if (entry.count > 1) {
                // A cheat for several: how many, the first few named; a click shows all of them below it, or hides them
                val key = "${entry.ts}\u0000${entry.admin}"
                val open = key in openEntries
                val more = entry.values.size > LOG_NAMED
                val shape = RoundedCornerShape(6.dp)
                Row(
                  if (more) Modifier.focusRing(shape).clip(shape).hand()
                    .clickable(role = Role.Button) { openEntries = if (open) openEntries - key else openEntries + key }
                  else Modifier,
                  horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                  Txt(
                    t.cheats.logLineSeveral(t.clock(entry.ts), entry.admin, entry.action, entry.slot, entry.value, entry.count),
                    size = 12.sp, color = p.muted, maxLines = 2, modifier = Modifier.weight(1f, fill = false),
                  )
                  if (more) Txt(if (open) t.cheats.hideAll else t.cheats.showAll(entry.values.size), size = 12.sp, color = p.accent, maxLines = 1)
                }
                if (open && more) {
                  WindowedColumn(entry.values, Modifier.fillMaxWidth().padding(start = 12.dp), maxHeight = PICK_LIST_HEIGHT) { shown ->
                    Txt(shown, size = 12.sp, color = p.muted, maxLines = 2)
                  }
                }
              } else Txt(
                t.cheats.logLine(t.clock(entry.ts), entry.admin, entry.action, entry.slot, entry.value),
                size = 12.sp, color = p.muted, maxLines = 2,
              )
            }
          }
        }
      }
    }
  }
}
