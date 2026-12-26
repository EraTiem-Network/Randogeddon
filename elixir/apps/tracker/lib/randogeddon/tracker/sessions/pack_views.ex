defmodule Randogeddon.Tracker.Sessions.PackViews do
  @moduledoc """
  What the web app gets of the tracker pack in use for a slot's game, as shared's models (TrackerPacks.kt's and
  PackLogics.kt's functions, TrackerPackRoutes.kt's `slotLocations`): what the slot has of its game (`locations/3`),
  the pack's map for it (`slot_pack_map/4`, `SlotPackMap`), and the pack's own logic for it (`logic/4`, `PackLogic`),
  with its items' states where they are asked for (`with_last_items/3`).
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.PackItems
  alias Randogeddon.Core.Models.PackParts
  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Core.Models.PreparedPack
  alias Randogeddon.Tracker.Sessions.Archives
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.SummaryJson
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.PackCount
  alias Randogeddon.Tracker.State.Queries

  @levels %{
    not_reachable: "NOT_REACHABLE",
    inspect: "INSPECT",
    sequence_break: "SEQUENCE_BREAK",
    reachable: "REACHABLE"
  }

  @typedoc """
  What a slot has of its game: the game and the names of all its locations (checked ones and the ones left); whether
  its session is finished (no game server runs for it any more), whether the slot is still locked (the pack's own logic
  isn't asked for it), and its last known items, as its PopTracker last reported them (`nil`: none known).
  """
  @type locations :: %{
          game: String.t(),
          names: [String.t()],
          finished: boolean(),
          locked: boolean(),
          items: PopTrackerReport.t() | nil
        }

  @typedoc "What `logic/4` answers with: the slot's locations' names; `items`: with the items' states, `last` known."
  @type asked :: %{names: [String.t()], items: boolean(), last: PopTrackerReport.t() | nil}

  # ------------------------------------------------------------------------------------------------- the slot

  @doc """
  What slot `slot` of `live` has of its game: a finished session's from its archive (its details), a running one's from
  its tracker (or its kept snapshot while that isn't connected yet); whether it is still locked, by the same source; its
  last known pack items, a finished session's from its archive, a running one's from its tracker (none of a slot
  still locked); `nil`: no such slot.
  """
  @spec locations(atom(), LiveSession.t(), integer()) :: locations() | nil
  def locations(sessions, %LiveSession{} = live, slot) do
    finished = LiveSession.finished?(live)
    archives = LiveSessions.settings(sessions).archives
    kept = if finished, do: Archives.read(archives, live.id), else: LiveViews.shown_kept_archive(sessions, live)

    case kept do
      nil -> LiveViews.read(sessions, live.id, &live_locations(&1, slot, finished))
      _kept -> kept_locations(kept, slot, finished, fn -> last_items(sessions, live, slot, finished) end)
    end
  end

  defp live_locations(s, slot, finished) do
    case Queries.locations_of(s, slot) do
      nil ->
        nil

      {game, names} ->
        locked = Queries.still_locked?(s, slot)
        %{game: game, names: names, finished: finished, locked: locked, items: Logic.last_pack_items(s, slot)}
    end
  end

  defp kept_locations(%{"summary" => summary, "details" => details}, slot, finished, items) do
    case Enum.find(details, &(&1["slot"] == slot)) do
      nil ->
        nil

      detail ->
        locked = summary |> Map.get("players", []) |> Enum.any?(&(&1["slot"] == slot and locked?(&1)))

        detail
        |> locations_of_detail()
        |> Map.merge(%{finished: finished, locked: locked, items: if(locked, do: nil, else: items.())})
    end
  end

  defp locked?(player), do: match?(%{"lock" => %{"unlocked" => false}}, player)

  @doc """
  The locations of a slot by its details (an archive's): the ones left, and the checked ones by the items they held. A
  checked location whose item no slot's list holds (none is known) would be missing: then it is neither on the map nor
  listed.
  """
  @spec locations_of_detail(SummaryJson.object()) :: %{game: String.t(), names: [String.t()]}
  def locations_of_detail(detail) do
    checked = detail |> Map.get("sentItems", []) |> Enum.map(& &1["location"])
    %{game: detail["game"], names: Enum.uniq(Map.get(detail, "missing", []) ++ checked)}
  end

  defp last_items(sessions, live, slot, false),
    do: LiveViews.read(sessions, live.id, &Logic.last_pack_items(&1, slot))

  # An archive has them as they were written, by the slots' numbers
  defp last_items(sessions, live, slot, true) do
    items = Archives.pack_items(LiveSessions.settings(sessions).archives, live.id)

    case PopTrackerReport.from_object(items[Integer.to_string(slot)]) do
      {:ok, report} -> report
      {:error, _none} -> nil
    end
  end

  # -------------------------------------------------------------------------------------------------- the map

  @doc """
  `pack`'s map for a slot that has the locations `names`: each place with only the checks among them (a place left
  without one isn't there), each map's image at `image_of` its index, and the slot's locations no place stands for; with
  the pack's item layouts as its file has them, each image sheet at `sheet_of` its index.
  """
  @spec slot_pack_map(
          PreparedPack.t(),
          [String.t()],
          (non_neg_integer() -> String.t()),
          (non_neg_integer() -> String.t())
        ) :: ApiJson.object()
  def slot_pack_map(%PreparedPack{} = pack, names, sheet_of, image_of) do
    wanted = Map.new(names, &{&1, true})
    places = Enum.map(pack.maps, &places(&1.places, wanted))
    placed = for of_map <- places, place <- of_map, name <- place.checks, into: %{}, do: {name, true}
    maps = [pack.maps, places] |> Enum.zip() |> Enum.with_index()

    ApiJson.compact(%{
      "pack" => pack.name,
      "version" => pack.version,
      "maps" => Enum.map(maps, fn {{map, places}, index} -> map_view(map, places, image_of.(index)) end),
      "unplaced" => names |> Enum.reject(&is_map_key(placed, &1)) |> Enum.uniq() |> Enum.sort(),
      "items" => items(pack.items, sheet_of)
    })
  end

  defp places(places, wanted) do
    Enum.flat_map(places, fn place ->
      case Enum.filter(place.checks, &is_map_key(wanted, &1)) do
        [] -> []
        checks -> [%{place | checks: checks}]
      end
    end)
  end

  defp map_view(map, places, image) do
    own = %{
      "name" => map.name,
      "size" => map.size,
      "border" => map.border,
      "places" => Enum.map(places, &PackParts.place_map/1)
    }

    if map.image,
      do: own |> Map.merge(%{"image" => image, "width" => map.width, "height" => map.height}) |> ApiJson.compact(),
      else: own
  end

  defp items(nil, _sheet_of), do: nil

  defp items(%PackItems{sheets: sheets} = items, sheet_of) do
    sheets = sheets |> Enum.with_index() |> Enum.map(fn {sheet, index} -> %{sheet | file: sheet_of.(index)} end)
    PackItems.to_map(%{items | sheets: sheets})
  end

  # ------------------------------------------------------------------------------------------------ the logic

  @doc "A pack's logic that is only `status` (nothing runs that reports)."
  @spec status(PopTrackerReport.status()) :: ApiJson.object()
  def status(status) do
    %{"status" => PopTrackerReport.fields(%PopTrackerReport{status: status})["status"], "levels" => %{}, "hidden" => []}
  end

  @doc """
  What the web app gets of `report` for a slot whose checks are `asked.names`, with `pack` (the one in use for its
  game): each check's level by its section's state, the hidden ones, the map the pack shows. Anything but a running
  PopTracker's report is its status alone; one of another preparation of the pack (it was just prepared again: the
  gateway starts it anew) is `STARTING`.

  With `asked.items` also the items' states: a running PopTracker's, as it reported them now (cut); with any other
  status the slot's last known ones, `asked.last`, but none for `SLOT_LOCKED`.
  """
  @spec logic(PopTrackerReport.t(), PreparedPack.t(), asked()) :: ApiJson.object()
  def logic(%PopTrackerReport{} = report, %PreparedPack{} = pack, asked) do
    cond do
      report.status != :running ->
        report.status |> status() |> with_known(asked.items and report.status != :slot_locked, asked.last, pack)

      report.pack not in [nil, pack.id] ->
        :starting |> status() |> with_known(asked.items, asked.last, pack)

      true ->
        report |> levels(pack, asked.names) |> with_reported(asked.items, report)
    end
  end

  defp with_known(logic, true, last, pack), do: with_last_items(logic, last, pack)
  defp with_known(logic, false, _last, _pack), do: logic

  defp with_reported(logic, false, _report), do: logic

  defp with_reported(logic, true, report) do
    items = %PopTrackerReport{status: :running, items: PackCount.cut_items(report.items)}
    with_items(logic, items, report.items_at)
  end

  @doc """
  `logic` with a slot's last known items (`last`, `PackCount.last_items_of/1`) where they are of `pack` (another pack in
  use now: none); what is answered while no PopTracker reports for the slot. No `items`: none known.
  """
  @spec with_last_items(ApiJson.object(), PopTrackerReport.t() | nil, PreparedPack.t()) :: ApiJson.object()
  def with_last_items(logic, %PopTrackerReport{pack: id, items: items} = last, %PreparedPack{id: id})
      when map_size(items) > 0,
      do: with_items(logic, last, last.items_at)

  def with_last_items(logic, _none, _pack), do: logic

  defp with_items(logic, report, at),
    do: ApiJson.compact(Map.merge(logic, %{"items" => PopTrackerReport.fields(report)["items"], "itemsAt" => at}))

  defp levels(report, pack, names) do
    judged = Enum.flat_map(names, &judged(report, pack, &1))

    ApiJson.compact(%{
      "status" => status(:running)["status"],
      "levels" => Map.new(judged, fn {name, level, _visible} -> {name, Map.fetch!(@levels, level)} end),
      "hidden" => Enum.sort(for {name, _level, false} <- judged, do: name),
      "map" => shown_map(report.tabs, pack.tabs, Enum.map(pack.maps, & &1.name)),
      "reportedAt" => report.reported_at
    })
  end

  defp judged(report, pack, name) do
    with code when is_binary(code) <- Map.get(pack.check_sections, name),
         %{level: level, visible: visible} <- Map.get(report.sections, code),
         level when level != nil <- PackCount.level_of(level) do
      [{name, level, visible}]
    else
      _none -> []
    end
  end

  @doc """
  The map the pack shows after the tab switches `burst` (in their order), by `tabs` (the pack's tabs and their maps),
  among `maps` (the names of the slot's pack map's maps): the map of the last title that shows exactly one of them, else
  the first map of the last one that shows several; `nil`: no title shows any (none came, or of another pack).
  """
  @spec shown_map([String.t()], [PackParts.tab()], [String.t()]) :: String.t() | nil
  def shown_map(burst, tabs, maps) do
    by_title = Map.new(tabs, &{&1.title, Enum.filter(&1.maps, fn map -> map in maps end)})
    shown = for title <- Enum.reverse(burst), [_one | _more] = of_title <- [Map.get(by_title, title)], do: of_title

    case Enum.find(shown, &match?([_only], &1)) || List.first(shown) do
      [map | _more] -> map
      nil -> nil
    end
  end
end
