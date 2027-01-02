// The codes the server and the app name things by (as in the API's JSON), and their types

/** A look of the app, in the order they are offered in */
export const THEMES = [
  'randogeddon', 'ocean', 'forest', 'ember', 'contrast', 'midnight', 'sakura', 'terminal', 'sepia', 'nes', 'snes',
  'n64', 'gamecube', 'wii', 'wiiu', 'switch', 'switch2', 'ps1', 'ps2', 'ps3', 'ps4', 'ps5', 'xbox', 'xbox360',
  'xbox-series', 'steamos',
] as const;
export type Theme = (typeof THEMES)[number];

/** How the themes are sorted: Randogeddon's own, then by maker */
export const THEME_GROUPS = ['own', 'nintendo', 'playstation', 'xbox', 'steam'] as const;
export type ThemeGroup = (typeof THEME_GROUPS)[number];

export const THEME_MODES = ['light', 'dark', 'auto'] as const;
export type ThemeMode = (typeof THEME_MODES)[number];

/** Where the font shows: as the font asks for it, for all text, only for headings */
export const FONT_SCOPES = ['auto', 'all', 'headings'] as const;
export type FontScope = (typeof FONT_SCOPES)[number];

export const AUTO_DELETES = ['2w', '4w', '3m', '6m', '1y', 'never'] as const;
export type AutoDelete = (typeof AUTO_DELETES)[number];

export const TIME_OUTS = ['1h', '3h', '6h', '12h', '1d', '2d', '3d', '7d', '14d', '30d'] as const;
export type TimeOut = (typeof TIME_OUTS)[number];

/** How far an account is: invited and not signed up yet, or active */
export const ACCOUNT_STATES = ['invited', 'active'] as const;

/** Where a release's game comes from: part of it, put into its folder by hand, uploaded in the panel */
export const GAME_SOURCES = ['bundled', 'manual', 'uploaded'] as const;

export const SESSION_STATUSES = ['live', 'finishing', 'paused', 'ended'] as const;
export type SessionStatus = (typeof SESSION_STATUSES)[number];

export const SESSION_ROLES = ['player', 'manager', 'support', 'watcher'] as const;
export type SessionRole = (typeof SESSION_ROLES)[number];

export const PLAYER_STATUSES = ['not_started', 'idle', 'locked', 'online', 'complete', 'goal', 'released'] as const;
export type PlayerStatus = (typeof PLAYER_STATUSES)[number];

export const GAME_SERVER_STATUSES = ['no_seed', 'starting', 'running', 'stopped', 'crashed', 'failed', 'idle'] as const;
export type GameServerStatus = (typeof GAME_SERVER_STATUSES)[number];

export const MINECRAFT_STATUSES = ['asleep', 'starting', 'running', 'crashed'] as const;
export type MinecraftStatus = (typeof MINECRAFT_STATUSES)[number];

export const CHEAT_ACTIONS = [
  'item', 'location', 'release', 'collect', 'hint', 'hint_location', 'key_location', 'key_hint', 'unlock',
] as const;
export type CheatAction = (typeof CHEAT_ACTIONS)[number];

export const AVAILABLE_UNKNOWNS = [
  'not_running', 'no_logic', 'logic_starting', 'logic_stopped', 'logic_failed', 'not_yet',
] as const;
export type AvailableUnknown = (typeof AVAILABLE_UNKNOWNS)[number];

export const LOGIC_STATUSES = ['starting', 'running', 'stopped', 'failed'] as const;
export type LogicStatus = (typeof LOGIC_STATUSES)[number];

export const PACK_LOGIC_STATUSES = [
  'RUNNING', 'STARTING', 'NO_POPTRACKER', 'NO_PACK', 'SERVER_NOT_RUNNING', 'BUSY', 'FAILED', 'GATEWAY_UNAVAILABLE',
  'SLOT_LOCKED', 'NO_AUTOTRACKING',
] as const;
export type PackLogicStatus = (typeof PACK_LOGIC_STATUSES)[number];

export const PLANDO_MODULES = ['bosses', 'connections', 'texts', 'items'] as const;
export type PlandoModule = (typeof PLANDO_MODULES)[number];

export const GENERATION_STEPS = ['CHECK', 'GENERATE', 'SET_UP', 'START'] as const;
export type GenerationStep = (typeof GENERATION_STEPS)[number];

