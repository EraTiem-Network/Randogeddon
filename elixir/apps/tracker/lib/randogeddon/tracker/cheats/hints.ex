defmodule Randogeddon.Tracker.Cheats.Hints do
  @moduledoc """
  Which copy a hint of the cheats names (Cheats.kt's `pickHint`, `pickKeyHint`, `keyHintPlacement`, `hintable`,
  `unhinted`, `itemCopies`), out of the seed's placements and what is checked and hinted, each as the worlds' names
  with a set of location names. Pure functions: the chance is the caller's (`chance`: a number below how many there
  are).
  """

  alias Randogeddon.Tracker.Spoiler.Placements.Placement
  alias Randogeddon.Tracker.State.IdSet

  @typedoc "Locations by their world's name."
  @type by_world :: %{optional(String.t()) => IdSet.t()}

  @typedoc """
  How a copy is picked: `pick`: by chance (the default), or the first in `playthrough` (its steps' locations in order,
  as world and location); a copy the playthrough doesn't have comes after those, in the spoiler log's order. `first`:
  the copies there come first, if one of them is left (a hint with its location names a copy hinted by its slot alone
  first).
  """
  @type option ::
          {:pick, :random | :next}
          | {:playthrough, [{String.t(), String.t()}]}
          | {:first, by_world()}
          | {:chance, (pos_integer() -> non_neg_integer())}

  @doc """
  One copy of `item` for the slot `slot` to hint: a placement of it whose location is neither checked nor hinted in
  its world; `nil` when none is left. Archipelago's `/hint` would name every copy.
  """
  @spec pick([Placement.t()], {String.t(), String.t()}, by_world(), by_world(), [option()]) :: Placement.t() | nil
  def pick(placed, {slot, item}, checked, hinted, options) do
    left = placed |> unhinted(slot, checked, hinted) |> Enum.filter(&(&1.item == item))

    case Enum.filter(left, &at?(Keyword.get(options, :first, %{}), &1)) do
      [] -> one_of(left, options)
      copies -> one_of(copies, options)
    end
  end

  defp one_of([], _options), do: nil

  defp one_of(copies, options) do
    case Keyword.get(options, :pick, :random) do
      :random -> Enum.at(copies, Keyword.fetch!(options, :chance).(length(copies)))
      :next -> next(copies, Keyword.get(options, :playthrough, []))
    end
  end

  # A copy the playthrough doesn't have has no number: an atom comes after every number
  defp next(copies, playthrough) do
    order = playthrough |> Enum.with_index() |> Map.new()
    Enum.min_by(copies, &Map.get(order, {&1.finder, &1.location}, :none))
  end

  @doc """
  The key for a key hint of a locked world: a placement of one of its `keys` for the lock slot at a location still
  `open` and not `hinted`; any one of them opens the world. The ones at `first` come first, if one is left. `nil` when
  none is left: a SyncLock's key hinted for one of its worlds is hinted for all of them.
  """
  @spec pick_key([Placement.t()], {String.t(), [String.t()]}, by_world(), by_world(), by_world()) ::
          Placement.t() | nil
  def pick_key(placed, {lock_slot, keys}, open, hinted, first \\ %{}) do
    left =
      Enum.filter(placed, &(&1.receiver == lock_slot and &1.item in keys and at?(open, &1) and not at?(hinted, &1)))

    Enum.find(left, List.first(left), &at?(first, &1))
  end

  @typedoc "What a key hint goes by: the locations still open, Archipelago's hints, and those of only the slot."
  @type key_state :: %{open: by_world(), hinted: by_world(), slot_hinted: by_world()}

  @doc """
  The key a key hint names, as `pick_key/5` picks it. Only the slot (`:slot`): a key hinted neither way; `nil` without
  the spoiler log's placements, so such a hint never names a location. With its location (`:location`): a key hinted
  by its slot alone first, else one not hinted, else `fallback` (the lock's own key, as before 0.24).
  """
  @spec key_placement(
          :slot | :location,
          [Placement.t()],
          {String.t(), [String.t()]},
          key_state(),
          Placement.t() | nil
        ) :: Placement.t() | nil
  def key_placement(detail, placed, lock, state, fallback \\ nil)

  def key_placement(:slot, placed, lock, state, _fallback),
    do: pick_key(placed, lock, state.open, both(state.hinted, state.slot_hinted))

  def key_placement(:location, placed, lock, state, fallback) do
    case pick_key(placed, lock, state.open, state.hinted, state.slot_hinted) do
      nil -> fallback
      placement -> placement
    end
  end

  @doc "The locations of `a` and of `b`, by world."
  @spec both(by_world(), by_world()) :: by_world()
  def both(a, b), do: Map.merge(a, b, fn _world, in_a, in_b -> Map.merge(in_a, in_b) end)

  @doc "The placements of the slot's items that are neither checked nor hinted yet."
  @spec unhinted([Placement.t()], String.t(), by_world(), by_world()) :: [Placement.t()]
  def unhinted(placed, slot, checked, hinted),
    do: Enum.filter(placed, &(&1.receiver == slot and not at?(checked, &1) and not at?(hinted, &1)))

  @doc """
  The placements of `slot`'s items that a hint can name: one of `items` (its game's item names) at a location of
  Archipelago's, one its world has (`locations`: each world's, checked or not). The spoiler log places a seed's events
  too (Hollow Knight's rooms and transitions, say), with neither an item nor a location of Archipelago's: a hint can't
  name those.
  """
  @spec hintable([Placement.t()], String.t(), [String.t()], by_world()) :: [Placement.t()]
  def hintable(placed, slot, items, locations) do
    known = IdSet.new(items)
    Enum.filter(placed, &(&1.receiver == slot and IdSet.member?(known, &1.item) and at?(locations, &1)))
  end

  @doc """
  How many copies of each item the seed places for `slot` (`placed`: the placements a hint can name, `hintable/4`: real
  items at real locations), checked or not, by the item's name.
  """
  @spec item_copies([Placement.t()], String.t()) :: %{optional(String.t()) => pos_integer()}
  def item_copies(placed, slot), do: placed |> Enum.filter(&(&1.receiver == slot)) |> Enum.frequencies_by(& &1.item)

  @doc "Whether the placement's location is among `locations`."
  @spec at?(by_world(), Placement.t()) :: boolean()
  def at?(locations, %Placement{finder: finder, location: location}) do
    case locations do
      %{^finder => names} -> IdSet.member?(names, location)
      _none -> false
    end
  end
end
