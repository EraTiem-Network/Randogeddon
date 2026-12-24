defmodule Randogeddon.Tracker.Cheats.Texts do
  @moduledoc """
  A cheat as the live feed and the cheat log show it (Cheats.kt's `who`, `cheatText`, `picksRecord`, `picksText`).
  Pure functions.
  """

  alias Randogeddon.Tracker.Cheats.PlannedPick
  alias Randogeddon.Tracker.State.Views.FeedEvent

  defmodule PicksRecord do
    @moduledoc """
    How a cheat for several is logged and shown, of what was carried out: `slot` its slot (several: each once, in one
    line), `values` each pick as it is shown ("5 × Small Key", "Bow"; with several slots each as "Slot · Location"),
    `value` the first three of those in one line, `count` how many in all (copies counted). One pick of one copy is
    as the single cheat: `value` alone, no `values`.
    """

    @enforce_keys [:slot, :value, :count, :values]
    defstruct [:slot, :value, :count, :values]

    @type t :: %__MODULE__{slot: String.t(), value: String.t(), count: pos_integer(), values: [String.t()]}
  end

  @doc "Who ran a cheat as the log and the feed show it: an Administrator by name, the others with their role."
  @spec who(String.t(), String.t()) :: String.t()
  def who(name, "manager"), do: "#{name} (Session-Manager)"
  def who(name, "support"), do: "#{name} (support)"
  def who(name, _administrator), do: name

  @doc ~s[For the live feed: "Alice gave Mantis Claw to Alice-HK", "Bob (support) …" for anyone but an Administrator.]
  @spec cheat(String.t(), FeedEvent.cheat_action(), String.t(), String.t() | nil, String.t()) :: String.t()
  def cheat(name, action, slot, value, role \\ "administrator"),
    do: "#{who(name, role)} #{did(action, slot, value)}"

  defp did(:item, slot, value), do: "gave #{value} to #{slot}"
  defp did(:location, slot, value), do: "checked #{value} in #{slot}"
  defp did(:release, slot, _value), do: "released #{slot}"
  defp did(:collect, slot, _value), do: "collected for #{slot}"
  defp did(:hint, slot, value), do: "hinted #{value} for #{slot}"
  defp did(:hint_location, slot, value), do: "hinted what is at #{value} in #{slot}"
  defp did(:key_location, slot, value), do: "checked the key to #{slot} at #{value}"
  defp did(:key_hint, slot, value), do: "hinted where the key to #{slot} is: #{value}"
  defp did(:unlock, slot, nil), do: "unlocked #{slot}"
  defp did(:unlock, slot, value), do: "unlocked #{slot} (its key at #{value})"

  @doc "How a cheat for several is logged and shown, of what was carried out (`done`, not empty, in the order asked)."
  @spec record([PlannedPick.t()]) :: PicksRecord.t()
  def record([%PlannedPick{count: 1} = pick]),
    do: %PicksRecord{slot: pick.world, value: pick.value, count: 1, values: []}

  def record(done) do
    slot = done |> Enum.map(& &1.world) |> Enum.uniq() |> Enum.join(", ")
    values = Enum.map(done, &shown(&1, slot))
    count = Enum.sum_by(done, & &1.count)
    %PicksRecord{slot: slot, value: values |> Enum.take(3) |> Enum.join(", "), count: count, values: values}
  end

  defp shown(pick, slot) do
    copies = if pick.count > 1, do: "#{pick.count} × #{pick.value}", else: pick.value
    if pick.world == slot, do: copies, else: "#{pick.world} · #{copies}"
  end

  @doc """
  For the live feed, a cheat for several: "Alice gave 5 × Small Key, Bow to Alice-HK", "Alice checked 12 locations in
  Alice-HK: A, B, C, …" (the count where the record's `value` doesn't name them all). One pick of one copy as the
  single cheat (`cheat/5`).
  """
  @spec picks(String.t(), FeedEvent.cheat_action(), PicksRecord.t(), String.t()) :: String.t()
  def picks(name, action, record, role \\ "administrator")

  def picks(name, action, %PicksRecord{values: []} = record, role),
    do: cheat(name, action, record.slot, record.value, role)

  def picks(name, action, %PicksRecord{} = record, role),
    do: "#{who(name, role)} #{did_picks(action, record, Enum.count_until(record.values, 4) <= 3)}"

  defp did_picks(:item, record, true), do: "gave #{record.value} to #{record.slot}"
  defp did_picks(:item, record, false), do: "gave #{record.count} items to #{record.slot}: #{record.value}, …"
  defp did_picks(_location, record, true), do: "checked #{record.value} in #{record.slot}"

  defp did_picks(_location, record, false),
    do: "checked #{record.count} locations in #{record.slot}: #{record.value}, …"
end
