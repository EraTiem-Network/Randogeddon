defmodule Randogeddon.Tracker.Web.CheatJson do
  @moduledoc """
  The cheats' answers as the web app reads them: names in camelCase, a `nil` left out, every default written, enums by
  their serial names. Each gives the object as a map for `Randogeddon.Tracker.Web.Answers.json/3`.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Tracker.Cheats.Offers
  alias Randogeddon.Tracker.Cheats.OwnHints
  alias Randogeddon.Tracker.State.Views.CheatNames

  @doc "`GET …/manage/cheat` and `…/support` (`CheatView`)."
  @spec view(Offers.view()) :: ApiJson.object()
  def view(view) do
    %{
      "slots" => view.slots,
      "done" => view.done,
      "cheatHints" => view.cheat_hints,
      "available" => view.available,
      "log" => Enum.map(view.log, &entry/1),
      "locked" => Enum.map(view.locked, &locked/1)
    }
  end

  defp entry(entry) do
    ApiJson.compact(%{
      "ts" => entry.ts,
      "admin" => entry.admin,
      "action" => entry.action,
      "slot" => entry.slot,
      "value" => entry.value,
      "count" => entry.count,
      "values" => entry.values
    })
  end

  defp locked(locked) do
    ApiJson.compact(%{
      "slot" => locked.slot,
      "key" => locked.key,
      "keyLocation" => locked.key_location,
      "keyWorld" => locked.key_world
    })
  end

  @doc "`GET …/manage/cheat/names` and `…/support/names` (`CheatNames`)."
  @spec names(CheatNames.t()) :: ApiJson.object()
  def names(%CheatNames{} = names) do
    ApiJson.compact(%{
      "items" => names.items,
      "locations" => names.locations,
      "incoming" => Enum.map(names.incoming, &incoming/1),
      "placementsKnown" => names.placements_known,
      "hintLocations" => names.hint_locations,
      "hintItems" => names.hint_items,
      "slotHintItems" => names.slot_hint_items,
      "itemCopies" => names.item_copies,
      "availableLocations" => names.available_locations,
      "availableUnknown" => reason(names.available_unknown)
    })
  end

  @doc "`GET …/hints` (`OwnHints`)."
  @spec own_hints(OwnHints.view()) :: ApiJson.object()
  def own_hints(view) do
    %{
      "max" => view.max,
      "open" => Enum.map(view.open, &%{"slot" => &1.slot, "item" => &1.item, "finder" => &1.finder}),
      "slots" => Enum.map(view.slots, &%{"name" => &1.name, "locked" => &1.locked})
    }
  end

  @doc "`GET …/hints/items` (`OwnHintItems`)."
  @spec own_items(OwnHints.items()) :: ApiJson.object()
  def own_items(items), do: %{"known" => items.known, "locked" => items.locked, "items" => items.items}

  # Why the logic can't say, by its serial name
  defp reason(nil), do: nil
  defp reason(unknown), do: Atom.to_string(unknown)

  defp incoming(check), do: %{"location" => check.location, "world" => check.world, "item" => check.item}
end
