defmodule Randogeddon.Tracker.State.Kept do
  @moduledoc """
  What is kept of a session's state as the baseline its events after it are replayed onto (SessionState.kt's
  `SavedState`, `historyJson`, `keptJson`, `loadSaved`, `applySaved`): the tracker's history file of before (the
  feed, the last activity, the connection logs) and, since 0.23.4, a running session's live snapshot (everything its
  events make, up to `server_cursor`). JSON as Kotlin's, in both directions: a snapshot kept by either is read by
  either.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Tracker.State.IdSet
  alias Randogeddon.Tracker.State.Lines
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.State.Player
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.ViewJson
  alias Randogeddon.Tracker.State.Views.ConnectionSession
  alias Randogeddon.Tracker.State.Views.FeedEvent

  @typedoc "A baseline as it was read (`SavedState`)."
  @type saved :: %{
          seed_name: String.t() | nil,
          event_seq: integer(),
          events: [FeedEvent.t()],
          last_activity: %{optional(integer()) => integer()},
          sessions: %{optional(integer()) => [ConnectionSession.t()]},
          first_check_at: %{optional(integer()) => integer()},
          goal_at: %{optional(integer()) => integer()},
          saved_at: integer() | nil,
          server_cursor: integer(),
          online: %{optional(integer()) => integer()} | nil,
          last_check_at: %{optional(integer()) => integer()},
          released_at: %{optional(integer()) => integer()},
          deaths: %{optional(integer()) => integer()},
          trap_links: %{optional(integer()) => integer()},
          total_deaths: integer(),
          total_trap_links: integer(),
          unlocked_by_server: [String.t()],
          handouts_sent: [integer()],
          handouts_shown: [integer()],
          slot_hints: [Lines.SlotHint.t()],
          pack_items: %{optional(integer()) => PopTrackerReport.t()},
          available_by: %{optional(integer()) => :pack | :ours},
          cheat_sends: %{optional(integer()) => [integer()]}
        }

  @doc """
  What the tracker's history file of before held (the baseline): the feed, the last activity, the connection logs;
  a test makes one so.
  """
  @spec history_json(SessionState.t()) :: String.t()
  def history_json(%SessionState{} = s), do: s |> fields(false) |> ApiJson.encode()

  @doc """
  Everything its events have made of the state, up to `server_cursor` (who is connected too): kept with a running
  session's live snapshot as the baseline the events after it are replayed onto.
  """
  @spec kept_json(SessionState.t()) :: String.t()
  def kept_json(%SessionState{} = s), do: s |> fields(true) |> ApiJson.encode()

  defp fields(s, all) do
    players = SessionState.players(s)

    history = %{
      "eventSeq" => s.event_seq,
      "events" => s |> SessionState.events() |> Enum.map(&ViewJson.feed_event/1),
      "lastActivity" => by_slot(players, & &1.last_activity),
      "sessions" => by_slot(players, &sessions_of/1),
      "firstCheckAt" => by_slot(players, & &1.first_check_at),
      "goalAt" => by_slot(players, & &1.goal_at),
      "savedAt" => SessionState.now(s),
      "serverCursor" => s.server_cursor,
      "lastCheckAt" => %{},
      "releasedAt" => %{},
      "deaths" => %{},
      "trapLinks" => %{},
      "totalDeaths" => 0,
      "totalTrapLinks" => 0,
      "unlockedByServer" => [],
      "handoutsSent" => [],
      "handoutsShown" => [],
      "slotHints" => [],
      "packItems" => %{},
      "availableBy" => %{},
      "cheatSends" => %{}
    }

    history = if s.seed_name, do: Map.put(history, "seedName", s.seed_name), else: history
    if all, do: Map.merge(history, all_fields(s, players)), else: history
  end

  defp all_fields(s, players) do
    %{
      "online" => by_slot(players, &positive(&1.online)),
      "lastCheckAt" => by_slot(players, & &1.last_check_at),
      "releasedAt" => by_slot(players, & &1.released_at),
      "deaths" => by_slot(players, &positive(&1.deaths)),
      "trapLinks" => by_slot(players, &positive(&1.trap_links)),
      "totalDeaths" => s.deaths,
      "totalTrapLinks" => s.trap_links,
      "unlockedByServer" => IdSet.to_list(s.unlocked_by_server),
      "handoutsSent" => IdSet.to_list(s.handouts_sent),
      "handoutsShown" => IdSet.to_list(s.handouts_shown),
      "slotHints" => s |> SessionState.slot_hints() |> Enum.map(&Lines.slot_hint_fields/1),
      "packItems" => s |> Logic.last_pack_items() |> string_keys(&PopTrackerReport.fields/1),
      "availableBy" => by_slot(players, &(&1.available_by && ViewJson.available_by_name(&1.available_by))),
      "cheatSends" => string_keys(s.cheat_sends, &IdSet.to_list/1)
    }
  end

  defp sessions_of(%Player{sessions: []}), do: nil
  defp sessions_of(%Player{sessions: sessions}), do: Enum.map(sessions, &ViewJson.connection_session/1)

  defp positive(n) when n > 0, do: n
  defp positive(_n), do: nil

  # Each player's value by its slot (as text: a JSON object's keys), where it has one
  defp by_slot(players, value) do
    players
    |> Enum.map(&{Integer.to_string(&1.slot), value.(&1)})
    |> Enum.reject(fn {_slot, v} -> is_nil(v) end)
    |> Map.new()
  end

  defp string_keys(map, value), do: Map.new(map, fn {k, v} -> {Integer.to_string(k), value.(v)} end)

  @doc """
  Reads the baseline (`history_json/1`, `kept_json/1`); it is only applied by `apply_saved/1`, once the seed is known
  to match. One that can't be read is none.
  """
  @spec load_saved(SessionState.t(), String.t() | nil) :: SessionState.t()
  def load_saved(%SessionState{} = s, nil), do: %{s | saved: nil}

  def load_saved(%SessionState{} = s, text) do
    case read(text) do
      {:ok, saved} -> %{s | saved: saved}
      {:error, _why} -> %{s | saved: nil}
    end
  end

  @doc "A baseline from its JSON, as Kotlin reads its `SavedState`."
  @spec read(String.t()) :: {:ok, saved()} | {:error, String.t()}
  def read(text) do
    with {:ok, o} <- ApiJson.decode_object(text),
         {:ok, seed} <- ApiJson.optional_string(o, "seedName"),
         :ok <- required(o, ["seedName", "eventSeq", "events", "lastActivity"]),
         {:ok, event_seq} <- ApiJson.integer(o, "eventSeq", :required, 64),
         {:ok, events} <- ApiJson.list(o, "events", :required, &ViewJson.read_feed_event/1),
         {:ok, maps} <- slot_maps(o),
         {:ok, sessions} <- by_slot_of(o, "sessions", &sessions/1),
         {:ok, saved_at} <- ApiJson.optional_integer(o, "savedAt", 64),
         {:ok, cursor} <- ApiJson.integer(o, "serverCursor", 0, 64),
         {:ok, online} <- optional_by_slot(o, "online"),
         {:ok, totals} <- totals(o),
         {:ok, sets} <- sets(o),
         {:ok, slot_hints} <- ApiJson.list(o, "slotHints", [], &Lines.slot_hint/1),
         {:ok, pack_items} <- by_slot_of(o, "packItems", &PopTrackerReport.from_object/1),
         {:ok, available_by} <- by_slot_of(o, "availableBy", &available_by/1),
         {:ok, cheat_sends} <- by_slot_of(o, "cheatSends", &longs/1) do
      saved = %{seed_name: seed, event_seq: event_seq, events: events, sessions: sessions, saved_at: saved_at}
      more = %{server_cursor: cursor, online: online, slot_hints: slot_hints, pack_items: pack_items}
      last = %{available_by: available_by, cheat_sends: cheat_sends}
      {:ok, saved |> Map.merge(maps) |> Map.merge(more) |> Map.merge(totals) |> Map.merge(sets) |> Map.merge(last)}
    end
  end

  # Kotlin's `SavedState` has no defaults for these (`seedName` may be `null`, not missing)
  defp required(o, keys) do
    case Enum.find(keys, &(not Map.has_key?(o, &1))) do
      nil -> :ok
      key -> {:error, "#{key}: missing"}
    end
  end

  @times [
    {:last_activity, "lastActivity"},
    {:first_check_at, "firstCheckAt"},
    {:goal_at, "goalAt"},
    {:last_check_at, "lastCheckAt"},
    {:released_at, "releasedAt"},
    {:deaths, "deaths"},
    {:trap_links, "trapLinks"}
  ]

  defp slot_maps(o) do
    Enum.reduce_while(@times, {:ok, %{}}, fn {field, key}, {:ok, acc} ->
      case by_slot_of(o, key, &long/1) do
        {:ok, map} -> {:cont, {:ok, Map.put(acc, field, map)}}
        error -> {:halt, error}
      end
    end)
  end

  defp totals(o) do
    with {:ok, deaths} <- ApiJson.integer(o, "totalDeaths", 0),
         {:ok, trap_links} <- ApiJson.integer(o, "totalTrapLinks", 0) do
      {:ok, %{total_deaths: deaths, total_trap_links: trap_links}}
    end
  end

  defp sets(o) do
    with {:ok, unlocked} <- ApiJson.list(o, "unlockedByServer", [], &ApiJson.string_value/1),
         {:ok, sent} <- ApiJson.list(o, "handoutsSent", [], &long/1),
         {:ok, shown} <- ApiJson.list(o, "handoutsShown", [], &long/1) do
      {:ok, %{unlocked_by_server: unlocked, handouts_sent: sent, handouts_shown: shown}}
    end
  end

  defp sessions(value) do
    ApiJson.list(%{"sessions" => value}, "sessions", :required, &ViewJson.read_connection_session/1)
  end

  defp longs(value), do: ApiJson.list(%{"set" => value}, "set", :required, &long/1)

  defp long(value) when is_integer(value), do: {:ok, value}
  defp long(_value), do: {:error, "not a number"}

  defp available_by(value) do
    case ViewJson.available_by(value) do
      {:ok, by} -> {:ok, by}
      :error -> {:error, "not a logic's name"}
    end
  end

  defp optional_by_slot(o, key) do
    if Map.get(o, key) == nil, do: {:ok, nil}, else: by_slot_of(o, key, &long/1)
  end

  # A `Map<Int, ...>` as kotlinx.serialization writes it: its keys as text
  defp by_slot_of(o, key, item) do
    with {:ok, map} <- ApiJson.map(o, key, %{}, item) do
      Enum.reduce_while(map, {:ok, %{}}, fn {slot, value}, {:ok, acc} -> slot_entry(acc, key, slot, value) end)
    end
  end

  defp slot_entry(acc, key, slot, value) do
    case Integer.parse(slot) do
      {number, ""} -> {:cont, {:ok, Map.put(acc, number, value)}}
      _other -> {:halt, {:error, "#{key}: not a slot"}}
    end
  end

  @doc """
  The baseline read (`load_saved/2`) onto the state, once the seed is known (no `room.json`, no connection yet: it
  stays for when it is) and only for the same seed: its feed before the events heard since, its times, counts and
  connection sessions (still connected when kept: the events after it say when they left; else cut by the restart).
  """
  @spec apply_saved(SessionState.t()) :: SessionState.t()
  def apply_saved(%SessionState{saved: nil} = s), do: s
  def apply_saved(%SessionState{seed_name: nil} = s), do: s

  def apply_saved(%SessionState{saved: %{seed_name: seed}, seed_name: known} = s) when seed != known,
    do: %{s | saved: nil}

  def apply_saved(%SessionState{saved: data} = s) do
    %{s | saved: nil}
    |> feed_before(data)
    |> each_slot(data.last_activity, &later_activity/2)
    |> each_slot(data.sessions, &saved_sessions(&1, &2, data))
    |> each_slot(data.first_check_at, &%{&1 | first_check_at: min(&2, &1.first_check_at || &2)})
    |> each_slot(data.goal_at, &%{&1 | goal_at: min(&2, &1.goal_at || &2)})
    |> each_slot(data.last_check_at, &%{&1 | last_check_at: max(&2, &1.last_check_at || &2)})
    |> each_slot(data.released_at, &%{&1 | released_at: min(&2, &1.released_at || &2)})
    |> each_slot(data.deaths, &%{&1 | deaths: &1.deaths + &2})
    |> each_slot(data.trap_links, &%{&1 | trap_links: &1.trap_links + &2})
    |> counts(data)
    |> slot_hints_before(data.slot_hints)
    |> each_slot(data.pack_items, &%{&1 | pack_items: &1.pack_items || &2})
    |> each_slot(data.available_by, &%{&1 | available_by: &1.available_by || &2})
    |> released_by_feed(data.events)
    |> SessionState.touch()
  end

  # Events that arrived before the baseline was restored come after it
  defp feed_before(s, data) do
    current = s |> SessionState.events() |> Enum.map(&%{&1 | id: &1.id + data.event_seq})
    events = (data.events ++ current) |> Enum.take(-SessionState.max_events()) |> Enum.reverse()
    cursor = max(s.server_cursor, data.server_cursor)
    %{s | events: events, event_seq: s.event_seq + data.event_seq, server_cursor: cursor}
  end

  defp each_slot(s, by_slot, fun) do
    Enum.reduce(by_slot, s, fn {slot, value}, s -> SessionState.update_player(s, slot, &fun.(&1, value)) end)
  end

  defp later_activity(p, ts) do
    if p.last_activity == nil or ts > p.last_activity, do: %{p | last_activity: ts}, else: p
  end

  # Still connected when it was kept (a state kept while running): the events after it say when they left; else the
  # sessions still open at the last save were cut by the restart
  defp saved_sessions(p, saved, data) do
    online = still_online(p, saved, data)
    last = length(saved) - 1

    closed =
      saved
      |> Enum.with_index()
      |> Enum.map(fn {session, i} -> close(session, online != nil and i == last, data.saved_at) end)

    p = %{p | sessions: Enum.take(closed ++ p.sessions, -Model.max_sessions())}
    if online, do: %{p | online: online}, else: p
  end

  defp still_online(p, saved, data) do
    online = data.online && Map.get(data.online, p.slot)
    last = List.last(saved)

    if online != nil and online > 0 and p.sessions == [] and p.online == 0 and (last == nil or last.stop == nil),
      do: online
  end

  defp close(%ConnectionSession{stop: nil} = session, false, saved_at),
    do: %{session | stop: saved_at || session.start, cut: true}

  defp close(session, _open, _saved_at), do: session

  defp counts(s, data) do
    cheat_sends =
      Enum.reduce(data.cheat_sends, s.cheat_sends, fn {slot, locations}, sends ->
        Map.update(sends, slot, IdSet.new(locations), &IdSet.union(&1, locations))
      end)

    %{
      s
      | deaths: s.deaths + data.total_deaths,
        trap_links: s.trap_links + data.total_trap_links,
        unlocked_by_server: IdSet.union(s.unlocked_by_server, data.unlocked_by_server),
        handouts_sent: IdSet.union(s.handouts_sent, data.handouts_sent),
        handouts_shown: IdSet.union(s.handouts_shown, data.handouts_shown),
        cheat_sends: cheat_sends
    }
  end

  # Before the ones heard since, in their order
  defp slot_hints_before(s, saved) do
    since = SessionState.slot_hints(s)
    {hints, order} = Enum.reduce(saved, {%{}, s.order}, &keep_hint(&2, &1, true))
    {hints, order} = Enum.reduce(since, {hints, order}, &keep_hint(&2, &1, false))
    %{s | slot_hints: hints, order: order}
  end

  defp keep_hint({hints, order}, hint, replace) do
    key = {hint.finder, hint.location}

    if replace or not Map.has_key?(hints, key),
      do: SessionState.keep(hints, key, hint, order),
      else: {hints, order}
  end

  # The history file had no release times: its feed has them (its last 500 events)
  defp released_by_feed(s, events) do
    for %{type: :release, slot: slot} = e <- events, slot != nil, reduce: s do
      s -> SessionState.update_player(s, slot, &%{&1 | released_at: min(e.ts, &1.released_at || e.ts)})
    end
  end
end
