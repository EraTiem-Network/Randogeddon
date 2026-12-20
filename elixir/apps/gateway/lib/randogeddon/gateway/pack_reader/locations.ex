defmodule Randogeddon.Gateway.PackReader.Locations do
  @moduledoc """
  A variant's maps and places, matched with a game's locations (PackReader.kt's `layout`): each map with its image's
  path in the pack and its places (only those with a check), and the counts; notes for what wasn't taken.

  A location's ID is the path of names from the top of its file (its `parent`, where it names one, instead of the one
  above it in the file), joined with `/`; a location without a name is one all the same (PopTracker shows it, its ID
  ending with `/`). Its sections are linked to Archipelago's locations: by the pack's ID table first
  (`Randogeddon.Gateway.PackReader.Lua`: `@Area/Location/Section` names the section `Section` of the location whose
  ID is `Area/Location`, else of the only one whose ID ends with it), then, for the sections it didn't reach, by name:
  the section's own, the location's (where it is the location's only section, or its only unnamed one), then
  `Location - Section`, `Location: Section`, `Location Section`. A section with `ref` stands for the section it names.
  A place on a map shows its location's sections (not its children's: they have places of their own), on the map its
  `map` names (exactly, else the one map of that name in other case).

  A place's `x` and `y` (numbers, or strings of one) are its square's centre, in the map image's pixels: PopTracker's
  map widget draws a location's square from `x - size / 2`, `y - size / 2`, with its border outside it.

  Kotlin's locations and sections were objects changed in place (a parent set, links added); here they are maps by
  their index in the order they were read, the links kept apart.
  """

  alias Randogeddon.Gateway.PackJson
  alias Randogeddon.Gateway.PackReader
  alias Randogeddon.Gateway.PackReader.Lua
  alias Randogeddon.Gateway.PackReader.Tabs

  # How deep a pack's locations nest at most (deeper ones are left out), and how far a section's `ref` is followed
  @max_depth 32
  @max_refs 8

  @typedoc "A place on a map (shared's `PackPlace`)."
  @type place :: %{
          name: String.t(),
          area: String.t(),
          x: integer(),
          y: integer(),
          size: integer(),
          checks: [String.t()]
        }

  @typedoc "A map laid out: its name, its image's path in the pack (`nil`: none), its squares and its places."
  @type laid_map :: %{name: String.t(), image: String.t() | nil, size: integer(), border: integer(), places: [place()]}

  @typedoc """
  A section as PopTracker names it (`@` and its location's path, `/`, its name: `code`) with the visibility rules of
  its location, of the locations above it and its own (each a rule set that must hold).
  """
  @type section :: %{code: String.t(), visibility: [[[String.t()]]]}

  @typedoc """
  A pack's maps and places for a variant (PackReader.kt's `PackLayout`): `locations` the game's (`nil`: no game to
  match with), how many of them a place stands for, how many of the pack's checks found none; what was read (for a
  report); the tabs; every section (no `ref`) for PopTracker's run; each Archipelago location matched with the code of
  its first section.
  """
  @type layout :: %{
          maps: [laid_map()],
          locations: non_neg_integer() | nil,
          placed: non_neg_integer(),
          unmatched: non_neg_integer(),
          notes: [String.t()],
          locations_read: non_neg_integer(),
          sections_read: non_neg_integer(),
          id_entries: non_neg_integer(),
          id_strings: non_neg_integer(),
          id_resolved: non_neg_integer(),
          id_unresolved: [String.t()],
          id_names: [String.t()],
          tabs: [Tabs.tab()],
          sections: [section()],
          check_sections: %{optional(String.t()) => String.t()}
        }

  @doc """
  `variant`'s maps and places, matched with `table` (the game's locations, name to ID; `nil`: no game).
  """
  @spec layout(PackReader.contents(), String.t(), %{optional(String.t()) => integer()} | nil) :: layout()
  def layout(contents, variant, table) do
    {maps, map_notes, map_looked} = PackReader.maps_of(contents, variant)
    {files, file_notes, file_looked} = PackReader.files_of(contents, variant, :locations, &looks_like_locations?/1)
    tree = read_files(contents, files)
    {tree, unparented} = parents(tree)
    tree = Map.put(tree, :ids, ids(tree))
    tree = Map.put(tree, :by_name, by_name(tree))
    tables = Lua.id_tables(contents, variant)
    ids = resolve_ids(tree, tables)
    linked = link(tree, tables, ids, table)
    {places, unknown_maps} = places(tree, maps, linked.links)
    {tabs, tab_notes, tab_looked} = Tabs.tabs_of(contents, variant, maps)
    laid = Enum.map(maps, &laid(contents, variant, &1, places))
    unparsed = PackReader.unparsed_notes(contents, map_looked ++ file_looked ++ tab_looked)

    notes =
      contents.notes ++
        map_notes ++
        file_notes ++
        unparented_note(unparented) ++
        linked.notes ++
        unknown_note(unknown_maps) ++
        tab_notes ++
        unparsed ++
        if(maps == [], do: ["No maps found for this variant"], else: []) ++
        Enum.flat_map(laid, &image_note/1)

    result(tree, table, linked, ids, %{maps: laid, tabs: tabs, notes: notes})
  end

  defp result(tree, table, linked, ids, laid) do
    placed = laid.maps |> Enum.flat_map(fn map -> Enum.flat_map(map.places, & &1.checks) end) |> MapSet.new()

    %{
      maps: Enum.map(laid.maps, &Map.delete(&1, :wanted)),
      locations: if(table, do: map_size(table)),
      placed: if(table, do: table |> Map.keys() |> Enum.count(&MapSet.member?(placed, &1)), else: 0),
      unmatched: if(table, do: Enum.count(checks(tree), &(Map.get(linked.links, &1, []) == [])), else: 0),
      notes: PackReader.cut(laid.notes),
      locations_read: map_size(tree.locs),
      sections_read: map_size(tree.secs),
      id_entries: length(ids.entries),
      id_strings: ids.entries |> Enum.map(&length(elem(&1, 1))) |> Enum.sum(),
      id_resolved: Enum.count(ids.entries, fn {_id, strings} -> Enum.all?(strings, &(ids.targets[&1] != nil)) end),
      id_unresolved: Enum.map(ids.unresolved, fn {string, why} -> "#{string}: #{why}" end),
      id_names: Enum.map(ids.names, fn {name, why} -> "#{name}: #{why}" end),
      tabs: laid.tabs,
      sections: sections(tree),
      check_sections: Map.new(linked.first, fn {name, sec} -> {name, code_of(tree, sec)} end)
    }
  end

  # A locations file: a list of objects, one at least with a name and children, sections or places on maps
  defp looks_like_locations?(element) do
    is_list(element) and element != [] and Enum.all?(element, &PackJson.object?/1) and
      Enum.any?(element, fn location ->
        PackJson.text(location, "name") != nil and
          Enum.any?(["children", "sections", "map_locations"], &PackJson.has?(location, &1))
      end)
  end

  # ------------------------------------------------------------------------------------------- reading the files

  defp read_files(contents, files) do
    tree = %{locs: %{}, secs: %{}}

    Enum.reduce(files, tree, fn file, tree ->
      contents |> PackReader.json(file) |> PackJson.list() |> Enum.reduce(tree, &read_location(&1, nil, 0, &2))
    end)
  end

  defp read_location({:obj, _pairs} = fields, parent, depth, tree) when depth <= @max_depth do
    index = map_size(tree.locs)
    sections = fields |> PackJson.get("sections") |> PackJson.list() |> Enum.filter(&PackJson.object?/1)
    first = map_size(tree.secs)
    secs = sections |> Enum.with_index(first) |> Map.new(fn {section, n} -> {n, section(section, index)} end)

    loc = %{
      name: PackJson.text(fields, "name") || "",
      parent: parent,
      parent_key: PackJson.text(fields, "parent"),
      spots: fields |> PackJson.get("map_locations") |> PackJson.list() |> Enum.flat_map(&spot/1),
      visibility: PackReader.rules_of(PackJson.get(fields, "visibility_rules")),
      sections: Enum.to_list(first..(first + length(sections) - 1)//1)
    }

    tree = %{tree | locs: Map.put(tree.locs, index, loc), secs: Map.merge(tree.secs, secs)}

    fields
    |> PackJson.get("children")
    |> PackJson.list()
    |> Enum.reduce(tree, &read_location(&1, index, depth + 1, &2))
  end

  defp read_location(_element, _parent, _depth, tree), do: tree

  defp spot(spot) do
    map = PackJson.text(spot, "map")
    x = PackJson.number(spot, "x")
    y = PackJson.number(spot, "y")

    if map != nil and x != nil and y != nil do
      [%{map: map, x: x, y: y, size: PackReader.rounded_if(PackJson.number(spot, "size"), &(&1 > 0))}]
    else
      []
    end
  end

  defp section(section, loc) do
    hosted = PackJson.has?(section, "hosted_item")

    count =
      case PackJson.number(section, "item_count") do
        nil -> if hosted, do: 0, else: 1
        count -> PackJson.round_int(count)
      end

    %{
      loc: loc,
      name: PackJson.text(section, "name"),
      ref: PackJson.text(section, "ref"),
      checks: count,
      visibility: PackReader.rules_of(PackJson.get(section, "visibility_rules"))
    }
  end

  # ------------------------------------------------------------------------------------------ IDs and parents

  # Each location's ID: the names from the top of the tree to it
  defp ids(tree) do
    Map.new(tree.locs, fn {index, _loc} ->
      names = tree |> ancestry(index) |> Enum.map(&tree.locs[&1].name) |> Enum.reverse()
      {index, Enum.join(names, "/")}
    end)
  end

  # The location and the ones above it, nearest first (at most a path's depth)
  defp ancestry(tree, index), do: ancestry(tree, index, [], 0)

  defp ancestry(_tree, nil, acc, _steps), do: Enum.reverse(acc)
  defp ancestry(_tree, _index, acc, steps) when steps > @max_depth, do: Enum.reverse(acc)
  defp ancestry(tree, index, acc, steps), do: ancestry(tree, tree.locs[index].parent, [index | acc], steps + 1)

  defp by_name(tree) do
    tree.locs |> Enum.sort_by(&elem(&1, 0)) |> Enum.group_by(fn {_index, loc} -> loc.name end, &elem(&1, 0))
  end

  # The locations `path` names: the one of that ID (as PopTracker looks first), else those whose ID ends with it
  defp located(tree, path) do
    clean = path |> String.replace_prefix("@", "") |> String.trim("/")
    last = clean |> String.split("/") |> List.last()

    found =
      tree.by_name
      |> Map.get(last, [])
      |> Enum.filter(&(tree.ids[&1] == clean or String.ends_with?(tree.ids[&1], "/" <> clean)))

    case Enum.filter(found, &(tree.ids[&1] == clean)) do
      [] -> found
      exact -> exact
    end
  end

  # Each `parent` taken where it names one location (not one below it); the IDs by the file's tree first
  defp parents(tree) do
    tree = tree |> Map.put(:ids, ids(tree)) |> then(&Map.put(&1, :by_name, by_name(&1)))
    keyed = tree.locs |> Enum.filter(fn {_index, loc} -> loc.parent_key != nil end) |> Enum.sort_by(&elem(&1, 0))

    Enum.reduce(keyed, {tree, 0}, fn {index, loc}, {tree, unparented} ->
      target =
        case located(tree, loc.parent_key) do
          [one] -> one
          _other -> nil
        end

      if target == nil or index in ancestry(tree, target) do
        {tree, unparented + 1}
      else
        {put_in(tree, [:locs, index, :parent], target), unparented}
      end
    end)
  end

  defp unparented_note(0), do: []

  defp unparented_note(count) do
    ["#{count} locations' parent wasn't found (or is one of their own): they stay where their file has them"]
  end

  # The section that `path` (`Area/Location/Section`, `@` before it or not) names: the only location of that path, its
  # (first) section of that name; else why not
  defp section_of(tree, path) do
    clean = path |> String.replace_prefix("@", "") |> String.trim()

    if String.contains?(clean, "/") do
      {location, name} = split_last(clean)

      case located(tree, location) do
        [one] -> named_section(tree, one, name)
        [] -> {:error, "no such location"}
        found -> {:error, "#{length(found)} locations of that path"}
      end
    else
      {:error, "it names no location and section"}
    end
  end

  defp named_section(tree, loc, name) do
    case Enum.find(tree.locs[loc].sections, &(tree.secs[&1].name == name)) do
      nil -> {:error, "its location has no such section"}
      sec -> {:ok, sec}
    end
  end

  defp split_last(text) do
    parts = String.split(text, "/")
    {parts |> Enum.drop(-1) |> Enum.join("/"), List.last(parts)}
  end

  # ------------------------------------------------------------------------------------------------ the ID table

  # The ID tables' entries, each `@` string looked up (the game's IDs or not), and the names their keys use that have
  # no number
  defp resolve_ids(tree, tables) do
    entries = Enum.flat_map(tables, & &1.entries)
    names = tables |> Enum.flat_map(& &1.unresolved) |> ordered_put()

    {targets, unresolved} =
      entries
      |> Enum.flat_map(&elem(&1, 1))
      |> Enum.reduce({%{}, []}, &look_up(tree, &1, &2))

    %{entries: entries, names: names, targets: targets, unresolved: Enum.reverse(unresolved)}
  end

  defp look_up(tree, string, {targets, unresolved}) do
    if Map.has_key?(targets, string) do
      {targets, unresolved}
    else
      case target(tree, string) do
        {:ok, sec} -> {Map.put(targets, string, sec), unresolved}
        {:error, why} -> {Map.put(targets, string, nil), [{string, why} | unresolved]}
      end
    end
  end

  defp target(tree, string) do
    case section_of(tree, string) do
      {:ok, sec} -> if tree.secs[sec].ref == nil, do: {:ok, sec}, else: {:error, "it names a section with ref"}
      error -> error
    end
  end

  # Pairs by their first place, each with its last value (a LinkedHashMap's `putAll`)
  defp ordered_put(pairs) do
    last = Map.new(pairs)
    pairs |> Enum.map(&elem(&1, 0)) |> Enum.uniq() |> Enum.map(&{&1, last[&1]})
  end

  # Every section with a check of its own (no `ref`), in the order read
  defp checks(tree) do
    tree.secs
    |> Enum.filter(fn {_index, sec} -> sec.ref == nil and sec.checks > 0 end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.sort()
  end

  # The links of the sections to Archipelago's locations: by the ID table, then by name for the rest
  defp link(_tree, _tables, _ids, nil), do: %{links: %{}, first: [], notes: []}

  defp link(tree, tables, ids, table) do
    by_id = Map.new(table, fn {name, id} -> {id, name} end)
    linked = %{links: %{}, first: [], unknown: 0, not_found: 0, missed: []}
    linked = Enum.reduce(ids.entries, linked, &link_entry(&1, &2, by_id, ids.targets))
    names = table |> Map.keys() |> MapSet.new()
    linked = by_names(tree, names, linked)
    notes = if tables == [], do: [], else: table_notes(tables, ids, linked)
    %{links: linked.links, first: Enum.reverse(linked.first), notes: notes}
  end

  defp link_entry({id, strings}, linked, by_id, targets) do
    case Map.fetch(by_id, id) do
      :error ->
        %{linked | unknown: linked.unknown + 1}

      {:ok, name} ->
        Enum.reduce(strings, linked, &link_string(&1, &2, name, targets))
    end
  end

  defp link_string(string, linked, name, targets) do
    case targets[string] do
      nil -> %{linked | not_found: linked.not_found + 1, missed: add_new(linked.missed, string)}
      sec -> add_link(linked, sec, name)
    end
  end

  defp add_link(linked, sec, name) do
    links = Map.update(linked.links, sec, [name], &add_new(&1, name))
    first = if List.keymember?(linked.first, name, 0), do: linked.first, else: [{name, sec} | linked.first]
    %{linked | links: links, first: first}
  end

  # A list as an ordered set: `item` at its end where it isn't in it
  defp add_new(list, item), do: if(item in list, do: list, else: list ++ [item])

  defp table_notes(tables, ids, linked) do
    skipped = tables |> Enum.map(& &1.skipped) |> Enum.sum()

    names =
      if ids.names == [] do
        ""
      else
        " (keys by a name without a number: " <>
          Enum.map_join(Enum.take(ids.names, 5), "; ", fn {name, why} -> "#{name}, #{why}" end) <> ")"
      end

    summary =
      "Its ID table: #{length(ids.entries)} entries; #{linked.unknown} IDs not of the game, #{linked.not_found} " <>
        "sections not found or not one alone, #{skipped} lines skipped" <> names

    missed =
      if linked.missed == [] do
        []
      else
        examples = Enum.map_join(Enum.take(linked.missed, 3), "; ", &"#{&1} (#{why_unresolved(ids, &1)})")
        ["Not found or not one alone, for example: " <> examples]
      end

    [summary | missed]
  end

  defp why_unresolved(ids, string) do
    case List.keyfind(ids.unresolved, string, 0) do
      {_string, why} -> why
      nil -> ""
    end
  end

  # By name, for the sections the table didn't reach
  defp by_names(tree, names, linked) do
    tree
    |> checks()
    |> Enum.filter(&(Map.get(linked.links, &1, []) == []))
    |> Enum.reduce(linked, fn sec, linked ->
      case name_match(tree, tree.secs[sec], names) do
        nil -> linked
        name -> add_link(linked, sec, name)
      end
    end)
  end

  defp name_match(tree, sec, names) do
    loc = tree.locs[sec.loc]
    only = only?(tree, loc, sec)

    cond do
      sec.name != nil and MapSet.member?(names, sec.name) -> sec.name
      only and MapSet.member?(names, loc.name) -> loc.name
      sec.name != nil -> Enum.find(combined(loc.name, sec.name), &MapSet.member?(names, &1))
      true -> nil
    end
  end

  # The location's only section, or its only unnamed one
  defp only?(tree, loc, sec) do
    siblings = Enum.map(loc.sections, &tree.secs[&1])
    length(siblings) == 1 or (sec.name == nil and Enum.count(siblings, &(&1.name == nil)) == 1)
  end

  defp combined(loc, section), do: ["#{loc} - #{section}", "#{loc}: #{section}", "#{loc} #{section}"]

  # What a section stands for: its own links, or those of the section its `ref` names (and so on, a few steps)
  defp links_of(tree, links, sec), do: links_of(tree, links, sec, @max_refs)

  defp links_of(_tree, _links, _sec, 0), do: []

  defp links_of(tree, links, sec, steps) do
    case tree.secs[sec].ref do
      nil ->
        Map.get(links, sec, [])

      ref ->
        case section_of(tree, ref) do
          {:ok, next} -> links_of(tree, links, next, steps - 1)
          {:error, _why} -> []
        end
    end
  end

  # ----------------------------------------------------------------------------------------------------- places

  # Each map's places (by its name), and the maps the places name that the variant doesn't have
  defp places(tree, maps, links) do
    by_name = Map.new(maps, &{&1.name, &1})
    start = {Map.new(maps, &{&1.name, []}), []}

    {places, unknown} =
      tree.locs
      |> Enum.sort_by(&elem(&1, 0))
      |> Enum.reduce(start, fn {_index, loc}, acc ->
        linked = loc.sections |> Enum.flat_map(&links_of(tree, links, &1)) |> Enum.uniq()
        Enum.reduce(loc.spots, acc, &place(&1, &2, {tree, loc, linked}, {maps, by_name}))
      end)

    {Map.new(places, fn {name, list} -> {name, Enum.reverse(list)} end), unknown}
  end

  defp place(spot, {places, unknown}, {tree, loc, linked}, {maps, by_name}) do
    case Map.get(by_name, spot.map) || only_case(maps, spot.map) do
      nil ->
        {places, add_new(unknown, spot.map)}

      _map when linked == [] ->
        {places, unknown}

      map ->
        area = if loc.parent == nil, do: "", else: tree.ids[loc.parent]
        x = PackJson.round_int(spot.x)
        y = PackJson.round_int(spot.y)
        place = %{name: loc.name, area: area, x: x, y: y, size: spot.size || map.size, checks: linked}
        {Map.update!(places, map.name, &[place | &1]), unknown}
    end
  end

  # The one map of that name in other case (as the pack's files are found)
  defp only_case(maps, name) do
    lower = String.downcase(name)

    case Enum.filter(maps, &(String.downcase(&1.name) == lower)) do
      [one] -> one
      _other -> nil
    end
  end

  defp unknown_note([]), do: []
  defp unknown_note(maps), do: ["Places on maps this variant doesn't have: " <> Enum.join(Enum.take(maps, 5), ", ")]

  defp laid(contents, variant, map, places) do
    image = PackReader.find(contents, map.image, variant)

    %{
      name: map.name,
      image: image,
      size: map.size,
      border: map.border,
      places: Map.fetch!(places, map.name),
      wanted: map.image
    }
  end

  defp image_note(%{image: nil} = map), do: ["Map #{map.name}: its image #{map.wanted} isn't in the pack"]
  defp image_note(_map), do: []

  # ---------------------------------------------------------------------------------------------------- sections

  # Every section (no `ref`) with the visibility rules of its location, of those above it and its own
  defp sections(tree) do
    tree.locs
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.flat_map(fn {index, loc} ->
      above = tree |> ancestry(index) |> Enum.map(&tree.locs[&1].visibility) |> Enum.reject(&(&1 == []))

      for sec <- loc.sections, tree.secs[sec].ref == nil do
        %{code: code_of(tree, sec), visibility: Enum.reject(above ++ [tree.secs[sec].visibility], &(&1 == []))}
      end
    end)
  end

  # A section's code as PopTracker names it: `@`, its location's ID, `/`, its name (empty where it has none)
  defp code_of(tree, sec) do
    "@" <> tree.ids[tree.secs[sec].loc] <> "/" <> (tree.secs[sec].name || "")
  end
end
