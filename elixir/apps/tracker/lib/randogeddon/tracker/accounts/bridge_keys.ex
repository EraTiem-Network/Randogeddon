defmodule Randogeddon.Tracker.Accounts.BridgeKeys do
  @moduledoc """
  Keys of Randogeddon Bridge (BridgeKeys.kt): each a login of its own kind (`bridge`, 30 days like the others), sent
  by the app as a bearer token and only taken on `/bridge/…` (never as the cookie). Stored as their SHA-256, like the
  cookie tokens; a new password ends them with every other login.

  Which keys were noted as used within 5 minutes is an Agent's (the context's `bridge_keys`): a bridge asks every few
  seconds, the database gets the note at most once in that time (in memory, so a restart notes each key again).
  """

  use Agent

  require Logger

  alias Randogeddon.Core.Stores.LoginSessions
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.AccountProblemError
  alias Randogeddon.Tracker.Accounts.Context
  alias Randogeddon.Tracker.Accounts.ExpiringMap
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.Tokens
  alias Randogeddon.Tracker.Accounts.Views
  alias Randogeddon.Tracker.Accounts.Views.BridgeKey
  alias Randogeddon.Tracker.Accounts.Views.BridgeKeyView

  # What a key starts with, so it is told apart from a cookie token (and found by secret scanners)
  @prefix "rgb_"
  # The first characters of a key's hash that name it in the list (enough to tell a person's keys apart)
  @id_length 16
  # The most keys one account has at once
  @max_keys 10
  # How often at most a key's last use is noted
  @touch_every_ms 5 * 60 * 1000

  @doc "Starts the notes of the keys used; `name:` its name (default: this module's)."
  @spec start_link(keyword()) :: Agent.on_start()
  def start_link(options \\ []) do
    Agent.start_link(fn -> ExpiringMap.new(@touch_every_ms) end, name: Keyword.get(options, :name, __MODULE__))
  end

  @doc "What a key starts with."
  @spec prefix() :: String.t()
  def prefix, do: @prefix

  @doc "The most keys one account has at once."
  @spec max_keys() :: pos_integer()
  def max_keys, do: @max_keys

  @doc "A new key for `user`, shown once; `AccountProblemError` (409, `too_many_keys`) once they have 10."
  @spec make(User.t(), DateTime.t()) :: BridgeKey.t()
  def make(%User{} = user, now \\ DateTime.utc_now()) do
    key = @prefix <> Tokens.new_token(48)
    bridge = LoginService.method(:bridge)
    expires = DateTime.add(now, LoginService.login_duration(bridge), :millisecond)
    # Counted and made at once: keys asked for at the same moment don't pass the limit together
    made = LoginSessions.create_within(@max_keys, Tokens.token_hash(key), user.id, expires, now, bridge)
    if not made, do: AccountProblemError.raise!(409, :too_many_keys, max: @max_keys)
    Logger.info("#{user.name} made a bridge key")
    %BridgeKey{key: key, expires_at: Views.millis(expires)}
  end

  @doc "The user of `key`, if it is a bridge key that hasn't ended or expired; notes that it was used."
  @spec user_of(Context.t(), String.t(), DateTime.t()) :: User.t() | nil
  def user_of(%Context{} = context, key, now \\ DateTime.utc_now()) do
    hash = Tokens.token_hash(key)
    bridge = LoginService.method(:bridge)

    with true <- String.starts_with?(key, @prefix),
         {id, ^bridge} <- LoginSessions.login_of(hash, now),
         %User{} = user <- Users.find_active(id),
         false <- User.kept_out?(user, now) do
      millis = DateTime.to_unix(now, :millisecond)
      first = Agent.get_and_update(context.bridge_keys, &ExpiringMap.put_new(&1, hash, true, millis))
      if first, do: LoginSessions.touch(hash, now, @touch_every_ms)
      %{user | login_method: bridge}
    else
      _ -> nil
    end
  end

  @doc "`user`'s keys that haven't expired, newest first."
  @spec list(User.t()) :: [BridgeKeyView.t()]
  def list(%User{} = user) do
    user.id
    |> LoginSessions.logins(LoginService.method(:bridge))
    |> Enum.map(fn login ->
      %BridgeKeyView{
        id: String.slice(login.token_hash, 0, @id_length),
        created_at: Views.millis(login.created_at),
        expires_at: Views.millis(login.expires_at),
        last_used_at: Views.millis(login.last_used_at)
      }
    end)
  end

  @doc "Ends `user`'s key `id` (from `list/1`); whether there was one."
  @spec end_key(User.t(), String.t()) :: boolean()
  def end_key(%User{} = user, id) do
    found =
      if String.length(id) == @id_length do
        user.id
        |> LoginSessions.logins(LoginService.method(:bridge))
        |> Enum.find(&String.starts_with?(&1.token_hash, id))
      end

    ended = found != nil and LoginSessions.delete_own(user.id, found.token_hash)
    if ended, do: Logger.info("#{user.name} ended a bridge key")
    ended
  end

  @doc "The app's logout: ends `key` itself."
  @spec logout(User.t(), String.t()) :: :ok
  def logout(%User{} = user, key) do
    _ = LoginSessions.delete_own(user.id, Tokens.token_hash(key))
    Logger.info("#{user.name} logged the bridge out")
  end
end
