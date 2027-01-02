defmodule Randogeddon.Tracker.Web.ProblemTexts do
  @moduledoc """
  The server's refusals, worded in English and German: every problem's words, its values (`Refusal`'s `args`) put in by
  name (`{name}`; a value that is missing is empty, so a text never fails over it). A problem without words here is
  worded by its code.
  """

  alias Randogeddon.Core.SessionIds
  alias Randogeddon.Tracker.Accounts.Refusal

  # The shortest and longest user name and password
  @name_min 3
  @name_max 32
  @password_min 12
  @password_max 256
  # The core's SessionIds
  @id_min SessionIds.min_length()
  @id_max SessionIds.max_length()

  @english %{
    not_possible: "Not possible",
    not_logged_in: "Not logged in",
    not_part: "{name} is not part of session {id}",
    only_administrators: "Only Administrators can do this",
    needs_two_factor: "Administrators need two-factor login: set it up under Your account first",
    administrator_use_sso: "Administrators log in with {provider}: log out and use its button",
    administrator_password: "Administrators log in with {provider}",
    other_site: "Refused: the request came from another site's page",
    wrong_login: "Wrong name or password",
    wrong_code: "That code isn't right",
    code_mismatch: "That code isn't right: check the authenticator's clock, or scan again",
    login_expired: "The login has expired: log in again",
    link_gone: "This link no longer works: ask for a new one",
    two_factor_on: "Two-factor login is on already",
    set_up_first: "Set it up first",
    administrators_need_two_factor: "Administrators need two-factor login",
    no_sso: "No single sign-on here",
    wrong_token: "Wrong token",
    no_subject: "No subject",
    sso_expired: "The login has expired: start it again",
    sso_failed: "The login didn't work: start it again",
    sso_linked_elsewhere: "{name} is linked to another login",
    sso_not_administrator:
      "Only Randogeddon's Administrators log in this way; players log in with their name and password",
    sso_cancelled: "The login was cancelled",
    sso_not_here: "The login didn't start here: start it again",
    sso_unreachable: "The login didn't work: {provider} can't be reached",
    name_or_address: "Type your account's name or e-mail address (at most {max} characters)",
    address_invited: "{address} is invited already (send the link again instead)",
    address_of: "{address} is the address of {name}",
    address_has_account: "That address has an account: pick them by name",
    no_address: "No address",
    address_other_account: "{address} belongs to another account",
    address_other_account_now: "{address} belongs to another account now",
    invitation_unknown: "This link doesn't work: it was replaced by a newer one, or never existed",
    invitation_used: "This link was used already: log in with the name you chose",
    invitation_expired: "This link has expired: ask an Administrator for a new one",
    signed_up_already: "You signed up already: log in",
    link_doesnt_work: "This link doesn't work",
    name_taken: "The name {name} is taken",
    account_gone: "The account is gone",
    wrong_password: "The current password is wrong",
    same_address: "That's your address already",
    mail_failed: "The mail to {address} couldn't be sent ({reason}); try again",
    invitation_failed: "The invitation to {address} couldn't be sent ({reason}); try again",
    confirmation_gone: "This link no longer works: ask for a new one in your settings",
    deleted_with_sso: "Your account is deleted when your {provider} account is",
    no_account: "No such account",
    signed_up: "{name} signed up already",
    not_an_address: "Not an e-mail address: {address}",
    name_too_short: "The name needs at least #{@name_min} characters",
    name_too_long: "The name can have at most #{@name_max} characters",
    name_characters: "The name may only contain letters (A–Z, a–z), digits and _",
    name_reserved: "That name is reserved",
    name_unwanted: "That name isn't allowed here: pick another one",
    password_too_short: "The password needs at least #{@password_min} characters",
    password_too_long: "The password can have at most #{@password_max} characters",
    password_has_name:
      "The password contains your name or e-mail address: choose a longer phrase of unrelated words, or " <>
        "let a password manager make one",
    password_too_simple:
      "The password is too easy to guess (a repeat, a run of keys, or a common word with digits): " <>
        "choose a longer phrase of unrelated words, or let a password manager make one",
    managed_by_sso: "Your {provider} account holds this: change it there",
    bridge_key_gone: "This key has ended or expired: create a new one under Your connection",
    no_such_font: "There is no such font",
    no_such_time_zone: "There is no such time zone",
    not_your_own: "Not your own account",
    administrator_elsewhere: "{name} is an Administrator: their account is managed where they log in",
    not_signed_up_yet: "{name} hasn't signed up yet: an invitation can only be deleted",
    not_kept_out: "{name} isn't timed out or suspended",
    reason_too_long: "The reason: at most {max} characters",
    no_file: "No such file",
    sessions_per_user: "Sessions per user: 0 to {max}",
    too_many_mails: "Too many mails in a short time: try again later",
    too_many_attempts: "Too many wrong attempts for this account: wait a few minutes",
    request_too_large: "The request is too large (at most {max})",
    too_many_keys: "At most {max} bridge keys at once: end one you no longer use (Your account)",
    # The sessions' people, share links, game servers and gateway
    no_session: "No session {id}",
    servers_in_use: "All {capacity} game servers are in use; finish or stop a session first",
    players_with_slots: "Players are set through the slots",
    administrator_everywhere: "{name} is an Administrator and reaches every session",
    whom: "Pick an account or enter an e-mail address",
    has_part: "{name} already has a role in {id}",
    no_part: "They have no role to remove",
    keep_manager: "A session keeps at least one Session-Manager: make someone else Session-Manager first",
    own_manager: "You can't remove your own Session-Manager role: another Session-Manager or an Administrator can",
    not_watching: "They aren't watching",
    not_a_watcher: "{name} isn't a watcher",
    gateway_answered: "The gateway answered {status}",
    gateway_refused: "The gateway refused it",
    gateway_unreachable: "The gateway can't be reached",
    command_control: "A command is one line, without control characters",
    share_link_gone: "This link no longer works",
    too_fast: "Too many requests in a short time: wait a moment",
    # A finished session's archive
    not_finished: "{id} isn't finished",
    # The session admin: the IDs, the limits, a new session and its generation, finishing and reopening,
    # the settings, the APWorlds and tracker packs, the console, the player YAMLs
    id_too_short: "The session ID needs at least #{@id_min} characters",
    id_too_long: "The session ID can have at most #{@id_max} characters",
    id_letter_first: "The session ID must start with a letter (a–z)",
    id_characters: "The session ID may only contain a–z, 0–9 and -",
    id_trailing_dash: "The session ID must not end with -",
    id_double_dash: "The session ID must not contain --",
    id_reserved: "{id} is reserved",
    id_unwanted: "That session ID isn't allowed here: pick another one",
    id_taken: "There is a session {id} already",
    only_administrators_create: "Only Administrators create sessions here",
    only_administrators_reopen: "Only Administrators reopen sessions here",
    creator_at_limit:
      "{name} created this session and already has {running} running (limit {limit}); an Administrator can reopen it",
    session_limit: "You already have {running} running sessions of your own (limit {limit}): finish one first",
    no_slots: "No slots: upload the player YAMLs",
    draft_generating: "{id} is being generated: nothing can be changed right now",
    draft_changed: "Someone changed this meanwhile: look at it again",
    draft_ready: "Your slots are locked in: unlock them to change something",
    draft_no_slots: "There is no slot yet: add one first",
    draft_not_ready: "Not locked in yet: {names}",
    draft_not_confirmed: "Hasn't agreed to take part yet: {names}",
    draft_slots_each: "Each player can add up to {max} slots here",
    draft_slots_each_range: "Each player can have 1 to {max} slots",
    draft_slot_name: "There is a slot called {name} already",
    draft_one_slot: "{file} has {n} slots: add a YAML for each",
    too_many_drafts: "You have started {max} sessions that are still being put together: finish or delete one first",
    not_in_yamls: "Not in the YAMLs: {names}",
    no_such_users: "No such users: {ids}",
    no_release: "The gateway has no Archipelago release",
    release_unsupported: "Archipelago {version} isn't supported here ({versions})",
    one_open: "At least one slot has to start open",
    random_two_slots: "Random locks need at least 2 slots",
    random_max_open: "With {slots} slots, at most {max} can start open for random locks",
    mixed_range:
      "With {sure} slots open for sure and {chance} left to chance, between {least} and {most} can start open",
    sync_lock_alone: "SyncLock {n} has only one slot: a SyncLock needs at least two, or none",
    keys_range: "{least} to {most} keys isn't possible: between 1 and {max}, the least not above the most",
    generation_failed:
      "Generation failed. Perhaps a game isn't supported by this Archipelago release, or a YAML has an " <>
        "option it doesn't know. Generate.py said:",
    generation_suspects: "Generation failed, possibly because of:\n{suspects}\n\nGenerate.py said:",
    generation_lock_fillers:
      "Generation failed: the other worlds have too few filler items for the keys. Each " <>
        "locked world's key takes the place of one filler item of another world. Lock fewer worlds, or add worlds " <>
        "with more filler items. Generate.py said:",
    generation_all_locked:
      "Generation failed: no world would start open. At least one world has to start open, " <>
        "where the first keys can be found. Generate.py said:",
    generation_too_long:
      "Generating took longer than {minutes} minutes and was stopped (a big multiworld fills " <>
        "on one core): try again with fewer slots, or ask an Administrator for more time (GENERATION_MINUTES).",
    server_not_running: "The game server isn't running",
    already_finished: "{id} is finished already",
    completed_no_reopen: "{id} was completed (100 %); a completed session can't be reopened",
    too_old_to_reopen: "{id} finished more than {days} days ago",
    slot_without_player: "Every slot needs a player or must be hosted: {slots}",
    game_servers: "Game servers at once: none (no limit) or 1 to {max}",
    idle_minutes: "Sleep after: 0 (never) to {max} minutes",
    minecraft_idle_minutes: "Minecraft sleeps after: 0 (never) to {max} minutes",
    watch_streams: "Share-link streams per address: none (no limit) or 1 to {max}",
    cancel_too_late: "Too late to cancel: the seed is there and the session is being set up",
    only_administrators_seed: "Only Administrators make a session from a seed generated elsewhere",
    seed_too_large: "Larger than 64 MB",
    seed_gone: "The uploaded seed isn't kept any more: choose its file again",
    seed_in_use: "This seed has a session already",
    apworld_too_large: "Larger than 64 MB",
    tracker_pack_too_large: "Larger than 96 MB",
    no_tracker_pack: "No tracker pack for this",
    creating_already: "You are creating a session already: wait until it is generated, or cancel it",
    too_many_yamls: "At most {max} YAML files for one session",
    too_many_slots: "At most {max} slots in one session",
    reopen_to_start: "The session is finished; reopen it to start the game server",
    empty_command: "Empty command",
    yaml_file: "{file}: not a .yaml or .yml file",
    yaml_empty: "{file}: empty",
    yaml_not_player: "{file}: not a player YAML",
    yaml_no_name: "{file}: no name",
    yaml_name_characters: "{file}: a slot's name can't be . or .., nor have line breaks or control characters",
    yaml_no_game: "{file}: no game for {name}",
    yaml_world_locks:
      "{file}: {name} is or could become a World Locks or Lockageddon slot (its game, or a " <>
        "trigger of it, names one of them); tick \"starts locked\" instead",
    yaml_duplicate: "{n} slots are called {name} ({files}); names must be unique",
    no_apworld: "No APWorld for {game} in Archipelago {version}: upload it under APWorlds",
    game_needs_file: "{game} can't be generated here: Archipelago needs the file \"{file}\", which the server lacks",
    yaml_name_too_long:
      "{file}: the name {name} is longer than {max} characters; Archipelago " <>
        "would cut it, and the slot would no longer be found by its name. Shorten it",
    yaml_name_placeholder:
      "{file}: the name {name} has a brace, %%, %player% or %number%; " <>
        "Archipelago reads braces as placeholders (such as {player} or {number}) and fails on a lone one, and fills " <>
        "in the others, so the slot would no longer be found by its name. Write the name out in full without them",
    yaml_locks_slot:
      "{file}: the name {name} is the locks' slot's: a session with locks has a Lockageddon " <>
        "slot (World Locks' was Locks), and Archipelago takes each name once (whatever its case). Rename the slot",
    session_finished: "The session is finished",
    own_hints_race: "In race mode there is no spoiler log, so players can't pick hints: choose another kind of hints",
    no_own_hints: "Players don't pick their own hints in this session",
    own_hints_used: "You have {max} open hints already: one is free again once its item is found",
    own_hints_changed: "{slot} was unlocked or locked meanwhile: look at it again",
    own_hints_unknown: "It isn't known yet where {slot}'s items are: try again once the game server has been running",
    no_cheat_hints: "This session doesn't allow cheat hints",
    no_slot: "No slot {slot}",
    slot_all_checked: "{slot} has checked every location already",
    not_an_item: "{value} isn't one of {slot}'s items",
    not_a_location: "{value} isn't one of {slot}'s open locations",
    no_unhinted_copy: "Every {value} of {slot} is checked or hinted already",
    already_hinted: "{value} in {slot} is hinted already",
    cheat_picks_action: "Several at once only for items and locations, not: {action}",
    too_many_picks: "At most {max} items or locations in one cheat",
    cheat_copies: "{value}: between 1 and {max} copies at once",
    support_cant: "Support can give items, check locations and give hints, but not: {action}",
    playthrough_not_yet:
      "The spoiler log's playthrough is still being worked out: a hint can name the next copy " <>
        "in it once it is done",
    spoiler_later: "The spoiler log is shown once the session is finished",
    no_spoiler: "No spoiler log for {id}",
    too_many_searches: "Searching too fast: wait a moment",
    query_length: "Search for {min} to {max} characters",
    logic_not_running: "The session's logic isn't running: it runs while the game server is awake",
    logic_no_answer:
      "The session's logic gave no answer for this check: its slot's world may not fit the seed, or the " <>
        "logic stopped meanwhile",
    blocked_full_busy: "A full lookup of this session is still being worked out: try again when it is done",
    blocked_full_stopped: "Someone stopped this lookup",
    game_icon_too_large: "Larger than 4 MB",
    no_game_icon: "No icon for this game",
    no_game: "This server has no such game",
    no_game_apworld: "This game has no APWorld of its own: Archipelago brings it",
    game_links: "At most {max} links, each with a title and a web address (https://…)",
    game_icons_failed: "The game icons failed: see the tracker's log",
    avatars_off: "Avatars can't be uploaded here",
    avatars_blocked: "An Administrator has switched avatars off for your account",
    too_many_avatars: "Too many avatars in a short time: try again later",
    avatar_too_large: "Larger than {max} MB",
    avatar_unreadable: "This picture can't be read: take a PNG, JPEG or WebP",
    avatar_size: "A square picture of {min} to {max} pixels is needed",
    avatar_refused: "This picture can't be your avatar{reasons}. Please choose another one",
    avatar_check_failed: "The picture can't be checked right now: try again later",
    no_avatar: "No such avatar"
  }

  @german %{
    not_possible: "Nicht möglich",
    not_logged_in: "Nicht angemeldet",
    not_part: "{name} ist nicht in Session {id} dabei",
    only_administrators: "Das können nur Administratoren",
    needs_two_factor: "Administratoren brauchen die Zwei-Faktor-Anmeldung: Richte sie zuerst unter Dein Konto ein",
    administrator_use_sso: "Administratoren melden sich mit {provider} an: Melde dich ab und nutze dessen Knopf",
    administrator_password: "Administratoren melden sich mit {provider} an",
    other_site: "Abgelehnt: Die Anfrage kam von der Seite einer anderen Website",
    wrong_login: "Falscher Name oder falsches Passwort",
    wrong_code: "Dieser Code stimmt nicht",
    code_mismatch: "Dieser Code stimmt nicht: Prüfe die Uhr des Authenticators oder scanne erneut",
    login_expired: "Die Anmeldung ist abgelaufen: Melde dich erneut an",
    link_gone: "Dieser Link funktioniert nicht mehr: Frag nach einem neuen",
    two_factor_on: "Die Zwei-Faktor-Anmeldung ist schon an",
    set_up_first: "Richte sie zuerst ein",
    administrators_need_two_factor: "Administratoren brauchen die Zwei-Faktor-Anmeldung",
    no_sso: "Hier gibt es kein Single Sign-on",
    wrong_token: "Falscher Token",
    no_subject: "Kein Subject",
    sso_expired: "Die Anmeldung ist abgelaufen: Starte sie erneut",
    sso_failed: "Die Anmeldung hat nicht geklappt: Starte sie erneut",
    sso_linked_elsewhere: "{name} ist mit einer anderen Anmeldung verknüpft",
    sso_not_administrator:
      "So melden sich nur die Administratoren von Randogeddon an; Spieler melden sich mit Name und Passwort an",
    sso_cancelled: "Die Anmeldung wurde abgebrochen",
    sso_not_here: "Die Anmeldung wurde nicht hier gestartet: Starte sie erneut",
    sso_unreachable: "Die Anmeldung hat nicht geklappt: {provider} ist nicht erreichbar",
    name_or_address: "Gib den Namen oder die E-Mail-Adresse deines Kontos ein (höchstens {max} Zeichen)",
    address_invited: "{address} ist schon eingeladen (sende stattdessen den Link erneut)",
    address_of: "{address} ist die Adresse von {name}",
    address_has_account: "Zu dieser Adresse gibt es ein Konto: Wähle die Person über den Namen",
    no_address: "Keine Adresse",
    address_other_account: "{address} gehört zu einem anderen Konto",
    address_other_account_now: "{address} gehört inzwischen zu einem anderen Konto",
    invitation_unknown: "Dieser Link funktioniert nicht: Er wurde durch einen neueren ersetzt oder gab es nie",
    invitation_used: "Dieser Link wurde schon benutzt: Melde dich mit dem gewählten Namen an",
    invitation_expired: "Dieser Link ist abgelaufen: Frag einen Administrator nach einem neuen",
    signed_up_already: "Du bist schon registriert: Melde dich an",
    link_doesnt_work: "Dieser Link funktioniert nicht",
    name_taken: "Der Name {name} ist vergeben",
    account_gone: "Das Konto gibt es nicht mehr",
    wrong_password: "Das aktuelle Passwort ist falsch",
    same_address: "Das ist schon deine Adresse",
    mail_failed: "Die Mail an {address} konnte nicht gesendet werden ({reason}); versuch es erneut",
    invitation_failed: "Die Einladung an {address} konnte nicht gesendet werden ({reason}); versuch es erneut",
    confirmation_gone: "Dieser Link funktioniert nicht mehr: Frag in deinen Einstellungen nach einem neuen",
    deleted_with_sso: "Dein Konto wird gelöscht, wenn dein {provider}-Konto gelöscht wird",
    no_account: "Dieses Konto gibt es nicht",
    signed_up: "{name} ist schon registriert",
    not_an_address: "Keine E-Mail-Adresse: {address}",
    name_too_short: "Der Name braucht mindestens #{@name_min} Zeichen",
    name_too_long: "Der Name darf höchstens #{@name_max} Zeichen haben",
    name_characters: "Der Name darf nur Buchstaben (A–Z, a–z), Ziffern und _ enthalten",
    name_reserved: "Dieser Name ist reserviert",
    name_unwanted: "Dieser Name ist hier nicht erlaubt: Wähle einen anderen",
    password_too_short: "Das Passwort braucht mindestens #{@password_min} Zeichen",
    password_too_long: "Das Passwort darf höchstens #{@password_max} Zeichen haben",
    password_has_name:
      "Das Passwort enthält deinen Namen oder deine E-Mail-Adresse: Wähle einen längeren Satz aus " <>
        "Wörtern, die nichts miteinander zu tun haben, oder lass einen Passwort-Manager eins erzeugen",
    password_too_simple:
      "Das Passwort ist zu leicht zu erraten (eine Wiederholung, eine Tastenfolge oder ein gängiges " <>
        "Wort mit Ziffern): Wähle einen längeren Satz aus Wörtern, die nichts miteinander zu tun haben, oder " <>
        "lass einen Passwort-Manager eins erzeugen",
    managed_by_sso: "Das verwaltet dein {provider}-Konto: Ändere es dort",
    bridge_key_gone: "Dieser Schlüssel ist beendet oder abgelaufen: Erstelle unter Deine Verbindung einen neuen",
    no_such_font: "Diese Schrift gibt es nicht",
    no_such_time_zone: "Diese Zeitzone gibt es nicht",
    not_your_own: "Nicht dein eigenes Konto",
    administrator_elsewhere:
      "{name} ist Administrator: Das Konto wird dort verwaltet, wo sich Administratoren anmelden",
    not_signed_up_yet: "{name} ist noch nicht registriert: Eine Einladung lässt sich nur löschen",
    not_kept_out: "{name} ist nicht gesperrt",
    reason_too_long: "Der Grund: höchstens {max} Zeichen",
    no_file: "Diese Datei gibt es nicht",
    sessions_per_user: "Sessions pro Benutzer: 0 bis {max}",
    too_many_mails: "Zu viele Mails in kurzer Zeit: Versuch es später noch einmal",
    too_many_attempts: "Zu viele falsche Versuche für dieses Konto: Warte ein paar Minuten",
    request_too_large: "Die Anfrage ist zu groß (höchstens {max})",
    too_many_keys: "Höchstens {max} Bridge-Schlüssel gleichzeitig: Beende einen, den du nicht mehr nutzt (Dein Konto)",
    no_session: "Keine Session {id}",
    servers_in_use: "Alle {capacity} Spielserver sind belegt; beende oder stoppe zuerst eine Session",
    players_with_slots: "Spieler werden über die Slots festgelegt",
    administrator_everywhere: "{name} ist Administrator und erreicht jede Session",
    whom: "Wähle ein Konto oder gib eine E-Mail-Adresse ein",
    has_part: "{name} hat in {id} schon eine Rolle",
    no_part: "Da gibt es keine Rolle zu entziehen",
    keep_manager:
      "Eine Session behält mindestens einen Session-Manager: Mach zuerst jemand anderen zum Session-Manager",
    own_manager:
      "Deine eigene Session-Manager-Rolle kannst du nicht abgeben; das kann ein anderer Session-Manager oder ein " <>
        "Administrator",
    not_watching: "Die Person schaut nicht zu",
    not_a_watcher: "{name} ist kein Zuschauer",
    gateway_answered: "Das Gateway antwortete {status}",
    gateway_refused: "Das Gateway hat es abgelehnt",
    gateway_unreachable: "Das Gateway ist nicht erreichbar",
    command_control: "Ein Befehl ist eine Zeile, ohne Steuerzeichen",
    share_link_gone: "Dieser Link funktioniert nicht mehr",
    too_fast: "Zu viele Anfragen in kurzer Zeit: Warte einen Moment",
    not_finished: "{id} ist nicht beendet",
    id_too_short: "Die Session-ID braucht mindestens #{@id_min} Zeichen",
    id_too_long: "Die Session-ID darf höchstens #{@id_max} Zeichen haben",
    id_letter_first: "Die Session-ID muss mit einem Buchstaben (a–z) beginnen",
    id_characters: "Die Session-ID darf nur a–z, 0–9 und - enthalten",
    id_trailing_dash: "Die Session-ID darf nicht mit - enden",
    id_double_dash: "Die Session-ID darf kein -- enthalten",
    id_reserved: "{id} ist reserviert",
    id_unwanted: "Diese Session-ID ist hier nicht erlaubt: Wähle eine andere",
    id_taken: "Es gibt schon eine Session {id}",
    only_administrators_create: "Hier erstellen nur Administratoren Sessions",
    only_administrators_reopen: "Hier öffnen nur Administratoren Sessions wieder",
    creator_at_limit:
      "{name} hat diese Session erstellt und hat schon {running} laufende (Limit {limit}); ein Administrator " <>
        "kann sie wieder öffnen",
    session_limit: "Du hast schon {running} eigene laufende Sessions (Limit {limit}): Beende zuerst eine",
    no_slots: "Keine Slots: Lade die YAMLs der Spieler hoch",
    draft_generating: "{id} wird gerade generiert: Im Moment lässt sich nichts ändern",
    draft_changed: "Jemand hat das inzwischen geändert: Sieh es dir noch einmal an",
    draft_ready: "Du hast deine Slots bestätigt: Nimm das zurück, um etwas zu ändern",
    draft_no_slots: "Es gibt noch keinen Slot: Füge erst einen hinzu",
    draft_not_ready: "Noch nicht bestätigt haben: {names}",
    draft_not_confirmed: "Noch nicht zugesagt haben: {names}",
    draft_slots_each: "Hier kann jeder Spieler höchstens {max} Slots hinzufügen",
    draft_slots_each_range: "Pro Spieler sind 1 bis {max} Slots möglich",
    draft_slot_name: "Es gibt schon einen Slot namens {name}",
    draft_one_slot: "{file} hat {n} Slots: Füge für jeden eine eigene YAML hinzu",
    too_many_drafts:
      "Du hast schon {max} Sessions gestartet, die noch vorbereitet werden: Schließe erst eine ab oder lösche sie",
    not_in_yamls: "Nicht in den YAMLs: {names}",
    no_such_users: "Diese Benutzer gibt es nicht: {ids}",
    no_release: "Das Gateway hat kein Archipelago-Release",
    release_unsupported: "Archipelago {version} wird hier nicht unterstützt ({versions})",
    one_open: "Mindestens ein Slot muss offen starten",
    random_two_slots: "Zufällige Sperren brauchen mindestens 2 Slots",
    random_max_open: "Bei {slots} Slots können mit zufälligen Sperren höchstens {max} offen starten",
    mixed_range:
      "Mit {sure} sicher offenen Slots und {chance} dem Zufall überlassenen können zwischen " <>
        "{least} und {most} offen starten",
    sync_lock_alone: "SyncLock {n} hat nur einen Slot: Eine SyncLock braucht mindestens zwei oder keinen",
    keys_range: "{least} bis {most} Schlüssel gehen nicht: zwischen 1 und {max}, der kleinste nicht über dem größten",
    generation_failed:
      "Das Generieren ist fehlgeschlagen. Vielleicht unterstützt dieses Archipelago-Release ein Spiel " <>
        "nicht, oder eine YAML hat eine Option, die es nicht kennt. Generate.py sagte:",
    generation_suspects: "Das Generieren ist fehlgeschlagen, möglicherweise wegen:\n{suspects}\n\nGenerate.py sagte:",
    generation_lock_fillers:
      "Das Generieren ist fehlgeschlagen: Die anderen Welten haben zu wenige Füll-Items für " <>
        "die Schlüssel. Der Schlüssel jeder gesperrten Welt nimmt den Platz eines Füll-Items einer anderen Welt " <>
        "ein. Sperre weniger Welten oder nimm Welten mit mehr Füll-Items dazu. Generate.py sagte:",
    generation_all_locked:
      "Das Generieren ist fehlgeschlagen: Keine Welt würde offen starten. Mindestens eine " <>
        "Welt muss offen starten, damit die ersten Schlüssel gefunden werden können. Generate.py sagte:",
    generation_too_long:
      "Das Generieren hat länger als {minutes} Minuten gedauert und wurde abgebrochen (eine große " <>
        "Multiworld wird auf einem Kern gefüllt): Versuche es mit weniger Slots, oder bitte einen Administrator um " <>
        "mehr Zeit (GENERATION_MINUTES).",
    server_not_running: "Der Spielserver läuft nicht",
    already_finished: "{id} ist schon beendet",
    completed_no_reopen: "{id} war komplett (100 %); eine komplette Session kann nicht wieder geöffnet werden",
    too_old_to_reopen: "{id} ist vor mehr als {days} Tagen beendet worden",
    slot_without_player: "Jeder Slot braucht einen Spieler oder muss gehostet sein: {slots}",
    game_servers: "Spielserver gleichzeitig: keine Angabe (ohne Grenze) oder 1 bis {max}",
    idle_minutes: "Schlafen nach: 0 (nie) bis {max} Minuten",
    minecraft_idle_minutes: "Minecraft schläft nach: 0 (nie) bis {max} Minuten",
    watch_streams: "Streams per Freigabe-Link je Adresse: keine Angabe (ohne Grenze) oder 1 bis {max}",
    cancel_too_late: "Zu spät zum Abbrechen: Der Seed ist da und die Session wird eingerichtet",
    only_administrators_seed: "Nur Administratoren erstellen eine Session aus einem woanders generierten Seed",
    seed_too_large: "Größer als 64 MB",
    seed_gone: "Der hochgeladene Seed liegt nicht mehr vor: wähle seine Datei erneut",
    seed_in_use: "Zu diesem Seed gibt es schon eine Session",
    apworld_too_large: "Größer als 64 MB",
    tracker_pack_too_large: "Größer als 96 MB",
    no_tracker_pack: "Kein Tracker-Pack dafür",
    creating_already: "Du erstellst gerade schon eine Session: Warte, bis sie generiert ist, oder brich sie ab",
    too_many_yamls: "Höchstens {max} YAML-Dateien für eine Session",
    too_many_slots: "Höchstens {max} Slots in einer Session",
    reopen_to_start: "Die Session ist beendet; öffne sie wieder, um den Spielserver zu starten",
    empty_command: "Leerer Befehl",
    yaml_file: "{file}: keine .yaml- oder .yml-Datei",
    yaml_empty: "{file}: leer",
    yaml_not_player: "{file}: keine Spieler-YAML",
    yaml_no_name: "{file}: kein Name",
    yaml_name_characters:
      "{file}: Der Name eines Slots kann nicht . oder .. sein und keine Zeilenumbrüche oder Steuerzeichen enthalten",
    yaml_no_game: "{file}: kein Spiel für {name}",
    yaml_world_locks:
      "{file}: {name} ist ein World-Locks- oder Lockageddon-Slot oder könnte einer werden " <>
        "(sein Spiel oder einer seiner Trigger nennt eines von beiden); hake stattdessen \"startet gesperrt\" an",
    yaml_duplicate: "{n} Slots heißen {name} ({files}); Namen müssen eindeutig sein",
    no_apworld: "Keine APWorld für {game} in Archipelago {version}: Lade sie unter APWorlds hoch",
    game_needs_file:
      "{game} lässt sich hier nicht generieren: Archipelago braucht die Datei „{file}“, und die hat der Server nicht",
    yaml_name_too_long:
      "{file}: Der Name {name} ist länger als {max} Zeichen; Archipelago würde " <>
        "ihn kürzen, und der Slot wäre unter seinem Namen nicht mehr zu finden. Kürze ihn",
    yaml_name_placeholder:
      "{file}: Der Name {name} enthält eine geschweifte Klammer, %%, %player% " <>
        "oder %number%; Archipelago liest Klammern als Platzhalter (wie {player} oder {number}) und scheitert an " <>
        "einer einzelnen, und es füllt die anderen aus, sodass der Slot unter seinem Namen nicht mehr zu finden " <>
        "wäre. Schreib den Namen ohne sie voll aus",
    yaml_locks_slot:
      "{file}: Der Name {name} ist der des Locks-Slots: Eine Session mit Sperren hat " <>
        "einen Lockageddon-Slot (der von World Locks hieß Locks), und Archipelago nimmt jeden Namen nur einmal " <>
        "(egal in welcher Schreibweise). Benenne den Slot um",
    session_finished: "Die Session ist beendet",
    own_hints_race:
      "Im Race-Modus gibt es keinen Spoiler-Log, deshalb können sich die Spieler keine Hinweise aussuchen: " <>
        "Wähle eine andere Art von Hinweisen",
    no_own_hints: "In dieser Session suchen sich die Spieler ihre Hinweise nicht selbst aus",
    own_hints_used: "Du hast schon {max} offene Hinweise: Sobald ein Item gefunden ist, wird wieder einer frei",
    own_hints_changed: "{slot} wurde inzwischen auf- oder zugesperrt: Sieh es dir noch einmal an",
    own_hints_unknown:
      "Wo die Items von {slot} liegen, ist noch nicht bekannt: Versuch es noch einmal, sobald der Spielserver lief",
    no_cheat_hints: "Diese Session erlaubt keine Cheat-Hinweise",
    no_slot: "Kein Slot {slot}",
    slot_all_checked: "{slot} hat schon jeden Ort gecheckt",
    not_an_item: "{value} ist keins der Items von {slot}",
    not_a_location: "{value} ist keiner der offenen Orte von {slot}",
    no_unhinted_copy: "Jedes {value} von {slot} ist schon gecheckt oder als Hinweis bekannt",
    already_hinted: "Zu {value} in {slot} gibt es schon einen Hinweis",
    cheat_picks_action: "Mehrere auf einmal nur für Items und Orte, nicht: {action}",
    too_many_picks: "Höchstens {max} Items oder Orte in einem Cheat",
    cheat_copies: "{value}: zwischen 1 und {max} Stück auf einmal",
    support_cant: "Support kann Items geben, Orte checken und Hinweise geben, aber nicht: {action}",
    playthrough_not_yet:
      "Der Lösungsweg des Spoiler-Logs wird noch berechnet: Ein Hinweis kann die nächste Kopie " <>
        "darin nennen, sobald er fertig ist",
    spoiler_later: "Das Spoiler-Log wird gezeigt, sobald die Session beendet ist",
    no_spoiler: "Kein Spoiler-Log für {id}",
    too_many_searches: "Zu schnell gesucht: Warte einen Moment",
    query_length: "Suche nach {min} bis {max} Zeichen",
    logic_not_running: "Die Logik der Session läuft nicht: Sie läuft, solange der Spielserver wach ist",
    logic_no_answer:
      "Die Logik der Session hat für diesen Check keine Antwort gegeben: Die Welt seines Slots passt " <>
        "vielleicht nicht zum Seed, oder die Logik hat inzwischen angehalten",
    blocked_full_busy:
      "Eine vollständige Abfrage dieser Session wird noch ausgearbeitet: Versuch es noch einmal, " <>
        "wenn sie fertig ist",
    blocked_full_stopped: "Jemand hat diese Abfrage gestoppt",
    game_icon_too_large: "Größer als 4 MB",
    no_game_icon: "Kein Symbol für dieses Spiel",
    no_game: "Dieses Spiel hat der Server nicht",
    no_game_apworld: "Dieses Spiel hat keine eigene APWorld: Archipelago bringt es mit",
    game_links: "Höchstens {max} Links, jeder mit Titel und Webadresse (https://…)",
    game_icons_failed: "Die Spielsymbole sind fehlgeschlagen: siehe das Log des Trackers",
    avatars_off: "Hier können keine Avatare hochgeladen werden",
    avatars_blocked: "Ein Administrator hat Avatare für dein Konto abgeschaltet",
    too_many_avatars: "Zu viele Avatare in kurzer Zeit: Versuch es später noch einmal",
    avatar_too_large: "Größer als {max} MB",
    avatar_unreadable: "Das Bild lässt sich nicht lesen: Nimm ein PNG, JPEG oder WebP",
    avatar_size: "Gebraucht wird ein quadratisches Bild mit {min} bis {max} Pixeln",
    avatar_refused: "Dieses Bild geht nicht als Avatar{reasons}. Bitte nimm ein anderes",
    avatar_check_failed: "Das Bild kann gerade nicht geprüft werden: Versuch es später noch einmal",
    no_avatar: "Diesen Avatar gibt es nicht"
  }

  # A session's parts by their codes, for ONLY_ROLES
  @roles %{
    "en" => %{"player" => "Player", "manager" => "Session-Manager", "support" => "Support", "watcher" => "Watcher"},
    "de" => %{"player" => "Spieler", "manager" => "Session-Manager", "support" => "Support", "watcher" => "Zuschauer"}
  }

  # What a cheat does, by its enum's name, for the refusals that name one
  @cheats %{
    "en" => %{
      "ITEM" => "Give an item",
      "LOCATION" => "Check a location",
      "RELEASE" => "Release",
      "COLLECT" => "Collect",
      "HINT" => "Hint an item",
      "HINT_LOCATION" => "Hint a location",
      "KEY_LOCATION" => "Check its key's location",
      "KEY_HINT" => "Hint its key",
      "UNLOCK" => "Unlock"
    },
    "de" => %{
      "ITEM" => "Item geben",
      "LOCATION" => "Ort checken",
      "RELEASE" => "Freigeben",
      "COLLECT" => "Einsammeln",
      "HINT" => "Hinweis auf ein Item",
      "HINT_LOCATION" => "Hinweis auf einen Ort",
      "KEY_LOCATION" => "Ort seines Schlüssels checken",
      "KEY_HINT" => "Hinweis auf seinen Schlüssel",
      "UNLOCK" => "Entsperren"
    }
  }

  # What the moderator may have seen in a picture, for AVATAR_REFUSED ("other": nothing more is said)
  @seen %{
    "en" => %{"sexual" => "nudity", "violence" => "violence", "hate" => "hate symbols"},
    "de" => %{"sexual" => "Nacktheit", "violence" => "Gewalt", "hate" => "Hasssymbole"}
  }

  @doc "The problems worded here (in both languages)."
  @spec worded() :: [atom()]
  def worded, do: Map.keys(@english) ++ [:only_roles, :account_timed_out, :account_suspended]

  @doc ~s[`refusal` worded in `language` (`"en"` or `"de"`; anything else: English).]
  @spec text(String.t(), Refusal.t()) :: String.t()
  def text("de", %Refusal{} = refusal), do: worded(:de, refusal.problem, refusal.args)
  def text(_english, %Refusal{} = refusal), do: worded(:en, refusal.problem, refusal.args)

  defp worded(language, :only_roles, args) do
    code = if language == :de, do: "de", else: "en"
    names = @roles[code]

    roles =
      (args["roles"] || "")
      |> String.split(",")
      |> Enum.flat_map(fn role -> if names[role], do: [names[role]], else: [] end)

    case language do
      :de -> "Das können nur #{Enum.join(roles, " oder ")} der Session"
      :en -> "Only the session's #{Enum.join(roles, " or ")} can do this"
    end
  end

  defp worded(:en, :account_timed_out, args),
    do: "An Administrator has timed your account out until #{args["until"]}." <> reason(" Reason: ", args)

  defp worded(:de, :account_timed_out, args),
    do: "Ein Administrator hat dein Konto bis #{args["until"]} gesperrt." <> reason(" Grund: ", args)

  defp worded(:en, :account_suspended, args),
    do: "An Administrator has suspended your account." <> reason(" Reason: ", args)

  defp worded(:de, :account_suspended, args),
    do: "Ein Administrator hat dein Konto gesperrt." <> reason(" Grund: ", args)

  # Its text names two of Archipelago's placeholders, which are no values
  defp worded(language, :yaml_name_placeholder, args) do
    texts = if language == :de, do: @german, else: @english
    fill(texts.yaml_name_placeholder, Map.merge(args, %{"player" => "{player}", "number" => "{number}"}))
  end

  # The cheat it names in words (an unknown one as it is)
  defp worded(language, problem, args) when problem in [:cheat_picks_action, :support_cant] do
    {texts, cheats} = if language == :de, do: {@german, @cheats["de"]}, else: {@english, @cheats["en"]}
    fill(Map.fetch!(texts, problem), Map.new(args, fn {name, value} -> {name, Map.get(cheats, value, value)} end))
  end

  defp worded(language, :avatar_refused, args) do
    {texts, seen, may_show, joined} =
      if language == :de,
        do: {@german, @seen["de"], " (es könnte zeigen: ", " und "},
        else: {@english, @seen["en"], " (it may show ", " and "}

    named = (args["reasons"] || "") |> String.split(",") |> Enum.flat_map(&List.wrap(seen[&1]))

    fill(texts.avatar_refused, %{
      "reasons" => if(named == [], do: "", else: may_show <> Enum.join(named, joined) <> ")")
    })
  end

  defp worded(language, problem, args) do
    texts = if language == :de, do: @german, else: @english

    case Map.fetch(texts, problem) do
      {:ok, template} -> fill(template, args)
      :error -> problem |> Atom.to_string() |> String.upcase()
    end
  end

  defp reason(label, args) do
    case args["reason"] do
      nil -> ""
      "" -> ""
      reason -> label <> reason
    end
  end

  # `{name}` by the value `name` (empty if it is missing)
  defp fill(template, args) do
    Regex.replace(~r/\{([a-z]+)\}/, template, fn _whole, key -> Map.get(args, key, "") end)
  end
end
