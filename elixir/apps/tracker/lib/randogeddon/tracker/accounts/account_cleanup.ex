defmodule Randogeddon.Tracker.Accounts.AccountCleanup do
  @moduledoc """
  The automatic deletion of accounts (AccountCleanup.kt): when an account is due (`deletes_at/2`), what to do with it
  now (`cleanup_step/2`), and a process that warns and deletes the accounts whose time has come every 6 hours (with the
  expired logins and password reset links: Kotlin's `cleanUp` loops of `LoginService` and `PasswordResets`).

  The process is not started by the tracker in this step: it refreshes the live sessions first (`Context`'s
  `refresh_sessions`), which come with a later step; `run_once/2` is what it does.
  """

  use GenServer

  require Logger

  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.Stores.Users.AccountActivity
  alias Randogeddon.Tracker.Accounts.AutoDelete
  alias Randogeddon.Tracker.Accounts.Context
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.Mails
  alias Randogeddon.Tracker.Accounts.PasswordResets
  alias Randogeddon.Tracker.Accounts.Preferences
  alias Randogeddon.Tracker.Accounts.TimeZones

  @day_seconds 24 * 60 * 60

  # The warning mail goes out this long before an account is deleted; at least this long between the warning and the
  # deletion (for the 2-week period, warned right away)
  @warning_days 14
  @after_warning_days 2

  @every_ms 6 * 60 * 60 * 1000

  @months ~w(January February March April May June July August September October November December)

  @type step :: :nothing | :warn | :unwarn | :delete

  @doc "How many days before the deletion the warning goes out."
  @spec warning_days() :: pos_integer()
  def warning_days, do: @warning_days

  @doc """
  When `activity`'s account is deleted by itself, as of `now`: its period after the end of the user's last session
  (or the sign-up, without one); `nil` while they play in a session that isn't finished, or with `never`. Never before
  the user had the time to read the warning.
  """
  @spec deletes_at(AccountActivity.t(), DateTime.t()) :: DateTime.t() | nil
  def deletes_at(%AccountActivity{} = activity, _now \\ DateTime.utc_now()) do
    days = AutoDelete.days(activity.user.auto_delete)
    since = activity.last_session_end || activity.user.signed_up_at

    if days != nil and not activity.playing and since != nil do
      due = DateTime.add(since, days * @day_seconds, :second)
      warned = if activity.user.email != nil, do: activity.warned_at

      if warned,
        do: later(due, DateTime.add(warned, @after_warning_days * @day_seconds, :second)),
        else: due
    end
  end

  defp later(one, other), do: if(DateTime.compare(one, other) == :lt, do: other, else: one)

  @doc """
  The next step for `activity`'s account: warn 14 days before its deletion (once; again after it moved later), delete
  when it's due. A user without an address can't be warned and is deleted when due.
  """
  @spec cleanup_step(AccountActivity.t(), DateTime.t()) :: step()
  def cleanup_step(%AccountActivity{} = activity, now \\ DateTime.utc_now()) do
    due = deletes_at(activity, now)
    can_warn = activity.user.email != nil

    cond do
      due == nil or DateTime.compare(now, DateTime.add(due, -@warning_days * @day_seconds, :second)) == :lt ->
        if activity.warned_at != nil, do: :unwarn, else: :nothing

      can_warn and activity.warned_at == nil ->
        :warn

      DateTime.compare(now, due) != :lt ->
        :delete

      true ->
        :nothing
    end
  end

  @doc """
  Warns and deletes the accounts whose time has come, as of `now`; one that fails (the database a moment away) doesn't
  keep the others from their step.
  """
  @spec run_once(Context.t(), DateTime.t()) :: :ok
  def run_once(%Context{} = context, now \\ DateTime.utc_now()) do
    # The sessions' finish state, as the database has it now
    _ = context.refresh_sessions.()

    Enum.each(Users.activity(), fn activity ->
      try do
        step(context, activity, now)
      rescue
        error ->
          who = activity.user.name || activity.user.id
          Logger.warning("Could not clean up the account of #{who}: #{Exception.message(error)}")
      end
    end)
  end

  defp step(context, %AccountActivity{user: user} = activity, now) do
    # With single sign-on, Administrators' accounts go when the provider deletes them (its webhook)
    if context.config.oidc != nil and user.administrator do
      :ok
    else
      case cleanup_step(activity, now) do
        :nothing -> :ok
        :unwarn -> Users.mark_warned(user.id, nil)
        :warn -> warn(context, activity, now)
        :delete -> delete(user, now)
      end
    end
  end

  defp warn(context, %AccountActivity{user: user} = activity, now) do
    due = deletes_at(%{activity | warned_at: now}, now)

    if due != nil and user.email != nil do
      language = Preferences.language_or(user.language, Preferences.default_language())
      # The day in their time zone (UTC without one)
      date = date(due, LoginService.zone_of(user.time_zone), language)
      link = "#{context.config.public_url}/#/settings"
      mail = Mails.deletion_warning(user.email, user.name || "", date, link, language)

      case context.mailer.(mail) do
        :ok -> Users.mark_warned(user.id, now)
        {:error, reason} -> Logger.warning("Could not warn #{user.name} about the deletion: #{reason}")
      end
    end
  end

  defp delete(user, now) do
    :ok = Users.delete(user.id, now)
    Logger.info("Deleted the account of #{user.name} (auto-deletion: #{AutoDelete.label(user.auto_delete)})")
  end

  @doc "The day of `at` in `zone` (`nil`: UTC) as the mail gives it: `5 March 2027`, in German `05.03.2027`."
  @spec date(DateTime.t(), String.t() | nil, String.t()) :: String.t()
  def date(at, zone, language) do
    offset = if zone, do: TimeZones.offset(zone, at) || 0, else: 0
    local = at |> DateTime.add(offset, :second) |> DateTime.to_date()

    if Preferences.numeric_dates?(language),
      do: Calendar.strftime(local, "%d.%m.%Y"),
      else: "#{local.day} #{Enum.at(@months, local.month - 1)} #{local.year}"
  end

  @doc """
  Starts the schedule: every 6 hours (the first time at once) the expired logins and password reset links go, and
  `run_once/2`. Options: `context:` (required), `name:`.
  """
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(options) do
    GenServer.start_link(__MODULE__, Keyword.fetch!(options, :context), name: Keyword.get(options, :name, __MODULE__))
  end

  @impl GenServer
  def init(%Context{} = context) do
    send(self(), :run)
    {:ok, context}
  end

  @impl GenServer
  def handle_info(:run, context) do
    _ = attempt("remove the expired logins", &LoginService.clean_up/0)
    _ = attempt("remove the password reset links that ran out", &PasswordResets.clean_up/0)
    _ = attempt("clean up the accounts", fn -> run_once(context) end)
    _ = Process.send_after(self(), :run, @every_ms)
    {:noreply, context}
  end

  defp attempt(what, work) do
    work.()
  rescue
    error -> Logger.warning("Could not #{what}: #{Exception.message(error)}")
  end
end
