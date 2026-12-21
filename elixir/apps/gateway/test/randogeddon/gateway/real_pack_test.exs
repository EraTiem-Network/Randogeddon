defmodule Randogeddon.Gateway.RealPackTest do
  # A real PopTracker pack read as the gateway reads one (RealPackTest.kt): for trying the reader on a pack an
  # Administrator uploaded, which is never in the repository (nothing of a real pack is). Runs only with the
  # environment variable REAL_PACK set to the pack's zip (`REAL_PACK=/path/to/pack.zip mix test
  # apps/gateway/test/randogeddon/gateway/real_pack_test.exs`), else it is skipped. Its report goes to the test's
  # output: per variant the maps (image, size, square size, places), the locations and sections read, the ID table,
  # what of it names no section and its keys' names without a number, the tabs with their maps, the item grid in counts
  # and the notes. The game's real locations aren't at hand here: a stand-in table of the pack's own ID table's IDs
  # (`L<id>` each) tries the way by ID from end to end. With REAL_PACK_RUN set to a folder, the copy PopTracker
  # would run on (`PackRunCopy.write/6`) of the first variant is written there too, to try with PopTracker itself
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.PackItems
  alias Randogeddon.Gateway.ImageHeaders
  alias Randogeddon.Gateway.PackItemsReader
  alias Randogeddon.Gateway.PackReader
  alias Randogeddon.Gateway.PackReader.Lua
  alias Randogeddon.Gateway.PackRunCopy

  @path System.get_env("REAL_PACK", "")

  @tag skip: if(@path == "", do: "REAL_PACK names no pack's zip", else: false)
  test "a real pack's maps, places and ID table, as a report" do
    pack = @path |> File.read!() |> PackReader.read_pack!()
    variants = PackReader.variants(pack)

    head = [
      "Pack: root '#{pack.root}', #{length(pack.files)} files, #{map_size(pack.texts)} JSON and Lua files read",
      "Variants: " <> Enum.map_join(variants, ", ", &"'#{&1.key}'")
    ]

    lines = head ++ Enum.flat_map(variants, &variant(pack, &1.key)) ++ run_copy(pack, hd(variants).key)
    IO.puts(Enum.join(lines, "\n"))
  end

  defp variant(pack, key) do
    ids = pack |> Lua.id_tables(key) |> Enum.flat_map(& &1.entries) |> Enum.map(&elem(&1, 0)) |> Enum.uniq()
    table = Map.new(ids, &{"L#{&1}", &1})
    layout = PackReader.layout(pack, key, table)
    wanted = for map <- layout.maps, map.image, do: map.image
    images = PackReader.read(pack, wanted, PackReader.max_pack_image())

    ["", "== Variant '#{key}' (stand-in table: #{map_size(table)} IDs)", "Maps: #{length(layout.maps)}"] ++
      (layout.maps |> Enum.with_index() |> Enum.map(fn {map, i} -> map_line(map, i, images) end)) ++
      [
        "Locations read: #{layout.locations_read}, sections read: #{layout.sections_read}",
        "ID table: #{layout.id_entries} entries (#{layout.id_strings} @ strings); " <>
          "#{layout.id_resolved} entries name only sections found alone; " <>
          "#{length(layout.id_unresolved)} strings not found or not one alone"
      ] ++
      Enum.map(Enum.take(layout.id_unresolved, 10), &"  #{&1}") ++
      ["ID table's key names without a number: #{length(layout.id_names)}"] ++
      Enum.map(layout.id_names, &"  #{&1}") ++
      [
        "Placed: #{layout.placed} of #{layout.locations}; sections without a check found: #{layout.unmatched}",
        "Tabs: #{length(layout.tabs)}",
        "Sections for PopTracker: #{length(layout.sections)}"
      ] ++
      Enum.map(layout.tabs, &"  '#{&1.title}': #{Enum.map_join(&1.maps, ", ", fn m -> "'#{m}'" end)}") ++
      items(pack, key) ++ ["Notes:" | Enum.map(layout.notes, &"  #{&1}")]
  end

  # REAL_PACK_RUN: the copy PopTracker runs on, of the first variant, in that folder
  defp run_copy(pack, key) do
    case System.get_env("REAL_PACK_RUN", "") do
      "" ->
        []

      run ->
        sections = PackReader.layout(pack, key, nil).sections
        :ok = PackRunCopy.write(pack.bytes, pack.root, key, sections, run, [])
        ["Run copy: #{run}"]
    end
  end

  defp map_line(map, i, images) do
    bytes = map.image && images[map.image]
    info = bytes && ImageHeaders.info(bytes)
    taken = if info, do: " (#{info.type} #{info.width} x #{info.height})", else: ""
    image = "#{map.image || "not found"}#{taken}"
    checks = map.places |> Enum.map(&length(&1.checks)) |> Enum.sum()

    "  #{i}. '#{map.name}': image #{image}, squares #{map.size} (border #{map.border}), " <>
      "#{length(map.places)} places, #{checks} checks"
  end

  # The item grid, in counts only (no item's name or code)
  defp items(pack, key) do
    read = PackItemsReader.read_items(pack, key)
    grid = read.items

    [
      "Items read: #{read.items_read}; grid items #{length((grid && grid.items) || [])}; cell codes resolved " <>
        "#{read.codes_resolved}, not #{read.codes_unresolved}; images wanted #{read.images_wanted}, found " <>
        "#{read.images_found}; item notes #{length(read.notes)}",
      "  Tree compact: #{PackItems.cell_count(grid && grid.compact)} item cells",
      "  Tree all: #{PackItems.cell_count(grid && grid.all)} item cells"
    ]
  end
end
