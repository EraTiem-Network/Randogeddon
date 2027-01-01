defmodule Randogeddon.Core.Models.PopTrackerReport do
  @moduledoc """
  The answer of `GET /internal/sessions/{id}/poptracker/{slot}`: what the slot's PopTracker reported last. `status`
  (`PackLogicStatus`, by its name: `:running` is `"RUNNING"`, `:no_autotracking` a pack whose variant doesn't follow Archipelago, ...): the sections, tabs and items only with `:running`;
  `pack` the ID of the pack it runs (`nil`: none runs); `sections` each of the pack's sections by its code (`@Location
  path/Section`) as PopTracker gives it (`level`: its `AccessibilityLevel`, `available`: its checks not done yet,
  `visible`), `tabs` the tab titles of the last burst of switches, `reported_at` when it last reported its sections
  (epoch ms; `nil`: not yet), `items` each item of the pack's item grid by its code (`PackItemState`: `icon`, `type`,
  `active`, `stage`, `count`, `badge`, `badge_color`) and `items_at` when it reported them. Its samples:
  contract/gateway/poptracker_report*.json.
  """

  alias Randogeddon.Core.ApiJson

  @statuses %{
    running: "RUNNING",
    starting: "STARTING",
    no_poptracker: "NO_POPTRACKER",
    no_pack: "NO_PACK",
    no_autotracking: "NO_AUTOTRACKING",
    server_not_running: "SERVER_NOT_RUNNING",
    busy: "BUSY",
    failed: "FAILED",
    gateway_unavailable: "GATEWAY_UNAVAILABLE",
    slot_locked: "SLOT_LOCKED"
  }

  @enforce_keys [:status]
  defstruct [:status, pack: nil, sections: %{}, tabs: [], reported_at: nil, items: %{}, items_at: nil]

  @typedoc "`PackLogicStatus`."
  @type status ::
          :running
          | :starting
          | :no_poptracker
          | :no_pack
          | :no_autotracking
          | :server_not_running
          | :busy
          | :failed
          | :gateway_unavailable
          | :slot_locked

  @typedoc "A section's state as PopTracker gives it (`PopTrackerSection`)."
  @type section :: %{level: integer(), available: integer(), visible: boolean()}

  @typedoc "An item as PopTracker has it now (`PackItemState`)."
  @type item_state :: %{
          icon: String.t(),
          type: String.t(),
          active: boolean(),
          stage: integer(),
          count: integer(),
          badge: String.t(),
          badge_color: String.t()
        }

  @type t :: %__MODULE__{
          status: status(),
          pack: String.t() | nil,
          sections: %{optional(String.t()) => section()},
          tabs: [String.t()],
          reported_at: integer() | nil,
          items: %{optional(String.t()) => item_state()},
          items_at: integer() | nil
        }

  @doc "An item's state with the defaults (empty texts, `false`, 0) for what `fields` doesn't give."
  @spec item_state(map() | keyword()) :: item_state()
  def item_state(fields) do
    Map.merge(%{icon: "", type: "", active: false, stage: 0, count: 0, badge: "", badge_color: ""}, Map.new(fields))
  end

  @doc "As `ApiJson` writes it: `nil` left out, the defaults written."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = report), do: report |> fields() |> ApiJson.encode_object()

  @doc "Its fields as an object, for a model that holds it (the tracker's kept state)."
  @spec fields(t()) :: ApiJson.object()
  def fields(%__MODULE__{} = report) do
    ApiJson.compact(%{
      "status" => Map.fetch!(@statuses, report.status),
      "pack" => report.pack,
      "sections" => Map.new(report.sections, fn {code, section} -> {code, section_fields(section)} end),
      "tabs" => report.tabs,
      "reportedAt" => report.reported_at,
      "items" => Map.new(report.items, fn {code, item} -> {code, item_fields(item)} end),
      "itemsAt" => report.items_at
    })
  end

  defp section_fields(section) do
    %{"level" => section.level, "available" => section.available, "visible" => section.visible}
  end

  defp item_fields(item) do
    %{
      "icon" => item.icon,
      "type" => item.type,
      "active" => item.active,
      "stage" => item.stage,
      "count" => item.count,
      "badge" => item.badge,
      "badgeColor" => item.badge_color
    }
  end

  @doc "As `ApiJson` reads it: only a status there is."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text), do: from_object(object)
  end

  @doc "From its JSON object, already read (one in a model that holds it)."
  @spec from_object(term()) :: {:ok, t()} | {:error, String.t()}
  def from_object(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, name} <- ApiJson.string(object, "status", :required),
         {:ok, status} <- status_of(name),
         {:ok, pack} <- ApiJson.optional_string(object, "pack"),
         {:ok, sections} <- ApiJson.map(object, "sections", %{}, &section/1),
         {:ok, tabs} <- ApiJson.list(object, "tabs", [], &ApiJson.string_value/1),
         {:ok, reported_at} <- ApiJson.optional_integer(object, "reportedAt", 64),
         {:ok, items} <- ApiJson.map(object, "items", %{}, &item/1),
         {:ok, items_at} <- ApiJson.optional_integer(object, "itemsAt", 64) do
      report = %__MODULE__{status: status, pack: pack, sections: sections, tabs: tabs, reported_at: reported_at}
      {:ok, %{report | items: items, items_at: items_at}}
    end
  end

  defp status_of(name) do
    case Enum.find(@statuses, fn {_status, serial} -> serial == name end) do
      {status, _serial} -> {:ok, status}
      nil -> {:error, "status: not a pack logic's status"}
    end
  end

  defp section(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, level} <- ApiJson.integer(object, "level", :required),
         {:ok, available} <- ApiJson.integer(object, "available", 0),
         {:ok, visible} <- ApiJson.boolean(object, "visible", true) do
      {:ok, %{level: level, available: available, visible: visible}}
    end
  end

  defp item(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, icon} <- ApiJson.string(object, "icon", ""),
         {:ok, type} <- ApiJson.string(object, "type", ""),
         {:ok, active} <- ApiJson.boolean(object, "active", false),
         {:ok, stage} <- ApiJson.integer(object, "stage", 0),
         {:ok, count} <- ApiJson.integer(object, "count", 0),
         {:ok, badge} <- ApiJson.string(object, "badge", ""),
         {:ok, badge_color} <- ApiJson.string(object, "badgeColor", "") do
      fields = [icon: icon, type: type, active: active, stage: stage, count: count, badge: badge]
      {:ok, item_state([{:badge_color, badge_color} | fields])}
    end
  end
end
