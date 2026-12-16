package net.eratiem.randogeddon.shared.web.manage

import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.BlockedItemStep
import net.eratiem.randogeddon.shared.BlockedStep
import net.eratiem.randogeddon.shared.BlockedWorking
import net.eratiem.randogeddon.shared.CheatAction
import net.eratiem.randogeddon.shared.CheatPick
import net.eratiem.randogeddon.shared.CheatRequest
import net.eratiem.randogeddon.shared.LogicStatus
import net.eratiem.randogeddon.shared.MAX_CHEAT_PICKS
import net.eratiem.randogeddon.shared.Summary
import net.eratiem.randogeddon.shared.i18n.SessionAdminTexts
import net.eratiem.randogeddon.shared.web.PictureCheck
import net.eratiem.randogeddon.shared.web.pathSegment

/*
 * The Blocked check of the Session-Management panel and support's view (the old app's manage/BlockedSection.kt and
 * api/AdminRepository.kt's lookups, 0.24.13 to 0.24.19), as plain logic: the slots to pick and whether the logic runs
 * (from the session's state), the lookups' requests and their answers (the chain, or a full lookup still worked out),
 * how long a full lookup has run, and the release of the checks kept in the picture (its requests, its question and how
 * it went). The chain's lines and summary are `web/BlockedChecks.kt`'s, its picture `web/BlockedPicture.kt`'s. Copied
 * in 0.25.8 for the new web app; the old app keeps its own copy until it goes.
 */

/**
 * What the browser keeps: the checks' names, every way, a check or an item, the picture or the text, resolved fully.
 */
const val BLOCKED_CHECK_NAMES_KEY = "ap-blocked-checks"
const val BLOCKED_EVERY_WAY_KEY = "ap-blocked-all"
const val BLOCKED_WHAT_KEY = "ap-blocked-what"
const val BLOCKED_VIEW_KEY = "ap-blocked-view"
const val BLOCKED_FULL_KEY = "ap-blocked-full"

/** How often a lookup resolved fully is asked again while the tracker works it out (`202`, [BlockedWorking]). */
const val BLOCKED_FULL_ASK_MS = 2_000L

/** The most a lookup resolved fully takes (s), shown until the tracker's first [BlockedWorking] says it. */
const val BLOCKED_FULL_MOST_SECONDS = 300

/** How often the section reads the session's slots and whether its logic runs (its dashboard's state: seldom). */
const val BLOCKED_STATE_ASK_MS = 15_000L

/** The text chain's frame in the card at its tallest (px): a longer chain is scrolled in it. */
const val BLOCKED_TEXT_MOST = 600

/** How many of the checks to release the question names, the rest counted. */
const val RELEASE_NAMED = 8

/**
 * After a release the tracker hears of the checks from the game server a moment later: how often the last one released
 * is looked for among its slot's open checks before the lookup is asked again, and how long between two looks.
 */
const val RELEASE_SEEN_TRIES = 15
const val RELEASE_SEEN_MS = 400L

/** A slot to pick: its number, its name as the dashboard shows it, its game, how many checks it has done. */
data class BlockedSlot(val slot: Int, val name: String, val game: String, val checked: Int)

/** The slots of [summary] with checks left: the ones a lookup may ask about. */
fun blockedSlots(summary: Summary): List<BlockedSlot> =
  summary.players.filter { it.checked < it.total }.map { BlockedSlot(it.slot, it.name, it.game, it.checked) }

/** Whether [summary]'s logic runs: a lookup is answered only then. */
fun blockedLogicRunning(summary: Summary): Boolean = summary.logic?.status == LogicStatus.RUNNING

/** [seconds] as minutes and seconds, "1:20": how long a full lookup has run and may run. */
fun blockedMinutes(seconds: Int): String {
  val s = seconds.coerceAtLeast(0)
  return "${s / 60}:${(s % 60).toString().padStart(2, '0')}"
}

/** `&full=true` for a lookup resolved fully; nothing for the normal one. */
private fun fullParameter(full: Boolean): String = if (full) "&full=true" else ""

/** What blocks [location] of [slot] (its number); [checks]: with the checks' names along the chain. */
fun blockedPath(id: String, slot: Int, location: String, checks: Boolean, full: Boolean): String =
  managePath(id, "manage/blocked?slot=$slot&location=${location.pathSegment()}&checks=$checks${fullParameter(full)}")

/** The names of the items [slot] (its number) can be asked about. */
fun blockedItemsPath(id: String, slot: Int): String = managePath(id, "manage/blocked/items?slot=$slot")

/** Where [slot]'s item [item] still lies and what blocks those checks, as [blockedPath] for a check. */
fun blockedItemPath(id: String, slot: Int, item: String, checks: Boolean, full: Boolean): String =
  managePath(id, "manage/blocked/item?slot=$slot&item=${item.pathSegment()}&checks=$checks${fullParameter(full)}")

/** The slot's details (its open checks, where the names can't be had by its name: an alias). */
fun blockedDetailPath(id: String, slot: Int): String = managePath(id, "player/$slot")

/**
 * A lookup's answer: the chain ([step] or [item]), or, for one resolved fully that the tracker is still working out,
 * how long it has been at it ([working]). Told apart by their shape (the chain is tried first: a [BlockedWorking]'s
 * small body fails it at once); `null` from [blockedReply]: neither.
 */
class BlockedReply(val step: BlockedStep?, val item: BlockedItemStep?, val working: BlockedWorking?)

/** [json] as a lookup's answer about an item ([item]) or a check. */
fun blockedReply(json: String, item: Boolean): BlockedReply? {
  val chain = runCatching {
    if (item) BlockedReply(null, ApiJson.decodeFromString(BlockedItemStep.serializer(), json), null)
    else BlockedReply(ApiJson.decodeFromString(BlockedStep.serializer(), json), null, null)
  }.getOrNull()
  return chain ?: runCatching {
    BlockedReply(null, null, ApiJson.decodeFromString(BlockedWorking.serializer(), json))
  }.getOrNull()
}

/**
 * The kept checks' release: one cheat that checks locations a part of [MAX_CHEAT_PICKS] at most (more than that, rare,
 * in several, stopped at the first refusal), each check's slot by its number (the picture knows a slot by the name the
 * dashboard shows, an alias perhaps; the server takes the name the game server knows from the number).
 */
fun releaseRequests(checks: List<PictureCheck>): List<CheatRequest> = checks.chunked(MAX_CHEAT_PICKS).map { part ->
  val first = part.first()
  CheatRequest(
    CheatAction.LOCATION, slot = first.slotName, number = first.slot,
    picks = part.map { CheatPick(value = it.check, slot = it.slotName, number = it.slot) },
  )
}

/** The question before a release of [checks]: the first ones as "slot · check", the rest counted. */
fun releaseQuestion(t: SessionAdminTexts, checks: List<PictureCheck>, support: Boolean): String {
  val named = checks.take(RELEASE_NAMED).joinToString(", ") { "${it.slotName} · ${it.check}" } +
    if (checks.size > RELEASE_NAMED) " " + t.blockedReleaseMore(checks.size - RELEASE_NAMED) else ""
  return t.blockedReleaseConfirm(checks.size, named, support)
}

/**
 * How a release of [total] checks went: [done] released, then the refusal's words ([refused]; `null`: none). `true`
 * first: all of them went.
 */
fun releaseOutcome(t: SessionAdminTexts, done: Int, total: Int, refused: String?): Pair<Boolean, String> =
  if (refused == null) true to t.blockedReleased(done)
  else false to ((if (done > 0) t.blockedReleased(done) + " " else "") + t.blockedReleaseRefused(total - done, refused))