export const GENERATION_STAGES = [
  'CHECKING', 'WAITING', 'STARTING', 'CREATING', 'ITEMS', 'RULES', 'PLANDO', 'PREFILL', 'FILLING', 'BALANCING',
  'PREOUTPUT', 'OUTPUT', 'PLAYTHROUGH', 'ARCHIVE', 'DONE', 'SAVING', 'SERVER',
] as const;
export type GenerationStage = (typeof GENERATION_STAGES)[number];

export const BLOCKED_STATES = ['CHECKED', 'REACHABLE', 'BLOCKED', 'UNKNOWN'] as const;
export type BlockedState = (typeof BLOCKED_STATES)[number];

export const BLOCKED_WAYS = ['ANY', 'ALL', 'UNCLEAR', 'NEVER'] as const;
export type BlockedBy = (typeof BLOCKED_WAYS)[number];

export const BLOCKED_NOTES = ['DEPTH', 'LOOP', 'NO_LOGIC', 'SKIPPED', 'TIME'] as const;
export type BlockedNote = (typeof BLOCKED_NOTES)[number];

export const PROBLEMS = [
  'NOT_POSSIBLE', 'NOT_LOGGED_IN', 'NOT_PART', 'ONLY_ADMINISTRATORS', 'ONLY_ROLES', 'NEEDS_TWO_FACTOR',
  'ADMINISTRATOR_USE_SSO', 'ADMINISTRATOR_PASSWORD', 'GATEWAY_ANSWERED', 'GATEWAY_REFUSED', 'GATEWAY_UNREACHABLE',
  'OUTPUT', 'OTHER_SITE', 'WRONG_LOGIN', 'WRONG_CODE', 'CODE_MISMATCH', 'LOGIN_EXPIRED', 'LINK_GONE', 'TWO_FACTOR_ON',
  'SET_UP_FIRST', 'ADMINISTRATORS_NEED_TWO_FACTOR', 'NO_SSO', 'WRONG_TOKEN', 'NO_SUBJECT', 'SSO_EXPIRED', 'SSO_FAILED',
  'SSO_LINKED_ELSEWHERE', 'SSO_NOT_ADMINISTRATOR', 'SSO_CANCELLED', 'SSO_NOT_HERE', 'SSO_UNREACHABLE',
  'NAME_OR_ADDRESS', 'ADDRESS_INVITED', 'ADDRESS_OF', 'ADDRESS_HAS_ACCOUNT', 'NO_ADDRESS', 'ADDRESS_OTHER_ACCOUNT',
  'ADDRESS_OTHER_ACCOUNT_NOW', 'INVITATION_UNKNOWN', 'INVITATION_USED', 'INVITATION_EXPIRED', 'SIGNED_UP_ALREADY',
  'LINK_DOESNT_WORK', 'NAME_TAKEN', 'ACCOUNT_GONE', 'WRONG_PASSWORD', 'SAME_ADDRESS', 'MAIL_FAILED',
  'INVITATION_FAILED', 'CONFIRMATION_GONE', 'DELETED_WITH_SSO', 'NO_ACCOUNT', 'SIGNED_UP', 'NOT_AN_ADDRESS',
  'NAME_TOO_SHORT', 'NAME_TOO_LONG', 'NAME_CHARACTERS', 'NAME_RESERVED', 'NAME_UNWANTED', 'PASSWORD_TOO_SHORT',
  'PASSWORD_TOO_LONG', 'MANAGED_BY_SSO', 'BRIDGE_KEY_GONE', 'TOO_MANY_MAILS', 'TOO_MANY_ATTEMPTS', 'REQUEST_TOO_LARGE',
  'TOO_MANY_KEYS', 'TOO_MANY_SEARCHES', 'QUERY_LENGTH', 'TOO_FAST', 'PASSWORD_HAS_NAME', 'PASSWORD_TOO_SIMPLE',
  'ID_TOO_SHORT', 'ID_TOO_LONG', 'ID_LETTER_FIRST', 'ID_CHARACTERS', 'ID_TRAILING_DASH', 'ID_DOUBLE_DASH',
  'ID_RESERVED', 'ID_UNWANTED', 'ID_TAKEN', 'NO_SESSION', 'ONLY_ADMINISTRATORS_CREATE', 'SESSION_LIMIT',
  'SERVERS_IN_USE', 'NO_SLOTS', 'NOT_IN_YAMLS', 'NO_SUCH_USERS', 'NO_RELEASE', 'RELEASE_UNSUPPORTED', 'ONE_OPEN',
  'RANDOM_TWO_SLOTS', 'RANDOM_MAX_OPEN', 'MIXED_RANGE', 'GENERATION_FAILED', 'GENERATION_SUSPECTS', 'SESSION_FINISHED',
  'NO_CHEAT_HINTS', 'NO_SLOT', 'SLOT_ALL_CHECKED', 'NOT_AN_ITEM', 'NOT_A_LOCATION', 'NO_UNHINTED_COPY',
  'ALREADY_HINTED', 'SERVER_NOT_RUNNING', 'ALREADY_FINISHED', 'NOT_FINISHED', 'COMPLETED_NO_REOPEN',
  'TOO_OLD_TO_REOPEN', 'PLAYERS_WITH_SLOTS', 'ADMINISTRATOR_EVERYWHERE', 'WHOM', 'HAS_PART', 'NO_PART', 'KEEP_MANAGER',
  'OWN_MANAGER', 'SLOT_WITHOUT_PLAYER', 'NOT_WATCHING', 'NOT_A_WATCHER', 'NO_FILE', 'SUPPORT_CANT', 'SESSIONS_PER_USER',
  'APWORLD_TOO_LARGE', 'REOPEN_TO_START', 'EMPTY_COMMAND', 'COMMAND_CONTROL', 'SPOILER_LATER', 'NO_SPOILER',
  'SHARE_LINK_GONE', 'CREATING_ALREADY', 'ONLY_ADMINISTRATORS_REOPEN', 'CREATOR_AT_LIMIT', 'NO_SUCH_FONT',
  'GAME_SERVERS', 'GENERATION_TOO_LONG', 'IDLE_MINUTES', 'MINECRAFT_IDLE_MINUTES', 'WATCH_STREAMS',
  'CANCEL_TOO_LATE', 'PLAYTHROUGH_NOT_YET', 'ONLY_ADMINISTRATORS_SEED', 'SEED_TOO_LARGE', 'SEED_GONE', 'SEED_IN_USE',
  'NO_SUCH_TIME_ZONE',
  'GENERATION_LOCK_FILLERS', 'GENERATION_ALL_LOCKED', 'LOGIC_NOT_RUNNING', 'LOGIC_NO_ANSWER', 'BLOCKED_FULL_BUSY',
  'BLOCKED_FULL_STOPPED',
  'CHEAT_PICKS_ACTION', 'TOO_MANY_PICKS', 'CHEAT_COPIES', 'SYNC_LOCK_ALONE', 'KEYS_RANGE', 'ACCOUNT_TIMED_OUT',
  'ACCOUNT_SUSPENDED', 'NOT_YOUR_OWN', 'ADMINISTRATOR_ELSEWHERE', 'NOT_SIGNED_UP_YET', 'NOT_KEPT_OUT',
  'REASON_TOO_LONG', 'YAML_FILE', 'YAML_EMPTY', 'YAML_NOT_PLAYER', 'YAML_NO_NAME', 'YAML_NAME_CHARACTERS',
  'YAML_NO_GAME', 'YAML_WORLD_LOCKS', 'YAML_DUPLICATE', 'NO_APWORLD', 'GAME_NEEDS_FILE', 'TOO_MANY_YAMLS',
  'TOO_MANY_SLOTS', 'YAML_NAME_TOO_LONG', 'YAML_NAME_PLACEHOLDER', 'YAML_LOCKS_SLOT', 'TRACKER_PACK_TOO_LARGE',
  'NO_TRACKER_PACK',
  'GAME_ICON_TOO_LARGE', 'NO_GAME_ICON', 'GAME_ICONS_FAILED',
  'NO_GAME', 'NO_GAME_APWORLD', 'GAME_LINKS',
  'AVATARS_OFF', 'AVATARS_BLOCKED', 'TOO_MANY_AVATARS', 'AVATAR_TOO_LARGE', 'AVATAR_UNREADABLE', 'AVATAR_SIZE',
  'AVATAR_REFUSED', 'AVATAR_CHECK_FAILED', 'NO_AVATAR',
  'DRAFT_GENERATING', 'DRAFT_CHANGED', 'DRAFT_READY', 'DRAFT_NO_SLOTS', 'DRAFT_NOT_READY', 'DRAFT_SLOTS_EACH',
  'DRAFT_SLOTS_EACH_RANGE', 'DRAFT_SLOT_NAME', 'DRAFT_ONE_SLOT', 'TOO_MANY_DRAFTS', 'DRAFT_NOT_CONFIRMED',
  'OWN_HINTS_RACE', 'NO_OWN_HINTS', 'OWN_HINTS_USED', 'OWN_HINTS_CHANGED', 'OWN_HINTS_UNKNOWN',
] as const;
export type Problem = (typeof PROBLEMS)[number];
