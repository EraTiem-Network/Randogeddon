defmodule Randogeddon.Tracker.Accounts.Mails do
  @moduledoc """
  The mails Randogeddon sends, plain text, in the recipient's language (Mail.kt's `Mails`; their words:
  `MailTexts`). `language`: `"en"` or `"de"`.
  """

  alias Randogeddon.Tracker.Accounts.Mail
  alias Randogeddon.Tracker.Accounts.MailTexts

  @doc "An invitation to `to`; `account`: the invited account's ID, for the log."
  @spec invitation(String.t(), String.t(), integer(), String.t(), String.t()) :: Mail.t()
  def invitation(to, link, valid_days, language, account \\ "") do
    text = MailTexts.invitation(language, link, valid_days)
    %Mail{to: to, subject: MailTexts.subject(language, :invitation), text: text, about: account}
  end

  @doc "The confirmation of a new address."
  @spec email_confirmation(String.t(), String.t(), String.t(), integer(), String.t()) :: Mail.t()
  def email_confirmation(to, name, link, valid_days, language) do
    text = MailTexts.confirmation(language, name, link, valid_days)
    %Mail{to: to, subject: MailTexts.subject(language, :confirmation), text: text, about: name}
  end

  @doc "To the address so far, when `new_address` is asked for."
  @spec address_change(String.t(), String.t(), String.t(), String.t()) :: Mail.t()
  def address_change(to, name, new_address, language) do
    text = MailTexts.address_change(language, name, new_address)
    %Mail{to: to, subject: MailTexts.subject(language, :address_change), text: text, about: name}
  end

  @doc "Timed out `until` (a time as `LoginService.time_for/2` gives it) or suspended (`nil`), maybe with a reason."
  @spec kept_out(String.t(), String.t(), String.t() | nil, String.t() | nil, String.t()) :: Mail.t()
  def kept_out(to, name, until, reason, language) do
    subject = MailTexts.subject(language, if(until, do: :timed_out, else: :suspended))
    %Mail{to: to, subject: subject, text: MailTexts.kept_out(language, name, until, reason), about: name}
  end

  @doc "Let in again."
  @spec let_in(String.t(), String.t(), String.t()) :: Mail.t()
  def let_in(to, name, language) do
    %Mail{to: to, subject: MailTexts.subject(language, :let_in), text: MailTexts.let_in(language, name), about: name}
  end

  @doc "Deleted by an Administrator, maybe with a reason."
  @spec removed(String.t(), String.t(), String.t() | nil, String.t()) :: Mail.t()
  def removed(to, name, reason, language) do
    text = MailTexts.removed(language, name, reason)
    %Mail{to: to, subject: MailTexts.subject(language, :removed), text: text, about: name}
  end

  @doc "The warning before the automatic deletion on `deletes_on`."
  @spec deletion_warning(String.t(), String.t(), String.t(), String.t(), String.t()) :: Mail.t()
  def deletion_warning(to, name, deletes_on, settings_link, language) do
    text = MailTexts.deletion_warning(language, name, deletes_on, settings_link)
    %Mail{to: to, subject: MailTexts.deletion_subject(language, deletes_on), text: text, about: name}
  end

  @doc "A link that sets a new password, working `valid_minutes` until `until`."
  @spec password_reset(String.t(), String.t(), String.t(), integer(), String.t(), String.t()) :: Mail.t()
  def password_reset(to, name, link, valid_minutes, until, language) do
    text = MailTexts.password_reset(language, name, link, valid_minutes, until)
    %Mail{to: to, subject: MailTexts.subject(language, :password_reset), text: text, about: name}
  end

  @doc "The password was set anew with such a link, `at` then."
  @spec password_changed(String.t(), String.t(), String.t(), String.t()) :: Mail.t()
  def password_changed(to, name, at, language) do
    text = MailTexts.password_changed(language, name, at)
    %Mail{to: to, subject: MailTexts.subject(language, :password_changed), text: text, about: name}
  end
end
