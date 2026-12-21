defmodule Randogeddon.Tracker.Accounts.PendingLogins do
  @moduledoc """
  Logins whose password was right and that wait for the second step (a code, or setting it up; TwoFactor.kt's
  `PendingLogins`): by a random token (kept as its hash), for 5 minutes, at most 5 wrong codes. An Agent, by its name
  (`server`); in memory: a restart only means typing the password again.
  """

  use Agent

  alias Randogeddon.Tracker.Accounts.ExpiringMap
  alias Randogeddon.Tracker.Accounts.Tokens

  @valid_ms 5 * 60 * 1000
  @max_wrong_codes 5

  @doc "Starts the pending logins; `name:` its name (default: this module's)."
  @spec start_link(keyword()) :: Agent.on_start()
  def start_link(options \\ []) do
    Agent.start_link(fn -> ExpiringMap.new(@valid_ms) end, name: Keyword.get(options, :name, __MODULE__))
  end

  @doc "A pending login of `user_id`; its token."
  @spec create(Agent.agent(), String.t(), integer()) :: String.t()
  def create(server, user_id, now \\ System.system_time(:millisecond)) do
    token = Tokens.new_token()
    :ok = Agent.update(server, &ExpiringMap.put(&1, Tokens.token_hash(token), {user_id, 0}, now))
    token
  end

  @doc "Whose pending login `token` is; `nil` once it expired, was finished or had too many wrong codes."
  @spec user_of(Agent.agent(), String.t(), integer()) :: String.t() | nil
  def user_of(server, token, now \\ System.system_time(:millisecond)) do
    case Agent.get(server, &ExpiringMap.get(&1, Tokens.token_hash(token), now)) do
      {user_id, _wrong_codes} -> user_id
      nil -> nil
    end
  end

  @doc "A wrong code; after 5 the pending login is gone (the password is needed again)."
  @spec wrong_code(Agent.agent(), String.t()) :: :ok
  def wrong_code(server, token) do
    key = Tokens.token_hash(token)
    Agent.update(server, &count_wrong(&1, key))
  end

  @doc "The pending login is done (or given up)."
  @spec finish(Agent.agent(), String.t()) :: :ok
  def finish(server, token) do
    key = Tokens.token_hash(token)
    Agent.update(server, fn map -> map |> ExpiringMap.remove(key, 0) |> elem(1) end)
  end

  @doc "Every pending login of `user_id` is gone: its password is another one now."
  @spec forget(Agent.agent(), String.t()) :: :ok
  def forget(server, user_id) do
    Agent.update(server, &ExpiringMap.remove_if(&1, fn {owner, _wrong_codes} -> owner == user_id end))
  end

  # Whatever its age: an expired one has no user for user_of already
  defp count_wrong(map, key) do
    case ExpiringMap.peek(map, key) do
      {_user_id, wrong} when wrong + 1 >= @max_wrong_codes -> map |> ExpiringMap.remove(key, 0) |> elem(1)
      {user_id, wrong} -> ExpiringMap.replace(map, key, {user_id, wrong + 1})
      nil -> map
    end
  end
end
