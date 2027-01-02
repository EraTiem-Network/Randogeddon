// The server's refusals, worded
import type { Problem } from '../codes.ts';
import { PASSWORD, SESSION_ID, USER_NAME } from '../limits.ts';
import { action, roles, seen, SEEN_ENGLISH, SEEN_GERMAN } from './problem-words.ts';
import { englishCheats, germanCheats } from './cheats.ts';
import { englishPeople, germanPeople } from './people.ts';

/** The server's refusals, worded: every `Problem` with its values (`args`, by name). */
export const englishProblems = {
  /** What the tracker says on the dashboard while it can't follow the game server (`refused`: it was turned away). */
  trackerError(refused: boolean, detail: string): string {
    return refused
      ? `The game server refused the tracker: ${detail}`
      : `The tracker can't reach the game server: ${detail}`;
  },
  text(problem: Problem, args: Record<string, string>): string {
    const a = (key: string): string => args[key] ?? '';
    switch (problem) {
      case 'NOT_POSSIBLE':
        return 'Not possible';
      case 'NOT_LOGGED_IN':
        return 'Not logged in';
      case 'NOT_PART':
        return `${a('name')} is not part of session ${a('id')}`;
      case 'ONLY_ADMINISTRATORS':
        return 'Only Administrators can do this';
      case 'ONLY_ROLES':
        return `Only the session's ${roles(englishPeople, a('roles'), 'or')} can do this`;
      case 'NEEDS_TWO_FACTOR':
        return 'Administrators need two-factor login: set it up under Your account first';
      case 'ADMINISTRATOR_USE_SSO':
        return `Administrators log in with ${a('provider')}: log out and use its button`;
      case 'ADMINISTRATOR_PASSWORD':
        return `Administrators log in with ${a('provider')}`;
      case 'GATEWAY_ANSWERED':
        return `The gateway answered ${a('status')}`;
      case 'GATEWAY_REFUSED':
        return 'The gateway refused it';
      case 'GATEWAY_UNREACHABLE':
        return "The gateway can't be reached";
      case 'OUTPUT':
        return "It didn't work:";
      case 'OTHER_SITE':
        return "Refused: the request came from another site's page";
      case 'WRONG_LOGIN':
        return 'Wrong name or password';
      case 'WRONG_CODE':
        return "That code isn't right";
      case 'CODE_MISMATCH':
        return "That code isn't right: check the authenticator's clock, or scan again";
      case 'LOGIN_EXPIRED':
        return 'The login has expired: log in again';
      case 'LINK_GONE':
        return 'This link no longer works: ask for a new one';
      case 'TWO_FACTOR_ON':
        return 'Two-factor login is on already';
      case 'SET_UP_FIRST':
        return 'Set it up first';
      case 'ADMINISTRATORS_NEED_TWO_FACTOR':
        return 'Administrators need two-factor login';
      case 'NO_SSO':
        return 'No single sign-on here';
      case 'WRONG_TOKEN':
        return 'Wrong token';
      case 'NO_SUBJECT':
        return 'No subject';
      case 'SSO_EXPIRED':
        return 'The login has expired: start it again';
      case 'SSO_FAILED':
        return "The login didn't work: start it again";
      case 'SSO_LINKED_ELSEWHERE':
        return `${a('name')} is linked to another login`;
      case 'SSO_NOT_ADMINISTRATOR':
        return "Only Randogeddon's Administrators log in this way; players log in with their name and password";
      case 'SSO_CANCELLED':
        return 'The login was cancelled';
      case 'SSO_NOT_HERE':
        return "The login didn't start here: start it again";
      case 'SSO_UNREACHABLE':
        return `The login didn't work: ${a('provider')} can't be reached`;
      case 'NAME_OR_ADDRESS':
        return `Type your account's name or e-mail address (at most ${a('max')} characters)`;
      case 'ADDRESS_INVITED':
        return `${a('address')} is invited already (send the link again instead)`;
      case 'ADDRESS_OF':
        return `${a('address')} is the address of ${a('name')}`;
      case 'ADDRESS_HAS_ACCOUNT':
        return 'That address has an account: pick them by name';
      case 'NO_ADDRESS':
        return 'No address';
      case 'ADDRESS_OTHER_ACCOUNT':
        return `${a('address')} belongs to another account`;
      case 'ADDRESS_OTHER_ACCOUNT_NOW':
        return `${a('address')} belongs to another account now`;
      case 'INVITATION_UNKNOWN':
        return "This link doesn't work: it was replaced by a newer one, or never existed";
      case 'INVITATION_USED':
        return 'This link was used already: log in with the name you chose';
      case 'INVITATION_EXPIRED':
        return 'This link has expired: ask an Administrator for a new one';
      case 'SIGNED_UP_ALREADY':
        return 'You signed up already: log in';
      case 'LINK_DOESNT_WORK':
        return "This link doesn't work";
      case 'NAME_TAKEN':
        return `The name ${a('name')} is taken`;
      case 'ACCOUNT_GONE':
        return 'The account is gone';
      case 'WRONG_PASSWORD':
        return 'The current password is wrong';
      case 'SAME_ADDRESS':
        return "That's your address already";
      case 'MAIL_FAILED':
        return `The mail to ${a('address')} couldn't be sent (${a('reason')}); try again`;
      case 'INVITATION_FAILED':
        return `The invitation to ${a('address')} couldn't be sent (${a('reason')}); try again`;
      case 'CONFIRMATION_GONE':
        return 'This link no longer works: ask for a new one in your settings';
      case 'DELETED_WITH_SSO':
        return `Your account is deleted when your ${a('provider')} account is`;
      case 'NO_ACCOUNT':
        return 'No such account';
      case 'SIGNED_UP':
        return `${a('name')} signed up already`;
      case 'NOT_AN_ADDRESS':
        return `Not an e-mail address: ${a('address')}`;
      case 'NAME_TOO_SHORT':
        return `The name needs at least ${USER_NAME.min} characters`;
      case 'NAME_TOO_LONG':
        return `The name can have at most ${USER_NAME.max} characters`;
      case 'NAME_CHARACTERS':
        return 'The name may only contain letters (A–Z, a–z), digits and _';
      case 'NAME_RESERVED':
        return 'That name is reserved';
      case 'NAME_UNWANTED':
        return "That name isn't allowed here: pick another one";
      case 'PASSWORD_TOO_SHORT':
        return `The password needs at least ${PASSWORD.min} characters`;
      case 'PASSWORD_TOO_LONG':
        return `The password can have at most ${PASSWORD.max} characters`;
      case 'PASSWORD_HAS_NAME':
        return 'The password contains your name or e-mail address: choose a longer phrase of unrelated words, ' +
          'or let a password manager make one';
      case 'PASSWORD_TOO_SIMPLE':
        return 'The password is too easy to guess (a repeat, a run of keys, or a common word with digits): ' +
          'choose a longer phrase of unrelated words, or let a password manager make one';
      case 'MANAGED_BY_SSO':
        return `Your ${a('provider')} account holds this: change it there`;
      case 'BRIDGE_KEY_GONE':
        return 'This key has ended or expired: create a new one under Your connection';
      case 'ID_TOO_SHORT':
        return `The session ID needs at least ${SESSION_ID.min} characters`;
      case 'ID_TOO_LONG':
        return `The session ID can have at most ${SESSION_ID.max} characters`;
      case 'ID_LETTER_FIRST':
        return 'The session ID must start with a letter (a–z)';
      case 'ID_CHARACTERS':
        return 'The session ID may only contain a–z, 0–9 and -';
      case 'ID_TRAILING_DASH':
        return 'The session ID must not end with -';
      case 'ID_DOUBLE_DASH':
        return 'The session ID must not contain --';
      case 'ID_RESERVED':
        return `${a('id')} is reserved`;
      case 'ID_UNWANTED':
        return "That session ID isn't allowed here: pick another one";
      case 'ID_TAKEN':
        return `There is a session ${a('id')} already`;
      case 'NO_SESSION':
        return `No session ${a('id')}`;
      case 'ONLY_ADMINISTRATORS_CREATE':
        return 'Only Administrators create sessions here';
      case 'ONLY_ADMINISTRATORS_REOPEN':
        return 'Only Administrators reopen sessions here';
      case 'NO_SUCH_FONT':
        return 'There is no such font';
      case 'NO_SUCH_TIME_ZONE':
        return 'There is no such time zone';
      case 'ACCOUNT_TIMED_OUT':
        return `An Administrator has timed your account out until ${a('until')}.` +
          (a('reason') === '' ? '' : ` Reason: ${a('reason')}`);
      case 'ACCOUNT_SUSPENDED':
        return `An Administrator has suspended your account.${a('reason') === '' ? '' : ` Reason: ${a('reason')}`}`;
      case 'NOT_YOUR_OWN':
        return 'Not your own account';
      case 'ADMINISTRATOR_ELSEWHERE':
        return `${a('name')} is an Administrator: their account is managed where they log in`;
      case 'NOT_SIGNED_UP_YET':
        return `${a('name')} hasn't signed up yet: an invitation can only be deleted`;
      case 'NOT_KEPT_OUT':
        return `${a('name')} isn't timed out or suspended`;
      case 'REASON_TOO_LONG':
        return `The reason: at most ${a('max')} characters`;
      case 'CREATOR_AT_LIMIT':
        return `${a('name')} created this session and already has ${a('running')} running (limit ${a('limit')}); ` +
          'an Administrator can reopen it';
      case 'SESSION_LIMIT':
        return `You already have ${a('running')} running sessions of your own (limit ${a('limit')}): finish one first`;
      case 'SERVERS_IN_USE':
        return `All ${a('capacity')} game servers are in use; finish or stop a session first`;
      case 'NO_SLOTS':
        return 'No slots: upload the player YAMLs';
      case 'NOT_IN_YAMLS':
        return `Not in the YAMLs: ${a('names')}`;
      case 'NO_SUCH_USERS':
        return `No such users: ${a('ids')}`;
      case 'NO_RELEASE':
        return 'The gateway has no Archipelago release';
      case 'RELEASE_UNSUPPORTED':
        return `Archipelago ${a('version')} isn't supported here (${a('versions')})`;
      case 'ONE_OPEN':
        return 'At least one slot has to start open';
      case 'RANDOM_TWO_SLOTS':
        return 'Random locks need at least 2 slots';
      case 'RANDOM_MAX_OPEN':
        return `With ${a('slots')} slots, at most ${a('max')} can start open for random locks`;
      case 'MIXED_RANGE':
        return `With ${a('sure')} slots open for sure and ${a('chance')} left to chance, between ${a('least')} ` +
          `and ${a('most')} can start open`;
      case 'SYNC_LOCK_ALONE':
        return `SyncLock ${a('n')} has only one slot: a SyncLock needs at least two, or none`;
      case 'KEYS_RANGE':
        return `${a('least')} to ${a('most')} keys isn't possible: between 1 and ${a('max')}, the least not ` +
          'above the most';
      case 'GENERATION_FAILED':
        return "Generation failed. Perhaps a game isn't supported by this Archipelago release, or a YAML has an " +
          "option it doesn't know. Generate.py said:";
      case 'GENERATION_SUSPECTS':
        return `Generation failed, possibly because of:\n${a('suspects')}\n\nGenerate.py said:`;
      case 'GENERATION_LOCK_FILLERS':
        return "Generation failed: the other worlds have too few filler items for the keys. Each locked world's " +
          'key takes the place of one filler item of another world. Lock fewer worlds, or add worlds with ' +
          'more filler items. Generate.py said:';
      case 'GENERATION_ALL_LOCKED':
        return 'Generation failed: no world would start open. At least one world has to start open, where the ' +
          'first keys can be found. Generate.py said:';
      case 'SESSION_FINISHED':
        return 'The session is finished';
      case 'OWN_HINTS_RACE':
        return "In race mode there is no spoiler log, so players can't pick hints: choose another kind of hints";
      case 'NO_OWN_HINTS':
        return "Players don't pick their own hints in this session";
      case 'OWN_HINTS_USED':
        return `You have ${a('max')} open hints already: one is free again once its item is found`;
      case 'OWN_HINTS_CHANGED':
        return `${a('slot')} was unlocked or locked meanwhile: look at it again`;
      case 'OWN_HINTS_UNKNOWN':
        return `It isn't known yet where ${a('slot')}'s items are: try again once the game server has been running`;
      case 'NO_CHEAT_HINTS':
        return "This session doesn't allow cheat hints";
      case 'NO_SLOT':
        return `No slot ${a('slot')}`;
      case 'SLOT_ALL_CHECKED':
        return `${a('slot')} has checked every location already`;
      case 'NOT_AN_ITEM':
        return `${a('value')} isn't one of ${a('slot')}'s items`;
      case 'NOT_A_LOCATION':
        return `${a('value')} isn't one of ${a('slot')}'s open locations`;
      case 'NO_UNHINTED_COPY':
        return `Every ${a('value')} of ${a('slot')} is checked or hinted already`;
      case 'ALREADY_HINTED':
        return `${a('value')} in ${a('slot')} is hinted already`;
      case 'SERVER_NOT_RUNNING':
        return "The game server isn't running";
      case 'LOGIC_NOT_RUNNING':
        return "The session's logic isn't running: it runs while the game server is awake";
      case 'LOGIC_NO_ANSWER':
        return "The session's logic gave no answer for this check: its slot's world may not fit the seed, or " +
          'the logic stopped meanwhile';
      case 'BLOCKED_FULL_BUSY':
        return 'A full lookup of this session is still being worked out: try again when it is done';
      case 'BLOCKED_FULL_STOPPED':
        return 'Someone stopped this lookup';
      case 'CHEAT_PICKS_ACTION':
        return `Several at once only for items and locations, not: ${action(englishCheats, a('action'))}`;
      case 'TOO_MANY_PICKS':
        return `At most ${a('max')} items or locations in one cheat`;
      case 'CHEAT_COPIES':
        return `${a('value')}: between 1 and ${a('max')} copies at once`;
      case 'ALREADY_FINISHED':
        return `${a('id')} is finished already`;
      case 'NOT_FINISHED':
        return `${a('id')} isn't finished`;
      case 'COMPLETED_NO_REOPEN':
        return `${a('id')} was completed (100 %); a completed session can't be reopened`;
      case 'TOO_OLD_TO_REOPEN':
        return `${a('id')} finished more than ${a('days')} days ago`;
      case 'PLAYERS_WITH_SLOTS':
        return 'Players are set through the slots';
      case 'ADMINISTRATOR_EVERYWHERE':
        return `${a('name')} is an Administrator and reaches every session`;
      case 'WHOM':
        return 'Pick an account or enter an e-mail address';
      case 'HAS_PART':
        return `${a('name')} already has a role in ${a('id')}`;
      case 'NO_PART':
        return 'They have no role to remove';
      case 'KEEP_MANAGER':
        return 'A session keeps at least one Session-Manager: make someone else Session-Manager first';
      case 'SLOT_WITHOUT_PLAYER':
        return `Every slot needs a player or must be hosted: ${a('slots')}`;
      case 'OWN_MANAGER':
        return "You can't remove your own Session-Manager role: another Session-Manager or an Administrator can";
      case 'NOT_WATCHING':
        return "They aren't watching";
      case 'NOT_A_WATCHER':
        return `${a('name')} isn't a watcher`;
      case 'NO_FILE':
        return 'No such file';
      case 'SUPPORT_CANT':
        return `Support can give items, check locations and give hints, but not: ${action(englishCheats, a('action'))}`;
      case 'SESSIONS_PER_USER':
        return `Sessions per user: 0 to ${a('max')}`;
      case 'GAME_SERVERS':
        return `Game servers at once: none (no limit) or 1 to ${a('max')}`;
      case 'IDLE_MINUTES':
        return `Sleep after: 0 (never) to ${a('max')} minutes`;
      case 'MINECRAFT_IDLE_MINUTES':
        return `Minecraft sleeps after: 0 (never) to ${a('max')} minutes`;
      case 'WATCH_STREAMS':
        return `Share-link streams per address: none (no limit) or 1 to ${a('max')}`;
      case 'CANCEL_TOO_LATE':
        return 'Too late to cancel: the seed is there and the session is being set up';
      case 'PLAYTHROUGH_NOT_YET':
        return "The spoiler log's playthrough is still being worked out: a hint can name the next copy in it " +
          'once it is done';
      case 'ONLY_ADMINISTRATORS_SEED':
        return 'Only Administrators make a session from a seed generated elsewhere';
      case 'SEED_TOO_LARGE':
        return 'Larger than 64 MB';
      case 'SEED_GONE':
        return "The uploaded seed isn't kept any more: choose its file again";
      case 'SEED_IN_USE':
        return 'This seed has a session already';
      case 'GENERATION_TOO_LONG':
        return `Generating took longer than ${a('minutes')} minutes and was stopped (a big multiworld fills on ` +
          'one core): try again with fewer slots, or ask an Administrator for more time ' +
          '(GENERATION_MINUTES).';
      case 'APWORLD_TOO_LARGE':
        return 'Larger than 64 MB';
      case 'TRACKER_PACK_TOO_LARGE':
        return 'Larger than 96 MB';
      case 'NO_TRACKER_PACK':
        return 'No tracker pack for this';
      case 'GAME_ICON_TOO_LARGE':
        return 'Larger than 4 MB';
      case 'NO_GAME':
        return 'This server has no such game';
      case 'NO_GAME_APWORLD':
        return 'This game has no APWorld of its own: Archipelago brings it';
      case 'GAME_LINKS':
        return `At most ${args.max} links, each with a title and a web address (https://…)`;
      case 'NO_GAME_ICON':
        return 'No icon for this game';
      case 'GAME_ICONS_FAILED':
        return "The game icons failed: see the tracker's log";
      case 'AVATARS_OFF':
        return "Avatars can't be uploaded here";
      case 'AVATARS_BLOCKED':
        return 'An Administrator has switched avatars off for your account';
      case 'TOO_MANY_AVATARS':
        return 'Too many avatars in a short time: try again later';
      case 'AVATAR_TOO_LARGE':
        return `Larger than ${a('max')} MB`;
      case 'AVATAR_UNREADABLE':
        return "This picture can't be read: take a PNG, JPEG or WebP";
      case 'AVATAR_SIZE':
        return `A square picture of ${a('min')} to ${a('max')} pixels is needed`;
      case 'AVATAR_REFUSED':
        return `This picture can't be your avatar${seen(SEEN_ENGLISH, a('reasons'))}. Please choose another one`;
      case 'AVATAR_CHECK_FAILED':
        return "The picture can't be checked right now: try again later";
      case 'NO_AVATAR':
        return 'No such avatar';
      case 'CREATING_ALREADY':
        return 'You are creating a session already: wait until it is generated, or cancel it';
      case 'DRAFT_GENERATING':
        return `${a('id')} is being generated: nothing can be changed right now`;
      case 'DRAFT_CHANGED':
        return 'Someone changed this meanwhile: look at it again';
      case 'DRAFT_READY':
        return 'Your slots are locked in: unlock them to change something';
      case 'DRAFT_NO_SLOTS':
        return 'There is no slot yet: add one first';
      case 'DRAFT_NOT_READY':
        return `Not locked in yet: ${a('names')}`;
      case 'DRAFT_NOT_CONFIRMED':
        return `Hasn't agreed to take part yet: ${a('names')}`;
      case 'DRAFT_SLOTS_EACH':
        return `Each player can add up to ${a('max')} slots here`;
      case 'DRAFT_SLOTS_EACH_RANGE':
        return `Each player can have 1 to ${a('max')} slots`;
      case 'DRAFT_SLOT_NAME':
        return `There is a slot called ${a('name')} already`;
      case 'DRAFT_ONE_SLOT':
        return `${a('file')} has ${a('n')} slots: add a YAML for each`;
      case 'TOO_MANY_DRAFTS':
        return `You have started ${a('max')} sessions that are still being put together: finish or delete one first`;
      case 'TOO_MANY_YAMLS':
        return `At most ${a('max')} YAML files for one session`;
      case 'TOO_MANY_SLOTS':
        return `At most ${a('max')} slots in one session`;
      case 'TOO_MANY_MAILS':
        return 'Too many mails in a short time: try again later';
      case 'TOO_MANY_ATTEMPTS':
        return 'Too many wrong attempts for this account: wait a few minutes';
      case 'REQUEST_TOO_LARGE':
        return `The request is too large (at most ${a('max')})`;
      case 'TOO_MANY_KEYS':
        return `At most ${a('max')} bridge keys at once: end one you no longer use (Your account)`;
      case 'REOPEN_TO_START':
        return 'The session is finished; reopen it to start the game server';
      case 'EMPTY_COMMAND':
        return 'Empty command';
      case 'COMMAND_CONTROL':
        return 'A command is one line, without control characters';
      case 'SPOILER_LATER':
        return 'The spoiler log is shown once the session is finished';
      case 'NO_SPOILER':
        return `No spoiler log for ${a('id')}`;
      case 'SHARE_LINK_GONE':
        return 'This link no longer works';
      case 'TOO_MANY_SEARCHES':
        return 'Searching too fast: wait a moment';
      case 'TOO_FAST':
        return 'Too many requests in a short time: wait a moment';
      case 'QUERY_LENGTH':
        return `Search for ${a('min')} to ${a('max')} characters`;
      case 'YAML_FILE':
        return `${a('file')}: not a .yaml or .yml file`;
      case 'YAML_EMPTY':
        return `${a('file')}: empty`;
      case 'YAML_NOT_PLAYER':
        return `${a('file')}: not a player YAML`;
      case 'YAML_NO_NAME':
        return `${a('file')}: no name`;
      case 'YAML_NAME_CHARACTERS':
        return `${a('file')}: a slot's name can't be . or .., nor have line breaks or control characters`;
      case 'YAML_NO_GAME':
        return `${a('file')}: no game for ${a('name')}`;
      case 'YAML_WORLD_LOCKS':
        return `${a('file')}: ${a('name')} is or could become a World Locks or Lockageddon slot (its game, or a ` +
          'trigger of it, names one of them); tick "starts locked" instead';
      case 'YAML_DUPLICATE':
        return `${a('n')} slots are called ${a('name')} (${a('files')}); names must be unique`;
      case 'NO_APWORLD':
        return `No APWorld for ${a('game')} in Archipelago ${a('version')}: upload it under APWorlds`;
      case 'GAME_NEEDS_FILE':
        return `${a('game')} can't be generated here: Archipelago needs the file "${a('file')}", which the ` +
          'server lacks';
      case 'YAML_NAME_TOO_LONG':
        return `${a('file')}: the name ${a('name')} is longer than ${a('max')} characters; Archipelago would ` +
          'cut it, and the slot would no longer be found by its name. Shorten it';
      case 'YAML_NAME_PLACEHOLDER':
        return `${a('file')}: the name ${a('name')} has a brace, %%, %player% or %number%; Archipelago reads ` +
          'braces as placeholders (such as {player} or {number}) and fails on a lone one, and fills in the ' +
          'others, so the slot would no longer be found by its name. Write the name out in full without ' +
          'them';
      case 'YAML_LOCKS_SLOT':
        return `${a('file')}: the name ${a('name')} is the locks' slot's: a session with locks has a ` +
          "Lockageddon slot (World Locks' was Locks), and Archipelago takes each name once (whatever its " +
          'case). Rename the slot';
    }
  },
};

