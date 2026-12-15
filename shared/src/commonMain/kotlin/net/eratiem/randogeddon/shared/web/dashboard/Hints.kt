package net.eratiem.randogeddon.shared.web.dashboard

import net.eratiem.randogeddon.shared.HintView
import net.eratiem.randogeddon.shared.ItemKind
import net.eratiem.randogeddon.shared.KeyNames
import net.eratiem.randogeddon.shared.PlayerSummary
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.i18n.DashboardTexts
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.itemKind

/* The dashboard's hints (the old web app's dashboard/Hints.kt). See Overview.kt. */

/** Hints are shown when a hint system is in play, or when the host handed some out anyway (/hint). */
fun showHints(s: Summary): Boolean = s.hintSettings.enabled || s.hints.isNotEmpty()

/** Hint states as players see them: Archipelago's HintStatus, plus "not found" for all open ones. */
enum class HintState(val matches: (HintView) -> Boolean) {
  OPEN({ !it.found }),
  ALL({ true }),
  FOUND({ it.found }),
  PRIORITY({ !it.found && it.status == 30 }),
  AVOID({ !it.found && it.status == 20 }),
  NO_PRIORITY({ !it.found && it.status == 10 }),
  UNSPECIFIED({ !it.found && it.status == 0 }),
  ;

  fun label(d: DashboardTexts): String = when (this) {
    OPEN -> d.hintNotFound
    ALL -> d.hintAllStates
    FOUND -> d.hintFound
    PRIORITY -> d.hintPriority
    AVOID -> d.hintAvoid
    NO_PRIORITY -> d.hintNoPriority
    UNSPECIFIED -> d.hintUnmarked
  }
}

/** The slots the hints' slot filter offers: [person]'s (`null`: everyone's). */
fun hintWorlds(s: Summary, person: String?): List<PlayerSummary> = person?.let { name ->
  val slots = s.people.firstOrNull { it.name == name }?.slots.orEmpty().toSet()
  s.players.filter { it.slot in slots }
} ?: s.players

/**
 * The hints shown under the filters: of [person]'s slots or of the slot [world] (`null`: all), a hint concerning a
 * slot if the item is for it or in it (key hints are "for" the world they unlock), in [state].
 */
fun hintsShown(s: Summary, person: String?, world: String?, state: HintState): List<HintView> {
  val shownWorlds = world?.let { setOf(it) } ?: hintWorlds(s, person).map { it.name }.toSet()
  return s.hints.filter { h ->
    val concerned = person == null && world == null || h.receiverName in shownWorlds || h.finderName in shownWorlds
    concerned && state.matches(h)
  }
}

/** Archipelago's HintStatus as a pill: players can mark their hints as priority, avoid or no priority. */
fun hintStatus(h: HintView, t: Texts): PillView {
  val d = t.dashboard
  return when {
    h.found || h.status == 40 -> PillView(d.pillFound, "ok")
    h.status == 30 -> PillView(d.pillPriority, "brandStart")
    h.status == 20 -> PillView(d.pillAvoid, "trap")
    h.status == 10 -> PillView(d.pillNoPriority, "muted")
    else -> PillView(d.pillOpen, "warn")
  }
}

/** An item's colour by its flags: progression, useful, trap, else the muted one. */
fun itemColor(flags: Int): String = when (itemKind(flags)) {
  ItemKind.PROGRESSION -> "progression"
  ItemKind.USEFUL -> "useful"
  ItemKind.TRAP -> "trap"
  ItemKind.FILLER -> "muted"
}

/** An item's name as a hint names it: a key (with the key's icon) in the key's colour, else in its kind's. */
fun hintItemColor(h: HintView): String = if (KeyNames.isKey(h.itemName)) "key" else itemColor(h.itemFlags)

/** A hint in one line (a narrow page): `{receiver}'s {item}`, the names stressed. */
fun hintItemLine(h: HintView, t: Texts): List<TextPart> = templateParts(
  t.dashboard.hintItem,
  mapOf(
    "receiver" to (h.receiverName to PartStyle(600)),
    "item" to (h.itemName to PartStyle(600, itemColor(h.itemFlags))),
  ),
)

/** Where a hinted item is, below it on a narrow page: the location in its slot, or only the slot. */
fun hintWhere(h: HintView, t: Texts): String =
  if (h.slotOnly) fillTemplate(t.dashboard.hintSomewhere, "finder" to h.finderName)
  else fillTemplate(t.dashboard.hintWhere, "location" to h.locationName, "finder" to h.finderName)

/** In a hint's slot column on a wide page, where only the slot is named: somewhere in its world. */
fun hintSomewhere(h: HintView, t: Texts): String = fillTemplate(t.dashboard.hintSomewhere, "finder" to h.finderName)

/** The open hints of a person's slots ([names]), in their panel. */
fun openHintsOf(s: Summary, names: Set<String>): List<HintView> =
  s.hints.filter { !it.found && it.receiverName in names }

/** Where a hinted item is and whom it is for, in a person's panel. */
fun hintWhereFor(h: HintView, t: Texts): String =
  if (h.slotOnly) fillTemplate(t.dashboard.hintSomewhereFor, "finder" to h.finderName, "receiver" to h.receiverName)
  else fillTemplate(
    t.dialogs.hintWhereFor, "location" to h.locationName, "finder" to h.finderName, "receiver" to h.receiverName,
  )
