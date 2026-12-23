defmodule Randogeddon.Tracker.Web.ProblemTexts do
  @moduledoc """
  The server's refusals, worded (shared ProblemTexts.kt, English and German): every problem the login, account,
  password reset and bridge key routes and the accounts' services answer with, word for word as Kotlin's, its values
  (`Refusal`'s `args`) put in by name (`{name}`; a value that is missing is empty, so a text never fails over it).

  The sessions' people, share links and the gateway's answers are worded too (0.26.17); the problems of the later
  steps (the sessions' lifecycle, their YAMLs, cheats, packs) come with their routes; until then such a problem is
  worded by its code (`REOPEN_TO_START`).
  """

  alias Randogeddon.Tracker.Accounts.Refusal

  # shared UserNames and PasswordRules
  @name_min 3
  @name_max 32
  @password_min 12
  @password_max 256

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
    # The sessions' people, share links, game servers and gateway (0.26.17)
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
    # A finished session's archive (0.26.19)
    not_finished: "{id} isn't finished"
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
    not_finished: "{id} ist nicht beendet"
  }

  # A session's parts by their codes (shared PeopleTexts' `role`), for ONLY_ROLES
  @roles %{
    "en" => %{"player" => "Player", "manager" => "Session-Manager", "support" => "Support", "watcher" => "Watcher"},
    "de" => %{"player" => "Spieler", "manager" => "Session-Manager", "support" => "Support", "watcher" => "Zuschauer"}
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
