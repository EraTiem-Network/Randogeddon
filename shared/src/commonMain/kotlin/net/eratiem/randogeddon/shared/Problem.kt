package net.eratiem.randogeddon.shared

import kotlinx.serialization.Serializable

/**
 * Why the server refused something, as a code: the web app words it in the viewer's language
 * (`Texts.problems`), the server in the request's for [ApiError.message]. Its values (a name, an address, a number)
 * travel in [ApiError.args] by the names the texts use.
 */
@Serializable
enum class Problem {
  // In general
  NOT_POSSIBLE, NOT_LOGGED_IN, NOT_PART, ONLY_ADMINISTRATORS, ONLY_ROLES, NEEDS_TWO_FACTOR, ADMINISTRATOR_USE_SSO,
  ADMINISTRATOR_PASSWORD, GATEWAY_ANSWERED, GATEWAY_REFUSED, GATEWAY_UNREACHABLE, OUTPUT, OTHER_SITE,

  // Logging in
  WRONG_LOGIN, WRONG_CODE, CODE_MISMATCH, LOGIN_EXPIRED, LINK_GONE, TWO_FACTOR_ON, SET_UP_FIRST, ADMINISTRATORS_NEED_TWO_FACTOR,
  NO_SSO, WRONG_TOKEN, NO_SUBJECT, SSO_EXPIRED, SSO_FAILED, SSO_LINKED_ELSEWHERE, SSO_NOT_ADMINISTRATOR, SSO_CANCELLED,
  SSO_NOT_HERE, SSO_UNREACHABLE,
  // A forgotten password: the first step without a name or address (or with one too long)
  NAME_OR_ADDRESS,

  // Accounts
  ADDRESS_INVITED, ADDRESS_OF, ADDRESS_HAS_ACCOUNT, NO_ADDRESS, ADDRESS_OTHER_ACCOUNT, ADDRESS_OTHER_ACCOUNT_NOW,
  INVITATION_UNKNOWN, INVITATION_USED, INVITATION_EXPIRED, SIGNED_UP_ALREADY, LINK_DOESNT_WORK, NAME_TAKEN, ACCOUNT_GONE,
  WRONG_PASSWORD, SAME_ADDRESS, MAIL_FAILED, INVITATION_FAILED, CONFIRMATION_GONE, DELETED_WITH_SSO, NO_ACCOUNT,
  SIGNED_UP, NOT_AN_ADDRESS, NAME_TOO_SHORT, NAME_TOO_LONG, NAME_CHARACTERS, NAME_RESERVED, NAME_UNWANTED, PASSWORD_TOO_SHORT,
  PASSWORD_TOO_LONG, MANAGED_BY_SSO, BRIDGE_KEY_GONE, TOO_MANY_MAILS, TOO_MANY_ATTEMPTS, REQUEST_TOO_LARGE,
  TOO_MANY_KEYS, TOO_MANY_SEARCHES, QUERY_LENGTH, TOO_FAST,
  // A new password that is obvious (PasswordRules.obvious)
  PASSWORD_HAS_NAME, PASSWORD_TOO_SIMPLE,

