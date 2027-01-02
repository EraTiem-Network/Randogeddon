defmodule Randogeddon.Tracker.State.Output do
  @moduledoc """
  What the session's state shows: the dashboard's summary (`summary/2`), a slot's details (`player_detail/2`), the feed
  with its names (`render/2`), the hints, a slot's status and percentages.
  """

  alias Randogeddon.Tracker.State.Feed
  alias Randogeddon.Tracker.State.IdSet
  alias Randogeddon.Tracker.State.KeyNames
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.State.Names
  alias Randogeddon.Tracker.State.Player
  alias Randogeddon.Tracker.State.PlayerText
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.Views.FeedEvent
  alias Randogeddon.Tracker.State.Views.HintSettings
  alias Randogeddon.Tracker.State.Views.HintView
  alias Randogeddon.Tracker.State.Views.LockInfo
  alias Randogeddon.Tracker.State.Views.MapNeedView
  alias Randogeddon.Tracker.State.Views.MapRegionView
  alias Randogeddon.Tracker.State.Views.MapView
  alias Randogeddon.Tracker.State.Views.PersonSummary
  alias Randogeddon.Tracker.State.Views.PlayerDetail
  alias Randogeddon.Tracker.State.Views.PlayerSummary
  alias Randogeddon.Tracker.State.Views.ReceivedItemView
  alias Randogeddon.Tracker.State.Views.SentItemView
  alias Randogeddon.Tracker.State.Views.Summary
  alias Randogeddon.Tracker.State.Views.Totals

  # A release this soon after the slot's goal is the automatic one where the release mode isn't known
  @auto_release_ms 5_000

  @progression 1
  @trap 4

  @doc """
  The dashboard's summary. Options: `:title`, `:error`, `:people` (person to their worlds' names, `session.yaml`'s),
  `:point_hints`, `:auto_hints` (both `true` by default), `:hint_picks` (0), `:release_mode` (`nil`: not known), `:max_events` (the last
  200 by default).
  """
  @spec summary(SessionState.t(), keyword()) :: Summary.t()
  def summary(%SessionState{} = s, options \\ []) do
    people = Keyword.get(options, :people, [])
    cost_percent = s.hint_cost || 0
    person_of = for {person, worlds} <- people, world <- worlds, into: %{}, do: {world, person}
    items = Enum.flat_map(SessionState.players(s), & &1.items)
    sent_by = Enum.frequencies_by(items, & &1.player)
    progression_by = items |> Enum.filter(&progression?/1) |> Enum.frequencies_by(& &1.player)
    shown = for p <- SessionState.players(s), not Names.lock_slot?(s, p.slot), do: p

    known = %{
      cost_percent: cost_percent,
      person_of: person_of,
      sent_by: sent_by,
      progression_by: progression_by,
      release_mode: options[:release_mode]
    }

    list = Enum.map(shown, &player_summary(s, &1, known))

    %Summary{
      title: Keyword.get(options, :title, ""),
      connected: s.connected,
      error: Keyword.get(options, :error),
      seed_name: s.seed_name,
      server_version: s.server_version,
      generator_version: s.generator_version,
      hint_cost: s.hint_cost,
      hint_settings: %HintSettings{
        point_hints: Keyword.get(options, :point_hints, true),
        auto_hints: Keyword.get(options, :auto_hints, true),
        picks: Keyword.get(options, :hint_picks, 0),
        cost_percent: cost_percent,
        check_points: s.check_points
      },
      started_at: s.started_at,
      version: s.version,
      totals: totals(s, list, shown),
      people: people(list, people),
      players: list,
      events:
        s
        |> shown_events(SessionState.events(s))
        |> Enum.take(-Keyword.get(options, :max_events, 200))
        |> Enum.map(&render(s, &1)),
      hints: render_hints(s)
    }
  end

  defp totals(s, list, shown) do
    checked = list |> Enum.map(& &1.checked) |> Enum.sum()
    total = list |> Enum.map(& &1.total) |> Enum.sum()
    # Found at a location, not the starting inventory (no location) or a cheat's
    sent = for p <- shown, item <- p.items, item.location >= 0, do: item

    %Totals{
      checked: checked,
      total: total,
      percent: progress(checked, total, Enum.map(list, & &1.status)),
      players: length(list),
      goals: Enum.count(list, &PlayerSummary.done?(&1.status)),
      online: Enum.count(list, & &1.online),
      locked: Enum.count(list, &match?(%LockInfo{unlocked: false}, &1.lock)),
      lockable: Enum.count(list, &(&1.lock != nil)),
      items_sent: length(sent),
      progression_sent: Enum.count(sent, &progression?/1),
      traps_sent: Enum.count(sent, &(Bitwise.band(&1.flags, @trap) != 0)),
      deaths: s.deaths,
      trap_links: s.trap_links
    }
  end

  defp progression?(item), do: Bitwise.band(item.flags, @progression) != 0

  defp player_summary(s, p, known) do
    total = Player.total(p)
    checked = map_size(p.checked)
    lock = Names.lock_of(s, p.slot)
    checks = Logic.progression_checks(s, p)
    pack_available = Logic.pack_shown_of(p, Logic.pack_available_of(s, p, lock))
    open_session = Player.open_session(p)
    status = status_of(p, lock, known.release_mode)

    %PlayerSummary{
      slot: p.slot,
      name: p.alias,
      game: p.game,
      checked: checked,
      total: total,
      percent: progress(checked, total, [status]),
      status: status,
      online: p.online > 0,
      connections: p.online,
      last_activity: p.last_activity,
      items_received: length(p.items),
      items_sent: Map.get(known.sent_by, p.slot, 0),
      progression_sent: Map.get(known.progression_by, p.slot, 0),
      progression_received: Logic.progression_received(p),
      progression_checks: checks && checks.locations,
      progression_checked: if(checks, do: checks.checked, else: 0),
      sent: checks && checks.sent,
      # The pack's own logic's where it judged an open check and the slot's choice isn't the session's logic, live
      # only while its PopTracker reports and the tracker is connected
      available: if(pack_available, do: length(pack_available), else: Player.available(p)),
      available_pack: pack_available && p.pack_live && s.connected,
      finishable: p.finishable,
      deaths: p.deaths,
      trap_links: p.trap_links,
      hint_points: p.hint_points,
      hint_cost: hint_cost(known.cost_percent, total),
      person: Map.get(known.person_of, p.name),
      play_time_ms: Player.play_time_ms(p),
      online_since: open_session && open_session.start,
      last_online_at: Player.last_online_at(p),
      first_check_at: p.first_check_at,
      goal_at: p.goal_at,
      released_at: p.released_at,
      last_check_at: p.last_check_at,
      completed_at: completed_at(p),
      lock: lock,
      logic_mismatch: p.logic_mismatch
    }
  end

  # Its goal and every check: since the later of the two
  defp completed_at(%Player{goal_at: goal_at, last_check_at: last_check_at} = p) do
    if Player.complete?(p) and goal?(p),
      do: [goal_at, last_check_at] |> Enum.reject(&is_nil/1) |> Enum.max(fn -> nil end)
  end

  defp goal?(p), do: p.goal_at != nil or p.status == Model.goal_status()

  # As MultiServer's Context.get_hint_cost
  defp hint_cost(0, _total), do: 0
  defp hint_cost(cost_percent, total), do: max(1, trunc(cost_percent * 0.01 * total))

  @doc "What one slot received and what is left in its world; `nil`: no such slot."
  @spec player_detail(SessionState.t(), integer()) :: PlayerDetail.t() | nil
  def player_detail(%SessionState{} = s, slot) do
    case SessionState.player(s, slot) do
      nil -> nil
      p -> detail(s, p)
    end
  end

  defp detail(s, p) do
    slot = p.slot
    checks = Logic.progression_checks(s, p)
    pack_available = Logic.pack_available_of(s, p)
    # The count by the slot's choice where both know it; the pack's list goes with it whatever the choice (the maps)
    pack_shown = Logic.pack_shown_of(p, pack_available)

    %PlayerDetail{
      slot: slot,
      name: p.alias,
      game: p.game,
      items: Enum.map(p.items, &received_view(s, slot, &1)),
      missing: p.missing |> IdSet.to_list() |> location_names(s, slot),
      checked: map_size(p.checked),
      total: Player.total(p),
      progression_received: Logic.progression_received(p),
      progression_checks: checks && checks.locations,
      progression_checked: if(checks, do: checks.checked, else: 0),
      sent: checks && checks.sent,
      available: if(pack_shown, do: length(pack_shown), else: Player.available(p)),
      # Still remaining (a check since the last count is no longer available); always the session logic's
      available_locations: still_available(s, p),
      available_pack: pack_shown && p.pack_live && s.connected,
      pack_available_locations: pack_available && location_names(pack_available, s, slot),
      available_by: Logic.available_by_of(p, pack_available),
      finishable: p.finishable,
      deaths: p.deaths,
      trap_links: p.trap_links,
      sessions: p.sessions,
      hint_points: p.hint_points,
      sent_items: sent_items(s, slot),
      map: map_view(s, p),
      logic_mismatch: p.logic_mismatch
    }
  end

  defp still_available(s, p) do
    p.available_locations |> IdSet.to_list() |> Enum.filter(&IdSet.member?(p.missing, &1)) |> location_names(s, p.slot)
  end

  defp location_names(ids, s, slot), do: ids |> Enum.map(&Names.location_name(s, &1, slot)) |> Enum.sort()

  defp received_view(s, slot, item) do
    %ReceivedItemView{
      item: Names.display_item_name(s, item.item, slot),
      from: Names.player_name(s, item.player),
      location: if(item.player != 0, do: Names.location_name(s, item.location, item.player), else: ""),
      flags: item.flags
    }
  end

  # Every slot's received items that came from this one's locations
  defp sent_items(s, slot) do
    for receiver <- SessionState.players(s), item <- receiver.items, item.player == slot do
      %SentItemView{
        item: Names.display_item_name(s, item.item, receiver.slot),
        to: Names.player_name(s, receiver.slot),
        location: Names.location_name(s, item.location, slot),
        flags: item.flags
      }
    end
    |> Enum.sort_by(& &1.location)
  end

  defp map_view(_s, %Player{map: nil}), do: nil

  defp map_view(s, %Player{map: map} = p) do
    regions =
      Enum.map(map.regions, fn region ->
        %MapRegionView{name: region.name, locations: Enum.map(region.locations, &Names.location_name(s, &1, p.slot))}
      end)

    %MapView{regions: regions, links: map.links, blocked: blocked(p, length(map.regions)), needs: map_needs(s, p)}
  end

  # What its logic didn't reach when last asked
  defp blocked(%Player{reached_regions: nil}, _count), do: []
  defp blocked(_p, 0), do: []
  defp blocked(p, count), do: for(index <- 0..(count - 1)//1, not IdSet.member?(p.reached_regions, index), do: index)

  # The items that open its blocked regions, by their names only: where one is the map never says
  defp map_needs(_s, %Player{reached_regions: nil}), do: []

  defp map_needs(s, p) do
    for {region, codes} <- Enum.sort(p.region_needs), not IdSet.member?(p.reached_regions, region), code <- codes do
      %MapNeedView{region: region, item: Names.display_item_name(s, code, p.slot)}
    end
  end

  @doc "Every event the feed has in memory, oldest first, as shown."
  @spec feed_events(SessionState.t()) :: [FeedEvent.t()]
  def feed_events(%SessionState{} = s), do: feed_events(s, SessionState.events(s))

  @doc "`events` as shown."
  @spec feed_events(SessionState.t(), [FeedEvent.t()]) :: [FeedEvent.t()]
  def feed_events(%SessionState{} = s, events), do: s |> shown_events(events) |> Enum.map(&render(s, &1))

  # The feed as it is shown: without the server's chat line of a hint of only the slot (MultiServer says it to
  # everyone; the feed has its hint line already)
  defp shown_events(%SessionState{slot_hints: hints}, events) when map_size(hints) == 0, do: events

  defp shown_events(s, events) do
    lines =
      s
      |> SessionState.slot_hints()
      |> Enum.map(&PlayerText.player_text(Feed.chat_line_of(s, &1), SessionState.max_chat()))
      |> IdSet.new()

    Enum.reject(events, &(&1.type == :chat and &1.slot == 0 and IdSet.member?(lines, &1.message)))
  end

  @doc "An event of the feed with its names, as they are known now."
  @spec render(SessionState.t(), FeedEvent.t()) :: FeedEvent.t()
  def render(%SessionState{} = s, %FeedEvent{type: :item} = e) do
    receiver = e.receiver || 0
    sender = e.sender || 0

    %{
      e
      | sender_name: Names.player_name(s, sender),
        receiver_name: Names.player_name(s, receiver),
        item_name: Names.display_item_name(s, e.item || 0, receiver),
        location_name: Names.location_name(s, e.location || 0, sender)
    }
  end

  def render(%SessionState{} = s, %FeedEvent{type: :unlock} = e) do
    receiver = e.receiver || 0
    sender = e.sender || 0
    worlds = Names.locked_slots(s, Names.item_name(s, e.item || 0, receiver))

    %{
      e
      | slot: List.first(worlds),
        player_name: worlds_name(s, worlds),
        sender_name: Names.player_name(s, sender),
        item_name: Names.display_item_name(s, e.item || 0, receiver),
        location_name: Names.location_name(s, e.location || 0, sender)
    }
  end

  def render(%SessionState{} = s, %FeedEvent{type: :handout} = e) do
    receiver = e.receiver || 0
    sender = e.sender || 0
    # The key whose location it was: its worlds
    worlds =
      case Map.get(s.key_locations, e.location || 0) do
        nil -> []
        key -> Names.locked_slots(s, key)
      end

    %{
      e
      | slot: List.first(worlds),
        player_name: worlds_name(s, worlds),
        sender_name: Names.player_name(s, sender),
        receiver_name: Names.player_name(s, receiver),
        item_name: Names.display_item_name(s, e.item || 0, receiver),
        location_name: Names.location_name(s, e.location || 0, sender)
    }
  end

  def render(%SessionState{} = s, %FeedEvent{type: :hint} = e) do
    receiver = e.receiver || 0
    finder = e.finder || 0

    %{
      e
      | finder_name: Names.player_name(s, finder),
        receiver_name: Names.player_name(s, receiver),
        item_name: Names.display_item_name(s, e.item || 0, receiver),
        # A hint of only the slot has no location: no name either (not "Location 0")
        location_name: e.location && Names.location_name(s, e.location, finder)
    }
  end

  def render(%SessionState{}, %FeedEvent{slot: nil} = e), do: e
  def render(%SessionState{} = s, %FeedEvent{} = e), do: %{e | player_name: Names.player_name(s, e.slot)}

  defp worlds_name(_s, []), do: nil
  defp worlds_name(s, worlds), do: worlds |> Enum.map(&Names.player_name(s, &1)) |> KeyNames.list()

  @doc """
  The hints: Archipelago's, and the copies hinted by their slot alone that no hint of Archipelago's names yet (one row
  each, without the location; found once that location is checked); by found, receiver and item.
  """
  @spec render_hints(SessionState.t()) :: [HintView.t()]
  def render_hints(%SessionState{} = s) do
    hints = Enum.map(SessionState.hints(s), &hint_view(s, &1))

    slot_only =
      for h <- SessionState.slot_hints(s), not Map.has_key?(s.hints, {h.finder, h.location}), do: slot_hint_view(s, h)

    Enum.sort_by(hints ++ slot_only, &{&1.found, &1.receiver_name, &1.item_name})
  end

  defp hint_view(s, h) do
    %HintView{
      receiving_player: h.receiving_player,
      finding_player: h.finding_player,
      location: h.location,
      item: h.item,
      found: h.found,
      entrance: h.entrance,
      item_flags: h.item_flags,
      status: h.status,
      finder_name: Names.player_name(s, h.finding_player),
      receiver_name: Names.receiver_name_of(s, h.item, h.receiving_player),
      item_name: Names.display_item_name(s, h.item, h.receiving_player),
      location_name: Names.location_name(s, h.location, h.finding_player)
    }
  end

  # Never its location, in no form
  defp slot_hint_view(s, h) do
    finder = SessionState.player(s, h.finder)

    %HintView{
      receiving_player: h.receiver,
      finding_player: h.finder,
      location: 0,
      item: h.item,
      found: finder != nil and IdSet.member?(finder.checked, h.location),
      item_flags: Feed.slot_hint_flags(s, h),
      finder_name: Names.player_name(s, h.finder),
      receiver_name: Names.receiver_name_of(s, h.item, h.receiver),
      item_name: Names.display_item_name(s, h.item, h.receiver),
      location_name: "",
      slot_only: true
    }
  end

  @doc """
  A world's status, the first that applies: released (not the automatic release at its goal), complete (its goal and
  every check), at its goal, locked, online, idle (connected before and has checks), not started.
  """
  @spec status_of(Player.t(), LockInfo.t() | nil, String.t() | nil) :: PlayerSummary.status()
  def status_of(%Player{} = p, lock, release_mode \\ nil) do
    goal = p.goal_at || if(p.status == Model.goal_status(), do: :always)
    released = p.released_at

    cond do
      released != nil and not auto_release?(released, goal, release_mode) -> :released
      goal != nil and Player.complete?(p) -> :complete
      goal != nil -> :goal
      true -> playing_status(p, lock)
    end
  end

  # A world not finished: locked, online, idle, not started
  defp playing_status(p, lock) do
    cond do
      match?(%LockInfo{unlocked: false}, lock) -> :locked
      p.online > 0 -> :online
      p.sessions != [] and map_size(p.checked) > 0 -> :idle
      true -> :not_started
    end
  end

  # With release mode `auto` every release after the goal: it is said once all its items are sent, which takes seconds
  # in a large world. A goal without its time is at the end of time: a release before it is never the automatic one
  defp auto_release?(released, goal, release_mode) when is_integer(released) and is_integer(goal),
    do: released >= goal and (release_mode == "auto" or released - goal <= @auto_release_ms)

  defp auto_release?(_released, _goal, _release_mode), do: false

  @doc """
  How far slots are, in percent: their checks (`checked` of `total`) and one step more for each, done once it is
  finished (`PlayerSummary.done?/1` of its `statuses`): every check without the goal isn't 100.
  """
  @spec progress(integer(), integer(), [PlayerSummary.status()]) :: float()
  def progress(checked, total, statuses),
    do: percent(checked + Enum.count(statuses, &PlayerSummary.done?/1), total + length(statuses))

  @doc """
  `part` of `total` in percent, to a tenth (half to even). 100 only when nothing is left: 4 998 of 5 000 is 99.9, not a
  rounded 100.0.
  """
  @spec percent(integer(), integer()) :: float()
  def percent(_part, 0), do: 0.0
  def percent(part, total) when part >= total, do: 100.0
  def percent(part, total), do: min(round_even(1000.0 * part / total) / 10, 99.9)

  defp round_even(x) do
    floor = Float.floor(x)

    cond do
      x - floor > 0.5 -> floor + 1
      x - floor < 0.5 -> floor
      rem(trunc(floor), 2) == 0 -> floor
      true -> floor + 1
    end
  end

  @doc """
  The worlds by person: first the people of `session.yaml` in its order (`people`: person to their worlds' names),
  then every world nobody claimed as a person of its own.
  """
  @spec people([PlayerSummary.t()], [{String.t(), [String.t()]}] | %{optional(String.t()) => [String.t()]}) ::
          [PersonSummary.t()]
  def people(worlds, people) do
    by_name = Map.new(worlds, &{&1.name, &1})
    groups = Enum.map(people, fn {person, names} -> {person, claimed_worlds(names, by_name)} end)
    claimed = for {_person, list} <- groups, world <- list, into: %{}, do: {world.slot, true}
    unclaimed = for world <- worlds, not Map.has_key?(claimed, world.slot), do: {world.name, [world]}

    for {person, [_first | _rest] = list} <- groups ++ unclaimed do
      checked = list |> Enum.map(& &1.checked) |> Enum.sum()
      total = list |> Enum.map(& &1.total) |> Enum.sum()

      %PersonSummary{
        name: person,
        slots: Enum.map(list, & &1.slot),
        checked: checked,
        total: total,
        percent: progress(checked, total, Enum.map(list, & &1.status)),
        goals: Enum.count(list, &PlayerSummary.done?(&1.status)),
        online: Enum.any?(list, & &1.online),
        last_activity: list |> Enum.map(& &1.last_activity) |> Enum.reject(&is_nil/1) |> Enum.max(fn -> nil end),
        play_time_ms: list |> Enum.map(& &1.play_time_ms) |> Enum.sum()
      }
    end
  end

  defp claimed_worlds(names, by_name), do: names |> Enum.map(&Map.get(by_name, &1)) |> Enum.reject(&is_nil/1)
end