export type ProblemTexts = typeof englishProblems;

export const germanProblems: ProblemTexts = {
  trackerError(refused: boolean, detail: string): string {
    return refused
      ? `Der Spielserver hat den Tracker abgewiesen: ${detail}`
      : `Der Tracker erreicht den Spielserver nicht: ${detail}`;
  },
  text(problem: Problem, args: Record<string, string>): string {
    const a = (key: string): string => args[key] ?? '';
    switch (problem) {
      case 'NOT_POSSIBLE':
        return 'Nicht möglich';
      case 'NOT_LOGGED_IN':
        return 'Nicht angemeldet';
      case 'NOT_PART':
        return `${a('name')} ist nicht in Session ${a('id')} dabei`;
      case 'ONLY_ADMINISTRATORS':
        return 'Das können nur Administratoren';
      case 'ONLY_ROLES':
        return `Das können nur ${roles(germanPeople, a('roles'), 'oder')} der Session`;
      case 'NEEDS_TWO_FACTOR':
        return 'Administratoren brauchen die Zwei-Faktor-Anmeldung: Richte sie zuerst unter Dein Konto ein';
      case 'ADMINISTRATOR_USE_SSO':
        return `Administratoren melden sich mit ${a('provider')} an: Melde dich ab und nutze dessen Knopf`;
      case 'ADMINISTRATOR_PASSWORD':
        return `Administratoren melden sich mit ${a('provider')} an`;
      case 'GATEWAY_ANSWERED':
        return `Das Gateway antwortete ${a('status')}`;
      case 'GATEWAY_REFUSED':
        return 'Das Gateway hat es abgelehnt';
      case 'GATEWAY_UNREACHABLE':
        return 'Das Gateway ist nicht erreichbar';
      case 'OUTPUT':
        return 'Das hat nicht geklappt:';
      case 'OTHER_SITE':
        return 'Abgelehnt: Die Anfrage kam von der Seite einer anderen Website';
      case 'WRONG_LOGIN':
        return 'Falscher Name oder falsches Passwort';
      case 'WRONG_CODE':
        return 'Dieser Code stimmt nicht';
      case 'CODE_MISMATCH':
        return 'Dieser Code stimmt nicht: Prüfe die Uhr des Authenticators oder scanne erneut';
      case 'LOGIN_EXPIRED':
        return 'Die Anmeldung ist abgelaufen: Melde dich erneut an';
      case 'LINK_GONE':
        return 'Dieser Link funktioniert nicht mehr: Frag nach einem neuen';
      case 'TWO_FACTOR_ON':
        return 'Die Zwei-Faktor-Anmeldung ist schon an';
      case 'SET_UP_FIRST':
        return 'Richte sie zuerst ein';
      case 'ADMINISTRATORS_NEED_TWO_FACTOR':
        return 'Administratoren brauchen die Zwei-Faktor-Anmeldung';
      case 'NO_SSO':
        return 'Hier gibt es kein Single Sign-on';
      case 'WRONG_TOKEN':
        return 'Falscher Token';
      case 'NO_SUBJECT':
        return 'Kein Subject';
      case 'SSO_EXPIRED':
        return 'Die Anmeldung ist abgelaufen: Starte sie erneut';
      case 'SSO_FAILED':
        return 'Die Anmeldung hat nicht geklappt: Starte sie erneut';
      case 'SSO_LINKED_ELSEWHERE':
        return `${a('name')} ist mit einer anderen Anmeldung verknüpft`;
      case 'SSO_NOT_ADMINISTRATOR':
        return 'So melden sich nur die Administratoren von Randogeddon an; Spieler melden sich mit Name und ' +
          'Passwort an';
      case 'SSO_CANCELLED':
        return 'Die Anmeldung wurde abgebrochen';
      case 'SSO_NOT_HERE':
        return 'Die Anmeldung wurde nicht hier gestartet: Starte sie erneut';
      case 'SSO_UNREACHABLE':
        return `Die Anmeldung hat nicht geklappt: ${a('provider')} ist nicht erreichbar`;
      case 'NAME_OR_ADDRESS':
        return `Gib den Namen oder die E-Mail-Adresse deines Kontos ein (höchstens ${a('max')} Zeichen)`;
      case 'ADDRESS_INVITED':
        return `${a('address')} ist schon eingeladen (sende stattdessen den Link erneut)`;
      case 'ADDRESS_OF':
        return `${a('address')} ist die Adresse von ${a('name')}`;
      case 'ADDRESS_HAS_ACCOUNT':
        return 'Zu dieser Adresse gibt es ein Konto: Wähle die Person über den Namen';
      case 'NO_ADDRESS':
        return 'Keine Adresse';
      case 'ADDRESS_OTHER_ACCOUNT':
        return `${a('address')} gehört zu einem anderen Konto`;
      case 'ADDRESS_OTHER_ACCOUNT_NOW':
        return `${a('address')} gehört inzwischen zu einem anderen Konto`;
      case 'INVITATION_UNKNOWN':
        return 'Dieser Link funktioniert nicht: Er wurde durch einen neueren ersetzt oder gab es nie';
      case 'INVITATION_USED':
        return 'Dieser Link wurde schon benutzt: Melde dich mit dem gewählten Namen an';
      case 'INVITATION_EXPIRED':
        return 'Dieser Link ist abgelaufen: Frag einen Administrator nach einem neuen';
      case 'SIGNED_UP_ALREADY':
        return 'Du bist schon registriert: Melde dich an';
      case 'LINK_DOESNT_WORK':
        return 'Dieser Link funktioniert nicht';
      case 'NAME_TAKEN':
        return `Der Name ${a('name')} ist vergeben`;
      case 'ACCOUNT_GONE':
        return 'Das Konto gibt es nicht mehr';
      case 'WRONG_PASSWORD':
        return 'Das aktuelle Passwort ist falsch';
      case 'SAME_ADDRESS':
        return 'Das ist schon deine Adresse';
      case 'MAIL_FAILED':
        return `Die Mail an ${a('address')} konnte nicht gesendet werden (${a('reason')}); versuch es erneut`;
      case 'INVITATION_FAILED':
        return `Die Einladung an ${a('address')} konnte nicht gesendet werden (${a('reason')}); versuch es erneut`;
      case 'CONFIRMATION_GONE':
        return 'Dieser Link funktioniert nicht mehr: Frag in deinen Einstellungen nach einem neuen';
      case 'DELETED_WITH_SSO':
        return `Dein Konto wird gelöscht, wenn dein ${a('provider')}-Konto gelöscht wird`;
      case 'NO_ACCOUNT':
        return 'Dieses Konto gibt es nicht';
      case 'SIGNED_UP':
        return `${a('name')} ist schon registriert`;
      case 'NOT_AN_ADDRESS':
        return `Keine E-Mail-Adresse: ${a('address')}`;
      case 'NAME_TOO_SHORT':
        return `Der Name braucht mindestens ${USER_NAME.min} Zeichen`;
      case 'NAME_TOO_LONG':
        return `Der Name darf höchstens ${USER_NAME.max} Zeichen haben`;
      case 'NAME_CHARACTERS':
        return 'Der Name darf nur Buchstaben (A–Z, a–z), Ziffern und _ enthalten';
      case 'NAME_RESERVED':
        return 'Dieser Name ist reserviert';
      case 'NAME_UNWANTED':
        return 'Dieser Name ist hier nicht erlaubt: Wähle einen anderen';
      case 'PASSWORD_TOO_SHORT':
        return `Das Passwort braucht mindestens ${PASSWORD.min} Zeichen`;
      case 'PASSWORD_TOO_LONG':
        return `Das Passwort darf höchstens ${PASSWORD.max} Zeichen haben`;
      case 'PASSWORD_HAS_NAME':
        return 'Das Passwort enthält deinen Namen oder deine E-Mail-Adresse: Wähle einen längeren Satz aus ' +
          'Wörtern, die nichts miteinander zu tun haben, oder lass einen Passwort-Manager eins erzeugen';
      case 'PASSWORD_TOO_SIMPLE':
        return 'Das Passwort ist zu leicht zu erraten (eine Wiederholung, eine Tastenfolge oder ein gängiges ' +
          'Wort mit Ziffern): Wähle einen längeren Satz aus Wörtern, die nichts miteinander zu tun haben, ' +
          'oder lass einen Passwort-Manager eins erzeugen';
      case 'MANAGED_BY_SSO':
        return `Das verwaltet dein ${a('provider')}-Konto: Ändere es dort`;
      case 'BRIDGE_KEY_GONE':
        return 'Dieser Schlüssel ist beendet oder abgelaufen: Erstelle unter Deine Verbindung einen neuen';
      case 'ID_TOO_SHORT':
        return `Die Session-ID braucht mindestens ${SESSION_ID.min} Zeichen`;
      case 'ID_TOO_LONG':
        return `Die Session-ID darf höchstens ${SESSION_ID.max} Zeichen haben`;
      case 'ID_LETTER_FIRST':
        return 'Die Session-ID muss mit einem Buchstaben (a–z) beginnen';
      case 'ID_CHARACTERS':
        return 'Die Session-ID darf nur a–z, 0–9 und - enthalten';
      case 'ID_TRAILING_DASH':
        return 'Die Session-ID darf nicht mit - enden';
      case 'ID_DOUBLE_DASH':
        return 'Die Session-ID darf kein -- enthalten';
      case 'ID_RESERVED':
        return `${a('id')} ist reserviert`;
      case 'ID_UNWANTED':
        return 'Diese Session-ID ist hier nicht erlaubt: Wähle eine andere';
      case 'ID_TAKEN':
        return `Es gibt schon eine Session ${a('id')}`;
      case 'NO_SESSION':
        return `Keine Session ${a('id')}`;
      case 'ONLY_ADMINISTRATORS_CREATE':
        return 'Hier erstellen nur Administratoren Sessions';
      case 'ONLY_ADMINISTRATORS_REOPEN':
        return 'Hier öffnen nur Administratoren Sessions wieder';
      case 'NO_SUCH_FONT':
        return 'Diese Schrift gibt es nicht';
      case 'NO_SUCH_TIME_ZONE':
        return 'Diese Zeitzone gibt es nicht';
      case 'ACCOUNT_TIMED_OUT':
        return `Ein Administrator hat dein Konto bis ${a('until')} gesperrt.` +
          (a('reason') === '' ? '' : ` Grund: ${a('reason')}`);
      case 'ACCOUNT_SUSPENDED':
        return `Ein Administrator hat dein Konto gesperrt.${a('reason') === '' ? '' : ` Grund: ${a('reason')}`}`;
      case 'NOT_YOUR_OWN':
        return 'Nicht dein eigenes Konto';
      case 'ADMINISTRATOR_ELSEWHERE':
        return `${a('name')} ist Administrator: Das Konto wird dort verwaltet, wo sich Administratoren anmelden`;
      case 'NOT_SIGNED_UP_YET':
        return `${a('name')} ist noch nicht registriert: Eine Einladung lässt sich nur löschen`;
      case 'NOT_KEPT_OUT':
        return `${a('name')} ist nicht gesperrt`;
      case 'REASON_TOO_LONG':
        return `Der Grund: höchstens ${a('max')} Zeichen`;
      case 'CREATOR_AT_LIMIT':
        return `${a('name')} hat diese Session erstellt und hat schon ${a('running')} laufende (Limit ` +
          `${a('limit')}); ein Administrator kann sie wieder öffnen`;
      case 'SESSION_LIMIT':
        return `Du hast schon ${a('running')} eigene laufende Sessions (Limit ${a('limit')}): Beende zuerst eine`;
      case 'SERVERS_IN_USE':
        return `Alle ${a('capacity')} Spielserver sind belegt; beende oder stoppe zuerst eine Session`;
      case 'NO_SLOTS':
        return 'Keine Slots: Lade die YAMLs der Spieler hoch';
      case 'NOT_IN_YAMLS':
        return `Nicht in den YAMLs: ${a('names')}`;
      case 'NO_SUCH_USERS':
        return `Diese Benutzer gibt es nicht: ${a('ids')}`;
      case 'NO_RELEASE':
        return 'Das Gateway hat kein Archipelago-Release';
      case 'RELEASE_UNSUPPORTED':
        return `Archipelago ${a('version')} wird hier nicht unterstützt (${a('versions')})`;
      case 'ONE_OPEN':
        return 'Mindestens ein Slot muss offen starten';
      case 'RANDOM_TWO_SLOTS':
        return 'Zufällige Sperren brauchen mindestens 2 Slots';
      case 'RANDOM_MAX_OPEN':
        return `Bei ${a('slots')} Slots können mit zufälligen Sperren höchstens ${a('max')} offen starten`;
      case 'MIXED_RANGE':
        return `Mit ${a('sure')} sicher offenen Slots und ${a('chance')} dem Zufall überlassenen können ` +
          `zwischen ${a('least')} und ${a('most')} offen starten`;
      case 'SYNC_LOCK_ALONE':
        return `SyncLock ${a('n')} hat nur einen Slot: Eine SyncLock braucht mindestens zwei oder keinen`;
      case 'KEYS_RANGE':
        return `${a('least')} bis ${a('most')} Schlüssel gehen nicht: zwischen 1 und ${a('max')}, der kleinste ` +
          'nicht über dem größten';
      case 'GENERATION_FAILED':
        return 'Das Generieren ist fehlgeschlagen. Vielleicht unterstützt dieses Archipelago-Release ein Spiel ' +
          'nicht, oder eine YAML hat eine Option, die es nicht kennt. Generate.py sagte:';
      case 'GENERATION_SUSPECTS':
        return `Das Generieren ist fehlgeschlagen, möglicherweise wegen:\n${a('suspects')}\n\nGenerate.py sagte:`;
      case 'GENERATION_LOCK_FILLERS':
        return 'Das Generieren ist fehlgeschlagen: Die anderen Welten haben zu wenige Füll-Items für die ' +
          'Schlüssel. Der Schlüssel jeder gesperrten Welt nimmt den Platz eines Füll-Items einer anderen ' +
          'Welt ein. Sperre weniger Welten oder nimm Welten mit mehr Füll-Items dazu. Generate.py sagte:';
      case 'GENERATION_ALL_LOCKED':
        return 'Das Generieren ist fehlgeschlagen: Keine Welt würde offen starten. Mindestens eine Welt muss ' +
          'offen starten, damit die ersten Schlüssel gefunden werden können. Generate.py sagte:';
      case 'SESSION_FINISHED':
        return 'Die Session ist beendet';
      case 'OWN_HINTS_RACE':
        return 'Im Race-Modus gibt es keinen Spoiler-Log, deshalb können sich die Spieler keine Hinweise aussuchen: ' +
          'Wähle eine andere Art von Hinweisen';
      case 'NO_OWN_HINTS':
        return 'In dieser Session suchen sich die Spieler ihre Hinweise nicht selbst aus';
      case 'OWN_HINTS_USED':
        return `Du hast schon ${a('max')} offene Hinweise: Sobald ein Item gefunden ist, wird wieder einer frei`;
      case 'OWN_HINTS_CHANGED':
        return `${a('slot')} wurde inzwischen auf- oder zugesperrt: Sieh es dir noch einmal an`;
      case 'OWN_HINTS_UNKNOWN':
        return `Wo die Items von ${a('slot')} liegen, ist noch nicht bekannt: Versuch es noch einmal, sobald der ` +
          'Spielserver lief';
      case 'NO_CHEAT_HINTS':
        return 'Diese Session erlaubt keine Cheat-Hinweise';
      case 'NO_SLOT':
        return `Kein Slot ${a('slot')}`;
      case 'SLOT_ALL_CHECKED':
        return `${a('slot')} hat schon jeden Ort gecheckt`;
      case 'NOT_AN_ITEM':
        return `${a('value')} ist keins der Items von ${a('slot')}`;
      case 'NOT_A_LOCATION':
        return `${a('value')} ist keiner der offenen Orte von ${a('slot')}`;
      case 'NO_UNHINTED_COPY':
        return `Jedes ${a('value')} von ${a('slot')} ist schon gecheckt oder als Hinweis bekannt`;
      case 'ALREADY_HINTED':
        return `Zu ${a('value')} in ${a('slot')} gibt es schon einen Hinweis`;
      case 'SERVER_NOT_RUNNING':
        return 'Der Spielserver läuft nicht';
      case 'LOGIC_NOT_RUNNING':
        return 'Die Logik der Session läuft nicht: Sie läuft, solange der Spielserver wach ist';
      case 'LOGIC_NO_ANSWER':
        return 'Die Logik der Session hat für diesen Check keine Antwort gegeben: Die Welt seines Slots passt ' +
          'vielleicht nicht zum Seed, oder die Logik hat inzwischen angehalten';
      case 'BLOCKED_FULL_BUSY':
        return 'Eine vollständige Abfrage dieser Session wird noch ausgearbeitet: Versuch es noch einmal, wenn ' +
          'sie fertig ist';
      case 'BLOCKED_FULL_STOPPED':
        return 'Jemand hat diese Abfrage gestoppt';
      case 'CHEAT_PICKS_ACTION':
        return `Mehrere auf einmal nur für Items und Orte, nicht: ${action(germanCheats, a('action'))}`;
      case 'TOO_MANY_PICKS':
        return `Höchstens ${a('max')} Items oder Orte in einem Cheat`;
      case 'CHEAT_COPIES':
        return `${a('value')}: zwischen 1 und ${a('max')} Stück auf einmal`;
      case 'ALREADY_FINISHED':
        return `${a('id')} ist schon beendet`;
      case 'NOT_FINISHED':
        return `${a('id')} ist nicht beendet`;
      case 'COMPLETED_NO_REOPEN':
        return `${a('id')} war komplett (100 %); eine komplette Session kann nicht wieder geöffnet werden`;
      case 'TOO_OLD_TO_REOPEN':
        return `${a('id')} ist vor mehr als ${a('days')} Tagen beendet worden`;
      case 'PLAYERS_WITH_SLOTS':
        return 'Spieler werden über die Slots festgelegt';
      case 'ADMINISTRATOR_EVERYWHERE':
        return `${a('name')} ist Administrator und erreicht jede Session`;
      case 'WHOM':
        return 'Wähle ein Konto oder gib eine E-Mail-Adresse ein';
      case 'HAS_PART':
        return `${a('name')} hat in ${a('id')} schon eine Rolle`;
      case 'NO_PART':
        return 'Da gibt es keine Rolle zu entziehen';
      case 'KEEP_MANAGER':
        return 'Eine Session behält mindestens einen Session-Manager: Mach zuerst jemand anderen zum Session-Manager';
      case 'SLOT_WITHOUT_PLAYER':
        return `Jeder Slot braucht einen Spieler oder muss gehostet sein: ${a('slots')}`;
      case 'OWN_MANAGER':
        return 'Deine eigene Session-Manager-Rolle kannst du nicht abgeben; das kann ein anderer ' +
          'Session-Manager oder ein Administrator';
      case 'NOT_WATCHING':
        return 'Die Person schaut nicht zu';
      case 'NOT_A_WATCHER':
        return `${a('name')} ist kein Zuschauer`;
      case 'NO_FILE':
        return 'Diese Datei gibt es nicht';
      case 'SUPPORT_CANT':
        return 'Support kann Items geben, Orte checken und Hinweise geben, aber nicht: ' +
          `${action(germanCheats, a('action'))}`;
      case 'SESSIONS_PER_USER':
        return `Sessions pro Benutzer: 0 bis ${a('max')}`;
      case 'GAME_SERVERS':
        return `Spielserver gleichzeitig: keine Angabe (ohne Grenze) oder 1 bis ${a('max')}`;
      case 'IDLE_MINUTES':
        return `Schlafen nach: 0 (nie) bis ${a('max')} Minuten`;
      case 'MINECRAFT_IDLE_MINUTES':
        return `Minecraft schläft nach: 0 (nie) bis ${a('max')} Minuten`;
      case 'WATCH_STREAMS':
        return `Streams per Freigabe-Link je Adresse: keine Angabe (ohne Grenze) oder 1 bis ${a('max')}`;
      case 'CANCEL_TOO_LATE':
        return 'Zu spät zum Abbrechen: Der Seed ist da und die Session wird eingerichtet';
      case 'PLAYTHROUGH_NOT_YET':
        return 'Der Lösungsweg des Spoiler-Logs wird noch berechnet: Ein Hinweis kann die nächste Kopie darin ' +
          'nennen, sobald er fertig ist';
      case 'ONLY_ADMINISTRATORS_SEED':
        return 'Nur Administratoren erstellen eine Session aus einem woanders generierten Seed';
      case 'SEED_TOO_LARGE':
        return 'Größer als 64 MB';
      case 'SEED_GONE':
        return 'Der hochgeladene Seed liegt nicht mehr vor: wähle seine Datei erneut';
      case 'SEED_IN_USE':
        return 'Zu diesem Seed gibt es schon eine Session';
      case 'GENERATION_TOO_LONG':
        return `Das Generieren hat länger als ${a('minutes')} Minuten gedauert und wurde abgebrochen (eine ` +
          'große Multiworld wird auf einem Kern gefüllt): Versuche es mit weniger Slots, oder bitte einen ' +
          'Administrator um mehr Zeit (GENERATION_MINUTES).';
      case 'APWORLD_TOO_LARGE':
        return 'Größer als 64 MB';
      case 'TRACKER_PACK_TOO_LARGE':
        return 'Größer als 96 MB';
      case 'NO_TRACKER_PACK':
        return 'Kein Tracker-Pack dafür';
      case 'GAME_ICON_TOO_LARGE':
        return 'Größer als 4 MB';
      case 'NO_GAME':
        return 'Dieses Spiel hat der Server nicht';
      case 'NO_GAME_APWORLD':
        return 'Dieses Spiel hat keine eigene APWorld: Archipelago bringt es mit';
      case 'GAME_LINKS':
        return `Höchstens ${args.max} Links, jeder mit Titel und Webadresse (https://…)`;
      case 'NO_GAME_ICON':
        return 'Kein Symbol für dieses Spiel';
      case 'GAME_ICONS_FAILED':
        return 'Die Spielsymbole sind fehlgeschlagen: siehe das Log des Trackers';
      case 'AVATARS_OFF':
        return 'Hier können keine Avatare hochgeladen werden';
      case 'AVATARS_BLOCKED':
        return 'Ein Administrator hat Avatare für dein Konto abgeschaltet';
      case 'TOO_MANY_AVATARS':
        return 'Zu viele Avatare in kurzer Zeit: Versuch es später noch einmal';
      case 'AVATAR_TOO_LARGE':
        return `Größer als ${a('max')} MB`;
      case 'AVATAR_UNREADABLE':
        return 'Das Bild lässt sich nicht lesen: Nimm ein PNG, JPEG oder WebP';
      case 'AVATAR_SIZE':
        return `Gebraucht wird ein quadratisches Bild mit ${a('min')} bis ${a('max')} Pixeln`;
      case 'AVATAR_REFUSED':
        return `Dieses Bild geht nicht als Avatar${seen(SEEN_GERMAN, a('reasons'))}. Bitte nimm ein anderes`;
      case 'AVATAR_CHECK_FAILED':
        return 'Das Bild kann gerade nicht geprüft werden: Versuch es später noch einmal';
      case 'NO_AVATAR':
        return 'Diesen Avatar gibt es nicht';
      case 'CREATING_ALREADY':
        return 'Du erstellst gerade schon eine Session: Warte, bis sie generiert ist, oder brich sie ab';
      case 'DRAFT_GENERATING':
        return `${a('id')} wird gerade generiert: Im Moment lässt sich nichts ändern`;
      case 'DRAFT_CHANGED':
        return 'Jemand hat das inzwischen geändert: Sieh es dir noch einmal an';
      case 'DRAFT_READY':
        return 'Du hast deine Slots bestätigt: Nimm das zurück, um etwas zu ändern';
      case 'DRAFT_NO_SLOTS':
        return 'Es gibt noch keinen Slot: Füge erst einen hinzu';
      case 'DRAFT_NOT_READY':
        return `Noch nicht bestätigt haben: ${a('names')}`;
      case 'DRAFT_NOT_CONFIRMED':
        return `Noch nicht zugesagt haben: ${a('names')}`;
      case 'DRAFT_SLOTS_EACH':
        return `Hier kann jeder Spieler höchstens ${a('max')} Slots hinzufügen`;
      case 'DRAFT_SLOTS_EACH_RANGE':
        return `Pro Spieler sind 1 bis ${a('max')} Slots möglich`;
      case 'DRAFT_SLOT_NAME':
        return `Es gibt schon einen Slot namens ${a('name')}`;
      case 'DRAFT_ONE_SLOT':
        return `${a('file')} hat ${a('n')} Slots: Füge für jeden eine eigene YAML hinzu`;
      case 'TOO_MANY_DRAFTS':
        return `Du hast schon ${a('max')} Sessions gestartet, die noch vorbereitet werden: Schließe erst eine ` +
          `ab oder lösche sie`;
      case 'TOO_MANY_YAMLS':
        return `Höchstens ${a('max')} YAML-Dateien für eine Session`;
      case 'TOO_MANY_SLOTS':
        return `Höchstens ${a('max')} Slots in einer Session`;
      case 'TOO_MANY_MAILS':
        return 'Zu viele Mails in kurzer Zeit: Versuch es später noch einmal';
      case 'TOO_MANY_ATTEMPTS':
        return 'Zu viele falsche Versuche für dieses Konto: Warte ein paar Minuten';
      case 'REQUEST_TOO_LARGE':
        return `Die Anfrage ist zu groß (höchstens ${a('max')})`;
      case 'TOO_MANY_KEYS':
        return `Höchstens ${a('max')} Bridge-Schlüssel gleichzeitig: Beende einen, den du nicht mehr nutzt ` +
          '(Dein Konto)';
      case 'REOPEN_TO_START':
        return 'Die Session ist beendet; öffne sie wieder, um den Spielserver zu starten';
      case 'EMPTY_COMMAND':
        return 'Leerer Befehl';
      case 'COMMAND_CONTROL':
        return 'Ein Befehl ist eine Zeile, ohne Steuerzeichen';
      case 'SPOILER_LATER':
        return 'Das Spoiler-Log wird gezeigt, sobald die Session beendet ist';
      case 'NO_SPOILER':
        return `Kein Spoiler-Log für ${a('id')}`;
      case 'SHARE_LINK_GONE':
        return 'Dieser Link funktioniert nicht mehr';
      case 'TOO_MANY_SEARCHES':
        return 'Zu schnell gesucht: Warte einen Moment';
      case 'TOO_FAST':
        return 'Zu viele Anfragen in kurzer Zeit: Warte einen Moment';
      case 'QUERY_LENGTH':
        return `Suche nach ${a('min')} bis ${a('max')} Zeichen`;
      case 'YAML_FILE':
        return `${a('file')}: keine .yaml- oder .yml-Datei`;
      case 'YAML_EMPTY':
        return `${a('file')}: leer`;
      case 'YAML_NOT_PLAYER':
        return `${a('file')}: keine Spieler-YAML`;
      case 'YAML_NO_NAME':
        return `${a('file')}: kein Name`;
      case 'YAML_NAME_CHARACTERS':
        return `${a('file')}: Der Name eines Slots kann nicht . oder .. sein und keine Zeilenumbrüche oder ` +
          'Steuerzeichen enthalten';
      case 'YAML_NO_GAME':
        return `${a('file')}: kein Spiel für ${a('name')}`;
      case 'YAML_WORLD_LOCKS':
        return `${a('file')}: ${a('name')} ist ein World-Locks- oder Lockageddon-Slot oder könnte einer werden ` +
          '(sein Spiel oder einer seiner Trigger nennt eines von beiden); hake stattdessen "startet ' +
          'gesperrt" an';
      case 'YAML_DUPLICATE':
        return `${a('n')} Slots heißen ${a('name')} (${a('files')}); Namen müssen eindeutig sein`;
      case 'NO_APWORLD':
        return `Keine APWorld für ${a('game')} in Archipelago ${a('version')}: Lade sie unter APWorlds hoch`;
      case 'GAME_NEEDS_FILE':
        return `${a('game')} lässt sich hier nicht generieren: Archipelago braucht die Datei „${a('file')}“, und die ` +
          'hat der Server nicht';
      case 'YAML_NAME_TOO_LONG':
        return `${a('file')}: Der Name ${a('name')} ist länger als ${a('max')} Zeichen; Archipelago würde ihn ` +
          'kürzen, und der Slot wäre unter seinem Namen nicht mehr zu finden. Kürze ihn';
      case 'YAML_NAME_PLACEHOLDER':
        return `${a('file')}: Der Name ${a('name')} enthält eine geschweifte Klammer, %%, %player% oder ` +
          '%number%; Archipelago liest Klammern als Platzhalter (wie {player} oder {number}) und scheitert ' +
          'an einer einzelnen, und es füllt die anderen aus, sodass der Slot unter seinem Namen nicht mehr ' +
          'zu finden wäre. Schreib den Namen ohne sie voll aus';
      case 'YAML_LOCKS_SLOT':
        return `${a('file')}: Der Name ${a('name')} ist der des Locks-Slots: Eine Session mit Sperren hat einen ` +
          'Lockageddon-Slot (der von World Locks hieß Locks), und Archipelago nimmt jeden Namen nur einmal ' +
          '(egal in welcher Schreibweise). Benenne den Slot um';
    }
  },
};
