defmodule Randogeddon.Tracker.Web.SpoilerJson do
  @moduledoc """
  The spoiler log's answers as `ApiJson` writes shared's models (Spoiler.kt): the Kotlin properties' names, a `nil` left
  out, every default written. Each gives the object as a map for `Randogeddon.Tracker.Web.Answers.json/3`.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Tracker.Spoiler.Paths.PathEntry
  alias Randogeddon.Tracker.Spoiler.Placements.Placement
  alias Randogeddon.Tracker.Spoiler.Playthrough
  alias Randogeddon.Tracker.Spoiler.Settings

  @type object :: ApiJson.object()

  @doc "`GET …/spoiler` (shared `Spoiler`): with the seed's `slots` by name and how many placements the log has."
  @spec playthrough(Playthrough.t(), [String.t()], non_neg_integer()) :: object()
  def playthrough(%Playthrough{} = playthrough, slots, placements) do
    ApiJson.compact(%{
      "seedName" => playthrough.seed,
      "spheres" => Enum.map(playthrough.spheres, &sphere/1),
      "lines" => playthrough.lines,
      "unreduced" => playthrough.unreduced,
      "pathsFrom" => playthrough.paths_from,
      "slots" => slots,
      "placements" => placements
    })
  end

  defp sphere(sphere), do: %{"number" => sphere.number, "entries" => sphere.entries, "checked" => sphere.checked}

  @doc "`GET …/spoiler/settings` (shared `SpoilerSettings`)."
  @spec settings(Settings.t()) :: object()
  def settings(%Settings{} = settings) do
    %{
      "general" => Enum.map(settings.general, &option/1),
      "slots" => Enum.map(settings.slots, &slot/1),
      "sections" => Enum.map(settings.sections, &section/1)
    }
  end

  defp option({name, value}), do: %{"name" => name, "value" => value}

  defp slot(slot) do
    ApiJson.compact(%{
      "number" => slot.number,
      "name" => slot.name,
      "game" => slot.game,
      "options" => Enum.map(slot.options, &option/1)
    })
  end

  defp section(section), do: %{"title" => section.title, "lines" => section.lines, "more" => section.more}

  @doc "`GET …/spoiler/placements` (shared `SpoilerPlacements`): a page, each with whether it is found already."
  @spec placements({non_neg_integer(), non_neg_integer(), [Placement.t()]}, (Placement.t() -> boolean())) :: object()
  def placements({total, from, placements}, checked?) do
    %{"total" => total, "from" => from, "placements" => Enum.map(placements, &placement(&1, checked?.(&1)))}
  end

  defp placement(placement, checked) do
    %{
      "location" => placement.location,
      "finder" => placement.finder,
      "item" => placement.item,
      "receiver" => placement.receiver,
      "checked" => checked
    }
  end

  @doc "`GET …/spoiler/paths` (shared `SpoilerPaths`): a page."
  @spec paths({non_neg_integer(), non_neg_integer(), [PathEntry.t()]}) :: object()
  def paths({total, from, paths}), do: %{"total" => total, "from" => from, "paths" => Enum.map(paths, &path/1)}

  defp path(path), do: %{"location" => path.location, "slot" => path.slot, "regions" => path.regions}

  @doc "`GET …/spoiler/log` (shared `SpoilerLines`): a page of the log's lines."
  @spec lines(%{from: non_neg_integer(), total: non_neg_integer(), lines: [String.t()]}) :: object()
  def lines(page), do: %{"from" => page.from, "total" => page.total, "lines" => page.lines}

  @doc "`GET …/spoiler/search` (shared `SpoilerFindings`): the numbers of the lines found."
  @spec findings(%{lines: [non_neg_integer()], more: boolean()}) :: object()
  def findings(found), do: %{"lines" => found.lines, "more" => found.more}
end
