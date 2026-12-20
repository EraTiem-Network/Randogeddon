defmodule Randogeddon.Gateway.PackReader.Tabs do
  @moduledoc """
  The tabs of a variant's layouts and the maps of the variant each one shows (PackReader.kt's `tabsOf`): what the
  pack's Lua names when it switches the tab shown (`Tracker:UiHint("ActivateTab", title)`).

  Its layouts files are the ones its Lua names in `Tracker:AddLayouts("…")`, else the JSON files that look like one
  (`layouts_in/1`); a layout's name a later file has again is that file's (PopTracker replaces it). A tab is a `tabbed`
  node's `{"title": …, "content": …}`; it shows the maps the `map` nodes below it name (`maps`), at any depth: through
  `content` (a node or a list of them), the tabs of `tabbed` nodes and `layout` nodes (the layout their `key` names,
  not one they are inside of already). Each title once, in the layouts' order (a title of several tabs with all their
  maps); the maps named as a place's map is (exactly, else the only one in other case), the variant's only. A tab
  without a map isn't listed, nor one with a `map` node without `maps` below it (that one shows every map: it tells
  none). Each layout is walked once; at most 128 levels deep and 100 000 nodes in all (a loop's work isn't done).
  """

  alias Randogeddon.Gateway.PackJson
  alias Randogeddon.Gateway.PackReader

  @max_depth 128
  @max_nodes 100_000

  @typedoc "A tab of the pack's layouts and the maps shown below it (shared's `PackTab`)."
  @type tab :: %{title: String.t(), maps: [String.t()]}

  @doc """
  The tabs of `variant`'s layouts that show some of `maps`, with the notes of finding its layouts files and the files
  looked at.
  """
  @spec tabs_of(PackReader.contents(), String.t(), [PackReader.map_def()]) :: {[tab()], [String.t()], [String.t()]}
  def tabs_of(_contents, _variant, []), do: {[], [], []}

  def tabs_of(contents, variant, maps) do
    {files, notes, looked} = PackReader.files_of(contents, variant, :layouts, &looks_like_layouts?/1)
    layouts = files |> Enum.flat_map(&layouts_in(PackReader.json(contents, &1))) |> ordered()
    by_key = Map.new(layouts)
    walk = %{layouts: by_key, tabs: %{}, titles: [], walked: %{}, nodes: 0}

    walk =
      Enum.reduce(layouts, walk, fn {key, node}, walk ->
        if Map.has_key?(walk.walked, key) do
          walk
        else
          {below, walk} = walk(node, MapSet.new([key]), 0, walk)
          %{walk | walked: Map.put(walk.walked, key, below)}
        end
      end)

    {walk.titles |> Enum.reverse() |> Enum.flat_map(&tab(&1, walk.tabs[&1], maps)), notes, looked}
  end

  # The layouts by their keys: each at its first place, with its last definition
  defp ordered(pairs) do
    last = Map.new(pairs)
    pairs |> Enum.map(&elem(&1, 0)) |> Enum.uniq() |> Enum.map(&{&1, last[&1]})
  end

  defp tab(_title, %{every: true}, _maps), do: []

  defp tab(title, below, maps) do
    shown =
      below.named
      |> Enum.flat_map(fn name ->
        case Enum.find(maps, &(&1.name == name)) || only_case(maps, name) do
          nil -> []
          map -> [map.name]
        end
      end)
      |> Enum.uniq()

    if shown == [], do: [], else: [%{title: title, maps: shown}]
  end

  defp only_case(maps, name) do
    lower = String.downcase(name)

    case Enum.filter(maps, &(String.downcase(&1.name) == lower)) do
      [one] -> one
      _other -> nil
    end
  end

  @doc """
  The layouts of a layouts file by their names, as PopTracker's `Tracker:AddLayouts` takes them: each of its keys
  with a node (an object with a `type`), or of its `layouts` (older packs'), or the file as one node with `content`
  (an older pack's broadcast view, `tracker_broadcast`).
  """
  @spec layouts_in(PackJson.value()) :: [{String.t(), PackJson.value()}]
  def layouts_in({:obj, _pairs} = fields) do
    layouts = PackJson.get(fields, "layouts")

    cond do
      PackJson.object?(layouts) -> layout_nodes(layouts)
      PackJson.text(fields, "type") != nil and PackJson.has?(fields, "content") -> [{"tracker_broadcast", fields}]
      true -> layout_nodes(fields)
    end
  end

  def layouts_in(_element), do: []

  defp layout_nodes(fields) do
    for {key, value} <- PackJson.pairs(fields), PackJson.object?(value), PackJson.text(value, "type") != nil do
      {key, value}
    end
  end

  @doc "A layouts file: an object of layouts, each a node with a `type` (nothing else), or an older shape."
  @spec looks_like_layouts?(PackJson.value()) :: boolean()
  def looks_like_layouts?({:obj, pairs} = fields) do
    older =
      PackJson.object?(PackJson.get(fields, "layouts")) or
        (PackJson.text(fields, "type") != nil and PackJson.has?(fields, "content"))

    if older do
      layouts_in(fields) != []
    else
      pairs != [] and length(layout_nodes(fields)) == length(pairs)
    end
  end

  def looks_like_layouts?(_element), do: false

  # ------------------------------------------------------------------------------------------------------ the walk

  # What is below a node: the maps its `map` nodes name, and whether one of them names none (it shows every map)
  defp below, do: %{named: [], every: false}

  defp add(below, other) do
    %{named: Enum.uniq(below.named ++ other.named), every: below.every or other.every}
  end

  defp walk(_element, _inside, depth, walk) when depth > @max_depth, do: {below(), walk}

  defp walk(element, inside, depth, walk) do
    walk = %{walk | nodes: walk.nodes + 1}
    if walk.nodes > @max_nodes, do: {below(), walk}, else: walk_element(element, inside, depth, walk)
  end

  defp walk_element(list, inside, depth, walk) when is_list(list) do
    Enum.reduce(list, {below(), walk}, fn child, {below, walk} ->
      {found, walk} = walk(child, inside, depth + 1, walk)
      {add(below, found), walk}
    end)
  end

  defp walk_element({:obj, _pairs} = node, inside, depth, walk) do
    {below, walk} = typed(PackJson.text(node, "type"), node, inside, depth, walk)
    {content, walk} = walk(PackJson.get(node, "content"), inside, depth + 1, walk)
    {add(below, content), walk}
  end

  defp walk_element(_element, _inside, _depth, walk), do: {below(), walk}

  defp typed("map", node, _inside, _depth, walk) do
    case PackJson.get(node, "maps") do
      list when is_list(list) -> {%{below() | named: for(name <- list, is_binary(name), do: String.trim(name))}, walk}
      _other -> {%{below() | every: true}, walk}
    end
  end

  defp typed("layout", node, inside, depth, walk) do
    key = PackJson.text(node, "key")

    cond do
      key == nil or MapSet.member?(inside, key) or not Map.has_key?(walk.layouts, key) -> {below(), walk}
      Map.has_key?(walk.walked, key) -> {walk.walked[key], walk}
      true -> walk_layout(key, inside, depth, walk)
    end
  end

  defp typed("tabbed", node, inside, depth, walk) do
    node
    |> PackJson.get("tabs")
    |> PackJson.list()
    |> Enum.filter(&PackJson.object?/1)
    |> Enum.reduce({below(), walk}, &walk_tab(&1, &2, inside, depth))
  end

  defp typed(_type, _node, _inside, _depth, walk), do: {below(), walk}

  defp walk_layout(key, inside, depth, walk) do
    {found, walk} = walk(walk.layouts[key], MapSet.put(inside, key), depth + 1, walk)
    {found, %{walk | walked: Map.put(walk.walked, key, found)}}
  end

  # A tab: its title (before the tabs inside it, as the layout has them) gets what is below it
  defp walk_tab(tab, {below, walk}, inside, depth) do
    title =
      case PackJson.get(tab, "title") do
        title when is_binary(title) -> if String.trim(title) == "", do: nil, else: title
        _other -> nil
      end

    walk = if title != nil and not Map.has_key?(walk.tabs, title), do: register(walk, title), else: walk
    {content, walk} = walk(PackJson.get(tab, "content"), inside, depth + 1, walk)
    walk = if title != nil, do: %{walk | tabs: Map.update!(walk.tabs, title, &add(&1, content))}, else: walk
    {add(below, content), walk}
  end

  defp register(walk, title), do: %{walk | tabs: Map.put(walk.tabs, title, below()), titles: [title | walk.titles]}
end