  // Sessions
  ID_TOO_SHORT, ID_TOO_LONG, ID_LETTER_FIRST, ID_CHARACTERS, ID_TRAILING_DASH, ID_DOUBLE_DASH, ID_RESERVED, ID_UNWANTED, ID_TAKEN,
  NO_SESSION, ONLY_ADMINISTRATORS_CREATE, SESSION_LIMIT, SERVERS_IN_USE, NO_SLOTS, NOT_IN_YAMLS, NO_SUCH_USERS, NO_RELEASE,
  RELEASE_UNSUPPORTED, ONE_OPEN, RANDOM_TWO_SLOTS, RANDOM_MAX_OPEN, MIXED_RANGE, GENERATION_FAILED, GENERATION_SUSPECTS,
  SESSION_FINISHED, NO_CHEAT_HINTS, NO_SLOT, SLOT_ALL_CHECKED, NOT_AN_ITEM, NOT_A_LOCATION, NO_UNHINTED_COPY, ALREADY_HINTED, SERVER_NOT_RUNNING,
  ALREADY_FINISHED, NOT_FINISHED, COMPLETED_NO_REOPEN, TOO_OLD_TO_REOPEN, PLAYERS_WITH_SLOTS, ADMINISTRATOR_EVERYWHERE,
  WHOM, HAS_PART, NO_PART, KEEP_MANAGER, OWN_MANAGER, SLOT_WITHOUT_PLAYER, NOT_WATCHING, NOT_A_WATCHER, NO_FILE, SUPPORT_CANT, SESSIONS_PER_USER,
  APWORLD_TOO_LARGE, REOPEN_TO_START, EMPTY_COMMAND, COMMAND_CONTROL, SPOILER_LATER, NO_SPOILER, SHARE_LINK_GONE, CREATING_ALREADY,
  ONLY_ADMINISTRATORS_REOPEN, CREATOR_AT_LIMIT, NO_SUCH_FONT, GAME_SERVERS, GENERATION_TOO_LONG, IDLE_MINUTES, WATCH_STREAMS, CANCEL_TOO_LATE, PLAYTHROUGH_NOT_YET,
  ONLY_ADMINISTRATORS_SEED, SEED_TOO_LARGE, SEED_GONE, SEED_IN_USE, NO_SUCH_TIME_ZONE,
  // A generation World Locks refused: too few filler items in the other worlds for its keys, no world left open
  GENERATION_LOCK_FILLERS, GENERATION_ALL_LOCKED,
  // What blocks a check (since 0.24.13): the session's logic doesn't run, or gave no answer
  LOGIC_NOT_RUNNING, LOGIC_NO_ANSWER,
  // A chain resolved fully (since 0.24.18): a full lookup of the session (of another question) is still being worked
  // out; a normal lookup meanwhile likewise
  BLOCKED_FULL_BUSY,
  // A cheat for several items or locations (since 0.24.18): for another action, with too many, an item's copies out of
  // range
  CHEAT_PICKS_ACTION, TOO_MANY_PICKS, CHEAT_COPIES,
  // The locks' form: a SyncLock with a single slot, a number of keys out of range
  SYNC_LOCK_ALONE, KEYS_RANGE,
  // Accounts kept out by an Administrator
  ACCOUNT_TIMED_OUT, ACCOUNT_SUSPENDED, NOT_YOUR_OWN, ADMINISTRATOR_ELSEWHERE, NOT_SIGNED_UP_YET, NOT_KEPT_OUT, REASON_TOO_LONG,

  // A new session's YAMLs
  YAML_FILE, YAML_EMPTY, YAML_NOT_PLAYER, YAML_NO_NAME, YAML_NAME_CHARACTERS, YAML_NO_GAME, YAML_WORLD_LOCKS,
  YAML_DUPLICATE, NO_APWORLD, TOO_MANY_YAMLS, TOO_MANY_SLOTS,
  // A slot's name Archipelago would change: cut to its length, or with a placeholder
  YAML_NAME_TOO_LONG, YAML_NAME_PLACEHOLDER,
  // A slot named like the World Locks slot a session with locks gets
  YAML_LOCKS_SLOT,

  // Tracker packs: an upload too large, a pack (or a slot's map) that isn't there
  TRACKER_PACK_TOO_LARGE, NO_TRACKER_PACK,

  // Game icons: an upload too large, an icon that isn't there
  GAME_ICON_TOO_LARGE, NO_GAME_ICON, GATEWAY_TOO_OLD, GAME_ICONS_FAILED,
}

/**
 * A refusal: its [problem] with the values its words need ([args]), and [detail]: what another program said (the
 * gateway, Generate.py), shown as it is under the words.
 */
data class Refusal(val problem: Problem, val args: Map<String, String> = emptyMap(), val detail: String? = null) {
  companion object {
    /** [problem] with its values by name, e.g. `Refusal.of(Problem.NAME_TAKEN, "name" to name)`. */
    fun of(problem: Problem, vararg args: Pair<String, Any?>, detail: String? = null) =
      Refusal(problem, args.associate { (k, v) -> k to v.toString() }, detail)
  }
}
