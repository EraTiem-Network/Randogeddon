defmodule Randogeddon.Tracker.Sessions.Directory do
  @moduledoc """
  The sessions the tracker knows (`KnownSession`), in place of LiveSessions.kt's `LiveSessions` until the live state
  comes: one session (`get/2`), all of them, the newest first (`all/1`), and reading them again after a change
  (`refresh/1`); what the login guards and the services ask of them (PastSessions.kt's `canSee`, `roleIn`,
  `managedBy`; AccountService.kt's `sessionsOf`).

  Functions, so a test gives its own and the live sessions take their place later. The tracker's own
  (`stored/0`) reads the database at every question: nothing to refresh. It knows every session row, where Kotlin's
  knows only those the gateway has the files of and the finished ones with their archive (the gateway's listing
  comes with the live state): the seam of a later step.
  """

  alias Randogeddon.Core.SessionIds
  alias Randogeddon.Core.Stores.Sessions
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Sessions.KnownSession
  alias Randogeddon.Tracker.Sessions.SessionProblemError

  @enforce_keys [:get, :all]
  defstruct [:get, :all, refresh: &__MODULE__.nothing_to_refresh/0]

  @type t :: %__MODULE__{
          get: (String.t() -> KnownSession.t() | nil),
          all: (-> [KnownSession.t()]),
          refresh: (-> any())
        }

  @doc "The tracker's own: the sessions of the database, read at every question."
  @spec stored() :: t()
  def stored, do: %__MODULE__{get: &__MODULE__.stored_session/1, all: &__MODULE__.stored_sessions/0}

  @doc false
  @spec stored_session(String.t()) :: KnownSession.t() | nil
  def stored_session(id) do
    case Sessions.by_id(id) do
      nil -> nil
      record -> KnownSession.new(record, SessionSetup.of(record.seed_name))
    end
  end

  @doc false
  @spec stored_sessions() :: [KnownSession.t()]
  def stored_sessions do
    setups = SessionSetup.all()
    Enum.map(Sessions.all(), &KnownSession.new(&1, Map.get(setups, &1.seed_name)))
  end

  @doc false
  @spec nothing_to_refresh() :: :ok
  def nothing_to_refresh, do: :ok

  @doc "Session `id`; `nil`: none (an ID that can't be a session's neither)."
  @spec get(t(), String.t() | nil) :: KnownSession.t() | nil
  def get(%__MODULE__{} = directory, id) do
    if is_binary(id) and SessionIds.valid?(id), do: directory.get.(id)
  end

  @doc "Every session, the newest first."
  @spec all(t()) :: [KnownSession.t()]
  def all(%__MODULE__{} = directory), do: directory.all.()

  @doc "The sessions are read again (a name or a part changed)."
  @spec refresh(t()) :: :ok
  def refresh(%__MODULE__{} = directory) do
    _ = directory.refresh.()
    :ok
  end

  @doc "Session `id`; a `SessionProblemError` (404, `NO_SESSION`) if there is none (LiveSessions' `require`)."
  @spec require!(t(), String.t() | nil) :: KnownSession.t()
  def require!(directory, id) do
    case get(directory, id) do
      nil -> SessionProblemError.no_session!(id)
      session -> session
    end
  end

  @doc "`user` sees session `id`: an Administrator (as their login acts), or anyone with a part in it."
  @spec may_see?(t(), User.t(), String.t()) :: boolean()
  def may_see?(directory, %User{} = user, id), do: user.administrator or role_in(directory, user, id) != nil

  @doc "`user`'s part in session `id` (a role's code); `nil`: none, or no such session."
  @spec role_in(t(), User.t(), String.t()) :: String.t() | nil
  def role_in(directory, %User{} = user, id) do
    case get(directory, id) do
      nil -> nil
      session -> KnownSession.role_of(session, user)
    end
  end

  @doc "The sessions `user_id` is a Session-Manager of, by their IDs, the newest first (`/api/me`'s `manages`)."
  @spec managed_by(t(), String.t()) :: [String.t()]
  def managed_by(directory, user_id) do
    for session <- all(directory), user_id in KnownSession.managers(session), do: session.id
  end

  @doc "The sessions each account plays in, by its ID (AccountService.kt's `sessionsOf`, for the admin panel's list)."
  @spec sessions_of(t()) :: %{optional(String.t()) => [String.t()]}
  def sessions_of(directory) do
    pairs =
      for %KnownSession{setup: %{members: members}} = session <- all(directory),
          user <- Map.keys(members),
          do: {user, session.id}

    Enum.group_by(pairs, fn {user, _id} -> user end, fn {_user, id} -> id end)
  end
end
