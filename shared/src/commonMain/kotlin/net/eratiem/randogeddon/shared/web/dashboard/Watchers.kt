package net.eratiem.randogeddon.shared.web.dashboard

import net.eratiem.randogeddon.shared.EmailAddresses
import net.eratiem.randogeddon.shared.SessionPerson
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.ShareLinkView
import net.eratiem.randogeddon.shared.UserRef
import net.eratiem.randogeddon.shared.WatcherRequest
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.web.Route
import net.eratiem.randogeddon.shared.web.hash

/*
 * The players' *Watchers* card on a session's dashboard: who watches the session with them, adding watchers (by name,
 * or a new address: an invitation) and taking them away, and the session's share link. Copied in 0.25.6 for the new
 * web app from the old web app's manage/People.kt (WatchersSection, AddPerson, PersonRow, ShareLinkPart), which keeps
 * its own copy until the old app goes.
 */

/** The card's line under its title: `…` until the watchers are known, nobody yet, or how many. */
fun watchersSubtitle(t: Texts, watchers: List<SessionPerson>?): String = when {
  watchers == null -> "…"
  watchers.isEmpty() -> t.people.nobodyWatches
  else -> t.people.watching(watchers.size)
}

/** A role's pill colour (a colour's name). */
fun roleColor(role: SessionRole): String = when (role) {
  SessionRole.MANAGER -> "accent"
  SessionRole.SUPPORT -> "useful"
  SessionRole.WATCHER -> "muted"
  SessionRole.PLAYER -> "ok"
}

/**
 * A watcher's row: their name ([deleted]: so marked), their account as its tip, their role's pill, their slots
 * (`null`: none).
 */
data class WatcherRow(
  val id: String,
  val name: String,
  val account: String,
  val deleted: Boolean,
  val role: String,
  val roleColor: String,
  val slots: String?,
  val takeAway: String,
)

fun watcherRow(t: Texts, person: SessionPerson): WatcherRow = WatcherRow(
  person.id,
  if (person.deleted) t.dashboard.deleted(person.name) else person.name,
  t.dashboard.account(person.id, person.deleted),
  person.deleted,
  t.people.role(person.role),
  roleColor(person.role),
  person.slots.takeIf { it.isNotEmpty() }?.joinToString(", "),
  t.people.takeAway(person.role),
)

/**
 * Adding a watcher: by an account of the choices ([userId]) or by a new address ([email], which wins once anything is
 * typed). [ready]: it can be sent (not [busy], a valid address or an account picked); [body] what is sent.
 */
data class WatcherAdd(val byAddress: Boolean, val address: String, val ready: Boolean, val body: WatcherRequest)

fun watcherAdd(userId: String?, email: String, busy: Boolean): WatcherAdd {
  val address = EmailAddresses.normalize(email)
  val byAddress = email.isNotBlank()
  val ready = !busy && (if (byAddress) EmailAddresses.valid(address) else userId != null)
  return WatcherAdd(
    byAddress, address, ready,
    if (byAddress) WatcherRequest(email = address) else WatcherRequest(userId = userId),
  )
}

/** The add button's word: while it adds, an invitation by address, or an account added. */
fun watcherAddLabel(t: Texts, busy: Boolean, byAddress: Boolean): String = when {
  busy -> t.people.adding
  byAddress -> t.people.invite
  else -> t.people.add
}

/** What a watcher added says: the address invited, or the account ([choices]' name for [userId]) watching now. */
fun watcherAdded(t: Texts, choices: List<UserRef>, userId: String?, email: String): String {
  val add = watcherAdd(userId, email, busy = false)
  if (add.byAddress) return t.people.invited(add.address, SessionRole.WATCHER)
  val name = choices.firstOrNull { it.id == userId }?.label ?: add.address
  return t.people.isNow(name, SessionRole.WATCHER)
}

/** The share link's state: `…` until known, off, or on since when and by whom ([date]: a time as the page says it). */
fun shareLinkLine(t: Texts, view: ShareLinkView?, date: (Long) -> String): String = when {
  view == null -> "…"
  !view.on -> t.people.off
  else -> t.people.onSince(view.createdAt?.let(date) ?: "…", view.createdBy)
}

/** A new share link's address: the page it was made on ([page], without its hash) with the share link's hash. */
fun shareLinkUrl(page: String, token: String): String = page + Route.Watch(token).hash
