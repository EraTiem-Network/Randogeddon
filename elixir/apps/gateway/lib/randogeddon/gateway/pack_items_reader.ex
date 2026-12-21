defmodule Randogeddon.Gateway.PackItemsReader do
  @moduledoc """
  A pack's items and item layouts read as data (reader 5, PackItemsReader.kt): its items files
  (`Tracker:AddItems("…")`, else the JSON files that look like one) and its layouts' two item views, the broadcast
  layout (`tracker_broadcast`) and the item content of its main one, as trees of nodes
  (`Randogeddon.Gateway.PackItemsReader.Tree`); the items their cells name and the images to put on sheets
  (`Randogeddon.Gateway.PackSprites`). How PopTracker lays them out is taken from its documentation and its source's
  behaviour (`layoutnode`, `trackerview`, `dock`): no code of it is used. Nothing of the pack runs.
  """

  alias Randogeddon.Core.Models.PackItems
  alias Randogeddon.Gateway.ImageHeaders
  alias Randogeddon.Gateway.PackItemsReader.Tree
  alias Randogeddon.Gateway.PackJson
  alias Randogeddon.Gateway.PackReader
  alias Randogeddon.Gateway.PackReader.Lua
  alias Randogeddon.Gateway.PackReader.Tabs

  # The most items a pack's trees may name: a cell naming one more is blank
  @max_pack_items 4_000

  # How many image files named in the pack's Lua (for the items its Lua makes) get a sprite at most
  @max_lua_images 300

  # The largest item image taken, in bytes and in pixels (a larger one gets no sprite: pack_sprites.py's limits)
  @max_item_image 8 * 1024 * 1024
  @max_item_pixels 16_000_000

  # The main window's root layouts, the first a layouts file defines is taken; the broadcast view's
  @main_roots ["tracker_default", "tracker_horizontal", "tracker_vertical"]
  @broadcast_roots ["tracker_broadcast"]

  @typedoc """
  An image to put on a sheet: its key (`image_key/1`), its file's path in the zip (`member`, with the pack's root) and
  the largest cell it is shown in (0: none known).
  """
  @type sprite_image :: %{key: String.t(), member: String.t(), width: integer(), height: integer()}

  @typedoc """
  What `read_items/2` found: the item grid without its sheets (`nil`: no layout of the pack has an item cell), the
  images a cell may show (each key once), the notes, and counts: the items of the pack's items files, the trees' cell
  codes an item of the pack's files has and those none has, the images wanted and those found and taken.
  """
  @type read :: %{
          items: PackItems.t() | nil,
          images: [sprite_image()],
          notes: [String.t()],
          items_read: non_neg_integer(),
          codes_resolved: non_neg_integer(),
          codes_unresolved: non_neg_integer(),
          images_wanted: non_neg_integer(),
          images_found: non_neg_integer()
        }

  @doc "The largest item image taken, in bytes."
  @spec max_item_image() :: pos_integer()
  def max_item_image, do: @max_item_image

  @doc "The most pixels an item image may have."
  @spec max_item_pixels() :: pos_integer()
  def max_item_pixels, do: @max_item_pixels

  @doc """
  The key an item image has in a pack's sprites (shared's `packImageKey`): `path` as the pack writes it, trimmed, with
  `/` for `\\`, without a leading `./` or `/`, in lower case (packs name a file with a leading `/` or in another
  letter case than its own).
  """
  @spec image_key(String.t()) :: String.t()
  def image_key(path), do: path |> String.trim() |> String.replace("\\", "/") |> strip_lead() |> String.downcase()

  defp strip_lead("./" <> rest), do: strip_lead(rest)
  defp strip_lead("/" <> rest), do: strip_lead(rest)
  defp strip_lead(key), do: key

  @doc """
  The items and item layouts of `variant`: its items files' items in load order (a code is the first item's that has
  it among its own or its stages' codes, exactly), the broadcast layout and the main layout's item content as trees
  (the first root name defined with an item cell; where several layouts files define it, the definition whose tree has
  the most item cells, on a tie the last), the items their cells name (and the base items of badged ones), what
  `@disabled` stands for (`settings.json`), and every image a cell may show (its item's, the overlays its mods name,
  and the image files the pack's Lua names) with the largest cell it is shown in. The images' own sizes come from
  their headers (`Randogeddon.Gateway.ImageHeaders.info/1`).
  """
  @spec read_items(PackReader.contents(), String.t()) :: read()
  def read_items(contents, variant) do
    {item_files, item_notes, item_looked} = PackReader.files_of(contents, variant, :items, &looks_like_items?/1)

    defs =
      for file <- item_files, entry <- PackJson.list(PackReader.json(contents, file)), known = item_of(entry), do: known

    by_code = Enum.reduce(defs, %{}, fn known, acc -> Enum.reduce(known.codes, acc, &Map.put_new(&2, &1, known)) end)

    {layout_files, layout_notes, layout_looked} =
      PackReader.files_of(contents, variant, :layouts, &Tabs.looks_like_layouts?/1)

    per_file = for file <- layout_files, json = PackReader.json(contents, file), do: Map.new(Tabs.layouts_in(json))
    layouts = Enum.reduce(per_file, %{}, &Map.merge(&2, &1))
    trees = %{per_file: per_file, layouts: layouts, notes: [], missing: []}
    {all_tree, trees} = tree(@main_roots, "main layout", trees)
    {compact_tree, trees} = tree(@broadcast_roots, "broadcast layout", trees)

    notes = item_notes ++ layout_notes ++ trees.notes ++ missing_note(trees.missing)
    register = %{codes: [], index: %{}, dropped: 0}
    {all, register} = registered(all_tree, register)
    {compact, register} = registered(compact_tree, register)
    compact = if compact == all, do: nil, else: compact
    notes = notes ++ dropped_note(register.dropped)
    notes = notes ++ PackReader.unparsed_notes(contents, item_looked ++ layout_looked)

    if all == nil and compact == nil do
      empty(notes, length(defs))
    else
      found = %{defs: defs, by_code: by_code, all: all, compact: compact, register: register, notes: notes}
      items_of(contents, variant, found)
    end
  end

  defp empty(notes, items_read) do
    %{
      items: nil,
      images: [],
      notes: notes,
      items_read: items_read,
      codes_resolved: 0,
      codes_unresolved: 0,
      images_wanted: 0,
      images_found: 0
    }
  end

  # The tree of the first of `roots` a layouts file defines with an item cell: of the definitions of that name (several
  # where the pack's Lua adds one of several layouts files at run time), the one whose tree has the most item cells,
  # on a tie the last in the files' order
  defp tree(roots, label, trees) do
    Enum.reduce_while(roots, {nil, trees}, fn name, {nil, trees} ->
      case best_tree(name, label, trees) do
        {nil, trees} -> {:cont, {nil, trees}}
        found -> {:halt, found}
      end
    end)
  end

  defp best_tree(name, label, trees) do
    roots = for layouts <- trees.per_file, root = layouts[name], do: root

    Enum.reduce(roots, {nil, trees}, fn root, {best, trees} ->
      built = Tree.build(trees.layouts, true, root, name)

      built =
        if built.result == nil and built.over == nil and built.map_tabs > 0,
          do: Tree.build(trees.layouts, false, root, name),
          else: built

      trees = %{trees | missing: Enum.uniq(trees.missing ++ built.missing)}

      if built.over != nil do
        {best, %{trees | notes: trees.notes ++ ["Its #{label} #{name} is left out: #{built.over}"]}}
      else
        cells = PackItems.cell_count(built.result)
        better = cells > 0 and cells >= PackItems.cell_count(best && best.result)
        {if(better, do: built, else: best), trees}
      end
    end)
  end

  defp missing_note([]), do: []

  defp missing_note(keys) do
    more = if length(keys) > 5, do: " and #{length(keys) - 5} more", else: ""
    ["Its layouts name layouts no layouts file has: " <> Enum.join(Enum.take(keys, 5), ", ") <> more]
  end

  defp dropped_note(0), do: []

  defp dropped_note(dropped),
    do: ["Its item layouts name more than #{@max_pack_items} items: #{dropped} cells are left blank"]

  # A tree's nodes with their cells' codes numbered in the pack's one list of items (for both trees)
  defp registered(nil, register), do: {nil, register}

  defp registered(built, register) do
    Tree.remap(built.result, register, fn index, register -> register(register, built.codes[index]) end)
  end

  defp register(register, code) do
    count = map_size(register.index)

    cond do
      Map.has_key?(register.index, code) -> {register.index[code], register}
      count >= @max_pack_items -> {-1, %{register | dropped: register.dropped + 1}}
      true -> {count, %{register | codes: [code | register.codes], index: Map.put(register.index, code, count)}}
    end
  end

  # ------------------------------------------------------------------------------------------ the items and images

  defp items_of(contents, variant, found) do
    codes = Enum.reverse(found.register.codes)
    cell_codes = length(codes)
    unresolved = Enum.reject(codes, &Map.has_key?(found.by_code, &1))
    notes = found.notes ++ unresolved_note(unresolved)
    {bases, register} = bases(codes, found.by_code, found.register)
    codes = Enum.reverse(register.codes)
    {boxes, natural} = boxes(Enum.reject([found.all, found.compact], &is_nil/1), bases)
    wanted = wanted(codes, found.by_code, boxes, natural)
    wanted = lua_images(contents, variant, wanted)
    {images, sizes, refused} = images(contents, variant, wanted)
    notes = notes ++ refused_note(refused)
    items = items(codes, found.by_code, bases, sizes)
    tuple = List.to_tuple(items)
    fix = &fix_natural(&1, tuple)

    %{
      items: %PackItems{
        compact: found.compact && fix.(found.compact),
        all: found.all && fix.(found.all),
        items: items,
        disabled: disabled_of(contents, variant)
      },
      images: images,
      notes: notes,
      items_read: length(found.defs),
      codes_resolved: cell_codes - length(unresolved),
      codes_unresolved: length(unresolved),
      images_wanted: length(wanted),
      images_found: length(images)
    }
  end

  defp unresolved_note([]), do: []

  defp unresolved_note(codes) do
    more = if length(codes) > 5, do: ", …", else: ""

    [
      "#{length(codes)} codes of its item layouts are no item of its items files (an item its Lua makes, or none): " <>
        Enum.join(Enum.take(codes, 5), ", ") <> more
    ]
  end

  # A badged item's cell shows its base item's image too: its base item registered, by the badged one's index
  defp bases(codes, by_code, register) do
    codes
    |> Enum.with_index()
    |> Enum.reduce({%{}, register}, fn {code, index}, acc -> base_of(by_code[code], index, acc) end)
  end

  defp base_of(%{type: "toggle_badged", base_item: base}, index, {bases, register}) when base != nil do
    case register(register, base) do
      {-1, register} -> {bases, register}
      {number, register} -> {Map.put(bases, index, number), register}
    end
  end

  defp base_of(_item, _index, acc), do: acc

  # The largest cell each item is shown in, and the items an `item` node shows at their own size
  defp boxes(trees, bases) do
    {boxes, natural} = Enum.reduce(trees, {%{}, MapSet.new()}, &walk/2)

    Enum.reduce(bases, {boxes, natural}, fn {badged, base}, {boxes, natural} ->
      boxes = if box = boxes[badged], do: grow(boxes, base, box), else: boxes
      natural = if MapSet.member?(natural, badged), do: MapSet.put(natural, base), else: natural
      {boxes, natural}
    end)
  end

  defp walk(%{kind: :grid} = node, {boxes, natural}) do
    boxes =
      for row <- node.rows, index <- row, index >= 0, reduce: boxes do
        boxes -> grow(boxes, index, {node.width, node.height})
      end

    {boxes, natural}
  end

  defp walk(%{kind: :item} = node, {boxes, natural}) do
    natural_width = Tree.natural()

    cond do
      node.item < 0 -> {boxes, natural}
      node.width == natural_width -> {boxes, MapSet.put(natural, node.item)}
      true -> {grow(boxes, node.item, {node.width, node.height}), natural}
    end
  end

  defp walk(node, acc), do: Enum.reduce(node.children, acc, &walk/2)

  defp grow(boxes, item, {width, height}) do
    Map.update(boxes, item, {width, height}, fn {w, h} -> {max(w, width), max(h, height)} end)
  end

  # Each image once, by its key, in order: its path as the pack writes it and the largest box it is shown in
  defp wanted(codes, by_code, boxes, natural) do
    codes
    |> Enum.with_index()
    |> Enum.reduce({[], %{}}, fn {code, index}, acc ->
      case by_code[code] do
        nil -> acc
        known -> Enum.reduce(known.images ++ known.overlays, acc, &want(&1, &2, {boxes[index], index in natural}))
      end
    end)
    |> then(fn {keys, by_key} -> keys |> Enum.reverse() |> Enum.map(&by_key[&1]) end)
  end

  defp want(path, {keys, by_key}, {box, natural}) do
    key = image_key(path)
    {keys, image} = if by_key[key], do: {keys, by_key[key]}, else: {[key | keys], new_image(key, path, false)}
    image = if box, do: grown(image, box), else: image
    image = if natural, do: %{image | natural: true}, else: image
    {keys, Map.put(by_key, key, image)}
  end

  defp grown(image, {width, height}), do: %{image | width: max(image.width, width), height: max(image.height, height)}

  defp new_image(key, path, lua), do: %{key: key, path: path, width: 0, height: 0, natural: false, lua: lua}

  # The images the pack's Lua names (an item its Lua makes shows one of them): those in the pack, without a box
  defp lua_images(contents, variant, wanted) do
    image_file = ~r/\.(png|gif|jpe?g|webp)$/i
    string = Lua.lua_string()
    keys = MapSet.new(wanted, & &1.key)

    named =
      contents.texts
      |> Enum.sort_by(&elem(&1, 0))
      |> Enum.filter(fn {path, _lua} -> own_lua?(contents, path, variant) end)
      |> Enum.flat_map(fn {_path, lua} -> lua |> Lua.without_comments() |> strings(string) end)

    {found, _keys} =
      Enum.reduce_while(named, {[], keys}, fn path, {found, keys} ->
        key = image_key(path)
        taken = Regex.match?(image_file, String.trim(path)) and not MapSet.member?(keys, key)

        cond do
          length(found) >= @max_lua_images ->
            {:halt, {found, keys}}

          taken and PackReader.find(contents, path, variant) != nil ->
            {:cont, {[new_image(key, path, true) | found], MapSet.put(keys, key)}}

          true ->
            {:cont, {found, keys}}
        end
      end)

    wanted ++ Enum.reverse(found)
  end

  defp own_lua?(contents, path, variant),
    do: PackReader.lua?(path) and not PackReader.elsewhere?(contents, path, variant)

  defp strings(lua, regex) do
    regex
    |> Regex.scan(lua, capture: :all_but_first)
    |> Enum.map(fn
      [first | rest] when first != "" or rest == [] -> first
      [_first, second | _rest] -> second
    end)
  end

  # Their files, and their sizes from their headers: the images taken, each key's size, the notes of those refused
  defp images(contents, variant, wanted) do
    files = Map.new(wanted, &{&1.key, PackReader.find(contents, &1.path, variant)})
    bytes = PackReader.read(contents, files |> Map.values() |> Enum.reject(&is_nil/1), @max_item_image)

    {images, sizes, refused} =
      Enum.reduce(wanted, {[], %{}, []}, fn image, {images, sizes, refused} ->
        file = files[image.key]
        content = file && bytes[file]
        info = content && ImageHeaders.info(content)

        case why(file, bytes, content, info) do
          nil ->
            member = contents.root <> file
            sprite = %{key: image.key, member: member, width: shown(image, :width), height: shown(image, :height)}
            {[sprite | images], Map.put(sizes, image.key, info), refused}

          _why when image.lua ->
            # An image the Lua names is only a guess: no note for it
            {images, sizes, refused}

          why ->
            {images, sizes, ["#{image.path} (#{why})" | refused]}
        end
      end)

    {Enum.reverse(images), sizes, Enum.reverse(refused)}
  end

  defp why(nil, _bytes, _content, _info), do: "not in the pack"

  defp why(file, bytes, content, info) do
    cond do
      not Map.has_key?(bytes, file) -> "can't be read"
      content == nil -> "larger than #{div(@max_item_image, 1024 * 1024)} MB"
      info == nil -> "no PNG, JPEG, WebP or GIF"
      info.width * info.height > @max_item_pixels -> "#{info.width} × #{info.height}, more than 16 megapixels"
      true -> nil
    end
  end

  # An item shown at its own size is shrunk no further than to 128 pixels (twice 64)
  defp shown(image, side) do
    size = Map.fetch!(image, side)
    if size > 0 and image.natural, do: max(size, 64), else: size
  end

  defp refused_note([]), do: []

  defp refused_note(refused) do
    more = if length(refused) > 3, do: "; …", else: ""

    [
      "#{length(refused)} item images get no picture (missing, of a kind not taken, or too large): " <>
        Enum.join(Enum.take(refused, 3), "; ") <> more
    ]
  end

  defp items(codes, by_code, bases, sizes) do
    codes
    |> Enum.with_index()
    |> Enum.map(fn {code, index} ->
      case by_code[code] do
        nil -> PackItems.new_item(code)
        known -> item(code, known, Map.get(bases, index, -1), size_of(known, sizes))
      end
    end)
  end

  defp item(code, known, base, {width, height}) do
    PackItems.new_item(code,
      name: known.name,
      type: known.type,
      base: base,
      stages: known.stages,
      allow_disabled: known.allow_disabled,
      max: known.max,
      overlay_align: known.overlay_align,
      overlay_size: known.overlay_size,
      overlay_background: known.overlay_background,
      image_width: width,
      image_height: height
    )
  end

  # The largest width and height over an item's own images, as their headers say; 0 where none is known
  defp size_of(known, sizes) do
    known = for path <- known.images, info = sizes[image_key(path)], do: info
    {known |> Enum.map(& &1.width) |> Enum.max(fn -> 0 end), known |> Enum.map(& &1.height) |> Enum.max(fn -> 0 end)}
  end

  # An `item` node at its item's own size: its largest image's (a badged one's base item's where it has none), else 32
  defp fix_natural(%{kind: :item} = node, items) do
    natural_width = Tree.natural()

    if node.width == natural_width do
      item = at(items, node.item)
      base = item && at(items, item.base)

      {width, height} =
        cond do
          item != nil and item.image_width > 0 -> {item.image_width, item.image_height}
          base != nil and base.image_width > 0 -> {base.image_width, base.image_height}
          true -> {32, 32}
        end

      %{node | width: width, height: height}
    else
      node
    end
  end

  defp fix_natural(%{children: []} = node, _items), do: node
  defp fix_natural(node, items), do: %{node | children: Enum.map(node.children, &fix_natural(&1, items))}

  defp at(items, index) when index >= 0 and index < tuple_size(items), do: elem(items, index)
  defp at(_items, _index), do: nil

  # What `@disabled` stands for in `variant`: its `settings.json`'s `disabled_image_filter` (mods separated by commas),
  # the variant's file over the root's; `grey` where neither says
  defp disabled_of(contents, variant) do
    files =
      [PackReader.find(contents, "settings.json", variant), PackReader.find(contents, "settings.json", "")]
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    filter =
      Enum.find_value(files, fn file ->
        case contents |> PackReader.json(file) |> PackJson.get("disabled_image_filter") do
          text when is_binary(text) -> text
          _other -> nil
        end
      end)

    if filter == nil do
      ["grey"]
    else
      filter |> String.split(",") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))
    end
  end

  # ---------------------------------------------------------------------------------------------- the items files

  # An items file: a list of objects, each with a `type` and codes or images, none of them a location
  defp looks_like_items?(element) do
    is_list(element) and element != [] and Enum.all?(element, &item_like?/1)
  end

  defp item_like?(entry) do
    PackJson.object?(entry) and PackJson.text(entry, "type") != nil and
      Enum.any?(["codes", "img", "stages", "images"], &PackJson.has?(entry, &1)) and
      not Enum.any?(["children", "sections", "map_locations"], &PackJson.has?(entry, &1))
  end

  # An item of an items file; `nil` for one without a `type` (or what isn't an object)
  defp item_of({:obj, _pairs} = fields) do
    case PackJson.text(fields, "type") do
      nil -> nil
      type -> item_of(fields, type)
    end
  end

  defp item_of(_entry), do: nil

  defp item_of(fields, type) do
    stages = fields |> PackJson.get("stages") |> PackJson.list() |> Enum.filter(&PackJson.object?/1)
    composites = fields |> PackJson.get("images") |> PackJson.list() |> Enum.filter(&PackJson.object?/1)
    parts = [fields | stages] ++ composites

    %{
      name: PackJson.text(fields, "name") || "",
      type: type,
      codes: parts_codes([fields | stages]),
      stages: Enum.map(stages, &(PackJson.text(&1, "name") || "")),
      allow_disabled: flag(fields, "allow_disabled") != false,
      max: PackReader.rounded_if(PackJson.number(fields, "max_quantity"), &(&1 >= 0)) || -1,
      overlay_align: overlay_align(PackJson.text(fields, "overlay_align")),
      overlay_size: overlay_size(fields),
      overlay_background: PackJson.text(fields, "overlay_background") || "",
      base_item: PackJson.text(fields, "base_item"),
      images: parts |> Enum.flat_map(&own_images/1) |> Enum.uniq(),
      overlays: parts |> Enum.flat_map(&part_overlays/1) |> Enum.uniq()
    }
  end

  defp parts_codes(parts), do: parts |> Enum.flat_map(&codes_of(PackJson.get(&1, "codes"))) |> Enum.uniq()

  # The images of a part (the item, a stage, a composite image): `img` and `disabled_img`; the overlays of their mods
  defp own_images(part), do: Enum.reject([PackJson.text(part, "img"), PackJson.text(part, "disabled_img")], &is_nil/1)

  defp part_overlays(part) do
    Enum.flat_map(["img_mods", "disabled_img_mods"], &overlays_in(mods_of(PackJson.get(part, &1))))
  end

  defp overlay_align(align) do
    case align && String.downcase(align) do
      "left" -> -1
      centre when centre in ["center", "centre", "middle"] -> 0
      _other -> 1
    end
  end

  defp overlay_size(fields) do
    size =
      case rounded(PackJson.number(fields, "overlay_font_size")) do
        size when size in [nil, 0] -> rounded(PackJson.number(fields, "badge_font_size"))
        size -> size
      end

    cond do
      size in [nil, 0] -> 11
      size < 0 -> max(11 + size, 1)
      true -> size
    end
  end

  defp rounded(nil), do: nil
  defp rounded(number), do: PackJson.round_int(number)

  # Codes as an items file writes them: one string of codes separated by commas (or a list of them), each trimmed
  defp codes_of(element) do
    element
    |> primitives()
    |> Enum.flat_map(&String.split(&1, ","))
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  # Image mods as a pack writes them: a string (`mod,mod`), or a list of them
  defp mods_of(element), do: element |> primitives() |> Enum.join(",")

  # The texts of a value: a string or a value without quotes, or those of a list (JSON's `null` none)
  defp primitives(nil), do: []

  defp primitives(list) when is_list(list),
    do: for(value <- list, value != nil, text = PackJson.content(value), do: text)

  defp primitives(value), do: value |> PackJson.content() |> List.wrap()

  @doc """
  The images the `overlay|path|…` mods of `mods` lay over an image (PopTracker's `imagefilter`: `,` between mods, `|`
  before their arguments).
  """
  @spec overlays_in(String.t()) :: [String.t()]
  def overlays_in(mods) do
    for mod <- String.split(mods, ","),
        [kind, path | _rest] <- [String.split(mod, "|")],
        String.downcase(String.trim(kind)) == "overlay",
        path = String.trim(path),
        path != "",
        do: path
  end

  # A flag, also written as a string (`"true"`, `"false"`)
  defp flag(fields, key) do
    case PackJson.get(fields, key) do
      nil -> nil
      value -> value |> PackJson.content() |> flag_text()
    end
  end

  defp flag_text(nil), do: nil

  defp flag_text(text) do
    case text |> String.trim() |> String.downcase() do
      "true" -> true
      "false" -> false
      _other -> nil
    end
  end
end
