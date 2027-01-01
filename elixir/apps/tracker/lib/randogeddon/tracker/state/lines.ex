defmodule Randogeddon.Tracker.State.Lines do
  @moduledoc """
  What the tracker writes among a session's events itself: a cheat's feed line (`CheatLine`, kind `cheat`), a key
  location it had the game server check (`HandoutLine`, kind `handout`), with the copies hinted by their slot alone
  (`SlotHint`) and the locations a cheat checks (`CheckedLocation`). JSON as earlier versions wrote it: their events are
  read here.
  """

  alias Randogeddon.Core.ApiJson

  defmodule SlotHint do
    @moduledoc """
    A copy of an item hinted by its slot alone: `item` of `receiver` at `location` of `finder` (slots and IDs). Its
    location is the tracker's alone: kept among the session's events and in its baseline, never in what is shown.
    `asked_by`: the account (ID) whose own hint it is; `nil`: a cheat's.
    """

    @enforce_keys [:receiver, :finder, :item, :location]
    defstruct [:receiver, :finder, :item, :location, :asked_by]

    @type t :: %__MODULE__{
            receiver: integer(),
            finder: integer(),
            item: integer(),
            location: integer(),
            asked_by: String.t() | nil
          }
  end

  defmodule CheckedLocation do
    @moduledoc "A location a cheat checks: `location` (its ID) of the world `slot`, the sender of its `ItemSend`."

    @enforce_keys [:slot, :location]
    defstruct [:slot, :location]

    @type t :: %__MODULE__{slot: integer(), location: integer()}
  end

  defmodule CheatLine do
    @moduledoc """
    A cheat's feed line as it is kept among the game server's events. `slot_hint`: the copy an item hint of only the
    slot named; `count`: a cheat for several items or locations, how many in all; `checks`: the locations a location
    cheat is about to check. One with an empty `message` is no feed line of its own (`checks`, a player's own hint).
    """

    alias Randogeddon.Tracker.State.Lines.CheckedLocation
    alias Randogeddon.Tracker.State.Lines.SlotHint
    alias Randogeddon.Tracker.State.Views.FeedEvent

    @enforce_keys [:message]
    defstruct [
      :message,
      action: nil,
      by: nil,
      role: nil,
      slot: nil,
      value: nil,
      slot_hint: nil,
      count: nil,
      checks: nil
    ]

    @type t :: %__MODULE__{
            message: String.t(),
            action: FeedEvent.cheat_action() | nil,
            by: String.t() | nil,
            role: String.t() | nil,
            slot: String.t() | nil,
            value: String.t() | nil,
            slot_hint: SlotHint.t() | nil,
            count: integer() | nil,
            checks: [CheckedLocation.t()] | nil
          }
  end

  @cheat_actions %{
    item: "item",
    location: "location",
    release: "release",
    collect: "collect",
    hint: "hint",
    hint_location: "hint_location",
    key_location: "key_location",
    key_hint: "key_hint",
    unlock: "unlock"
  }

  @doc "A cheat's action by its serial name (`CheatAction`)."
  @spec cheat_action_name(atom()) :: String.t()
  def cheat_action_name(action), do: Map.fetch!(@cheat_actions, action)

  @doc "A cheat's action from its serial name; `:error` for none."
  @spec cheat_action(term()) :: {:ok, atom()} | :error
  def cheat_action(name) do
    case Enum.find(@cheat_actions, fn {_action, serial} -> serial == name end) do
      {action, _serial} -> {:ok, action}
      nil -> :error
    end
  end

  @doc "A cheat's line as kept (kind `cheat`)."
  @spec cheat_json(CheatLine.t()) :: String.t()
  def cheat_json(%CheatLine{} = line) do
    ApiJson.encode_object(%{
      "message" => line.message,
      "action" => line.action && cheat_action_name(line.action),
      "by" => line.by,
      "role" => line.role,
      "slot" => line.slot,
      "value" => line.value,
      "slotHint" => line.slot_hint && slot_hint_fields(line.slot_hint),
      "count" => line.count,
      "checks" => line.checks && Enum.map(line.checks, &%{"slot" => &1.slot, "location" => &1.location})
    })
  end

  @doc "A cheat's line from what was kept; `:error` for one that can't be read."
  @spec read_cheat(String.t()) :: {:ok, CheatLine.t()} | :error
  def read_cheat(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, message} <- ApiJson.required_string(object, "message"),
         {:ok, action} <- optional_action(object),
         {:ok, by} <- ApiJson.optional_string(object, "by"),
         {:ok, role} <- ApiJson.optional_string(object, "role"),
         {:ok, slot} <- ApiJson.optional_string(object, "slot"),
         {:ok, value} <- ApiJson.optional_string(object, "value"),
         {:ok, slot_hint} <- optional(object, "slotHint", &slot_hint/1),
         {:ok, count} <- ApiJson.optional_integer(object, "count"),
         {:ok, checks} <- optional(object, "checks", &checks/1) do
      line = %CheatLine{message: message, action: action, by: by, role: role, slot: slot, value: value}
      {:ok, %{line | slot_hint: slot_hint, count: count, checks: checks}}
    else
      _error -> :error
    end
  end

  defp optional_action(object) do
    case Map.get(object, "action") do
      nil -> {:ok, nil}
      name -> with :error <- cheat_action(name), do: {:error, "action: not a cheat's action"}
    end
  end

  defp optional(object, key, read) do
    case Map.get(object, key) do
      nil -> {:ok, nil}
      value -> read.(value)
    end
  end

  defp checks(value) do
    ApiJson.list(%{"checks" => value}, "checks", :required, fn check ->
      with {:ok, object} <- ApiJson.object(check),
           {:ok, slot} <- ApiJson.integer(object, "slot", :required),
           {:ok, location} <- ApiJson.integer(object, "location", :required, 64) do
        {:ok, %CheckedLocation{slot: slot, location: location}}
      end
    end)
  end

  @doc "A key location's line as kept (kind `handout`)."
  @spec handout_json(integer()) :: String.t()
  def handout_json(location), do: ApiJson.encode_object(%{"location" => location})

  @doc "A key location from what was kept; `:error` for one that can't be read."
  @spec read_handout(String.t()) :: {:ok, integer()} | :error
  def read_handout(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, location} <- ApiJson.integer(object, "location", :required, 64) do
      {:ok, location}
    else
      _error -> :error
    end
  end

  @doc "A slot hint's fields, as kept."
  @spec slot_hint_fields(SlotHint.t()) :: ApiJson.object()
  def slot_hint_fields(%SlotHint{} = hint) do
    ApiJson.compact(%{
      "receiver" => hint.receiver,
      "finder" => hint.finder,
      "item" => hint.item,
      "location" => hint.location,
      "askedBy" => hint.asked_by
    })
  end

  @doc "A slot hint from its kept object."
  @spec slot_hint(term()) :: {:ok, SlotHint.t()} | {:error, String.t()}
  def slot_hint(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, receiver} <- ApiJson.integer(object, "receiver", :required),
         {:ok, finder} <- ApiJson.integer(object, "finder", :required),
         {:ok, item} <- ApiJson.integer(object, "item", :required, 64),
         {:ok, location} <- ApiJson.integer(object, "location", :required, 64),
         {:ok, asked_by} <- ApiJson.optional_string(object, "askedBy") do
      {:ok, %SlotHint{receiver: receiver, finder: finder, item: item, location: location, asked_by: asked_by}}
    end
  end
end
