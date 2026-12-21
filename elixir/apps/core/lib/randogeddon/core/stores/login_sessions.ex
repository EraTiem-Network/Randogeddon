defmodule Randogeddon.Core.Stores.LoginSessions do
  @moduledoc """
  Logged-in browsers and bridge keys, by the SHA-256 of their token (AccountStores.kt's `LoginSessionStore`). `method`:
  how the login was made (`password`, `oidc`, `link`, `bridge`).
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.AccountRows

  defmodule LoginRow do
    @moduledoc "A login as a list shows it: by the hash of its token (AccountStores.kt's `LoginRow`)."

    @enforce_keys [:token_hash, :created_at, :expires_at, :last_used_at]
    defstruct [:token_hash, :created_at, :expires_at, :last_used_at]

    @type t :: %__MODULE__{
            token_hash: String.t(),
            created_at: DateTime.t(),
            expires_at: DateTime.t(),
            last_used_at: DateTime.t() | nil
          }
  end

  @insert "INSERT INTO login_sessions (token_hash, user_id, created_at, expires_at, method, provider_session) " <>
            "VALUES ($1, $2, $3, $4, $5, $6)"
  @alive "user_id = $1 AND method = $2 AND expires_at > $3"
  # How often at most a login's use is noted (AccountStores.kt's `touch`: 5 minutes)
  @touch_every_ms 5 * 60 * 1000

  @doc """
  A login `token_hash` of `user_id` until `expires_at`. Options: `now`, `method` (`password`), `provider_session` (its
  session at the provider, for a login through it).
  """
  @spec create(String.t(), String.t(), DateTime.t(), keyword()) :: :ok
  def create(token_hash, user_id, expires_at, options \\ []) do
    now = Keyword.get(options, :now, DateTime.utc_now())
    method = Keyword.get(options, :method, "password")

    Database.transaction(fn ->
      insert(token_hash, user_id, expires_at, now, method, options[:provider_session])
    end)
  end

  @doc """
  As `create/4`, unless `user_id` has `most` logins of `method` already that haven't expired: `false` then, and none is
  made. Counted and made in one transaction with the user's row locked, so logins made at the same moment can't pass
  `most` together.
  """
  @spec create_within(pos_integer(), String.t(), String.t(), DateTime.t(), DateTime.t(), String.t()) :: boolean()
  def create_within(most, token_hash, user_id, expires_at, now \\ DateTime.utc_now(), method \\ "password") do
    Database.transaction(fn ->
      :ok = AccountRows.lock_user(user_id)
      count = "SELECT count(*) FROM login_sessions WHERE #{@alive}"
      [[has]] = Database.rows(count, [AccountRows.raw(user_id), method, AccountRows.stored(now)])

      if has >= most do
        false
      else
        :ok = insert(token_hash, user_id, expires_at, now, method, nil)
        true
      end
    end)
  end

  @doc """
  Ends the logins of `method` that came from the provider's session `provider_session`; with `user_id` also that
  user's logins of `method` without one (made before it was kept). How many ended.
  """
  @spec delete_of_provider_session(String.t(), String.t(), String.t() | nil) :: non_neg_integer()
  def delete_of_provider_session(method, provider_session, nil) do
    statement = "DELETE FROM login_sessions WHERE method = $1 AND provider_session = $2"
    Database.transaction(fn -> AccountRows.count(statement, [method, provider_session]) end)
  end

  def delete_of_provider_session(method, provider_session, user_id) do
    statement =
      "DELETE FROM login_sessions WHERE (method = $1 AND provider_session = $2) OR " <>
        "(method = $1 AND user_id = $3 AND provider_session IS NULL)"

    Database.transaction(fn -> AccountRows.count(statement, [method, provider_session, AccountRows.raw(user_id)]) end)
  end

  @doc """
  Ends `user_id`'s logins made by one of `methods`, all but `keep` (a token's hash; `nil`: all of them). How many
  ended.
  """
  @spec delete_others(String.t(), [String.t()], String.t() | nil) :: non_neg_integer()
  def delete_others(user_id, methods, keep \\ nil) do
    theirs = "DELETE FROM login_sessions WHERE user_id = $1 AND method = ANY($2)"
    raw = AccountRows.raw(user_id)

    {statement, params} =
      if keep == nil, do: {theirs, [raw, methods]}, else: {theirs <> " AND token_hash <> $3", [raw, methods, keep]}

    Database.transaction(fn -> AccountRows.count(statement, params) end)
  end

  @doc "Ends all of `user_id`'s logins made by `method`. How many ended."
  @spec delete_of(String.t(), String.t()) :: non_neg_integer()
  def delete_of(user_id, method) do
    statement = "DELETE FROM login_sessions WHERE user_id = $1 AND method = $2"
    Database.transaction(fn -> AccountRows.count(statement, [AccountRows.raw(user_id), method]) end)
  end

  @doc "The user of a login that hasn't expired yet."
  @spec user_of(String.t(), DateTime.t()) :: String.t() | nil
  def user_of(token_hash, now \\ DateTime.utc_now()) do
    case login_of(token_hash, now) do
      {user_id, _method} -> user_id
      nil -> nil
    end
  end

  @doc "The user of a login that hasn't expired yet, and how it was made."
  @spec login_of(String.t(), DateTime.t()) :: {String.t(), String.t()} | nil
  def login_of(token_hash, now \\ DateTime.utc_now()) do
    statement = "SELECT user_id, method FROM login_sessions WHERE token_hash = $1 AND expires_at > $2"

    Database.transaction(fn ->
      case Database.rows(statement, [token_hash, AccountRows.stored(now)]) do
        [[user_id, method]] -> {AccountRows.id(user_id), method}
        _ -> nil
      end
    end)
  end

  @doc "Ends the login `token_hash`."
  @spec delete(String.t()) :: :ok
  def delete(token_hash) do
    Database.transaction(fn ->
      _ = Database.rows("DELETE FROM login_sessions WHERE token_hash = $1", [token_hash])
      :ok
    end)
  end

  @doc "Removes the logins that expired. How many."
  @spec delete_expired(DateTime.t()) :: non_neg_integer()
  def delete_expired(now \\ DateTime.utc_now()) do
    statement = "DELETE FROM login_sessions WHERE expires_at < $1"
    Database.transaction(fn -> AccountRows.count(statement, [AccountRows.stored(now)]) end)
  end

  @doc "`user_id`'s logins made by `method` that haven't expired, newest first."
  @spec logins(String.t(), String.t(), DateTime.t()) :: [LoginRow.t()]
  def logins(user_id, method, now \\ DateTime.utc_now()) do
    statement =
      "SELECT token_hash, created_at, expires_at, last_used_at FROM login_sessions WHERE #{@alive} " <>
        "ORDER BY created_at DESC"

    Database.transaction(fn ->
      statement
      |> Database.rows([AccountRows.raw(user_id), method, AccountRows.stored(now)])
      |> Enum.map(fn [token_hash, created_at, expires_at, last_used_at] ->
        %LoginRow{
          token_hash: token_hash,
          created_at: AccountRows.time(created_at),
          expires_at: AccountRows.time(expires_at),
          last_used_at: AccountRows.time(last_used_at)
        }
      end)
    end)
  end

  @doc "Notes that the login was used `now`, unless that was noted less than `every_ms` before."
  @spec touch(String.t(), DateTime.t(), non_neg_integer()) :: :ok
  def touch(token_hash, now \\ DateTime.utc_now(), every_ms \\ @touch_every_ms) do
    statement =
      "UPDATE login_sessions SET last_used_at = $2 WHERE token_hash = $1 AND " <>
        "(last_used_at IS NULL OR last_used_at < $3)"

    before = DateTime.add(now, -every_ms, :millisecond)

    Database.transaction(fn ->
      _ = Database.rows(statement, [token_hash, AccountRows.stored(now), AccountRows.stored(before)])
      :ok
    end)
  end

  @doc "Ends `user_id`'s login `token_hash` (not someone else's; LoginSessionStore's `delete(userId, tokenHash)`)."
  @spec delete_own(String.t(), String.t()) :: boolean()
  def delete_own(user_id, token_hash) do
    statement = "DELETE FROM login_sessions WHERE token_hash = $1 AND user_id = $2"
    Database.transaction(fn -> AccountRows.count(statement, [token_hash, AccountRows.raw(user_id)]) > 0 end)
  end

  @doc "Ends `user_id`'s oldest logins made by `method` beyond the newest `keep`. How many ended."
  @spec keep_newest(String.t(), String.t(), non_neg_integer()) :: non_neg_integer()
  def keep_newest(user_id, method, keep) do
    statement = "SELECT token_hash FROM login_sessions WHERE user_id = $1 AND method = $2 ORDER BY created_at DESC"

    Database.transaction(fn ->
      case statement |> Database.rows([AccountRows.raw(user_id), method]) |> Enum.drop(keep) do
        [] -> 0
        old -> AccountRows.count("DELETE FROM login_sessions WHERE token_hash = ANY($1)", [List.flatten(old)])
      end
    end)
  end

  defp insert(token_hash, user_id, expires_at, now, method, provider_session) do
    values = [token_hash, AccountRows.raw(user_id), AccountRows.stored(now), AccountRows.stored(expires_at), method]
    _ = Database.rows(@insert, values ++ [provider_session])
    :ok
  end
end
