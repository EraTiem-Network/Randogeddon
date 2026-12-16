package net.eratiem.randogeddon.shared.web

import net.eratiem.randogeddon.shared.AutoDelete
import net.eratiem.randogeddon.shared.EmailAddresses
import net.eratiem.randogeddon.shared.FontChoice
import net.eratiem.randogeddon.shared.Me
import net.eratiem.randogeddon.shared.SessionEntry
import net.eratiem.randogeddon.shared.SessionRole
import net.eratiem.randogeddon.shared.SessionStatus
import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.TimeZoneRequest
import net.eratiem.randogeddon.shared.UserNames
import net.eratiem.randogeddon.shared.fontOf
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.decimal
import net.eratiem.randogeddon.shared.i18n.text

/*
 * The logged-in frame, the sessions' page and *Your account* as the web apps show them: moved here from the old web
 * app (app/App.kt, dashboard/Header.kt, dashboard/PastSessions.kt, account/, api/TrackerRepository.kt) in 0.25.5 for
 * the new web app; the old app keeps its own copy until it goes. Dates come formatted by the caller ([date]: the
 * browser's), colours by their names in ThemeColors.
 */

/**
 * What this browser keeps of the person using it that goes without a login (logged out, or the login ended), besides
 * the theme, the font and the language (the account's, set again by the next login): the feed's place, the bridge's
 * fold, the maps' views, the cheats' way of picking a hint. The next person on the browser starts fresh.
 */
val FORGOTTEN_SETTINGS: List<String> = listOf(
  "ap-feed-visible", "ap-feed-position", "ap-feed-pinned", "ap-feed-folded", "ap-feed-at",
  "ap-bridge",
  "ap-map-links", "ap-map-items", "ap-items-layout", "ap-map-autofit", "ap-map-view", "ap-map-source", "ap-map-logic",
  "ap-map-follow",
  "ap-hint-pick",
)

/** The sessions the user has a role in (an Administrator also sees the others, without one). */
fun ownSessions(sessions: List<SessionEntry>): List<SessionEntry> = sessions.filter { it.myRole != null }

/** The top card's switch: the user's sessions, and the one shown ([shown]; an Administrator may watch another). */
fun switchableSessions(sessions: List<SessionEntry>, shown: String?): List<SessionEntry> =
  sessions.filter { it.myRole != null || it.id == shown }

/** The top card's heading is a switch: the user has more than one session of their own. */
fun sessionSwitch(sessions: List<SessionEntry>): Boolean = sessions.count { it.myRole != null } > 1

/** Where "back to the sessions" goes, by its words: for someone with one session, that one ([homeTarget]). */
fun toSessions(t: Texts, sessions: List<SessionEntry>): String =
  if (sessions.count { it.myRole != null } == 1) t.common.yourSession else t.common.allYourSessions

/** A session in the top card's switch: how it stands, how far it got, the user's slots. */
fun sessionLine(t: Texts, session: SessionEntry): String = listOfNotNull(
  t.sessions.status(session.status),
  "${t.decimal(session.percent)}%",
  session.mySlots.takeIf { it.isNotEmpty() }?.joinToString(", "),
).joinToString(" · ")

/**
 * The top card's line under the heading without a session's summary: nothing while one is shown (its summary says
 * it) or without any session, else *Pick one of your sessions*.
 */
fun heroLine(t: Texts, sessions: List<SessionEntry>, shown: String?): String? = when {
  shown != null -> null
  sessions.isEmpty() -> null
  else -> t.frame.pickOneOfYourSessions
}

/** The top card's heading without a switch: the session shown, else what there is to do. */
fun heroHeading(t: Texts, sessions: List<SessionEntry>, shown: String?): String =
  shown ?: if (sessions.isNotEmpty()) t.frame.pickASession else t.frame.noSession

/**
 * The session the panel's button opens: the one shown, if the panel has it (the user manages or supports it; an
 * Administrator: any); `null`: the panel's first page.
 */
