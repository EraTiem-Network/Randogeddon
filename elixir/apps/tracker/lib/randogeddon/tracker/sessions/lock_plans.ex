defmodule Randogeddon.Tracker.Sessions.LockPlans do
  @moduledoc """
  The locks of a new session (SessionAdmin.kt's `planLocks`, `pickLocked`, `pickMixed`): which slots start locked, as
  the form says or picked by chance, its SyncLocks and the keys; and which slots can be given to someone at all
  (`require_givable!/2`). Refused with a `SessionProblemError` (400).

  What is picked by chance comes from `chance`, a module with `int/1` (a number below a bound) and `shuffle/1`: the
  system's strong random source (`Randogeddon.Tracker.Accounts.SecureRandom`) unless a test gives its own.
  """

  alias Randogeddon.Core.Models.GenerateRequest
  alias Randogeddon.Tracker.Accounts.SecureRandom
  alias Randogeddon.Tracker.Sessions.SessionOptions
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Sessions.WorldPlan
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.State.Room

  # The locks' accessibility values the form offers (Archipelago's)
  @accessibility ["full", "minimal"]

  defstruct locked: [], sync_groups: [], keys: %{min: 1, max: 1}, keys_per_slot: %{}

  @typedoc "Who starts locked, the SyncLocks' slots, the keys of a locked world, and the slots' own numbers of them."
  @type t :: %__MODULE__{
          locked: [String.t()],
          sync_groups: [[String.t()]],
          keys: GenerateRequest.key_range(),
          keys_per_slot: %{optional(String.t()) => GenerateRequest.key_range()}
        }

  @doc """
  The locks of a new session from the form's `plans` (in the slots' order) and `options`: the SyncLock groups (the
  slots of one number: at least two each; they are locked and left out of the picking), which of the others start
  locked (as the plans say, or picked by chance), and the keys: the session's number for every locked world, a slot's
  own for it (for a SyncLock the first of its slots that has one: the APWorld takes one name for it).
  """
  @spec plan([WorldPlan.t()], SessionOptions.t(), module()) :: t()
  def plan(plans, %SessionOptions{} = options, chance \\ SecureRandom) do
    sync_groups = sync_groups(plans)
    sync_slots = List.flatten(sync_groups)
    pickable = Enum.reject(plans, &(&1.name in sync_slots))
    locked = locked(pickable, options, length(sync_slots), chance)
    # Someone has to start: the keys are found in the open slots
    if length(locked) + length(sync_slots) >= length(plans), do: refused!(:one_open)
    keys = %{min: options.keys_min, max: options.keys_max}
    :ok = valid_keys!([keys | for(%{keys: own} when own != nil <- plans, do: own)])
    :ok = valid_settings!(options)
    groups = Enum.map(locked, &[&1]) ++ sync_groups
    own = Map.new(plans, &{&1.name, &1.keys})
    keys_per_slot = groups |> Enum.flat_map(&own_keys(&1, own)) |> Map.new()
    %__MODULE__{locked: locked, sync_groups: sync_groups, keys: keys, keys_per_slot: keys_per_slot}
  end

  defp sync_groups(plans) do
    plans
    |> Enum.filter(& &1.sync_lock)
    |> Enum.group_by(& &1.sync_lock, & &1.name)
    |> Enum.sort()
    |> Enum.map(fn
      {number, [_alone]} -> refused!(:sync_lock_alone, n: number)
      {_number, names} -> names
    end)
  end

  defp locked(pickable, %SessionOptions{open_slots: nil}, _elsewhere, _chance),
    do: for(%{locked: true, name: name} <- pickable, do: name)

  defp locked(pickable, options, elsewhere, chance) do
    if Enum.any?(pickable, & &1.random),
      do: pick_mixed(pickable, options.open_slots, options.open_by_chance, elsewhere, chance),
      else: pick_locked(Enum.map(pickable, & &1.name), options.open_slots, chance)
  end

  # A group's first slot with keys of its own, and these
  defp own_keys(names, own) do
    case Enum.find(names, &own[&1]) do
      nil -> []
      name -> [{name, own[name]}]
    end
  end

  defp valid_keys!(ranges) do
    case Enum.reject(ranges, &WorldPlan.valid_keys?/1) do
      [] -> :ok
      [range | _others] -> refused!(:keys_range, least: range.min, most: range.max, max: WorldPlan.max_keys())
    end
  end

  defp valid_settings!(options) do
    if options.locks_progression_balancing in 0..99 and options.locks_accessibility in @accessibility,
      do: :ok,
      else: refused!(:not_possible)
  end

  @doc """
  Random locks: `open` of the `slots`, picked at random, start open; the others are locked, in the slots' order. At
  least one has to be open (or no key could ever be found), and there must be something to lock.
  """
  @spec pick_locked([String.t()], integer(), module()) :: [String.t()]
  def pick_locked(slots, open, chance \\ SecureRandom) do
    count = length(slots)

    cond do
      count < 2 -> refused!(:random_two_slots)
      open < 1 -> refused!(:one_open)
      open >= count -> refused!(:random_max_open, slots: count, max: count - 1)
      true -> slots -- (slots |> chance.shuffle() |> Enum.take(open))
    end
  end

  @doc """
  Mixed locks: the slots that aren't `random` start open or locked as they say; of the random ones, as many start open
  as make a number in all that is picked at random from `asked` (at least) up to the most the form's bar allows (so
  `asked` at the bar's end is exact), or with `by_chance` from the bar's start; the rest are locked. At least one slot
  starts open. `elsewhere`: how many slots are locked besides these (a SyncLock's).
  """
  @spec pick_mixed([WorldPlan.t()], integer(), boolean(), non_neg_integer(), module()) :: [String.t()]
  def pick_mixed(plans, asked, by_chance \\ false, elsewhere \\ 0, chance \\ SecureRandom) do
    pool = for %{random: true, name: name} <- plans, do: name
    bar = bar(plans, length(pool), elsewhere)
    from = if by_chance, do: bar.least, else: asked
    if not in_bar?(bar, asked, by_chance), do: out_of_bar!(bar, by_chance)
    # At least the bar's value: any number from it up to the most (by chance: from the bar's start)
    open = from + chance.int(max(bar.most, from) - from + 1)
    picked = pool |> chance.shuffle() |> Enum.take(open - bar.sure)
    for plan <- plans, starts_locked?(plan, picked), do: plan.name
  end

  # The form's bar: from `least` (one open slot at least, or those set open) to its most, one less than all of the
  # slots left to chance unless another slot is locked for sure (a SyncLock's too)
  defp bar(plans, pool, elsewhere) do
    sure = Enum.count(plans, &(not &1.random and not &1.locked))
    locked_for_sure = Enum.count(plans, &(not &1.random and &1.locked)) + elsewhere
    all = sure + pool
    %{sure: sure, chance: pool, all: all, least: max(1, sure), most: if(locked_for_sure == 0, do: all - 1, else: all)}
  end

  defp in_bar?(bar, _asked, true), do: bar.most >= bar.least
  defp in_bar?(bar, asked, false), do: asked >= bar.least and asked <= bar.all

  @spec out_of_bar!(map(), boolean()) :: no_return()
  defp out_of_bar!(bar, by_chance) do
    most = max(bar.most, if(by_chance, do: bar.least, else: bar.all))
    refused!(:mixed_range, sure: bar.sure, chance: bar.chance, least: bar.least, most: most)
  end

  defp starts_locked?(%WorldPlan{random: true, name: name}, picked), do: name not in picked
  defp starts_locked?(%WorldPlan{locked: locked}, _picked), do: locked

  @doc """
  `slot` is one of `room`'s players (404 otherwise, as without a room.json) that can be given to someone: not the lock
  slot (a lock game's), which nobody plays, is opened to all or hosted (400).
  """
  @spec require_givable!(Room.t() | nil, String.t()) :: :ok
  def require_givable!(room, slot) do
    case game_of(room, slot) do
      nil -> SessionProblemError.raise!(404, :not_possible)
      game -> if Model.lock_game?(game), do: refused!(:not_possible), else: :ok
    end
  end

  @doc "The game of `room`'s slot `slot`; `nil`: no such slot (or no room.json yet)."
  @spec game_of(Room.t() | nil, String.t()) :: String.t() | nil
  def game_of(nil, _slot), do: nil
  def game_of(%Room{} = room, slot), do: Enum.find_value(Room.players(room), &if(&1.name == slot, do: &1.game))

  @spec refused!(atom()) :: no_return()
  defp refused!(problem), do: SessionProblemError.raise!(400, problem)

  @spec refused!(atom(), keyword()) :: no_return()
  defp refused!(problem, args), do: SessionProblemError.raise!(400, problem, args)
end
