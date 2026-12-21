defmodule Randogeddon.Tracker.Accounts.LoginAttempts do
  @moduledoc """
  Wrong passwords and wrong two-factor codes per account, whatever address they come from (the rate limit counts per
  address; Limits.kt's `LoginAttempts`): after 10 within 10 minutes that account's step is refused until the oldest of
  them is 10 minutes old. Counted by the name as typed (an unknown one too, so the answer doesn't tell whether it
  exists), the codes by the account. An Agent, by its name (`server`); in memory.
  """

  use Agent

  alias Randogeddon.Tracker.Accounts.Counts
  alias Randogeddon.Tracker.Accounts.Text

  @max 10
  @window_ms 10 * 60 * 1000

  @doc "Starts the counts; `name:` its name (default: this module's)."
  @spec start_link(keyword()) :: Agent.on_start()
  def start_link(options \\ []) do
    Agent.start_link(fn -> Counts.new(@window_ms) end, name: Keyword.get(options, :name, __MODULE__))
  end

  @doc "How many wrong tries hold a login up."
  @spec max() :: pos_integer()
  def max, do: @max

  @doc "Whether `key`'s step is refused for now."
  @spec blocked?(Agent.agent(), String.t(), integer()) :: boolean()
  def blocked?(server, key, now \\ System.system_time(:millisecond)) do
    Agent.get_and_update(server, &Counts.of(&1, key, now)) >= @max
  end

  @doc "A wrong try of `key`."
  @spec failed(Agent.agent(), String.t(), integer()) :: :ok
  def failed(server, key, now \\ System.system_time(:millisecond)) do
    Agent.update(server, &Counts.add(&1, key, now))
  end

  @doc "The key of a password try for the name (or address) as typed."
  @spec password(String.t()) :: String.t()
  def password(name), do: "password:" <> (name |> String.trim() |> String.downcase() |> Text.take(300))

  @doc """
  The key of a password try for the account `id`, at the login and at a password change: beside the name as typed
  (`password/1`), so its name and its address share one count.
  """
  @spec account_password(String.t()) :: String.t()
  def account_password(id), do: "password-of:" <> id

  @doc "The key of a two-factor code try for the account `id`."
  @spec code(String.t()) :: String.t()
  def code(id), do: "code:" <> id
end
