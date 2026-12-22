defmodule Randogeddon.Core.Stores.SessionRoles do
  @moduledoc """
  Who has which role in a session besides the players: Session-Managers (`manager`), support (`support`) and watchers
  (`watcher`), one role per person (SessionStores.kt's `SessionRoleStore`). By the session's public ID and the
  account's ID; whether someone may get a role is the caller's to check. The tracker's alone.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.AccountRows
  alias Randogeddon.Core.Stores.SessionRows

  @typedoc "What `leave/3` did: done, the person had no role there, or they are its last Session-Manager."
  @type leaving :: :done | :none | :last_manager

  @add "INSERT INTO session_roles (session_id, user_id, role, user_name, added_by, added_at) " <>
         "VALUES ($1, $2, $3, $4, $5, $6) ON CONFLICT DO NOTHING"
  @managed "SELECT count(*) FROM session_roles r JOIN sessions s ON s.id = r.session_id " <>
             "WHERE r.user_id = $1 AND r.role = 'manager' AND s.finished_at IS NULL"

  @doc """
  Gives `user_id` `role` in the session `public_id` (`name`: what it shows of them; `by`: who gave it); `false` if
  they have a role there already (the primary key decides: two at once give one `true`), or there is no such session.
  """
  @spec add(String.t(), String.t(), String.t(), String.t() | nil, String.t() | nil, DateTime.t()) :: boolean()
  def add(public_id, user_id, role, name, by, now \\ DateTime.utc_now()) do
    Database.transaction(fn ->
      case SessionRows.key_of_public(public_id) do
        nil -> false
        key -> AccountRows.count(@add, [key, AccountRows.raw(user_id), role, name, by, SessionRows.stored(now)]) > 0
      end
    end)
  end

  @doc "Gives `user_id` `role` in place of the one they have in the session `public_id`; `false` if they had none."
  @spec change(String.t(), String.t(), String.t()) :: boolean()
  def change(public_id, user_id, role) do
    statement = "UPDATE session_roles SET role = $3 WHERE session_id = $1 AND user_id = $2"
    in_session(public_id, fn key -> AccountRows.count(statement, [key, AccountRows.raw(user_id), role]) > 0 end)
  end

  @doc "Takes `user_id`'s role in the session `public_id` away; `false` if they had none."
  @spec remove(String.t(), String.t()) :: boolean()
  def remove(public_id, user_id) do
    statement = "DELETE FROM session_roles WHERE session_id = $1 AND user_id = $2"
    in_session(public_id, fn key -> AccountRows.count(statement, [key, AccountRows.raw(user_id)]) > 0 end)
  end

  defp in_session(public_id, work) do
    Database.transaction(fn ->
      case SessionRows.key_of_public(public_id) do
        nil -> false
        key -> work.(key)
      end
    end)
  end

  @doc """
  Takes `user_id`'s role in the session `public_id` away (`role` `nil`), or gives them `role` in its place; the last
  Session-Manager keeps theirs. Checked and done in one transaction with the session's row locked, so two
  Session-Managers taking each other's part at once can't leave it with none.
  """
  @spec leave(String.t(), String.t(), String.t() | nil) :: leaving()
  def leave(public_id, user_id, role \\ nil) do
    Database.transaction(fn ->
      case Database.rows("SELECT id FROM sessions WHERE public_id = $1 FOR UPDATE", [public_id]) do
        [[key]] -> leave_locked(key, AccountRows.raw(user_id), role)
        [] -> :none
      end
    end)
  end

  defp leave_locked(key, user, role) do
    case Database.rows("SELECT role FROM session_roles WHERE session_id = $1 AND user_id = $2", [key, user]) do
      [[^role]] -> :done
      [[had]] -> leave_role(key, user, had, role)
      [] -> :none
    end
  end

  defp leave_role(key, user, had, role) do
    if had == "manager" and managers(key) <= 1 do
      :last_manager
    else
      _ = changed(key, user, role)
      :done
    end
  end

  defp managers(key) do
    [[count]] = Database.rows("SELECT count(*) FROM session_roles WHERE session_id = $1 AND role = 'manager'", [key])
    count
  end

  defp changed(key, user, nil),
    do: AccountRows.count("DELETE FROM session_roles WHERE session_id = $1 AND user_id = $2", [key, user])

  defp changed(key, user, role) do
    AccountRows.count("UPDATE session_roles SET role = $3 WHERE session_id = $1 AND user_id = $2", [key, user, role])
  end

  @doc "How many sessions that aren't finished `user_id` manages (for the per-user limit)."
  @spec running_managed_by(String.t()) :: non_neg_integer()
  def running_managed_by(user_id) do
    Database.transaction(fn ->
      [[count]] = Database.rows(@managed, [AccountRows.raw(user_id)])
      count
    end)
  end
end
