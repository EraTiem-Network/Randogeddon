defmodule Randogeddon.Tracker.State.Player do
  @moduledoc """
  One slot of the session as the tracker follows it: its locations (checked and missing, as sets of IDs), the items it
  received (`NetworkItem`s, their `player` the sender, oldest first), its status, its game clients and connection
  sessions, its counts, what the session's logic and its pack's logic last said of it.
  """

  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Tracker.State.IdSet
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.State.Model.NetworkItem
  alias Randogeddon.Tracker.State.Views.ConnectionSession

  @enforce_keys [:slot, :name, :game, :alias]
  # A map past 32 keys is a hash map: one per slot, no hot path
  # credo:disable-for-next-line Credo.Check.Warning.StructFieldAmount
  defstruct [
    :slot,
    :name,
    :game,
    :alias,
    checked: %{},
    missing: %{},
    items: [],
    status: 0,
    online: 0,
    released_at: nil,
    last_check_at: nil,
    last_activity: nil,
    hint_points: nil,
    sessions: [],
    first_check_at: nil,
    goal_at: nil,
    deaths: 0,
    trap_links: 0,
    available: nil,
    available_locations: %{},
    finishable: nil,
    available_asked: nil,
    logic_mismatch: nil,
    map: nil,
    map_asked: false,
    reached_regions: nil,
    region_needs: %{},
    pack_judged: nil,
    pack_reachable: %{},
    pack_live: false,
    pack_items: nil,
    available_by: nil
  ]

  @typedoc "A slot's map as the session's logic gave it (`AvailableAnswer`'s `maps`' value)."
  @type slot_map :: %{regions: [%{name: String.t(), locations: [integer()]}], links: [[integer()]]}

  @type t :: %__MODULE__{
          slot: integer(),
          name: String.t(),
          game: String.t(),
          alias: String.t(),
          checked: IdSet.t(),
          missing: IdSet.t(),
          items: [NetworkItem.t()],
          status: integer(),
          online: integer(),
          released_at: integer() | nil,
          last_check_at: integer() | nil,
          last_activity: integer() | nil,
          hint_points: integer() | nil,
          sessions: [ConnectionSession.t()],
          first_check_at: integer() | nil,
          goal_at: integer() | nil,
          deaths: integer(),
          trap_links: integer(),
          available: integer() | nil,
          available_locations: IdSet.t(),
          finishable: boolean() | nil,
          available_asked: {integer(), integer(), integer()} | nil,
          logic_mismatch: String.t() | nil,
          map: slot_map() | nil,
          map_asked: boolean(),
          reached_regions: IdSet.t() | nil,
          region_needs: %{optional(integer()) => [integer()]},
          pack_judged: IdSet.t() | nil,
          pack_reachable: IdSet.t(),
          pack_live: boolean(),
          pack_items: PopTrackerReport.t() | nil,
          available_by: :pack | :ours | nil
        }

  @doc "A new slot, its alias its name."
  @spec new(integer(), String.t(), String.t()) :: t()
  def new(slot, name, game), do: %__MODULE__{slot: slot, name: name, game: game, alias: name}

  @doc "Its locations not checked yet, sorted."
  @spec open(t()) :: [integer()]
  def open(%__MODULE__{} = player) do
    player.missing |> IdSet.to_list() |> Enum.reject(&IdSet.member?(player.checked, &1))
  end

  @doc """
  Its checks available now where the pack's logic counts them: of its open locations, those the pack judged where it
  reaches them, the others where the session's logic does; `nil`: none kept, or the pack judged none still open.
  """
  @spec pack_available(t()) :: [integer()] | nil
  def pack_available(%__MODULE__{pack_judged: nil}), do: nil

  def pack_available(%__MODULE__{pack_judged: judged} = player) do
    open = open(player)

    if Enum.any?(open, &IdSet.member?(judged, &1)) do
      Enum.filter(open, &pack_reaches?(player, judged, &1))
    end
  end

  defp pack_reaches?(player, judged, location) do
    if IdSet.member?(judged, location),
      do: IdSet.member?(player.pack_reachable, location),
      else: IdSet.member?(player.available_locations, location)
  end

  @doc """
  How many of its checks the session's logic says are available now; `nil`: not known. Only its open ones: the logic's
  rebuild of a world can have locations the seed hasn't, which are never checked.
  """
  @spec available(t()) :: non_neg_integer() | nil
  def available(%__MODULE__{available: nil}), do: nil

  def available(%__MODULE__{available: count} = player) when is_integer(count) do
    gone = Enum.count(IdSet.to_list(player.available_locations), &(not IdSet.member?(player.missing, &1)))
    max(count - gone, 0)
  end

  @doc "Its open connection session, if any."
  @spec open_session(t()) :: ConnectionSession.t() | nil
  def open_session(%__MODULE__{sessions: sessions}) do
    case List.last(sessions) do
      %ConnectionSession{stop: nil} = session -> session
      _other -> nil
    end
  end

  @doc "Every location checked (by playing, or by a release)."
  @spec complete?(t()) :: boolean()
  def complete?(%__MODULE__{} = player), do: total(player) > 0 and map_size(player.missing) == 0

  @doc "When its last game client left; `nil`: one is there, or none ever was."
  @spec last_online_at(t()) :: integer() | nil
  def last_online_at(%__MODULE__{sessions: sessions}) do
    case List.last(sessions) do
      %ConnectionSession{stop: stop} -> stop
      nil -> nil
    end
  end

  @doc "Its finished sessions' time; the open one is added by whoever knows the current time."
  @spec play_time_ms(t()) :: integer()
  def play_time_ms(%__MODULE__{sessions: sessions}) do
    Enum.reduce(sessions, 0, fn
      %ConnectionSession{start: start, stop: stop}, sum when is_integer(stop) and is_integer(start) ->
        sum + stop - start

      _session, sum ->
        sum
    end)
  end

  @doc "A game client is there: a session starts (or a cut one within the gap goes on)."
  @spec go_online(t(), integer(), boolean()) :: t()
  def go_online(%__MODULE__{} = player, now, implicit) do
    cond do
      open_session(player) -> player
      merges?(List.last(player.sessions), now) -> %{player | sessions: reopen_last(player.sessions)}
      true -> %{player | sessions: keep_last(player.sessions ++ [%ConnectionSession{start: now, implicit: implicit}])}
    end
  end

  # Only the tracker was gone: the same session goes on
  defp merges?(%ConnectionSession{cut: true, stop: stop}, now) when is_integer(stop) and is_integer(now),
    do: now - stop <= Model.session_merge_gap_ms()

  defp merges?(_last, _now), do: false

  defp reopen_last(sessions) do
    List.update_at(sessions, -1, &%{&1 | stop: nil, cut: false})
  end

  defp keep_last(sessions), do: Enum.take(sessions, -Model.max_sessions())

  @doc "Its open session ends at `now`; `cut`: the tracker stops seeing the world, the client may still be there."
  @spec go_offline(t(), integer(), boolean()) :: t()
  def go_offline(%__MODULE__{} = player, now, cut \\ false) do
    if open_session(player),
      do: %{player | sessions: List.update_at(player.sessions, -1, &%{&1 | stop: now, cut: cut})},
      else: player
  end

  @doc "Its locations, checked or not (a location in both counts once)."
  @spec total(t()) :: non_neg_integer()
  def total(%__MODULE__{} = player) do
    map_size(player.checked) + Enum.count(Map.keys(player.missing), &(not IdSet.member?(player.checked, &1)))
  end
end
