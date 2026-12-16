@file:JsExport

package net.eratiem.randogeddon.sharedjs

import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.SessionPeople
import net.eratiem.randogeddon.shared.SessionPerson
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.ShareLinkView
import net.eratiem.randogeddon.shared.UserRef
import net.eratiem.randogeddon.shared.WatcherRequest
import net.eratiem.randogeddon.shared.web.dashboard.watcherAdd as watcherAddOf
import net.eratiem.randogeddon.shared.web.dashboard.watcherAddLabel as watcherAddLabelOf
import net.eratiem.randogeddon.shared.web.dashboard.watcherAdded as watcherAddedOf
import net.eratiem.randogeddon.shared.web.dashboard.watcherRow
import net.eratiem.randogeddon.shared.web.dashboard.watchersSubtitle as watchersSubtitleOf
import net.eratiem.randogeddon.shared.web.dashboard.shareLinkLine as shareLinkLineOf
import net.eratiem.randogeddon.shared.web.dashboard.shareLinkUrl as shareLinkUrlOf
import net.eratiem.randogeddon.shared.web.pathSegment

/*
 * The players' *Watchers* card on a session's dashboard (`#/<id>`, for its players): its watchers, adding and taking
 * them away, and the session's share link. The answers decoded and the bodies encoded here by ApiJson, what the card
 * shows worked out here (shared's web/dashboard/Watchers.kt). Paths are the origin's (`/api/…`).
 */

private fun <T> decodeWatcherAnswer(serializer: KSerializer<T>, json: String): T? =
  runCatching { ApiJson.decodeFromString(serializer, json) }.getOrNull()

/** The card's requests' paths under session [id]: `watchers`, `watchers/choices`, `share`. */
fun watchersPath(id: String, rest: String): String = "/api/sessions/${id.pathSegment()}/$rest"

/** Taking watcher [userId] away (`DELETE`). */
fun watcherPath(id: String, userId: String): String =
  "/api/sessions/${id.pathSegment()}/watchers/${userId.pathSegment()}"

/** A watcher's row; see shared's `WatcherRow`. [roleColor] as CSS. */
class WatcherJs internal constructor(p: SessionPerson, t: TextsJs) {
  private val row = watcherRow(t.texts, p)
  val id: String = row.id
  val name: String = row.name
  /** The name's initial and hue, for the avatar. */
  val initial: String = p.name.take(1).uppercase()
  val hue: String = "var(--c-hue-${net.eratiem.randogeddon.shared.web.dashboard.hue(p.name)})"
  val account: String = row.account
  val deleted: Boolean = row.deleted
  val role: String = row.role
  val roleColor: String = "var(${cssVariable(row.roleColor)})"
  val slots: String? = row.slots
  /** The question before taking their part. */
  val takeAway: String = row.takeAway
}

/** `GET /api/sessions/{id}/watchers`: the session's watchers. */
class WatchersJs internal constructor(internal val people: List<SessionPerson>) {
  val count: Int = people.size
  fun rows(t: TextsJs): Array<WatcherJs> = people.map { WatcherJs(it, t) }.toTypedArray()
}

fun decodeWatchers(json: String): WatchersJs? =
  decodeWatcherAnswer(SessionPeople.serializer(), json)?.let { WatchersJs(it.people) }

/** The card's line under its title: `…` while [watchers] isn't known (`null`), nobody yet, or how many. */
fun watchersSubtitle(t: TextsJs, watchers: WatchersJs?): String = watchersSubtitleOf(t.texts, watchers?.people)

/** `GET /api/sessions/{id}/watchers/choices`: the accounts that can be added (value: the ID; label: the name). */
class WatcherChoicesJs internal constructor(internal val refs: List<UserRef>) {
  val options: Array<OptionJs> = refs.map { OptionJs(it.id, it.label) }.toTypedArray()
}

fun decodeWatcherChoices(json: String): WatcherChoicesJs? =
  decodeWatcherAnswer(ListSerializer(UserRef.serializer()), json)?.let(::WatcherChoicesJs)

/**
 * Adding a watcher by the account [userId] picked or a new address [email] (it wins once anything is typed): [ready]
 * to be sent unless [busy], its [body] (`POST …/watchers`), the button's [label].
 */
class WatcherAddJs internal constructor(userId: String?, email: String, busy: Boolean, t: TextsJs) {
  private val add = watcherAddOf(userId, email, busy)
  val byAddress: Boolean = add.byAddress
  val ready: Boolean = add.ready
  val body: String = ApiJson.encodeToString(WatcherRequest.serializer(), add.body)
  val label: String = watcherAddLabelOf(t.texts, busy, add.byAddress)
}

fun watcherAdd(t: TextsJs, userId: String?, email: String, busy: Boolean): WatcherAddJs =
  WatcherAddJs(userId, email, busy, t)

/** What an added watcher says: the address invited, or the account (by its name in [choices]) watching now. */
fun watcherAdded(t: TextsJs, choices: WatcherChoicesJs?, userId: String?, email: String): String =
  watcherAddedOf(t.texts, choices?.refs.orEmpty(), userId, email)

/** The ⓘ beside the card's title: what a watcher may do. */
fun watcherRoleTip(t: TextsJs): String = t.texts.people.roleTip(SessionRole.WATCHER)

/** `GET`/`POST /api/sessions/{id}/share`: the share link on or off; [token] only in the answer that made it. */
class ShareLinkJs internal constructor(internal val v: ShareLinkView) {
  val on: Boolean = v.on
  val token: String? = v.token
  /** Off, or on since when and by whom. */
  fun line(t: TextsJs): String = shareLinkLineOf(t.texts, v) { t.date(it.toDouble()) }
}

fun decodeShareLink(json: String): ShareLinkJs? =
  decodeWatcherAnswer(ShareLinkView.serializer(), json)?.let(::ShareLinkJs)

/** The share link [token]'s address on the page [page] it was made on (without its hash), as the old app's. */
fun shareLinkUrl(page: String, token: String): String = shareLinkUrlOf(page, token)

/** The share link's state while it isn't known yet. */
fun shareLinkUnknown(t: TextsJs): String = shareLinkLineOf(t.texts, null) { "" }
