defmodule Randogeddon.Tracker.Sessions.SessionPeople do
  @moduledoc """
  Who has which part in a session besides playing (SessionPeople.kt's `SessionPeopleService`): its Session-Managers,
  support and watchers. Given and taken by its Session-Managers (and Administrators); nobody gets a second part, and
  Administrators none (they reach every session anyway). A session always keeps one Session-Manager, for
  Administrators too: someone else becomes one first. Its watchers are also added and taken by its players.

  Each step names the sessions it works on (`Directory`) and, where it may invite someone, the accounts' context. A
  refused step raises `AccountProblemError` as Kotlin's `AccountProblem`, a session that isn't there
  `SessionProblemError` (404).
  """

  require Logger

  alias Randogeddon.Core.Stores.SessionRoles
  alias Randogeddon.Core.Stores.SessionRows
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.AccountProblemError
  alias Randogeddon.Tracker.Accounts.AccountService
  alias Randogeddon.Tracker.Accounts.Context
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Sessions.Directory
  alias Randogeddon.Tracker.Sessions.KnownSession
  alias Randogeddon.Tracker.Sessions.Views.SessionPeople, as: PeopleView
  alias Randogeddon.Tracker.Sessions.Views.SessionPerson
  alias Randogeddon.Tracker.Sessions.Views.UserRef

  # The roles in their order (SessionRole's): a list shows them so
  @roles ["player", "manager", "support", "watcher"]

  # An ID as Kotlin's `Uuid.parse` takes it
  @uuid ~r/\A[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\z/

  @typedoc "Someone to give a part (shared `AddPersonRequest`): an account, or an address to invite."
  @type add_request :: %{
          required(:role) => String.t(),
          optional(:user_id) => String.t() | nil,
          optional(:email) => String.t() | nil,
          optional(:suggested_name) => String.t() | nil
        }

  @doc "The roles by their codes, in their order."
  @spec roles() :: [String.t()]
  def roles, do: @roles

  @doc "Everyone with a part in session `id`: players with their slots, and the others with their role."
  @spec list(Directory.t(), String.t()) :: PeopleView.t()
  def list(directory, id), do: people_of(Directory.require!(directory, id))

  defp people_of(%KnownSession{setup: nil}), do: %PeopleView{}

  defp people_of(%KnownSession{setup: setup} = session) do
    slots = KnownSession.people(session)

    players =
      for {user, name} <- setup.members do
        %SessionPerson{
          id: user,
          name: name,
          role: "player",
          slots: KnownSession.slots_of(slots, name),
          deleted: MapSet.member?(setup.deleted, user)
        }
      end

    others =
      for {user, entry} <- setup.roles, entry.role in @roles do
        %SessionPerson{
          id: user,
          name: entry.name,
          role: entry.role,
          slots: KnownSession.slots_of(slots, entry.name),
          deleted: entry.deleted
        }
      end

    # A Session-Manager who also plays is listed once, as a manager (with their slots)
    listed = MapSet.new(others, & &1.id)
    people = others ++ Enum.reject(players, &MapSet.member?(listed, &1.id))
    %PeopleView{people: Enum.sort_by(people, &{order(&1.role), String.downcase(&1.name)})}
  end

  defp order(role), do: Enum.find_index(@roles, &(&1 == role))

  @doc "Who can still be given a part in session `id`: accounts with a name, without one there, no Administrators."
  @spec choices(Directory.t(), String.t()) :: [UserRef.t()]
  def choices(directory, id) do
    taken = directory |> Directory.require!(id) |> taken()
    pickable(fn user -> not user.administrator and user.id not in taken end)
  end

  @doc "The accounts with a name to pick people by (those `keep` keeps), by name."
  @spec pickable((User.t() -> boolean())) :: [UserRef.t()]
  def pickable(keep \\ fn _user -> true end) do
    Users.active()
    |> Enum.filter(keep)
    |> Enum.map(&%UserRef{id: &1.id, name: &1.name})
    |> Enum.sort_by(&String.downcase(UserRef.label(&1)))
  end

  @doc """
  Gives someone a part in session `id` (not `player`: players come with the slots): an account (not an
  Administrator's), or a new address (invited, in `language`), by `by`.
  """
  @spec add(Context.t(), Directory.t(), String.t(), add_request(), User.t(), String.t()) :: SessionPerson.t()
  def add(%Context{} = context, directory, id, %{role: role} = request, %User{} = by, language) do
    session = Directory.require!(directory, id)
    if role == "player", do: AccountProblemError.raise!(400, :players_with_slots)
    {user_id, name} = whom(context, request, by, language)
    if user_id in taken(session), do: has_part!(name, session.id)
    if not SessionRoles.add(session.id, user_id, role, name, by.name), do: has_part!(name, session.id)
    :ok = Directory.refresh(directory)
    Logger.info("#{by.name} made #{name} #{role} of #{session.id}")
    %SessionPerson{id: user_id, name: name, role: role}
  end

  defp whom(_context, %{user_id: user_id}, _by, _language) when is_binary(user_id) do
    case active(user_id) do
      nil -> AccountProblemError.raise!(404, :no_account)
      %User{administrator: true} = user -> AccountProblemError.raise!(409, :administrator_everywhere, name: user.name)
      user -> {user.id, user.name}
    end
  end

  defp whom(context, %{email: email} = request, by, language) when is_binary(email) do
    suggested = Map.get(request, :suggested_name)
    invited = invite_new(context, email, suggested, by, language)
    {invited.id, invited.name || SessionRows.invited_name(invited.id, suggested)}
  end

  defp whom(_context, _request, _by, _language), do: AccountProblemError.raise!(400, :whom)

  defp active(user_id), do: if(Regex.match?(@uuid, user_id), do: Users.find_active(String.downcase(user_id)))

  @spec has_part!(String.t(), String.t()) :: no_return()
  defp has_part!(name, id), do: AccountProblemError.raise!(409, :has_part, name: name, id: id)

  @doc """
  Gives `user_id` `role` in session `id` in place of their part: a player gets it besides their slots, someone with a
  part has it changed. Leaving Session-Manager follows `remove/4`'s rules.
  """
  @spec change(Directory.t(), String.t(), String.t(), String.t(), User.t()) :: SessionPerson.t()
  def change(directory, id, user_id, role, %User{} = by) do
    session = Directory.require!(directory, id)
    if role == "player", do: AccountProblemError.raise!(400, :players_with_slots)
    entry = KnownSession.role_entry(session, user_id)
    name = part_name(session, entry, user_id)
    person = %SessionPerson{id: user_id, name: name, role: role}

    if entry != nil and entry.role == role do
      person
    else
      :ok = give(session, user_id, entry, role, name, by)
      :ok = Directory.refresh(directory)
      Logger.info("#{by.name} made #{name} #{role} of #{session.id} (was #{if entry, do: entry.role, else: "player"})")
      person
    end
  end

  defp part_name(_session, %{name: name}, _user_id), do: name

  defp part_name(%KnownSession{setup: setup}, nil, user_id) do
    case setup && Map.get(setup.members, user_id) do
      nil -> AccountProblemError.raise!(404, :no_part)
      name -> name
    end
  end

  # A player gets the part besides their slots; someone with one has it changed
  defp give(session, user_id, nil, role, name, by) do
    _added = SessionRoles.add(session.id, user_id, role, name, by.name)
    :ok
  end

  defp give(session, user_id, entry, role, _name, by) do
    if entry.role == "manager", do: may_leave_manager!(user_id, by)
    left!(SessionRoles.leave(session.id, user_id, role))
  end

  @doc """
  Takes `user_id`'s part (not a player's) in session `id`. The last Session-Manager stays (for Administrators too):
  someone else becomes one first. A Session-Manager doesn't take their own part (another one or an Administrator
  does).
  """
  @spec remove(Directory.t(), String.t(), String.t(), User.t()) :: :ok
  def remove(directory, id, user_id, %User{} = by) do
    session = Directory.require!(directory, id)
    entry = KnownSession.role_entry(session, user_id) || AccountProblemError.raise!(404, :no_part)
    if entry.role == "manager", do: may_leave_manager!(user_id, by)
    :ok = left!(SessionRoles.leave(session.id, user_id))
    :ok = Directory.refresh(directory)
    Logger.info("#{by.name} took #{entry.name}'s part (#{entry.role}) in #{session.id}")
  end

  @doc "Session `id`'s watchers (accounts; the share link is apart)."
  @spec watchers(Directory.t(), String.t()) :: PeopleView.t()
  def watchers(directory, id) do
    %PeopleView{people: Enum.filter(list(directory, id).people, &(&1.role == "watcher"))}
  end

  @doc "A watcher of session `id`, added by a player or a Session-Manager: the same rules as `add/6`."
  @spec add_watcher(Context.t(), Directory.t(), String.t(), map(), User.t(), String.t()) :: SessionPerson.t()
  def add_watcher(context, directory, id, request, by, language) do
    add(context, directory, id, Map.put(request, :role, "watcher"), by, language)
  end

  @doc "Takes a watcher away; players take only watchers, not support or Session-Managers."
  @spec remove_watcher(Directory.t(), String.t(), String.t(), User.t()) :: :ok
  def remove_watcher(directory, id, user_id, by) do
    session = Directory.require!(directory, id)

    case KnownSession.role_entry(session, user_id) do
      nil -> AccountProblemError.raise!(404, :not_watching)
      %{role: "watcher"} -> remove(directory, id, user_id, by)
      entry -> AccountProblemError.raise!(403, :not_a_watcher, name: entry.name)
    end
  end

  @doc "Invites `email` for a session (a player, or a part in it): only if no account has that address."
  @spec invite_new(Context.t(), String.t(), String.t() | nil, User.t(), String.t()) :: UserRef.t()
  def invite_new(%Context{} = context, email, suggested_name, %User{} = by, language) do
    account = AccountService.invite(context, email, suggested_name, by, language, Refusal.of(:address_has_account))
    %UserRef{id: account.id, name: account.name, email: if(account.name == nil, do: account.email)}
  end

  # Whether `user_id` may stop being a Session-Manager: not on their own. Never the last one: the store checks that as
  # it takes the part (`left!/1`)
  defp may_leave_manager!(user_id, %User{} = by) do
    if user_id == by.id and not by.administrator, do: AccountProblemError.raise!(409, :own_manager)
    :ok
  end

  # What taking or changing a part did, as the caller is told: refused for the last Session-Manager
  defp left!(:done), do: :ok
  defp left!(:none), do: AccountProblemError.raise!(404, :no_part)
  defp left!(:last_manager), do: AccountProblemError.raise!(409, :keep_manager)

  # The accounts with a part in the session: its players and its roles
  defp taken(%KnownSession{setup: nil}), do: []

  defp taken(%KnownSession{setup: setup}) do
    Map.keys(setup.members) ++ Map.keys(setup.roles)
  end
end
