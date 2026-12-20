defmodule Randogeddon.Gateway.Logic.Questions do
  @moduledoc """
  The logic's questions as `logic_run.py` reads them and its answers as the gateway reads them (Logic.kt's
  `available`, `blocked`, `blockedItem` and `mismatchesOf`).

  A question is one JSON object on one line, its fields in the order Kotlin wrote them (`ApiJson` encoding the
  request, the keys in the order of its properties) and its number (`id`) last: `pairs/1` give the fields, each
  value as JSON already, and `line/1` writes them with the number (`Randogeddon.Gateway.Logic.Run` adds it). The
  script reads it as JSON, so the order is only Kotlin's, kept to compare the lines.

      available     {"slots": [...], "maps": [...], "locks": {...}}
      blocked       {"slots": [...], "locks": {...}, "blocked": {"slot", "location", "depth", "most", "full"}}
      blocked_item  {"slots": [...], "locks": {...}, "blocked_item": {"slot", "item", "depth", "most", "full"}}

  (`locks` left out where there are none.) The answers are read as Kotlin reads them: what can't be read is left out,
  not an error (a slot whose map isn't one, a region that isn't a number).
  """

  alias Randogeddon.Core.Models.AvailableAnswer
  alias Randogeddon.Core.Models.AvailableRequest
  alias Randogeddon.Core.Models.AvailableSlot
  alias Randogeddon.Core.Models.BlockedCheck
  alias Randogeddon.Core.Models.BlockedItemFound
  alias Randogeddon.Core.Models.BlockedItemRequest
  alias Randogeddon.Core.Models.BlockedRequest
  alias Randogeddon.Core.Models.LocksFound
  alias Randogeddon.Core.Models.LogicJson
  alias Randogeddon.Gateway.LogSecrets

  # The longest reason a slot's mismatch is kept with (one line of the script's)
  @max_mismatch 500

  @typedoc "A question's fields in their order, each value as JSON."
  @type pairs :: [{String.t(), iodata()}]

  @typedoc "The slots whose rebuild doesn't fit the seed, with why (the script's ready line)."
  @type mismatches :: %{optional(integer()) => String.t()}

  @doc "The question's fields, as the script reads them."
  @spec pairs(AvailableRequest.t() | BlockedRequest.t() | BlockedItemRequest.t()) :: pairs()
  def pairs(%AvailableRequest{} = request) do
    [{"slots", slots(request.slots)}, {"maps", JSON.encode!(request.maps)}] ++ locks(request.locks)
  end

  def pairs(%BlockedRequest{} = request) do
    asked = [{"slot", int(request.slot)}, {"location", int(request.location)} | limits(request)]
    [{"slots", slots(request.slots)} | locks(request.locks)] ++ [{"blocked", object(asked)}]
  end

  def pairs(%BlockedItemRequest{} = request) do
    asked = [{"slot", int(request.slot)}, {"item", int(request.item)} | limits(request)]
    [{"slots", slots(request.slots)} | locks(request.locks)] ++ [{"blocked_item", object(asked)}]
  end

  @doc "The question's line (without its line end) with its number `id` last."
  @spec line(pairs(), pos_integer()) :: iolist()
  def line(pairs, id), do: object(pairs ++ [{"id", int(id)}])

  defp slots(slots), do: ["[", Enum.map_intersperse(slots, ",", &slot/1), "]"]

  defp slot(%AvailableSlot{} = slot) do
    object([{"slot", int(slot.slot)}, {"items", JSON.encode!(slot.items)}, {"checked", JSON.encode!(slot.checked)}])
  end

  defp locks(nil), do: []

  defp locks(%LocksFound{} = locks) do
    [{"locks", object([{"slot", int(locks.slot)}, {"items", JSON.encode!(locks.items)}])}]
  end

  defp limits(request) do
    [{"depth", int(request.depth)}, {"most", int(request.most)}, {"full", Atom.to_string(request.full)}]
  end

  defp int(number), do: Integer.to_string(number)

  defp object(pairs) do
    ["{", Enum.map_intersperse(pairs, ",", fn {key, value} -> [JSON.encode!(key), ":", value] end), "}"]
  end

  @doc """
  The answer to an available question (`asked`: its slots and maps), or `nil` where the script's reply has no
  `available` object (a failed answer). Each slot's count (a list's length; a number from a logic before 0.21.8),
  its reachable locations, the maps, the regions it reaches, what opens its blocked regions, whether its goal is in
  reach (each left out where the logic before didn't say it), and the asked slots' `mismatches`.
  """
  @spec available(map(), AvailableRequest.t(), mismatches()) :: AvailableAnswer.t() | nil
  def available(%{"available" => answers} = reply, %AvailableRequest{} = request, mismatches) when is_map(answers) do
    asked = MapSet.new(Enum.map(request.slots, & &1.slot) ++ request.maps)

    %AvailableAnswer{
      available: by_slot(answers, &count/1),
      locations: by_slot(answers, &numbers(&1, :long)),
      maps: by_slot(object_of(reply, "maps"), &slot_map/1),
      regions: by_slot(object_of(reply, "regions"), &numbers(&1, :int)),
      needs: by_slot(object_of(reply, "needs"), &needs/1),
      mismatches: Map.filter(mismatches, fn {slot, _why} -> MapSet.member?(asked, slot) end),
      finishable: by_slot(object_of(reply, "finishable"), &finishable/1)
    }
  end

  def available(_reply, _request, _mismatches), do: nil

  # Each entry with a slot's number as its key whose value reads ({:ok, value}); the others left out
  defp by_slot(object, read) do
    for {key, value} <- object,
        {:ok, slot} <- [LogicJson.int_key(key)],
        {:ok, found} <- [read.(value)],
        into: %{} do
      {slot, found}
    end
  end

  defp object_of(reply, key) do
    case Map.get(reply, key) do
      object when is_map(object) -> object
      _ -> %{}
    end
  end

  # A list: how many; a number (a logic before 0.21.8): that; anything else: no answer for the slot
  defp count(found) when is_list(found), do: {:ok, length(found)}

  defp count(found) do
    case LogicJson.int(found) do
      {:ok, number} -> {:ok, number}
      {:error, _} -> {:ok, nil}
    end
  end

  # A list's numbers that read, the others left out (Kotlin's mapNotNull); no list: none
  defp numbers(values, kind) when is_list(values) do
    read = if kind == :long, do: &LogicJson.long/1, else: &LogicJson.int/1
    {:ok, for(value <- values, {:ok, number} <- [read.(value)], do: number)}
  end

  defp numbers(_values, _kind), do: :error

  defp slot_map(value) do
    case AvailableAnswer.slot_map(value) do
      {:ok, map} -> {:ok, map}
      {:error, _} -> :error
    end
  end

  defp needs(by_region) when is_map(by_region), do: {:ok, by_slot(by_region, &numbers(&1, :long))}
  defp needs(_by_region), do: :error

  defp finishable(reached) when is_boolean(reached), do: {:ok, reached}
  defp finishable(_reached), do: :error

  @doc "What blocks the check, from the script's reply (its `blocked`); `nil`: none, or not a chain."
  @spec blocked(map()) :: BlockedCheck.t() | nil
  def blocked(%{"blocked" => node}) when is_map(node) do
    case BlockedCheck.from_value(node) do
      {:ok, check} -> check
      {:error, _} -> nil
    end
  end

  def blocked(_reply), do: nil

  @doc "Where the item lies, from the script's reply (`blocked_item`); `nil`: none, or not that."
  @spec blocked_item(map()) :: BlockedItemFound.t() | nil
  def blocked_item(%{"blocked_item" => found}) when is_map(found) do
    case BlockedItemFound.from_value(found) do
      {:ok, item} -> item
      {:error, _} -> nil
    end
  end

  def blocked_item(_reply), do: nil

  @doc """
  The slots whose rebuild doesn't fit the seed, from the script's ready line (`mismatches`: slot to why), each reason
  on one line and at most 500 characters; none from a script of before.
  """
  @spec mismatches_of(map()) :: mismatches()
  def mismatches_of(%{"mismatches" => mismatches}) when is_map(mismatches) do
    for {key, why} <- mismatches,
        {:ok, slot} <- [LogicJson.int_key(key)],
        reason when is_binary(reason) <- [reason(why)],
        into: %{} do
      {slot, reason |> LogSecrets.one_line() |> String.slice(0, @max_mismatch)}
    end
  end

  def mismatches_of(_ready), do: %{}

  # A JSON primitive's content, as Kotlin's contentOrNull: a string, a number or a boolean as text; null: none
  defp reason(why) when is_binary(why), do: why
  defp reason(why) when is_number(why) or is_boolean(why), do: to_string(why)
  defp reason(_why), do: nil
end
