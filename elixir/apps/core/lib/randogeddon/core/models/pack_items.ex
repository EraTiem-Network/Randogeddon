defmodule Randogeddon.Core.Models.PackItems do
  @moduledoc """
  A tracker pack's item grid (shared's PackItems.kt `PackItems`, with `PackItemNode`, `PackItem`, `PackSheet` and
  `PackSprite`): its broadcast layout (`compact`) and the item content of its main one (`all`) as trees of nodes, the
  items their cells name, the sheets their images are on and each image's place there (by its key, shared's
  `packImageKey`), and what `@disabled` stands for. Kept in a prepared pack's `pack.json`
  (`Randogeddon.Core.Models.PreparedPack`), which the tracker reads. Its sample is in contract/gateway/
  tracker_pack_prepared.json.

  A node is a map with every field of shared's `PackItemNode` (`node/2` fills the defaults): its `kind` (`:row`,
  `:column`, `:group`, `:tabs`, `:grid`, `:item`, `:text`; in JSON the Kotlin enum's names), its children, its title,
  a grid's rows (indexes into `items`, -1 a blank cell), an item's index, a cell's size, a grid's gaps, its margin, a
  grid's alignment and the image's in its cell.
  """

  alias Randogeddon.Core.ApiJson

  defstruct compact: nil, all: nil, items: [], sheets: [], sprites: %{}, disabled: ["grey"]

  @typedoc "What a node is (shared's `PackNodeKind`)."
  @type kind :: :row | :column | :group | :tabs | :grid | :item | :text

  @typedoc "A node of an item layout (shared's `PackItemNode`)."
  @type item_node :: %{
          kind: kind(),
          children: [item_node()],
          title: String.t() | nil,
          rows: [[integer()]],
          item: integer(),
          width: integer(),
          height: integer(),
          gap_x: integer(),
          gap_y: integer(),
          margin: [integer()],
          align: integer(),
          image_h: integer(),
          image_v: integer()
        }

  @typedoc "An item the cells name (shared's `PackItem`)."
  @type item :: %{
          code: String.t(),
          name: String.t(),
          type: String.t(),
          base: integer(),
          stages: [String.t()],
          allow_disabled: boolean(),
          max: integer(),
          overlay_align: integer(),
          overlay_size: integer(),
          overlay_background: String.t(),
          image_width: integer(),
          image_height: integer()
        }

  @typedoc "A sheet of item images (shared's `PackSheet`)."
  @type sheet :: %{file: String.t(), type: String.t(), hash: String.t(), width: integer(), height: integer()}

  @typedoc "An image's place on a sheet (shared's `PackSprite`)."
  @type sprite :: %{
          sheet: integer(),
          x: integer(),
          y: integer(),
          width: integer(),
          height: integer(),
          full_width: integer(),
          full_height: integer()
        }

  @type t :: %__MODULE__{
          compact: item_node() | nil,
          all: item_node() | nil,
          items: [item()],
          sheets: [sheet()],
          sprites: %{optional(String.t()) => sprite()},
          disabled: [String.t()]
        }

  @kinds %{
    row: "ROW",
    column: "COLUMN",
    group: "GROUP",
    tabs: "TABS",
    grid: "GRID",
    item: "ITEM",
    text: "TEXT"
  }

  @node_defaults %{
    children: [],
    title: nil,
    rows: [],
    item: -1,
    width: 32,
    height: 32,
    gap_x: 5,
    gap_y: 5,
    margin: [],
    align: 0,
    image_h: -1,
    image_v: -1
  }

  @item_defaults %{
    name: "",
    type: "",
    base: -1,
    stages: [],
    allow_disabled: true,
    max: -1,
    overlay_align: 1,
    overlay_size: 11,
    overlay_background: "",
    image_width: 0,
    image_height: 0
  }

  # Each integer field of a node, an item, a sheet and a sprite: its JSON key and its default (`:required`: none)
  @node_integers [
    {"item", :item, -1},
    {"width", :width, 32},
    {"height", :height, 32},
    {"gapX", :gap_x, 5},
    {"gapY", :gap_y, 5},
    {"align", :align, 0},
    {"imageH", :image_h, -1},
    {"imageV", :image_v, -1}
  ]
  @item_integers [
    {"base", :base, -1},
    {"max", :max, -1},
    {"overlayAlign", :overlay_align, 1},
    {"overlaySize", :overlay_size, 11},
    {"imageWidth", :image_width, 0},
    {"imageHeight", :image_height, 0}
  ]
  @sheet_integers [{"width", :width, 0}, {"height", :height, 0}]
  @sprite_integers [
    {"sheet", :sheet, :required},
    {"x", :x, :required},
    {"y", :y, :required},
    {"width", :width, :required},
    {"height", :height, :required},
    {"fullWidth", :full_width, :required},
    {"fullHeight", :full_height, :required}
  ]

  @doc "A node of `kind` with `fields`, the others as shared's defaults have them."
  @spec new_node(kind(), map() | keyword()) :: item_node()
  def new_node(kind, fields \\ %{}), do: @node_defaults |> Map.merge(Map.new(fields)) |> Map.put(:kind, kind)

  @doc "An item of `code` with `fields`, the others as shared's defaults have them."
  @spec new_item(String.t(), map() | keyword()) :: item()
  def new_item(code, fields \\ %{}), do: @item_defaults |> Map.merge(Map.new(fields)) |> Map.put(:code, code)

  @doc "How many item cells (not blank) `node` has, all its tabs' included (shared's `packItemCellCount`)."
  @spec cell_count(item_node() | nil) :: non_neg_integer()
  def cell_count(nil), do: 0
  def cell_count(%{kind: :grid} = node), do: node.rows |> List.flatten() |> Enum.count(&(&1 >= 0))
  def cell_count(%{kind: :item} = node), do: if(node.item >= 0, do: 1, else: 0)
  def cell_count(node), do: Enum.reduce(node.children, 0, fn child, sum -> sum + cell_count(child) end)

  @doc "As `ApiJson` writes it, as a value to put into an object (a prepared pack's `items`)."
  @spec to_map(t()) :: ApiJson.object()
  def to_map(%__MODULE__{} = items) do
    ApiJson.compact(%{
      "compact" => items.compact && node_map(items.compact),
      "all" => items.all && node_map(items.all),
      "items" => Enum.map(items.items, &item_map/1),
      "sheets" => Enum.map(items.sheets, &sheet_map/1),
      "sprites" => Map.new(items.sprites, fn {key, sprite} -> {key, sprite_map(sprite)} end),
      "disabled" => items.disabled
    })
  end

  defp node_map(node) do
    ApiJson.compact(%{
      "kind" => Map.fetch!(@kinds, node.kind),
      "children" => Enum.map(node.children, &node_map/1),
      "title" => node.title,
      "rows" => node.rows,
      "item" => node.item,
      "width" => node.width,
      "height" => node.height,
      "gapX" => node.gap_x,
      "gapY" => node.gap_y,
      "margin" => node.margin,
      "align" => node.align,
      "imageH" => node.image_h,
      "imageV" => node.image_v
    })
  end

  defp item_map(item) do
    %{
      "code" => item.code,
      "name" => item.name,
      "type" => item.type,
      "base" => item.base,
      "stages" => item.stages,
      "allowDisabled" => item.allow_disabled,
      "max" => item.max,
      "overlayAlign" => item.overlay_align,
      "overlaySize" => item.overlay_size,
      "overlayBackground" => item.overlay_background,
      "imageWidth" => item.image_width,
      "imageHeight" => item.image_height
    }
  end

  defp sheet_map(sheet) do
    %{
      "file" => sheet.file,
      "type" => sheet.type,
      "hash" => sheet.hash,
      "width" => sheet.width,
      "height" => sheet.height
    }
  end

  defp sprite_map(sprite) do
    %{
      "sheet" => sprite.sheet,
      "x" => sprite.x,
      "y" => sprite.y,
      "width" => sprite.width,
      "height" => sprite.height,
      "fullWidth" => sprite.full_width,
      "fullHeight" => sprite.full_height
    }
  end

  @doc "As `ApiJson` reads it, from a value of an object (a prepared pack's `items`)."
  @spec from_map(term()) :: {:ok, t()} | {:error, String.t()}
  def from_map(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, compact} <- optional_node(object, "compact"),
         {:ok, all} <- optional_node(object, "all"),
         {:ok, items} <- ApiJson.list(object, "items", [], &item_from/1),
         {:ok, sheets} <- ApiJson.list(object, "sheets", [], &sheet_from/1),
         {:ok, sprites} <- ApiJson.map(object, "sprites", %{}, &sprite_from/1),
         {:ok, disabled} <- ApiJson.list(object, "disabled", ["grey"], &ApiJson.string_value/1) do
      {:ok, %__MODULE__{compact: compact, all: all, items: items, sheets: sheets, sprites: sprites, disabled: disabled}}
    end
  end

  defp optional_node(object, key) do
    case Map.get(object, key) do
      nil ->
        {:ok, nil}

      value ->
        case node_from(value) do
          {:ok, node} -> {:ok, node}
          {:error, why} -> {:error, "#{key}: #{why}"}
        end
    end
  end

  defp node_from(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, kind} <- kind_from(object),
         {:ok, children} <- ApiJson.list(object, "children", [], &node_from/1),
         {:ok, title} <- ApiJson.optional_string(object, "title"),
         {:ok, rows} <- ApiJson.list(object, "rows", [], &row_from/1),
         {:ok, margin} <- ApiJson.list(object, "margin", [], &integer_value/1),
         {:ok, fields} <- integers(object, @node_integers) do
      {:ok, Map.merge(fields, %{kind: kind, children: children, title: title, rows: rows, margin: margin})}
    end
  end

  defp kind_from(object) do
    with {:ok, name} <- ApiJson.string(object, "kind", :required), do: kind_named(name)
  end

  defp kind_named(name) do
    case Enum.find(@kinds, fn {_kind, text} -> text == name end) do
      {kind, _text} -> {:ok, kind}
      nil -> {:error, "kind: not a node's kind"}
    end
  end

  defp row_from(value) do
    if is_list(value), do: integer_list(value), else: {:error, "not a list"}
  end

  defp integer_list(values) do
    if Enum.all?(values, &int32?/1), do: {:ok, values}, else: {:error, "not a list of numbers"}
  end

  defp integer_value(value), do: if(int32?(value), do: {:ok, value}, else: {:error, "not a number"})

  defp int32?(value), do: is_integer(value) and value >= -2_147_483_648 and value <= 2_147_483_647

  defp item_from(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, code} <- ApiJson.string(object, "code", :required),
         {:ok, name} <- ApiJson.string(object, "name", ""),
         {:ok, type} <- ApiJson.string(object, "type", ""),
         {:ok, stages} <- ApiJson.list(object, "stages", [], &ApiJson.string_value/1),
         {:ok, allow_disabled} <- ApiJson.boolean(object, "allowDisabled", true),
         {:ok, background} <- ApiJson.string(object, "overlayBackground", ""),
         {:ok, fields} <- integers(object, @item_integers) do
      texts = %{code: code, name: name, type: type, stages: stages, allow_disabled: allow_disabled}
      {:ok, fields |> Map.merge(texts) |> Map.put(:overlay_background, background)}
    end
  end

  defp sheet_from(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, file} <- ApiJson.string(object, "file", :required),
         {:ok, type} <- ApiJson.string(object, "type", "image/png"),
         {:ok, hash} <- ApiJson.string(object, "hash", ""),
         {:ok, fields} <- integers(object, @sheet_integers) do
      {:ok, Map.merge(fields, %{file: file, type: type, hash: hash})}
    end
  end

  defp sprite_from(value) do
    with {:ok, object} <- ApiJson.object(value), do: integers(object, @sprite_integers)
  end

  # Each `{key, field, default}` read as an `Int`
  defp integers(object, specs) do
    Enum.reduce_while(specs, {:ok, %{}}, fn {key, field, default}, {:ok, acc} ->
      case ApiJson.integer(object, key, default) do
        {:ok, value} -> {:cont, {:ok, Map.put(acc, field, value)}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end
end
