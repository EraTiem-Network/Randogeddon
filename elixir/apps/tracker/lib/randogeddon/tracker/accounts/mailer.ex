defmodule Randogeddon.Tracker.Accounts.Mailer do
  @moduledoc """
  Sends the mails (Mail.kt's `MailSender`): through the SMTP server of the settings' `mail`, or only into the log
  without one (no `MAIL_HOST`). `{:error, reason}` if the mail server refused it or can't be reached (Kotlin's
  `IOException`); the reason names the step, never an address.
  """

  require Logger

  alias Randogeddon.Tracker.Accounts.Mail
  alias Randogeddon.Tracker.Accounts.Smtp
  alias Randogeddon.Tracker.Config.Mail, as: MailConfig

  @type send_fun :: (Mail.t() -> :ok | {:error, String.t()})

  @doc "The sending function of the settings `mail` (what the accounts' `Context` takes)."
  @spec for_config(MailConfig.t()) :: send_fun()
  def for_config(%MailConfig{} = config) do
    if String.trim(config.host) == "", do: Logger.warning("No MAIL_HOST: mails are only written to the log")
    &deliver(config, &1)
  end

  @doc "Sends `mail` through `config`'s server, or writes it to the log without one."
  @spec deliver(MailConfig.t(), Mail.t()) :: :ok | {:error, String.t()}
  def deliver(%MailConfig{} = config, %Mail{} = mail) do
    if String.trim(config.host) == "" do
      Logger.info("Mail to #{mail.to} (not sent, no MAIL_HOST): #{mail.subject}\n#{mail.text}")
    else
      config |> Smtp.send(config.from, mail) |> logged(mail)
    end
  end

  defp logged(:ok, mail) do
    who = if mail.about == "", do: "an address", else: mail.about
    Logger.info("Mail to #{who}: #{mail.subject}")
  end

  defp logged(error, _mail), do: error
end
