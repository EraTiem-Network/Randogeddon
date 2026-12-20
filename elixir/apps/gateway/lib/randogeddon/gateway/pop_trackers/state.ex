defmodule Randogeddon.Gateway.PopTrackers.State do
  @moduledoc """
  What a PopTracker reported last (PopTrackers.kt's `PopTrackerState` and `readPopTrackerLine`): its sections by code
  (`@Location/Section`) and when (`updated`; 0: not yet), the pack's files it loaded, the tab titles of its last burst
  of switches (`tabs`, in their order; `tab_at`: the last), and the items its item grids name by code, those it found
  (`items`), and when it reported them (`items_at`; 0: not yet).

  Our Lua (`priv/poptracker/randogeddon.lua`) prints three kinds of lines: `RG-STATE {json}` (per section
  `[AccessibilityLevel, AvailableChestCount, visible 1/0]`), `RG-ITEMS {json}` (per code `[Type, Active 1/0,
  CurrentStage, AcquiredCount, Icon, BadgeText, BadgeTextColor]`) and `RG-TAB "title"`; PopTracker itself says which
  of the pack's files it loads. Their JSON is read as the pack reader reads a pack's (`Randogeddon.Gateway.PackJson`,
  lenient), as Kotlin read it with `PackJson`. Texts are cut by code points (Kotlin cut UTF-16 units: the same but for
  characters beyond the BMP).
  """

  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Gateway.PackJson
  alias Randogeddon.Gateway.PackRunCopy

  @state_line "RG-STATE "
  @items_line "RG-ITEMS "
  @tab_line "RG-TAB "
  # Tab switches at most this far apart are one burst (a pack switches nested tabs one after another)
  @tab_burst 1_000
  # The most tab switches kept of one burst (the last ones)
  @max_tabs 16
  # The longest item `Icon` kept, and the longest `Type`, badge text or badge text colour
  @max_icon 400
  @max_item_text 60

  defstruct sections: %{}, files: [], updated: 0, tabs: [], tab_at: 0, items: %{}, items_at: 0

  @type t :: %__MODULE__{
          sections: %{optional(String.t()) => PopTrackerReport.section()},
          files: [String.t()],
          updated: integer(),
          tabs: [String.t()],
          tab_at: integer(),
          items: %{optional(String.t()) => PopTrackerReport.item_state()},
          items_at: integer()
        }

  @typedoc "What kind of line of a run's output a line is: one of our Lua's three, or another."
  @type kind :: :state | :items | :tab | :other

  @doc "How far apart tab switches may be to be one burst (ms)."
  @spec tab_burst() :: pos_integer()
  def tab_burst, do: @tab_burst

  @doc "Which kind of line `line` is."
  @spec kind(String.t()) :: kind()
  def kind(@state_line <> _rest), do: :state
  def kind(@items_line <> _rest), do: :items
  def kind(@tab_line <> _rest), do: :tab
  def kind(_line), do: :other

  @doc """
  `state` with one line of PopTracker's output taken in (its sections' states, its items' states, a tab it switched
  to, or a file it loaded) at `now`; `nil`: nothing new. A tab within `tab_burst/0` of the last one joins its burst,
  else starts one. Of the items' line, an entry that isn't as our Lua writes it is left out, and
  `PackRunCopy.max_item_codes/0` are taken at most.
  """
  @spec read_line(String.t(), t(), integer()) :: t() | nil
  def read_line(line, %__MODULE__{} = state, now) do
    case line do
      @state_line <> json -> sections(json, state, now)
      @items_line <> json -> items(json, state, now)
      @tab_line <> json -> tab(json, state, now)
      _other -> loaded(line, state)
    end
  end

  defp loaded(line, state) do
    case Regex.run(file_loaded(), line, capture: :all_but_first) do
      [kind, path] ->
        file = "#{kind}:#{path}"
        if file in state.files, do: nil, else: %{state | files: state.files ++ [file]}

      nil ->
        nil
    end
  end

  defp file_loaded, do: ~r/\ALoading (maps|locations|items|layouts) from "(.+)"\.\.\.\s*\z/u

  defp items(json, state, now) do
    case PackJson.parse(json) do
      {:ok, {:obj, pairs}} ->
        items =
          pairs
          |> Stream.flat_map(fn {code, value} -> item_entry(code, value) end)
          |> Enum.take(PackRunCopy.max_item_codes())
          |> Map.new()

        %{state | items: items, items_at: now}

      _other ->
        nil
    end
  end

  # An item's entry of an RG-ITEMS line: `[Type, Active 1/0, CurrentStage, AcquiredCount, Icon, BadgeText,
  # BadgeTextColor]`; none where it isn't a list of seven of those kinds
  defp item_entry(code, [type, active, stage, count, icon, badge, color]) do
    values = [
      text(icon, @max_icon),
      text(type, @max_item_text),
      PackJson.int(active),
      PackJson.int(stage),
      PackJson.int(count),
      text(badge, @max_item_text),
      text(color, @max_item_text)
    ]

    if Enum.any?(values, &is_nil/1), do: [], else: [{code, item_of(values)}]
  end

  defp item_entry(_code, _value), do: []

  defp item_of([icon, type, active, stage, count, badge, color]) do
    fields = [icon: icon, type: type, active: active != 0, stage: stage, count: count, badge: badge]
    PopTrackerReport.item_state([{:badge_color, color} | fields])
  end

  defp text(value, max) when is_binary(value), do: String.slice(value, 0, max)
  defp text(_value, _max), do: nil

  defp tab(json, state, now) do
    case PackJson.parse(json) do
      {:ok, title} when is_binary(title) ->
        burst =
          if state.tabs != [] and now - state.tab_at <= @tab_burst,
            do: Enum.take(state.tabs ++ [title], -@max_tabs),
            else: [title]

        %{state | tabs: burst, tab_at: now}

      _other ->
        nil
    end
  end

  defp sections(json, state, now) do
    case PackJson.parse(json) do
      {:ok, {:obj, pairs}} ->
        sections = pairs |> Enum.flat_map(fn {code, value} -> section(code, value) end) |> Map.new()
        %{state | sections: sections, updated: now}

      _other ->
        nil
    end
  end

  # A section's numbers: three at least, every one a whole number (kotlinx.serialization's `intOrNull`, which reads a
  # string's content too)
  defp section(code, values) when is_list(values) do
    case Enum.map(values, &int_content/1) do
      [level, available, visible | _more] = numbers ->
        if Enum.any?(numbers, &is_nil/1),
          do: [],
          else: [{code, %{level: level, available: available, visible: visible != 0}}]

      _fewer ->
        []
    end
  end

  defp section(_code, _value), do: []

  defp int_content(text) when is_binary(text), do: PackJson.int({:lit, text})
  defp int_content(value), do: PackJson.int(value)
end