fun panelTarget(me: Me, sessions: List<SessionEntry>, selected: String?): String? = selected?.takeIf { id ->
  me.administrator || id in me.manages || sessions.any { it.id == id && it.myRole == SessionRole.SUPPORT }
}

/** The bubble at the panel's button on the sessions' page: the user has no session yet and may create one. */
fun newSessionHint(me: Me, sessions: List<SessionEntry>?): Boolean =
  sessions != null && sessions.none { it.myRole != null } && me.createsSessions

/** A session card's second line: its ID, and when it finished or since when it runs. */
fun sessionPlace(t: Texts, session: SessionEntry, date: (Long) -> String): String = listOfNotNull(
  session.id,
  session.finishedAt?.let { t.sessions.finishedOn(date(it)) } ?: session.createdAt?.let { t.sessions.since(date(it)) },
).joinToString(" · ")

/** A session card's last line: the user's slots and who is online, else how many slots it has. */
fun sessionPeople(t: Texts, session: SessionEntry): String = listOfNotNull(
  session.mySlots.takeIf { it.isNotEmpty() }?.let { t.sessions.yourSlots(it.joinToString(", ")) },
  session.online.takeIf { it > 0 && session.status.running }?.let { t.sessions.online(it) },
).joinToString(" · ").ifEmpty { t.sessions.slots(session.slots) }

/** The colour of a session's state: live, ending soon, paused, ended. */
fun statusColor(status: SessionStatus): String = when (status) {
  SessionStatus.LIVE -> "ok"
  SessionStatus.FINISHING -> "key"
  SessionStatus.PAUSED -> "warn"
  SessionStatus.ENDED -> "muted"
}

/** How many session cards stand in a row [width] wide: cards of 360 at least, 16 apart, one to three. */
fun pickerColumns(width: Double): Int = ((width + 16) / (360 + 16)).toInt().coerceIn(1, 3)

/**
 * The browser's time zone ([browser]) to tell the account, which has [account]: only a real name that isn't the
 * account's already; `null`: nothing to tell.
 */
fun timeZoneToTell(browser: String?, account: String?): String? =
  browser?.takeIf { it.isNotBlank() && it.length <= TimeZoneRequest.MAX_LENGTH && it != account }

/** What's wrong with the [name] typed, the account's being [current]; `null`: nothing, or it is unchanged. */
fun nameProblem(t: Texts, name: String, current: String): String? =
  if (name == current) null else UserNames.problem(name.trim())?.let { t.problems.text(it) }

/** The name typed can be saved: changed, and nothing wrong with it. */
fun nameReady(name: String, current: String): Boolean = name.trim() != current && UserNames.problem(name.trim()) == null

/** A new address typed can be sent: it looks like one. */
fun emailReady(email: String): Boolean = EmailAddresses.valid(EmailAddresses.normalize(email))

/** A two-factor secret as typed in by hand: in groups of four. */
fun secretGroups(secret: String): String = secret.chunked(4).joinToString(" ")

/** The line under the deletion's choice: never, not while a session runs, or when. */
fun deletionLine(t: Texts, autoDelete: AutoDelete, deletesAt: Long?, date: (Long) -> String): String = when {
  autoDelete == AutoDelete.NEVER -> t.account.staysUntilChanged
  deletesAt == null -> t.account.notWhileRunning
  else -> t.account.deletesOn(date(deletesAt))
}

/**
 * The font's choices with [theme]: the theme's own (value `null`), the original, and each theme's that brings one;
 * each with what it says.
 */
fun fontChoices(t: Texts, theme: Theme): List<Pair<String?, String>> =
  listOf<Pair<String?, String>>(
    null to t.account.fontOfTheme(fontOf(theme)?.family),
    FontChoice.ORIGINAL to t.account.fontOriginal,
  ) + FontChoice.themes.map { it.code to t.account.fontOf(t.account.theme(it), fontOf(it)!!.family) }

/** Whether the choice of where the font shows is offered: a font shows with [theme] for [choice]. */
fun fontScopeOffered(theme: Theme, choice: String?): Boolean = FontChoice.font(theme, choice) != null
