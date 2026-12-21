defmodule Randogeddon.Tracker.Accounts.MailLimits do
  @moduledoc """
  Mails an account makes the server send (invitations, the confirmation of a new address; Limits.kt's `MailLimits`):
  at most 10 in 10 minutes and 40 a day each, so nobody sends mail to strangers in the server's name at will. An Agent,
  by its name (`server`); in memory.
  """

  use Agent

  alias Randogeddon.Tracker.Accounts.AccountProblemError
  alias Randogeddon.Tracker.Accounts.Counts

  @soon 10
  @daily 40
  @soon_ms 10 * 60 * 1000
  @day_ms 24 * 60 * 60 * 1000

  @doc "Starts the counts; `name:` its name (default: this module's)."
  @spec start_link(keyword()) :: Agent.on_start()
  def start_link(options \\ []) do
    name = Keyword.get(options, :name, __MODULE__)
    Agent.start_link(fn -> {Counts.new(@soon_ms), Counts.new(@day_ms)} end, name: name)
  end

  @doc "The most mails in 10 minutes."
  @spec soon() :: pos_integer()
  def soon, do: @soon

  @doc "The most mails a day."
  @spec daily() :: pos_integer()
  def daily, do: @daily

  @doc """
  Counts a mail of `sender` (an account's ID: a new name doesn't start afresh), or a try that would have sent one;
  raises `AccountProblemError` (429, `too_many_mails`) past a limit.
  """
  @spec count(Agent.agent(), String.t(), integer()) :: :ok
  def count(server, sender, now \\ System.system_time(:millisecond)) do
    counted = Agent.get_and_update(server, &count_in(&1, sender, now))
    if counted, do: :ok, else: AccountProblemError.raise!(429, :too_many_mails)
  end

  defp count_in({soon, daily}, sender, now) do
    {in_soon, soon} = Counts.of(soon, sender, now)
    {in_daily, daily} = Counts.of(daily, sender, now)

    if in_soon >= @soon or in_daily >= @daily do
      {false, {soon, daily}}
    else
      {true, {Counts.add(soon, sender, now), Counts.add(daily, sender, now)}}
    end
  end
end
