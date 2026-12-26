defmodule Randogeddon.Tracker.State.PackCount do
  @moduledoc """
  What a background answer of the gateway's PopTracker does to a slot's count of available checks (PackLogics.kt's
  `PackCount`, `packCountOf`, `lastItemsOf`, `cutItems`): `{:live, judged}` (PopTracker reports now: the open checks it
  judged and of those the reachable ones, by their location names), `:kept` (the last judgement stays, as the last
  known), `:dropped` (none: the slot's count is the session's logic's again). The asking itself (the gateway's
  PopTrackers, every few seconds, kept for a second) is `Randogeddon.Tracker.Sessions.PackLogics`'.
  """

  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Core.Models.PreparedPack

  @max_pack_items 4_000
  @max_item_icon 400
  @max_item_text 60

  @typedoc "What the pack's own logic judged of a slot's open checks (`PackJudged`), by their names."
  @type judged :: %{judged: [String.t()], reachable: [String.t()]}

  @type t :: {:live, judged()} | :kept | :dropped

  @typedoc "How far a check can be reached by the pack's own logic (shared's `PackLevel`)."
  @type level :: :not_reachable | :inspect | :sequence_break | :reachable

  @doc """
  What `report` does to the count of a slot whose open checks are `open` (their names), with `pack` in use for its
  game: a running PopTracker's judges each open check whose section it reported with a level it knows and as visible,
  reachable where the level is (`1`, `6`, `7`); one it judged none of is `:dropped`. Another preparation of the pack,
  a PopTracker starting, a game server not running and a gateway not answering keep the last judgement.
  """
  @spec of(PopTrackerReport.t(), PreparedPack.t(), [String.t()]) :: t()
  def of(%PopTrackerReport{status: :running} = report, %PreparedPack{} = pack, open) do
    if report.pack != nil and report.pack != pack.id, do: :kept, else: judge(report, pack, open)
  end

  def of(%PopTrackerReport{status: status}, _pack, _open)
      when status in [:starting, :server_not_running, :gateway_unavailable],
      do: :kept

  def of(%PopTrackerReport{}, _pack, _open), do: :dropped

  defp judge(report, pack, open) do
    levels = open |> Enum.sort() |> Enum.flat_map(&judged(report, pack, &1))

    case levels do
      [] ->
        :dropped

      _some ->
        reachable = for {name, :reachable} <- levels, do: name
        {:live, %{judged: Enum.map(levels, &elem(&1, 0)), reachable: reachable}}
    end
  end

  defp judged(report, pack, name) do
    with code when is_binary(code) <- Map.get(pack.check_sections, name),
         %{visible: true, level: level} <- Map.get(report.sections, code),
         level when level != nil <- level_of(level) do
      [{name, level}]
    else
      _none -> []
    end
  end

  @doc """
  A section's `AccessibilityLevel` (PopTracker's) as a check's level (shared's `PackLevel`); `nil`: none PopTracker
  gives. Partial (some of it) and Cleared (all done: whether a check is checked is ours to say) as reachable.
  """
  @spec level_of(integer()) :: level() | nil
  def level_of(0), do: :not_reachable
  def level_of(3), do: :inspect
  def level_of(5), do: :sequence_break
  def level_of(level) when level in [1, 6, 7], do: :reachable
  def level_of(_level), do: nil

  @doc """
  The items `report` says the slot has now, as they are kept as its last known ones: only a running PopTracker's that
  reported some, of its pack, cut (`cut_items/1`); a report of only that pack, the items and when they came. `nil`: it
  has none to keep.
  """
  @spec last_items_of(PopTrackerReport.t()) :: PopTrackerReport.t() | nil
  def last_items_of(%PopTrackerReport{status: :running, pack: pack, items: items} = report)
      when is_binary(pack) and map_size(items) > 0 do
    %PopTrackerReport{
      status: :running,
      pack: pack,
      items: cut_items(items),
      items_at: report.items_at || report.reported_at
    }
  end

  def last_items_of(%PopTrackerReport{}), do: nil

  @doc """
  `items` with at most 4 000 of them (one whose code is longer than 400 characters is left out), each icon cut to 400
  characters and each text (type, badge, its colour) to 60, as the gateway cuts them. Which 4 000 where there are
  more: the first by their codes (a map has no order; Kotlin's keeps the report's).
  """
  @spec cut_items(%{optional(String.t()) => PopTrackerReport.item_state()}) ::
          %{optional(String.t()) => PopTrackerReport.item_state()}
  def cut_items(items) do
    if map_size(items) <= @max_pack_items and Enum.all?(items, &fits?/1) do
      items
    else
      items
      |> Enum.sort()
      |> Enum.reject(fn {code, _state} -> String.length(code) > @max_item_icon end)
      |> Enum.take(@max_pack_items)
      |> Map.new(fn {code, state} -> {code, cut(state)} end)
    end
  end

  defp fits?({code, state}) do
    String.length(code) <= @max_item_icon and String.length(state.icon) <= @max_item_icon and
      Enum.all?([state.type, state.badge, state.badge_color], &(String.length(&1) <= @max_item_text))
  end

  defp cut(state) do
    %{
      state
      | icon: String.slice(state.icon, 0, @max_item_icon),
        type: String.slice(state.type, 0, @max_item_text),
        badge: String.slice(state.badge, 0, @max_item_text),
        badge_color: String.slice(state.badge_color, 0, @max_item_text)
    }
  end
end
