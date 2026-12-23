defmodule Randogeddon.Tracker.Sessions.KnownSession do
  @moduledoc """
  A session as the tracker knows it without its live state (LiveSessions.kt's `LiveSession`, the part of it that is
  the database's): its ID, its row (`Sessions.SessionRecord`) and its setup (`SessionSetup.Setup`, `nil` for a seed
  from before Phase 4 without one). Who plays it (`people/1`), someone's part in it (`role_of/2`, `person_of/2`) and
  its Session-Managers (`managers/1`), as Kotlin works them out.

  A session whose setup names no slots (a seed from before, or an archived one) has its people in its archive's
  summary (`archived_people`, which the live sessions take from `Randogeddon.Tracker.Sessions.Archives`); one the
  database alone knows (`Directory.stored/0`) has none.
  """

  alias Randogeddon.Core.Stores.Sessions.SessionRecord
  alias Randogeddon.Core.Stores.SessionSetup.RoleEntry
  alias Randogeddon.Core.Stores.SessionSetup.Setup
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.UserNames

  @enforce_keys [:id, :record]
  defstruct [:id, :record, setup: nil, archived_people: []]

  @type t :: %__MODULE__{
          id: String.t(),
          record: SessionRecord.t(),
          setup: Setup.t() | nil,
          archived_people: people()
        }

  @typedoc "Its people in their order: each person's name in it with the slots they play (by name)."
  @type people :: [{String.t(), [String.t()]}]

  # The parts besides playing, by their codes (SessionRole's `code`)
  @roles ["manager", "support", "watcher"]

  @doc "The session of `record` with `setup`."
  @spec new(SessionRecord.t(), Setup.t() | nil) :: t()
  def new(%SessionRecord{} = record, setup), do: %__MODULE__{id: record.id, record: record, setup: setup}

  @doc """
  Who plays which of its slots (LiveSessions.kt's `people`): the people by name, each one's slots by name, not the
  hosted ones; then the slots everyone plays together (`Everyone`) and the hosted ones (`Hosted`), each as if one
  person played them (no account can be called so). Without slots in its setup (or without a setup): the people its
  archive names (`archived_people`).
  """
  @spec people(t()) :: people()
  def people(%__MODULE__{setup: %Setup{} = setup} = session) do
    if setup.worlds == %{} and MapSet.size(setup.hosted) == 0, do: session.archived_people, else: people_of(setup)
  end

  def people(%__MODULE__{archived_people: people}), do: people

  @doc """
  The people an archive's summary (a JSON object) names, each with their slots by name (LiveSessions.kt's `people`
  of a seed from before without a setup).
  """
  @spec people_of_archive(map()) :: people()
  def people_of_archive(summary) do
    names = Map.new(summary["players"] || [], &{&1["slot"], &1["name"]})

    for %{"name" => name} = person <- summary["people"] || [] do
      {name, for(slot <- person["slots"] || [], Map.has_key?(names, slot), do: names[slot])}
    end
  end

  defp people_of(setup) do
    hosted = setup.hosted

    played =
      for {slot, users} <- setup.worlds, not MapSet.member?(hosted, slot), user <- users, do: {user, slot}

    ordered =
      played
      |> Enum.group_by(fn {user, _slot} -> user end, fn {_user, slot} -> slot end)
      |> Enum.sort_by(fn {person, _slots} -> String.downcase(person) end)
      |> Enum.map(fn {person, slots} -> {person, by_name(slots)} end)

    open = MapSet.difference(setup.open, hosted)
    ordered ++ together(UserNames.everyone(), open) ++ together(UserNames.hosted(), hosted)
  end

  defp together(name, slots), do: if(MapSet.size(slots) == 0, do: [], else: [{name, by_name(slots)}])

  defp by_name(slots), do: Enum.sort_by(slots, &String.downcase/1)

  @doc "The slots of `person` in `people` (`people/1`); none for someone who plays none."
  @spec slots_of(people(), String.t()) :: [String.t()]
  def slots_of(people, person), do: Enum.find_value(people, [], fn {name, slots} -> if name == person, do: slots end)

  @doc "`user`'s part in it, by its code (LiveSessions.kt's `roleOf`): their role, else `player` if they play it."
  @spec role_of(t(), User.t()) :: String.t() | nil
  def role_of(%__MODULE__{} = session, %User{} = user) do
    case role_entry(session, user.id) do
      %{role: role} when role in @roles -> role
      _none -> if person_of(session, user) != nil, do: "player"
    end
  end

  @doc "`user_id`'s role entry in it (`SessionSetup.RoleEntry`); `nil`: none."
  @spec role_entry(t(), String.t()) :: RoleEntry.t() | nil
  def role_entry(%__MODULE__{setup: %Setup{roles: roles}}, user_id), do: Map.get(roles, user_id)
  def role_entry(%__MODULE__{}, _user_id), do: nil

  @doc "The IDs of its Session-Managers."
  @spec managers(t()) :: [String.t()]
  def managers(%__MODULE__{setup: %Setup{roles: roles}}) do
    for {id, %{role: "manager"}} <- roles, do: id
  end

  def managers(%__MODULE__{}), do: []

  @doc "Who `user` is in it: the name they play it by; `nil`: not one of its players (LiveSessions.kt's `personOf`)."
  @spec person_of(t(), User.t()) :: String.t() | nil
  def person_of(%__MODULE__{} = session, %User{} = user) do
    person_in(session.setup, user, fn -> Enum.map(people(session), fn {name, _slots} -> name end) end)
  end

  @doc """
  Who `user` is in a session of `setup` (LiveSessions.kt's `personIn`): the name they have in it, by their ID; `nil`:
  not part of it. Only a seed from before (no setup, or one without the admin panel's options and without members) by
  name, in any case, among its `people` (asked only then): in a session made in the admin panel nobody is a player by
  their name alone.
  """
  @spec person_in(Setup.t() | nil, User.t(), (-> [String.t()])) :: String.t() | nil
  def person_in(%Setup{members: members, options: options}, %User{} = user, _people)
      when members != %{} or options != nil,
      do: Map.get(members, user.id)

  def person_in(_setup, %User{name: name}, people) do
    wanted = String.downcase(name)
    Enum.find(people.(), &(String.downcase(&1) == wanted))
  end
end
