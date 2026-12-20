defmodule Randogeddon.Gateway.PackItemsReader.Tree do
  @moduledoc """
  One tree of a layout as item nodes (PackItemsReader.kt's `TreeBuilder`, `Randogeddon.Core.Models.PackItems`):
  `build/4` takes its root and turns the item content below it into nodes, the codes of its cells numbered in the
  order found (mapped onto the pack's list afterwards: `remap/3`). With `skip_map_tabs` a tab whose content holds a
  `map` node is left out (its items belong to the map view).

  `itemgrid` is a GRID, `item` an ITEM, `array` a ROW or COLUMN, `dock` nested ROWs and COLUMNs, `container` and
  `canvas` their content, `group` a GROUP, `tabbed` TABS, `layout` the layout its `key` names (not one it is inside of
  already), `text` a TEXT; a map, the recent pins and anything else nothing, as is a node without an item cell below
  it. At most 40 levels deep; a tree of more than 20 000 nodes or 5 000 cells is left out (`over`).

  Kotlin's builder was an object changed in place; here its state is a map passed along and returned.
  """

  alias Randogeddon.Core.Models.PackItems
  alias Randogeddon.Gateway.PackJson
  alias Randogeddon.Gateway.PackReader

  @max_depth 40
  @max_nodes 20_000
  @max_cells 5_000

  # `item_size` 0 to 7 as PopTracker takes them (`layoutnode`): pixels from 8 to 128; 8 and above are pixels
  @item_sizes {8, 16, 24, 32, 48, 64, 96, 128}

  # An `item` node's size until its item's images are known: the item's natural size
  @natural -1

  # A node's margin where it gives none: an item grid's, an array's outside another array (PopTracker's 5)
  @default_margin [5, 5, 5, 5]

  @typedoc """
  A tree built: its root node (`nil`: no item cell, or over a limit), its cells' codes by their numbers, why it is
  left out (`over`), how many tabs were left out for their maps, the `layout` keys no layouts file has (in order).
  """
  @type t :: %{
          result: PackItems.item_node() | nil,
          codes: %{optional(non_neg_integer()) => String.t()},
          over: String.t() | nil,
          map_tabs: non_neg_integer(),
          missing: [String.t()]
        }

  @doc "The `natural` width an `item` node has until its item's images are known."
  @spec natural() :: integer()
  def natural, do: @natural

  @doc "The tree of `root` (the layout `name`), its `layout` nodes found in `layouts`."
  @spec build(%{optional(String.t()) => PackJson.value()}, boolean(), PackJson.value(), String.t()) :: t()
  def build(layouts, skip_map_tabs, root, name) do
    state = %{
      layouts: layouts,
      skip_map_tabs: skip_map_tabs,
      codes: %{},
      index: %{},
      over: nil,
      map_tabs: 0,
      missing: [],
      nodes: 0,
      cells: 0,
      looked: 0,
      maps_in: %{}
    }

    {node, state} = node(root, MapSet.new([name]), 0, false, state)
    result = if node != nil and state.over == nil and has_items?(node), do: node

    %{
      result: result,
      codes: state.codes,
      over: state.over,
      map_tabs: state.map_tabs,
      missing: Enum.reverse(state.missing)
    }
  end

  defp numbered(state, code) do
    case Map.fetch(state.index, code) do
      {:ok, number} ->
        {number, state}

      :error ->
        number = map_size(state.index)
        {number, %{state | index: Map.put(state.index, code, number), codes: Map.put(state.codes, number, code)}}
    end
  end

  defp nodes(list, inside, depth, in_array, state) when is_list(list) do
    {found, state} =
      Enum.reduce(list, {[], state}, fn child, {found, state} ->
        if PackJson.object?(child) do
          {node, state} = node(child, inside, depth, in_array, state)
          {if(node, do: [node | found], else: found), state}
        else
          {found, state}
        end
      end)

    {Enum.reverse(found), state}
  end

  defp nodes({:obj, _pairs} = fields, inside, depth, in_array, state) do
    {node, state} = node(fields, inside, depth, in_array, state)
    {if(node, do: [node], else: []), state}
  end

  defp nodes(_element, _inside, _depth, _in_array, state), do: {[], state}

  defp node(fields, inside, depth, in_array, state) do
    cond do
      state.over != nil or depth > @max_depth ->
        {nil, state}

      state.nodes + 1 > @max_nodes ->
        {nil, %{state | nodes: state.nodes + 1, over: "more than #{@max_nodes} nodes"}}

      true ->
        state = %{state | nodes: state.nodes + 1}
        margin = if numbers = numbers(fields, "margin"), do: margin_of(numbers)
        type = if type = PackJson.text(fields, "type"), do: String.downcase(type)
        typed(type, fields, {inside, depth, in_array, margin}, state)
    end
  end

  defp typed("itemgrid", fields, {_inside, _depth, _in_array, margin}, state), do: grid(fields, margin, state)
  defp typed("item", fields, {_inside, _depth, _in_array, margin}, state), do: item(fields, margin, state)

  defp typed("array", fields, {inside, depth, in_array, margin}, state) do
    horizontal = (PackJson.text(fields, "orientation") || "") |> String.downcase() == "horizontal"
    kind = if horizontal, do: :row, else: :column
    {children, state} = nodes(PackJson.get(fields, "content"), inside, depth + 1, true, state)
    {box(kind, children, margin || if(in_array, do: [], else: @default_margin)), state}
  end

  defp typed("dock", fields, {inside, depth, _in_array, margin}, state), do: dock(fields, inside, depth, margin, state)

  defp typed(type, fields, {inside, depth, _in_array, margin}, state) when type in ["container", "canvas"] do
    {children, state} = nodes(PackJson.get(fields, "content"), inside, depth + 1, false, state)
    {box(:column, children, margin), state}
  end

  defp typed("group", fields, {inside, depth, _in_array, margin}, state) do
    {children, state} = nodes(PackJson.get(fields, "content"), inside, depth + 1, false, state)

    if Enum.any?(children, &has_items?/1) do
      title = PackJson.text(fields, "header")
      {PackItems.new_node(:group, children: children, title: title, margin: margin || []), state}
    else
      {nil, state}
    end
  end

  defp typed("tabbed", fields, {inside, depth, _in_array, margin}, state),
    do: tabs(fields, inside, depth, margin, state)

  defp typed("layout", fields, place, state), do: layout(PackJson.text(fields, "key"), place, state)

  defp typed("text", fields, {_inside, _depth, _in_array, margin}, state) do
    title =
      case PackJson.get(fields, "text") do
        text when is_binary(text) -> String.slice(text, 0, 200)
        _other -> ""
      end

    {PackItems.new_node(:text, title: title, margin: margin || []), state}
  end

  defp typed(_type, _fields, _place, state), do: {nil, state}

  defp layout(nil, _place, state), do: {nil, state}

  defp layout(key, {inside, depth, in_array, margin}, state) do
    cond do
      MapSet.member?(inside, key) ->
        {nil, state}

      not Map.has_key?(state.layouts, key) ->
        missing = if key in state.missing, do: state.missing, else: [key | state.missing]
        {nil, %{state | missing: missing}}

      true ->
        case node(state.layouts[key], MapSet.put(inside, key), depth + 1, in_array, state) do
          {nil, state} -> {nil, state}
          {content, state} when margin in [nil, []] -> {content, state}
          {content, state} -> {box(:column, [content], margin), state}
        end
    end
  end

  # An item grid: its rows of codes (`""`: a blank cell), its cells' size (`item_size`: 0 to 7 from the table, else
  # pixels; `item_width`, `item_height` over it; 32 x 32 where none is given), the space on each side of each cell
  # (`item_margin`, 5 by default), where a shorter row lies (`h_alignment`) and the image in its cell
  defp grid(fields, margin, state) do
    {rows, state} =
      fields
      |> PackJson.get("rows")
      |> PackJson.list()
      |> Enum.map_reduce(state, fn row, state -> row |> PackJson.list() |> Enum.map_reduce(state, &cell/2) end)

    if state.over != nil or not Enum.any?(rows, fn row -> Enum.any?(row, &(&1 >= 0)) end) do
      {nil, state}
    else
      {PackItems.new_node(:grid, grid_of(fields, rows, margin)), state}
    end
  end

  defp grid_of(fields, rows, margin) do
    {width, height} = cell_size(fields)
    {gap_x, gap_y} = if numbers = numbers(fields, "item_margin"), do: pair_of(numbers), else: {5, 5}

    %{
      rows: rows,
      width: width,
      height: height,
      gap_x: gap_x,
      gap_y: gap_y,
      margin: margin || @default_margin,
      align: row_alignment(lower(fields, "h_alignment")),
      image_h: alignment(PackJson.text(fields, "item_h_alignment"), "right"),
      image_v: alignment(PackJson.text(fields, "item_v_alignment"), "bottom")
    }
  end

  # `item_size` (32 x 32 where none is given), `item_width` and `item_height` over it
  defp cell_size(fields) do
    {width, height} = if numbers = numbers(fields, "item_size"), do: item_size(numbers), else: {32, 32}
    width = PackReader.rounded_if(PackJson.number(fields, "item_width"), &(&1 > 0)) || width
    height = PackReader.rounded_if(PackJson.number(fields, "item_height"), &(&1 > 0)) || height
    {width, height}
  end

  defp row_alignment("left"), do: -1
  defp row_alignment("right"), do: 1
  defp row_alignment(_alignment), do: 0

  defp cell(cell, state) do
    state = count_cell(state)

    code =
      case cell do
        text when is_binary(text) -> text
        {:lit, text} -> text
        _other -> ""
      end

    if code == "", do: {-1, state}, else: numbered(state, code)
  end

  defp count_cell(state) do
    cells = state.cells + 1
    over = if cells > @max_cells and state.over == nil, do: "more than #{@max_cells} cells", else: state.over
    %{state | cells: cells, over: over}
  end

  # One item: its size `width` and `height` (both over 0), else `item_size`, else its images' own (natural for now)
  defp item(fields, margin, state) do
    case PackJson.get(fields, "item") do
      code when is_binary(code) and code != "" ->
        width = rounded(PackJson.number(fields, "width"))
        height = rounded(PackJson.number(fields, "height"))
        {w, h} = item_box(fields, width, height)
        state = count_cell(state)
        {number, state} = numbered(state, code)
        h_align = PackJson.text(fields, "item_h_alignment") || PackJson.text(fields, "h_alignment")
        v_align = PackJson.text(fields, "item_v_alignment") || PackJson.text(fields, "v_alignment")

        node = %{
          item: number,
          width: w,
          height: h,
          margin: margin || [],
          image_h: alignment(h_align, "right"),
          image_v: alignment(v_align, "bottom")
        }

        {PackItems.new_node(:item, node), state}

      _other ->
        {nil, state}
    end
  end

  defp rounded(nil), do: 0
  defp rounded(number), do: PackJson.round_int(number)

  defp item_box(_fields, width, height) when width > 0 and height > 0, do: {width, height}

  defp item_box(fields, _width, _height) do
    if numbers = numbers(fields, "item_size"), do: item_size(numbers), else: {@natural, @natural}
  end

  # A dock's children as nested rows and columns: each docked child (`dock` left, right, top or bottom; up and down as
  # top and bottom) takes its side of everything after it; the children without `dock` share the rest, side by side
  # where every docked one is left or right, else below one another (PopTracker's `dock`)
  defp dock(fields, inside, depth, margin, state) do
    children =
      case PackJson.get(fields, "content") do
        list when is_list(list) -> Enum.filter(list, &PackJson.object?/1)
        {:obj, _pairs} = one -> [one]
        _other -> []
      end

    {docked, rest, state} = Enum.reduce(children, {[], [], state}, &dock_child(&1, &2, inside, depth))

    # `docked` is reversed already: the last docked child is joined first
    across = Enum.all?(docked, fn {side, _node} -> side in [:left, :right] end)
    inner = box(if(across, do: :row, else: :column), Enum.reverse(rest), nil)
    inner = Enum.reduce(docked, inner, &docked/2)
    {inner && box(:column, [inner], margin), state}
  end

  defp dock_child(child, {docked, rest, state}, inside, depth) do
    {converted, state} = node(child, inside, depth + 1, false, state)

    case side(lower(child, "dock")) do
      nil -> {docked, if(converted, do: [converted | rest], else: rest), state}
      side -> {[{side, converted} | docked], rest, state}
    end
  end

  defp side("left"), do: :left
  defp side("right"), do: :right
  defp side(side) when side in ["top", "up"], do: :top
  defp side(side) when side in ["bottom", "down"], do: :bottom
  defp side(_side), do: nil

  defp docked({_side, nil}, inner), do: inner
  defp docked({_side, node}, nil), do: node
  defp docked({:left, node}, inner), do: joined(:row, node, inner)
  defp docked({:right, node}, inner), do: joined(:row, inner, node)
  defp docked({:top, node}, inner), do: joined(:column, node, inner)
  defp docked({:bottom, node}, inner), do: joined(:column, inner, node)

  # A `tabbed` node's tabs with items, each a COLUMN with its title (one tab left: its content alone)
  defp tabs(fields, inside, depth, margin, state) do
    {tabs, state} =
      fields
      |> PackJson.get("tabs")
      |> PackJson.list()
      |> Enum.filter(&PackJson.object?/1)
      |> Enum.reduce({[], state}, &tab(&1, &2, inside, depth))

    case Enum.reverse(tabs) do
      [] -> {nil, state}
      [one] -> {box(:column, one.children, margin), state}
      tabs -> {PackItems.new_node(:tabs, children: tabs, margin: margin || []), state}
    end
  end

  defp tab(tab, {tabs, state}, inside, depth) do
    content = PackJson.get(tab, "content")
    {holds, state} = if state.skip_map_tabs, do: holds_map(content, inside, depth + 1, state), else: {false, state}

    if holds do
      {tabs, %{state | map_tabs: state.map_tabs + 1}}
    else
      {children, state} = nodes(content, inside, depth + 1, false, state)

      if Enum.any?(children, &has_items?/1) do
        title = PackJson.text(tab, "title") || ""
        {[PackItems.new_node(:column, children: children, title: title) | tabs], state}
      else
        {tabs, state}
      end
    end
  end

  # Whether a `map` node is below `element` (through content, tabs and layouts), within bounds
  defp holds_map(element, inside, depth, state) do
    looked = state.looked + 1

    cond do
      depth > @max_depth -> {false, state}
      looked > @max_nodes * 5 -> {false, %{state | looked: looked}}
      true -> holds_map_in(element, inside, depth, %{state | looked: looked})
    end
  end

  defp holds_map_in(list, inside, depth, state) when is_list(list) do
    any(list, state, &holds_map(&1, inside, depth + 1, &2))
  end

  defp holds_map_in({:obj, _pairs} = element, inside, depth, state) do
    case lower(element, "type") do
      "map" ->
        {true, state}

      "layout" ->
        layout_holds_map(PackJson.text(element, "key"), inside, depth, state)

      _other ->
        tabs = element |> PackJson.get("tabs") |> PackJson.list() |> Enum.filter(&PackJson.object?/1)
        parts = [PackJson.get(element, "content") | Enum.map(tabs, &PackJson.get(&1, "content"))]
        any(parts, state, &holds_map(&1, inside, depth + 1, &2))
    end
  end

  defp holds_map_in(_element, _inside, _depth, state), do: {false, state}

  defp layout_holds_map(key, inside, depth, state) do
    cond do
      key == nil or MapSet.member?(inside, key) ->
        {false, state}

      Map.has_key?(state.maps_in, key) ->
        {state.maps_in[key], state}

      Map.has_key?(state.layouts, key) ->
        {holds, state} = holds_map(state.layouts[key], MapSet.put(inside, key), depth + 1, state)
        {holds, %{state | maps_in: Map.put(state.maps_in, key, holds)}}

      true ->
        {false, state}
    end
  end

  # Whether `check` holds for one of `list`, in order, stopping at the first (its state passed along)
  defp any([], state, _check), do: {false, state}

  defp any([first | rest], state, check) do
    case check.(first, state) do
      {true, state} -> {true, state}
      {false, state} -> any(rest, state, check)
    end
  end

  # -------------------------------------------------------------------------------------------- nodes and numbers

  @doc "`children` as a `kind` with `margin`; `nil` where none has an item cell, the one child alone without margin."
  @spec box(PackItems.kind(), [PackItems.item_node()], [integer()] | nil) :: PackItems.item_node() | nil
  def box(kind, children, margin) do
    own = margin || []

    cond do
      not Enum.any?(children, &has_items?/1) -> nil
      own == [] and length(children) == 1 -> hd(children)
      true -> PackItems.new_node(kind, children: children, margin: own)
    end
  end

  # `first` and `second` side by side (`kind`), a plain row or column of the same kind taken apart into them
  defp joined(kind, first, second), do: PackItems.new_node(kind, children: parts(first, kind) ++ parts(second, kind))

  defp parts(%{kind: kind, margin: [], title: nil} = node, kind), do: node.children
  defp parts(node, _kind), do: [node]

  @doc "Whether `node` has an item cell (not blank) below it."
  @spec has_items?(PackItems.item_node()) :: boolean()
  def has_items?(%{kind: :grid} = node), do: Enum.any?(node.rows, fn row -> Enum.any?(row, &(&1 >= 0)) end)
  def has_items?(%{kind: :item} = node), do: node.item >= 0
  def has_items?(node), do: Enum.any?(node.children, &has_items?/1)

  @doc """
  `node` with each item index mapped by `to` (`fn index, acc -> {new, acc} end`, its accumulator passed along: its
  children first, then its rows, then its item); blank cells stay blank.
  """
  @spec remap(PackItems.item_node(), acc, (non_neg_integer(), acc -> {integer(), acc})) :: {PackItems.item_node(), acc}
        when acc: term()
  def remap(node, acc, to) do
    {children, acc} = Enum.map_reduce(node.children, acc, &remap(&1, &2, to))
    {rows, acc} = Enum.map_reduce(node.rows, acc, &remap_row(&1, &2, to))
    {item, acc} = remap_index(node.item, acc, to)
    {%{node | children: children, rows: rows, item: item}, acc}
  end

  defp remap_row(row, acc, to), do: Enum.map_reduce(row, acc, &remap_index(&1, &2, to))

  defp remap_index(index, acc, _to) when index < 0, do: {-1, acc}
  defp remap_index(index, acc, to), do: to.(index, acc)

  # A short text of an object in lower case; `nil` where it has none
  defp lower(fields, key), do: if(text = PackJson.text(fields, key), do: String.downcase(text))

  # Numbers as layouts write them: `5`, `"5"`, `"8,4"`, `"1,2,3,4"` or a list; `nil`: not given, or not numbers
  defp numbers(fields, key) do
    parts =
      case PackJson.get(fields, key) do
        nil -> nil
        list when is_list(list) -> list |> Enum.map(&PackJson.content/1) |> all_texts()
        {:obj, _pairs} -> nil
        value -> value |> PackJson.content() |> String.split(",")
      end

    numbers = Enum.map(parts || [], &whole/1)
    if numbers == [] or nil in numbers, do: nil, else: numbers
  end

  defp all_texts(texts), do: if(nil in texts, do: nil, else: texts)

  defp whole(text) do
    case PackJson.to_double(String.trim(text)) do
      nil -> nil
      number -> PackJson.round_int(number)
    end
  end

  # One number for both, or two
  defp pair_of([one]), do: {one, one}
  defp pair_of([first, second | _rest]), do: {first, second}

  # An `item_size`: 0 to 7 from PopTracker's table, 8 and above as pixels; a negative one as the default 32
  defp item_size(numbers) do
    {width, height} = pair_of(numbers)
    {size(width), size(height)}
  end

  defp size(value) when value in 0..7, do: elem(@item_sizes, value)
  defp size(value) when value > 7, do: value
  defp size(_value), do: 32

  # A margin: one number for each side, `x,y`, or left, top, right, bottom; empty where it is none
  defp margin_of(numbers) do
    sides =
      case numbers do
        [one] -> [one, one, one, one]
        [x, y] -> [x, y, x, y]
        [x, y, z] -> [x, y, z, y]
        _other -> Enum.take(numbers, 4)
      end

    if Enum.all?(sides, &(&1 == 0)), do: [], else: sides
  end

  # 1 for `last` (`right`, `bottom`), 0 centred, else -1 (left or top, also where unset)
  defp alignment(value, last) do
    case value && String.downcase(value) do
      ^last -> 1
      centre when centre in ["center", "centre", "middle"] -> 0
      _other -> -1
    end
  end
end
