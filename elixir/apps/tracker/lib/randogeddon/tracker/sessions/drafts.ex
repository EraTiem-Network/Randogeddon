defmodule Randogeddon.Tracker.Sessions.Drafts do
  @moduledoc """
  Sessions put together by their players: one starts it with the session's ID and is its manager, people are added
  (accounts, or someone invited) and confirm that they take part, or decline; each makes their slots, and says when they
  are ready with them. Once everyone who plays is, a manager generates the session (`request!/3`, made by
  `Randogeddon.Tracker.Sessions.Creations`), and the draft is gone.

  Until someone confirmed, they see who takes part but nobody's slots, have no manager's rights and can't be said ready;
  nobody confirms for another. Who was invited by mail confirms with their sign-up (`AccountService.sign_up/3`).

  A slot is its owner's to change until they are ready; a manager may change, add and remove anyone's, which makes the
  owner not ready again, and may say ready for them. Managers see every slot; what the players see of each other's is
  set when it is started and never changes: people set their slots up relying on it. Administrators are managers of
  each. While the session generates, nothing changes.

  A refused step raises `SessionProblemError` or `AccountProblemError`.
  """

  require Logger

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.DatabaseError
  alias Randogeddon.Core.Stores.AccountRows
  alias Randogeddon.Core.Stores.SessionDrafts
  alias Randogeddon.Core.Stores.SessionDrafts.Person
  alias Randogeddon.Core.Stores.SessionDrafts.Slot
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.AccountProblemError
  alias Randogeddon.Tracker.Accounts.Context
  alias Randogeddon.Tracker.Sessions.Creations
  alias Randogeddon.Tracker.Sessions.PlayerYamls
  alias Randogeddon.Tracker.Sessions.SessionLimit
  alias Randogeddon.Tracker.Sessions.SessionPeople
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Sessions.SessionRequests
  alias Randogeddon.Tracker.Sessions.SlotForm
  alias Randogeddon.Tracker.Sessions.WorldPlan

  # What the players see of each other's slots: everything, their names and games, only who is ready
  @visibilities ["all", "games", "ready"]
  # The most slots a manager may let each player add, and the most drafts one may have started
  @most_each 20
  @most_started 5

  @type changes :: %{
          optional(:role) => String.t() | nil,
          optional(:plays) => boolean() | nil,
          optional(:ready) => boolean() | nil,
          optional(:confirmed) => true | nil
        }
  @type new_slot :: %{
          yaml: String.t() | nil,
          file_name: String.t(),
          form: SlotForm.t() | nil,
          owner: String.t() | nil
        }

  @doc "What the players may see of each other's slots, by the codes."
  @spec visibilities() :: [String.t()]
  def visibilities, do: @visibilities

  @doc "Those `user` takes part in (an Administrator: every one), the newest first."
  @spec list(User.t()) :: [SessionDrafts.listed()]
  def list(%User{} = user), do: SessionDrafts.list(user.id, user.administrator)

  @doc "`user` starts one for the session `id`; `plays`: they'll have slots too."
  @spec start(GenServer.server(), SessionRequests.draft_start(), User.t()) :: SessionDrafts.t()
  def start(creations, %{id: id, visibility: visibility, slots_each: each, plays: plays}, %User{} = user) do
    :ok = may_start!(user)
    :ok = valid_each!(each)
    id = String.trim(id)
    :ok = Creations.check_id!(creations, id)
    if not SessionDrafts.create(id, visibility, each, user.id, plays), do: refused!(409, :id_taken, id: id)
    Logger.info("#{user.name} starts putting session #{id} together")
    of!(id, user)
  end

  defp may_start!(%User{administrator: true}), do: :ok

  defp may_start!(%User{id: id}) do
    case SessionLimit.of(id) do
      %{limit: 0} -> refused!(403, :only_administrators_create)
      _may -> if SessionDrafts.started_by(id) >= @most_started, do: refused!(409, :too_many_drafts, max: @most_started)
    end

    :ok
  end

  defp valid_each!(each) when each in 1..@most_each, do: :ok
  defp valid_each!(_each), do: refused!(400, :draft_slots_each_range, max: @most_each)

  @doc "The draft `id` for `user`, who takes part in it."
  @spec of!(String.t(), User.t()) :: SessionDrafts.t()
  def of!(id, %User{} = user) do
    %SessionDrafts{} = draft = SessionDrafts.of(id) || SessionProblemError.no_session!(id)
    :ok = takes_part!(draft, user)
    draft
  end

  @doc "Whether `user` manages it."
  @spec manager?(SessionDrafts.t(), User.t()) :: boolean()
  def manager?(draft, %User{} = user),
    do: user.administrator or match?(%Person{role: "manager", confirmed: true}, person(draft, user.id))

  @doc "Whether `user` takes part for sure: they confirmed it, or are an Administrator who only looks after it."
  @spec confirmed?(SessionDrafts.t(), User.t()) :: boolean()
  def confirmed?(draft, %User{} = user), do: not match?(%Person{confirmed: false}, person(draft, user.id))

  @doc "What `user` sees of `slot`: everything of it, its name and game, or nothing."
  @spec sight(SessionDrafts.t(), User.t(), Slot.t()) :: :all | :game | :none
  def sight(draft, user, slot) do
    cond do
      slot.owner == user.id or manager?(draft, user) -> :all
      not confirmed?(draft, user) -> :none
      draft.visibility == "all" -> :all
      draft.visibility == "games" -> :game
      true -> :none
    end
  end

  @doc "A slot's player YAML."
  @spec yaml(Slot.t()) :: String.t()
  def yaml(%Slot{yaml: yaml}) when is_binary(yaml), do: yaml
  def yaml(%Slot{} = slot), do: slot |> form() |> SlotForm.yaml()

  @doc "The form a slot is made of; `nil`: it is a YAML of its own."
  @spec form(Slot.t()) :: SlotForm.t() | nil
  def form(%Slot{form: nil}), do: nil

  def form(%Slot{form: form}) do
    {:ok, object} = ApiJson.decode_object(form)
    {:ok, form} = SlotForm.from_object(object)
    form
  end

  @doc "How many slots each player may add (managers)."
  @spec set_slots_each(GenServer.server(), String.t(), integer(), User.t()) :: :ok
  def set_slots_each(creations, id, each, user) do
    :ok = valid_each!(each)
    managed(creations, id, user, &SessionDrafts.set_slots_each(&1, each))
  end

  @doc "Keeps the session's settings as the form has them (managers)."
  @spec set_settings(GenServer.server(), String.t(), ApiJson.object(), User.t()) :: :ok
  def set_settings(creations, id, settings, user) do
    draft = of!(id, user)
    :ok = manages!(draft, user)
    :ok = idle!(creations, id)
    _kept = SessionDrafts.set_settings(id, ApiJson.encode_object(settings))
    :ok
  end

  @doc "Gives it up (managers): its slots are gone."
  @spec delete(GenServer.server(), String.t(), User.t()) :: :ok
  def delete(creations, id, user) do
    draft = of!(id, user)
    :ok = manages!(draft, user)
    :ok = idle!(creations, id)
    _deleted = SessionDrafts.delete(id)
    Logger.info("#{user.name} gives up session #{id}, which was being put together")
    :ok
  end

  # ------------------------------------------------------------------------------------------------------ the people

  @doc """
  Adds an account, or someone invited by their address (in `language`), as a player or a manager (managers); they take
  part once they confirm it.
  """
  @spec add_person(GenServer.server(), Context.t(), String.t(), SessionPeople.add_request(), User.t(), String.t()) ::
          :ok
  def add_person(creations, context, id, request, user, language) do
    draft = of!(id, user)
    :ok = manages!(draft, user)
    :ok = idle!(creations, id)
    {person, name} = whom!(context, request, user, language)

    managed(creations, id, user, fn draft ->
      if not SessionDrafts.add_person(draft, person, role(request.role), request.role != "manager", user.id),
        do: AccountProblemError.raise!(409, :has_part, name: name, id: id)

      # Asked once more
      if name in draft.declined, do: :ok = SessionDrafts.set_declined(draft, List.delete(draft.declined, name))
      Logger.info("#{user.name} adds #{name} to session #{id}, which is being put together")
    end)
  end

  defp role("manager"), do: "manager"
  defp role(_other), do: "player"

  defp whom!(_context, %{user_id: id}, _by, _language) when is_binary(id) do
    account = if AccountRows.id?(id), do: Users.find_active(String.downcase(id))
    if account == nil, do: AccountProblemError.raise!(404, :no_account)
    {account.id, account.name}
  end

  defp whom!(context, %{email: email} = request, by, language) when is_binary(email) do
    invited = SessionPeople.invite_new(context, email, request[:suggested_name], by, language)
    {invited.id, invited.name || invited.email}
  end

  defp whom!(_context, _request, _by, _language), do: AccountProblemError.raise!(400, :whom)

  @doc """
  Changes someone's part: `confirmed` (only themselves), `ready` (themselves, or a manager), `plays` (a manager's, who
  loses their slots without it) and `role` (by managers; the last manager stays one).
  """
  @spec change_person(GenServer.server(), String.t(), String.t(), changes(), User.t()) :: :ok
  def change_person(creations, id, person_id, changes, user) do
    changed(creations, id, user, fn draft ->
      :ok = may_change_person!(draft, person_id, changes, user)
      before = person!(draft, person_id)
      person = with_changes(before, Map.reject(changes, fn {_key, value} -> value == nil end))
      slots = slots_of(draft, person_id)
      if person.role != "manager" and before.role == "manager", do: :ok = other_manager!(draft, person_id)
      if person.ready, do: :ok = can_be_ready!(person, slots)
      if not person.plays, do: Enum.each(slots, &SessionDrafts.remove_slot(draft, &1))
      SessionDrafts.set_person(draft, person)
    end)
  end

  defp may_change_person!(draft, person_id, changes, user) do
    own = person_id == user.id
    if changes[:confirmed] && not own, do: refused!(403, :not_possible)
    if not own or changes[:role] != nil or changes[:plays] != nil, do: manages!(draft, user)
    :ok
  end

  defp can_be_ready!(_person, []), do: refused!(409, :draft_no_slots)
  defp can_be_ready!(person, _slots), do: confirmed!([person])

  defp confirmed!(people) do
    case for(person <- people, not person.confirmed, do: person.name) do
      [] -> :ok
      names -> refused!(409, :draft_not_confirmed, names: Enum.join(names, ", "))
    end
  end

  defp with_changes(person, changes) do
    person = struct!(person, changes)
    # A player without slots has no part
    plays = person.role == "player" or person.plays
    %{person | plays: plays, ready: plays and person.ready}
  end

  @doc """
  Takes someone out with their slots: a manager anyone, each themselves; the last manager stays. Who hadn't confirmed
  yet declines with it, which its managers see.
  """
  @spec remove_person(GenServer.server(), String.t(), String.t(), User.t()) :: :ok
  def remove_person(creations, id, person_id, user) do
    changed(creations, id, user, fn draft ->
      if person_id != user.id, do: manages!(draft, user)
      person = person!(draft, person_id)
      if person.role == "manager", do: :ok = other_manager!(draft, person_id)
      if person_id == user.id and not person.confirmed, do: :ok = declined(draft, person)
      SessionDrafts.remove_person(draft, person_id)
    end)
  end

  # Taken out meanwhile
  defp declined(_draft, nil), do: :ok

  defp declined(draft, %Person{name: name}) do
    Logger.info("#{name} doesn't take part in session #{draft.id}, which is being put together")
    SessionDrafts.set_declined(draft, Enum.uniq(draft.declined ++ [name]))
  end

  @doc "The invited account `user_id` declines every draft it was asked to take part in, before it goes."
  @spec decline_all(String.t()) :: :ok
  def decline_all(user_id) do
    Enum.each(SessionDrafts.asked(user_id), fn %{id: id} ->
      SessionDrafts.change(id, &declined(&1, person(&1, user_id)))
    end)
  end

  defp other_manager!(draft, id) do
    if Enum.any?(draft.people, &(&1.role == "manager" and &1.confirmed and &1.id != id)),
      do: :ok,
      else: AccountProblemError.raise!(409, :keep_manager)
  end

  # ------------------------------------------------------------------------------------------------------- the slots

  @doc "A new slot, `user`'s own or (by a manager) someone else's; its ID."
  @spec add_slot(GenServer.server(), String.t(), new_slot(), User.t()) :: String.t()
  def add_slot(creations, id, request, user) do
    found = content!(request)

    changed(creations, id, user, fn draft ->
      owner = person!(draft, request.owner || user.id)
      :ok = may_change!(draft, owner, user)
      count = length(slots_of(draft, owner.id))

      if count >= draft.slots_each and not manager?(draft, user),
        do: refused!(409, :draft_slots_each, max: draft.slots_each)

      if length(draft.slots) >= PlayerYamls.max_files(),
        do: refused!(409, :too_many_yamls, max: PlayerYamls.max_files())

      slot = struct!(Slot, Map.merge(found, %{id: AccountRows.new_id(), owner: owner.id}))
      :ok = put!(draft, slot)
      # A manager's own slot makes them play
      :ok = SessionDrafts.set_person(draft, %{owner | plays: true, ready: false})
      slot.id
    end)
  end

  @doc "A slot set anew by its owner or a manager."
  @spec change_slot(GenServer.server(), String.t(), String.t(), new_slot(), User.t()) :: :ok
  def change_slot(creations, id, slot_id, request, user) do
    found = content!(request)

    changed(creations, id, user, fn draft ->
      {slot, owner} = slot!(draft, slot_id, user)
      :ok = put!(draft, Map.merge(slot, Map.merge(%{yaml: nil, form: nil}, found)))
      SessionDrafts.set_person(draft, %{owner | ready: false})
    end)
  end

  @doc "Removes a slot (its owner, a manager)."
  @spec remove_slot(GenServer.server(), String.t(), String.t(), User.t()) :: :ok
  def remove_slot(creations, id, slot_id, user) do
    changed(creations, id, user, fn draft ->
      {slot, owner} = slot!(draft, slot_id, user)
      :ok = SessionDrafts.remove_slot(draft, slot)
      SessionDrafts.set_person(draft, %{owner | ready: false})
    end)
  end

  defp slot!(draft, slot_id, user) do
    slot = Enum.find(draft.slots, &(&1.id == slot_id)) || refused!(404, :draft_changed)
    owner = person!(draft, slot.owner)
    :ok = may_change!(draft, owner, user)
    {slot, owner}
  end

  # Their own only until they are ready (they say first that they aren't any more); a manager anyone's
  defp may_change!(draft, %Person{id: id, ready: ready} = owner, user) do
    if id != user.id, do: manages!(draft, user), else: confirmed!([owner])
    if id == user.id and ready, do: refused!(409, :draft_ready), else: :ok
  end

  # One slot, as the request has it: its name and its game are what its YAML says
  defp content!(%{form: %SlotForm{} = form}) do
    found = found!("#{form.game}.yaml", SlotForm.yaml(form))
    Map.put(found, :form, form |> SlotForm.to_object() |> ApiJson.encode_object())
  end

  defp content!(%{yaml: yaml, file_name: file}) when is_binary(yaml), do: Map.put(found!(file, yaml), :yaml, yaml)
  defp content!(_neither), do: refused!(400, :no_slots)

  defp found!(file, yaml) do
    case PlayerYamls.inspect_files([%{file_name: file, content: yaml}]) do
      %{invalid: [], worlds: [%{name: name, game: game}]} -> %{name: name, game: game}
      %{invalid: [], worlds: worlds} -> refused!(400, :draft_one_slot, file: file, n: length(worlds))
      %{problems: [problem | _others]} -> SessionProblemError.raise!(400, problem)
    end
  end

  # Archipelago takes each name once, whatever its case
  defp put!(draft, %Slot{} = slot) do
    same = &(&1.id != slot.id and String.downcase(&1.name) == String.downcase(slot.name))
    if Enum.any?(draft.slots, same), do: refused!(409, :draft_slot_name, name: slot.name)
    SessionDrafts.put_slot(draft, slot)
  end

  # --------------------------------------------------------------------------------------------------- the generation

  @doc """
  The new session the draft `id` stands for (`NewSession.prepare/3` takes it), its settings as a manager has them; the
  slots, and who plays them, are the draft's. Refused until everyone confirmed and who plays is ready, and if it changed
  since the revision the manager saw.
  """
  @spec request!(String.t(), SessionRequests.draft_generation(), User.t()) :: SessionRequests.create()
  def request!(id, asked, user) do
    draft = of!(id, user)
    :ok = manages!(draft, user)
    if asked.revision != draft.revision, do: refused!(409, :draft_changed)
    if draft.slots == [], do: refused!(409, :draft_no_slots)
    :ok = confirmed!(draft.people)
    waiting = for person <- draft.people, person.plays and not person.ready, do: person.name
    if waiting != [], do: refused!(409, :draft_not_ready, names: Enum.join(waiting, ", "))

    %{
      id: id,
      yamls:
        for({slot, n} <- Enum.with_index(draft.slots, 1), do: %{file_name: file_name(slot, n), content: yaml(slot)}),
      worlds: worlds(draft, asked.worlds),
      options: asked.options,
      ap_version: asked.ap_version,
      versions: asked.versions,
      seed: nil,
      draft: %{managers: for(person <- draft.people, person.role == "manager", do: {person.id, person.name})}
    }
  end

  # The settings' plan of each slot, a plain one where they have none; played by its owner
  defp worlds(draft, asked) do
    names = Enum.map(draft.slots, & &1.name)

    for slot <- draft.slots do
      plan = Enum.find(asked, %WorldPlan{name: slot.name}, &(&1.name == slot.name))
      %{plan | user_ids: if(plan.open, do: [], else: [slot.owner])}
    end ++ Enum.reject(asked, &(&1.name in names))
  end

  defp file_name(%Slot{name: name}, n), do: "#{n}-#{String.replace(name, ~r/[^A-Za-z0-9_-]/, "_")}.yaml"

  # ------------------------------------------------------------------------------------------------- what they share

  defp managed(creations, id, user, change) do
    changed(creations, id, user, fn draft ->
      :ok = manages!(draft, user)
      change.(draft)
    end)
  end

  defp changed(creations, id, user, change) do
    :ok = idle!(creations, id)

    result =
      SessionDrafts.change(id, fn draft ->
        :ok = takes_part!(draft, user)
        change.(draft)
      end)

    if result == :none, do: SessionProblemError.no_session!(id), else: result
  rescue
    error in DatabaseError ->
      # Two at once took the same name
      if AccountRows.unique_violation?(error), do: refused!(409, :draft_changed), else: reraise(error, __STACKTRACE__)
  end

  defp idle!(creations, id) do
    if Creations.creating?(creations, id), do: refused!(409, :draft_generating, id: id), else: :ok
  end

  defp takes_part!(draft, user) do
    if user.administrator or person(draft, user.id) != nil,
      do: :ok,
      else: refused!(403, :not_part, name: user.name, id: draft.id)
  end

  defp manages!(draft, user) do
    if manager?(draft, user), do: :ok, else: refused!(403, :only_roles, roles: "manager")
  end

  defp person(draft, id), do: Enum.find(draft.people, &(&1.id == id))
  defp person!(draft, id), do: person(draft, id) || AccountProblemError.raise!(404, :no_part)
  defp slots_of(draft, owner), do: Enum.filter(draft.slots, &(&1.owner == owner))

  @spec refused!(pos_integer(), atom()) :: no_return()
  @spec refused!(pos_integer(), atom(), keyword()) :: no_return()
  defp refused!(status, problem, args \\ []), do: SessionProblemError.raise!(status, problem, args)
end
