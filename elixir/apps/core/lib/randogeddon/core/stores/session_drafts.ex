defmodule Randogeddon.Core.Stores.SessionDrafts do
  @moduledoc """
  The sessions being put together by their players, by the ID the session will have: who takes part, their slots and the
  session's settings. What someone may change is the caller's to check, inside `change/2`. The tracker's alone.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.AccountRows
  alias Randogeddon.Core.Stores.SessionRows

  defmodule Person do
    @moduledoc """
    Someone who takes part: `plays` with their own slots, `ready` with them; `confirmed`: they agreed to take part, as
    `added_by` (a name) asked them; `invited`: not signed up yet.
    """
    @enforce_keys [:id, :name, :role, :plays, :ready]
    defstruct [:id, :name, :role, :plays, :ready, :avatar, :added_by, confirmed: true, invited: false]

    @type t :: %__MODULE__{
            id: String.t(),
            name: String.t(),
            role: String.t(),
            plays: boolean(),
            ready: boolean(),
            avatar: String.t() | nil,
            added_by: String.t() | nil,
            confirmed: boolean(),
            invited: boolean()
          }
  end

  defmodule Slot do
    @moduledoc "A slot of `owner`'s: its `yaml`, or the `form` (JSON) it is made of."
    @enforce_keys [:id, :owner, :name, :game]
    defstruct [:id, :owner, :name, :game, :yaml, :form]

    @type t :: %__MODULE__{
            id: String.t(),
            owner: String.t(),
            name: String.t(),
            game: String.t(),
            yaml: String.t() | nil,
            form: String.t() | nil
          }
  end

  @enforce_keys [:id, :visibility, :slots_each, :revision]
  defstruct [:id, :visibility, :slots_each, :revision, :settings, declined: [], people: [], slots: []]

  @typedoc """
  `visibility`: what the players see of each other's slots (`all`, `games`, `ready`); `settings`: the session's, as the
  form keeps them (JSON); `revision`: counted with each change of the people and their slots; `declined`: the names of
  those who didn't want to take part.
  """
  @type t :: %__MODULE__{
          id: String.t(),
          visibility: String.t(),
          slots_each: pos_integer(),
          revision: non_neg_integer(),
          settings: String.t() | nil,
          declined: [String.t()],
          people: [Person.t()],
          slots: [Slot.t()]
        }

  @typedoc """
  One in someone's list: whether they confirmed that they take part, how many take part with slots, and how many of
  them are ready.
  """
  @type listed :: %{
          id: String.t(),
          manager: boolean(),
          confirmed: boolean(),
          ready: boolean(),
          players: integer(),
          done: integer()
        }

  @typedoc "A draft someone is asked to take part in, and by whom (a name; `nil`: their account is gone)."
  @type asked :: %{id: String.t(), by: String.t() | nil}

  @draft "SELECT visibility, slots_each, revision, settings, declined FROM session_drafts WHERE id = $1"
  @people "SELECT p.user_id, u.name, p.role, p.plays, p.ready, a.hash, p.confirmed, b.name FROM draft_people p " <>
            "JOIN users u ON u.id = p.user_id LEFT JOIN avatars a ON a.user_id = p.user_id " <>
            "LEFT JOIN users b ON b.id = p.added_by " <>
            "WHERE p.draft_id = $1 ORDER BY p.added_at, p.user_id"
  @slots "SELECT id, user_id, name, game, yaml, form FROM draft_slots WHERE draft_id = $1 ORDER BY position"
  # `$2`: an Administrator, who sees and manages every one
  @list "SELECT d.id, $2 OR coalesce(bool_or(p.user_id = $1 AND p.role = 'manager' AND p.confirmed), false), " <>
          "coalesce(bool_and(p.confirmed) FILTER (WHERE p.user_id = $1), true), " <>
          "coalesce(bool_or(p.user_id = $1 AND p.ready), false), count(*) FILTER (WHERE p.plays), " <>
          "count(*) FILTER (WHERE p.plays AND p.ready) FROM session_drafts d " <>
          "LEFT JOIN draft_people p ON p.draft_id = d.id " <>
          "GROUP BY d.id, d.created_at HAVING $2 OR bool_or(p.user_id = $1) ORDER BY d.created_at DESC"
  @create "INSERT INTO session_drafts (id, visibility, slots_each, created_by, created_at) " <>
            "VALUES ($1, $2, $3, $4, $5) ON CONFLICT DO NOTHING"
  @add_person "INSERT INTO draft_people (draft_id, user_id, role, plays, added_at, confirmed, added_by) " <>
                "VALUES ($1, $2, $3, $4, $5, $6, $7) ON CONFLICT DO NOTHING"
  @change_person "UPDATE draft_people SET role = $3, plays = $4, ready = $5, confirmed = $6 " <>
                   "WHERE draft_id = $1 AND user_id = $2"
  @asked "SELECT p.draft_id, b.name FROM draft_people p LEFT JOIN users b ON b.id = p.added_by " <>
           "WHERE p.user_id = $1 AND NOT p.confirmed ORDER BY p.added_at, p.draft_id"
  @count_change "UPDATE session_drafts SET revision = revision + 1 WHERE id = $1"
  @put_slot "INSERT INTO draft_slots (id, draft_id, user_id, name, game, yaml, form) " <>
              "VALUES ($1, $2, $3, $4, $5, $6, $7) ON CONFLICT (id) DO UPDATE SET name = EXCLUDED.name, game = EXCLUDED.game, yaml = EXCLUDED.yaml, " <>
              "form = EXCLUDED.form"

  @doc "Every one's ID."
  @spec ids() :: [String.t()]
  def ids, do: Enum.concat(Database.transaction(fn -> Database.rows("SELECT id FROM session_drafts") end))

  @doc "Those `user_id` takes part in (`all`: every one), the newest first."
  @spec list(String.t(), boolean()) :: [listed()]
  def list(user_id, all) do
    for [id, manager, confirmed, ready, players, done] <-
          Database.transaction(fn -> Database.rows(@list, [AccountRows.raw(user_id), all]) end) do
      %{id: id, manager: manager, confirmed: confirmed, ready: ready, players: players, done: done}
    end
  end

  @doc "Those `user_id` is asked to take part in and hasn't confirmed, the oldest first."
  @spec asked(String.t()) :: [asked()]
  def asked(user_id) do
    for [id, by] <- Database.transaction(fn -> Database.rows(@asked, [AccountRows.raw(user_id)]) end),
        do: %{id: id, by: by}
  end

  @doc "`user_id` takes part in those of `ids` they were asked to."
  @spec confirm(String.t(), [String.t()]) :: :ok
  def confirm(user_id, ids) do
    statement = "UPDATE draft_people SET confirmed = true WHERE draft_id = $1 AND user_id = $2 AND NOT confirmed"

    Enum.each(ids, fn id ->
      Database.transaction(fn ->
        _ = Database.rows(@count_change, [id])
        Database.rows(statement, [id, AccountRows.raw(user_id)])
      end)
    end)
  end

  @doc "How many of those there are `user_id` started."
  @spec started_by(String.t()) :: non_neg_integer()
  def started_by(user_id) do
    Database.transaction(fn ->
      [[count]] = Database.rows("SELECT count(*) FROM session_drafts WHERE created_by = $1", [AccountRows.raw(user_id)])
      count
    end)
  end

  @doc "`id`'s; `nil`: none."
  @spec of(String.t()) :: t() | nil
  def of(id), do: Database.transaction(fn -> read(id, "") end)

  @doc "A new one started by `user_id`, its manager; `false`: there is one of this ID."
  @spec create(String.t(), String.t(), integer(), String.t(), boolean(), DateTime.t()) :: boolean()
  def create(id, visibility, slots_each, user_id, plays, now \\ DateTime.utc_now()) do
    [raw, at] = [AccountRows.raw(user_id), SessionRows.stored(now)]

    Database.transaction(fn ->
      made = AccountRows.count(@create, [id, visibility, slots_each, raw, at]) > 0
      _ = made && Database.rows(@add_person, [id, raw, "manager", plays, at, true, nil])
      made
    end)
  end

  @doc """
  What `change` does with `id`'s, alone with it until done (what it raises leaves everything as it was); `:none`: there
  is none. Its steps are this module's `add_person/5` and the ones after.
  """
  @spec change(String.t(), (t() -> result)) :: result | :none when result: var
  def change(id, change) do
    Database.transaction(fn ->
      case read(id, " FOR UPDATE") do
        nil ->
          :none

        draft ->
          _ = Database.rows(@count_change, [id])
          change.(draft)
      end
    end)
  end

  defp read(id, lock) do
    case Database.rows(@draft <> lock, [id]) do
      [[visibility, slots_each, revision, settings, declined]] ->
        %__MODULE__{
          id: id,
          visibility: visibility,
          slots_each: slots_each,
          revision: revision,
          settings: settings,
          declined: declined,
          people: @people |> Database.rows([id]) |> Enum.map(&person/1),
          slots: @slots |> Database.rows([id]) |> Enum.map(&slot/1)
        }

      [] ->
        nil
    end
  end

  defp person([raw, name, role, plays, ready, avatar, confirmed, added_by]) do
    id = AccountRows.id(raw)

    %Person{
      id: id,
      name: name || SessionRows.invited_name(id, nil),
      role: role,
      plays: plays,
      ready: ready,
      avatar: avatar,
      added_by: added_by,
      confirmed: confirmed,
      invited: name == nil
    }
  end

  defp slot([id, owner, name, game, yaml, form]),
    do: %Slot{id: AccountRows.id(id), owner: AccountRows.id(owner), name: name, game: game, yaml: yaml, form: form}

  @doc "Deletes `id`'s; `false`: there was none."
  @spec delete(String.t()) :: boolean()
  def delete(id),
    do: Database.transaction(fn -> AccountRows.count("DELETE FROM session_drafts WHERE id = $1", [id]) > 0 end)

  @doc "The session's settings, as the form keeps them; no change of its people or slots. `false`: there is none."
  @spec set_settings(String.t(), String.t()) :: boolean()
  def set_settings(id, settings) do
    statement = "UPDATE session_drafts SET settings = $2 WHERE id = $1"
    Database.transaction(fn -> AccountRows.count(statement, [id, settings]) > 0 end)
  end

  @doc "In `change/2`: how many slots each may add."
  @spec set_slots_each(t(), integer()) :: :ok
  def set_slots_each(%__MODULE__{id: id}, slots_each) do
    _ = Database.rows("UPDATE session_drafts SET slots_each = $2 WHERE id = $1", [id, slots_each])
    :ok
  end

  @doc """
  In `change/2`: `user_id` takes part once they confirm it (at once where they add themselves: `by`); `false`: they did
  already.
  """
  @spec add_person(t(), String.t(), String.t(), boolean(), String.t()) :: boolean()
  def add_person(%__MODULE__{id: id}, user_id, role, plays, by) do
    now = SessionRows.stored(DateTime.utc_now())
    values = [id, AccountRows.raw(user_id), role, plays, now, user_id == by, AccountRows.raw(by)]
    AccountRows.count(@add_person, values) > 0
  end

  @doc "In `change/2`: the names of those who declined, as they are now."
  @spec set_declined(t(), [String.t()]) :: :ok
  def set_declined(%__MODULE__{id: id}, names) do
    _ = Database.rows("UPDATE session_drafts SET declined = $2 WHERE id = $1", [id, names])
    :ok
  end

  @doc "In `change/2`: the person as they are now."
  @spec set_person(t(), Person.t()) :: :ok
  def set_person(%__MODULE__{id: id}, %Person{} = person) do
    values = [id, AccountRows.raw(person.id), person.role, person.plays, person.ready, person.confirmed]
    _ = Database.rows(@change_person, values)
    :ok
  end

  @doc "In `change/2`: takes the person out, with their slots."
  @spec remove_person(t(), String.t()) :: :ok
  def remove_person(%__MODULE__{id: id}, user_id) do
    _ = Database.rows("DELETE FROM draft_people WHERE draft_id = $1 AND user_id = $2", [id, AccountRows.raw(user_id)])
    :ok
  end

  @doc "In `change/2`: the slot, new or in place of the one of its ID."
  @spec put_slot(t(), Slot.t()) :: :ok
  def put_slot(%__MODULE__{id: id}, %Slot{} = slot) do
    ids = [AccountRows.raw(slot.id), id, AccountRows.raw(slot.owner)]
    _ = Database.rows(@put_slot, ids ++ [slot.name, slot.game, slot.yaml, slot.form])
    :ok
  end

  @doc "In `change/2`: deletes the slot."
  @spec remove_slot(t(), Slot.t()) :: :ok
  def remove_slot(%__MODULE__{}, %Slot{id: slot}) do
    _ = Database.rows("DELETE FROM draft_slots WHERE id = $1", [AccountRows.raw(slot)])
    :ok
  end
end
