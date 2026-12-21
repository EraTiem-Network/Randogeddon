defmodule Randogeddon.Tracker.Accounts.MailTexts do
  @moduledoc """
  The mails Randogeddon sends (plain text), each one's subject and text, in English (`"en"`) and German (`"de"`), word
  for word as shared MailTexts.kt has them (`EnglishMails`, `GermanMails`). Any other language reads English.
  """

  @type language :: String.t()

  @doc "The subject of the mail `kind`."
  @spec subject(language(), atom()) :: String.t()
  def subject("de", kind), do: Map.fetch!(german_subjects(), kind)
  def subject(_language, kind), do: Map.fetch!(english_subjects(), kind)

  @doc "The subject of the warning that the account will be deleted on `date`."
  @spec deletion_subject(language(), String.t()) :: String.t()
  def deletion_subject("de", date), do: "Dein Randogeddon-Konto wird am #{date} gelöscht"
  def deletion_subject(_language, date), do: "Your Randogeddon account will be deleted on #{date}"

  defp english_subjects do
    %{
      invitation: "Your invitation to Randogeddon",
      confirmation: "Confirm your new address for Randogeddon",
      address_change: "A new address was asked for your Randogeddon account",
      timed_out: "Your Randogeddon account is timed out",
      suspended: "Your Randogeddon account is suspended",
      let_in: "You can log in to Randogeddon again",
      removed: "Your Randogeddon account was deleted",
      password_reset: "A new password for your Randogeddon account",
      password_changed: "The password of your Randogeddon account was changed"
    }
  end

  defp german_subjects do
    %{
      invitation: "Deine Einladung zu Randogeddon",
      confirmation: "Bestätige deine neue Adresse für Randogeddon",
      address_change: "Für dein Randogeddon-Konto wurde eine neue Adresse angefordert",
      timed_out: "Dein Randogeddon-Konto ist vorübergehend gesperrt",
      suspended: "Dein Randogeddon-Konto ist gesperrt",
      let_in: "Du kannst dich wieder bei Randogeddon anmelden",
      removed: "Dein Randogeddon-Konto wurde gelöscht",
      password_reset: "Ein neues Passwort für dein Randogeddon-Konto",
      password_changed: "Das Passwort deines Randogeddon-Kontos wurde geändert"
    }
  end

  @doc "An invitation: the sign-up `link`, working `valid_days`."
  @spec invitation(language(), String.t(), integer()) :: String.t()
  def invitation("de", link, valid_days) do
    """
    Hallo,

    du wurdest zu Randogeddon eingeladen, wo die Archipelago-Sessions deiner Gruppe verfolgt werden. Wähle hier deinen
    Namen und dein Passwort:

    #{link}

    Der Link funktioniert einmal, #{valid_days} Tage lang. Wenn du diese Mail nicht erwartet hast, kannst du sie
    ignorieren.
    """
  end

  def invitation(_language, link, valid_days) do
    """
    Hi,

    you've been invited to Randogeddon, where your group's Archipelago sessions are tracked. Choose your name and
    password here:

    #{link}

    The link works once, for #{valid_days} days. If you didn't expect this mail, you can ignore it.
    """
  end

  @doc "The confirmation of a new address: its `link`, working `valid_days`."
  @spec confirmation(language(), String.t(), String.t(), integer()) :: String.t()
  def confirmation("de", name, link, valid_days) do
    """
    Hallo #{name},

    um diese Adresse für dein Randogeddon-Konto zu nutzen, öffne diesen Link:

    #{link}

    Der Link funktioniert einmal, #{valid_days} Tage lang. Bis dahin bleibt deine alte Adresse. Wenn du das nicht
    angefordert hast, kannst du diese Mail ignorieren.
    """
  end

  def confirmation(_language, name, link, valid_days) do
    """
    Hi #{name},

    to use this address for your Randogeddon account, open this link:

    #{link}

    The link works once, for #{valid_days} days. Until then your old address stays. If you didn't ask for this, you can
    ignore this mail.
    """
  end

  @doc "To the account's address so far, when another one (`new_address`) is asked for."
  @spec address_change(language(), String.t(), String.t()) :: String.t()
  def address_change("de", name, new_address) do
    """
    Hallo #{name},

    jemand, der in deinem Randogeddon-Konto angemeldet ist, möchte dessen E-Mail-Adresse zu #{new_address} ändern. Sie
    ändert sich, sobald der Link geöffnet wird, der dorthin ging.

    Wenn du das warst, ist nichts zu tun. Wenn nicht, ändere sofort dein Passwort in deinen Einstellungen: Das beendet
    jede Anmeldung deines Kontos.
    """
  end

  def address_change(_language, name, new_address) do
    """
    Hi #{name},

    someone logged in to your Randogeddon account asked to change its e-mail address to #{new_address}. It changes once
    the link sent there is opened.

    If that was you, there is nothing to do. If not, change your password in your settings right away: that ends
    every login of your account.
    """
  end

  @doc "The warning that the account will be deleted on `date`; `settings_link` where to keep it."
  @spec deletion_warning(language(), String.t(), String.t(), String.t()) :: String.t()
  def deletion_warning("de", name, date, settings_link) do
    """
    Hallo #{name},

    wie du es bei der Registrierung gewählt hast, wird dein Randogeddon-Konto am #{date} gelöscht, weil deine letzte
    Session schon eine Weile vorbei ist. Deine Sessions bleiben, mit deinem Namen darin; nur das Konto geht
    (Anmeldung, E-Mail-Adresse, Einstellungen).

    Um es zu behalten, wähle in deinen Einstellungen einen längeren Zeitraum oder "nie":

    #{settings_link}

    Eine neue Session, in der du mitspielst, schiebt das Löschen auch hinaus.
    """
  end

  def deletion_warning(_language, name, date, settings_link) do
    """
    Hi #{name},

    as you chose when you signed up, your Randogeddon account will be deleted on #{date}, since your last session
    ended a while ago. Your sessions stay, with your name in them; only the account goes (login, e-mail address,
    settings).

    To keep it, choose a longer period or "never" in your settings:

    #{settings_link}

    A new session you play in postpones the deletion too.
    """
  end

  @doc "An Administrator keeps the account out: `until` when (`nil`: suspended), and why if they said."
  @spec kept_out(language(), String.t(), String.t() | nil, String.t() | nil) :: String.t()
  def kept_out("de", name, until, reason) do
    since =
      if until,
        do: "ein Administrator hat dein Randogeddon-Konto bis #{until} gesperrt. Bis dahin",
        else: "ein Administrator hat dein Randogeddon-Konto gesperrt. Bis die Sperre aufgehoben wird,"

    told = reason("de", reason)

    """
    Hallo #{name},

    #{since}
    kannst du dich nicht anmelden, und deine Anmeldungen (auch die von Randogeddon Bridge) sind beendet.#{told}

    Deine Sessions laufen weiter, und deine Spiele bleiben verbunden.
    """
  end

  def kept_out(_language, name, until, reason) do
    since =
      if until,
        do: "an Administrator has timed your Randogeddon account out until #{until}. Until then",
        else: "an Administrator has suspended your Randogeddon account. Until that is lifted"

    """
    Hi #{name},

    #{since}
    you can't log in, and your logins (Randogeddon Bridge's too) have ended.#{reason("en", reason)}

    Your sessions go on, and your games stay connected.
    """
  end

  @doc "They can log in again (taken back before its time)."
  @spec let_in(language(), String.t()) :: String.t()
  def let_in("de", name) do
    """
    Hallo #{name},

    ein Administrator hat die Sperre deines Randogeddon-Kontos aufgehoben: Du kannst dich wie zuvor anmelden.
    """
  end

  def let_in(_language, name) do
    """
    Hi #{name},

    an Administrator has let your Randogeddon account in again: you can log in as before.
    """
  end

  @doc "An Administrator deleted the account, maybe saying why."
  @spec removed(language(), String.t(), String.t() | nil) :: String.t()
  def removed("de", name, reason) do
    """
    Hallo #{name},

    ein Administrator hat dein Randogeddon-Konto gelöscht (Anmeldung, E-Mail-Adresse, Einstellungen). Deine Sessions
    bleiben, mit deinem Namen darin.#{reason("de", reason)}
    """
  end

  def removed(_language, name, reason) do
    """
    Hi #{name},

    an Administrator has deleted your Randogeddon account (login, e-mail address, settings). Your sessions stay, with
    your name in them.#{reason("en", reason)}
    """
  end

  @doc "A link that sets a new password: it works once, `valid_minutes` long, until `until`."
  @spec password_reset(language(), String.t(), String.t(), integer(), String.t()) :: String.t()
  def password_reset("de", name, link, valid_minutes, until) do
    minutes = valid_minutes

    """
    Hallo #{name},

    jemand möchte das Passwort deines Randogeddon-Kontos zurücksetzen. Um ein neues zu wählen, öffne diesen Link:

    #{link}

    Der Link funktioniert einmal, #{minutes} Minuten lang (bis #{until}). Deine Zwei-Faktor-Anmeldung bleibt, wie sie
    ist.

    Wenn du das nicht angefordert hast, kannst du diese Mail ignorieren: Dein Passwort bleibt, wie es ist.
    """
  end

  def password_reset(_language, name, link, valid_minutes, until) do
    """
    Hi #{name},

    someone asked to reset the password of your Randogeddon account. To choose a new one, open this link:

    #{link}

    The link works once, for #{valid_minutes} minutes (until #{until}). Your two-factor login stays as it is.

    If you didn't ask for this, you can ignore this mail: your password stays as it is.
    """
  end

  @doc "The password was set anew with such a link, `at` then; every login ended."
  @spec password_changed(language(), String.t(), String.t()) :: String.t()
  def password_changed("de", name, at) do
    """
    Hallo #{name},

    das Passwort deines Randogeddon-Kontos wurde mit einem Link aus einer Mail an diese Adresse neu gesetzt (#{at}).
    Jede Anmeldung deines Kontos ist beendet (auch die von Randogeddon Bridge).

    Wenn du das warst, ist nichts zu tun. Wenn nicht, kann jemand deine Mails lesen: Sichere dein Postfach und setze
    dein Passwort danach erneut über die Anmeldeseite zurück.
    """
  end

  def password_changed(_language, name, at) do
    """
    Hi #{name},

    the password of your Randogeddon account was set anew with a link from a mail to this address (#{at}). Every
    login of your account has ended (Randogeddon Bridge's too).

    If that was you, there is nothing to do. If not, someone can read your mail: secure your mailbox, then reset
    your password again from the login page.
    """
  end

  # The reason an Administrator gave, as a paragraph of its own; nothing without one
  defp reason(language, reason) do
    cond do
      reason == nil or String.trim(reason) == "" -> ""
      language == "de" -> "\n\nDer angegebene Grund: #{reason}"
      true -> "\n\nThe reason given: #{reason}"
    end
  end
end
