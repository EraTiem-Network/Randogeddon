defmodule Randogeddon.Tracker.Sessions.LiveViews do
  @moduledoc """
  What a live session shows: its summary, built at most once per change and kept in the live sessions' summaries table
  with its three JSON texts (with the logic's reasons, without them, a share link's), frozen at its finish (its
  archive); a slot's details; its feed's events; its checked locations, World Keys and locked slots; whether a viewer
  may choose which logic counts a slot's available checks.

  A running session's summary is its tracker's state (`Randogeddon.Tracker.State.Output`) with the session's own
  fields (its ID, the logic, the game server's sleep, the spoiler log, the times, the release mode); while its tracker
  hasn't been connected since its start, the dashboard kept of it, with who is online now. Without a tracker (a
  finished session without an archive) an empty state's.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.LogicProgress
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Live.TrackerService
  alias Randogeddon.Tracker.Sessions.Archives
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.Ranges
  alias Randogeddon.Tracker.Sessions.SummaryJson
  alias Randogeddon.Tracker.State.IdSet
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.Output
  alias Randogeddon.Tracker.State.Player
  alias Randogeddon.Tracker.State.Queries
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.ViewJson

  @no_status %{last_error: nil, last_error_refused: false, connected_once: false}

  @typedoc "A session's summary as it is served: the object, and its JSON with and without the logic's reasons, public."
  @type shown :: %{summary: SummaryJson.object(), json: String.t(), blanked: String.t(), public: String.t()}

  @doc "The summaries' table of the live sessions `sessions`."
  @spec table(atom()) :: atom()
  def table(sessions), do: Module.concat(sessions, Summaries)

  @doc "Its summary, as it is served (built anew only after a change)."
  @spec shown(atom(), LiveSession.t()) :: shown()
  def shown(sessions, %LiveSession{id: id} = live) do
    key = key(sessions, live)

    case lookup(sessions, id) do
      {^key, shown} -> shown
      _other -> remember(sessions, id, key, made(sessions, live))
    end
  end

  @doc "The summary for one of its viewers: `reasons`, with why a slot's logic doesn't fit."
  @spec json(atom(), LiveSession.t(), boolean()) :: String.t()
  def json(sessions, live, true), do: shown(sessions, live).json
  def json(sessions, live, false), do: shown(sessions, live).blanked

  @doc "The summary for its share link (`SummaryJson.public/1`)."
  @spec public_json(atom(), LiveSession.t()) :: String.t()
  def public_json(sessions, live), do: shown(sessions, live).public

  @doc "Its summary is built anew at the next question (it went, or it was deleted)."
  @spec forget(atom(), String.t()) :: :ok
  def forget(sessions, id) do
    _ = :ets.delete(table(sessions), id)
    :ok
  rescue
    ArgumentError -> :ok
  end

  defp lookup(sessions, id) do
    case :ets.lookup(table(sessions), id) do
      [{^id, key, shown}] -> {key, shown}
      [] -> nil
    end
  rescue
    ArgumentError -> nil
  end

  defp remember(sessions, id, key, summary) do
    shown = shown_of(summary)
    :ok = insert(table(sessions), {id, key, shown})
    shown
  end

  defp insert(table, entry) do
    _ = :ets.insert(table, entry)
    :ok
  rescue
    # No summaries' table (the live sessions stopped): built again next time
    ArgumentError -> :ok
  end

  defp shown_of(summary) do
    %{
      summary: summary,
      json: ApiJson.encode(summary),
      blanked: ApiJson.encode(SummaryJson.without_logic_reasons(summary)),
      public: ApiJson.encode(SummaryJson.public(summary))
    }
  end

  # A finished session's archive is what it shows; else its version
  defp key(sessions, live) do
    if archive(sessions, live),
      do: {:archived, live.finish.finished_at, live.setup && {live.setup.deleted, live.setup.avatars}},
      else: {:live, version(sessions, live)}
  end

  defp archive(sessions, live) do
    if LiveSession.finished?(live), do: Archives.read(LiveSessions.settings(sessions).archives, live.id)
  end

  defp made(sessions, live) do
    summary =
      case archive(sessions, live) do
        nil -> build(sessions, live)
        archived -> Map.put(archived["summary"], "sessionId", live.id)
      end

    SummaryJson.with_accounts(summary, live.setup)
  end

  @doc """
  What changes with its summary: its state's version, its people (with their avatars) and options, its time's count, its
  finishing, a Session-Manager kept out, its game server's sleep, its spoiler log and its logic.
  """
  @spec version(atom(), LiveSession.t()) :: term()
  def version(sessions, %LiveSession{} = live) do
    own = {
      LiveSession.people(live),
      live.time,
      LiveSession.options(live),
      live.finish,
      live.setup && {live.setup.deleted, live.setup.avatars},
      LiveSession.manager_unavailable?(live),
      LiveSession.asleep?(live),
      LiveSession.spoiler_completing?(live),
      LiveSession.playthrough_ready?(live),
      LiveSession.logic(live)
    }

    {read(sessions, live.id, & &1.version), :erlang.phash2(own)}
  end

  @doc """
  The live summary, built now: the tracker's state's, or the dashboard kept while the tracker hasn't been connected
  since its start; the available checks not counted since then from the kept one.
  """
  @spec build(atom(), LiveSession.t()) :: SummaryJson.object()
  def build(sessions, %LiveSession{} = live) do
    options = LiveSession.options(live)
    asleep = LiveSession.asleep?(live)
    status = status(sessions, live.id)
    error = if asleep, do: nil, else: status.last_error

    summary_options = [
      title: LiveSessions.settings(sessions).title,
      error: error,
      people: LiveSession.people(live),
      point_hints: options.point_hints,
      auto_hints: options.auto_hints,
      hint_picks: options.hint_picks,
      release_mode: options.release_mode
    ]

    {summary, presence, connected} =
      read(sessions, live.id, &{Output.summary(&1, summary_options), presence(&1), &1.connected})

    own =
      Map.merge(LiveSession.summary_fields(live), %{
        "logic" => logic_fields(LiveSession.logic(live)),
        "errorRefused" => error != nil and status.last_error_refused,
        # As the gateway said at its last look; connected again: awake (it woke for a player since)
        "serverAsleep" => asleep and not connected
      })

    kept = LiveSessions.kept(sessions, live.id)

    shown =
      summary
      |> ViewJson.summary()
      |> shown_kept(kept, status, presence)
      |> SummaryJson.with_kept_available(kept)

    Enum.reduce(own, shown, fn {key, value}, acc -> SummaryJson.put(acc, key, value) end)
  end

  defp shown_kept(summary, %{"summary" => kept}, %{connected_once: false}, presence),
    do: SummaryJson.with_presence(kept, summary, presence)

  defp shown_kept(summary, _kept, _status, _presence), do: summary

  defp presence(s) do
    Map.new(SessionState.players(s), fn player ->
      {player.slot, {player.online, start_of(Player.open_session(player))}}
    end)
  end

  defp start_of(nil), do: nil
  defp start_of(session), do: session.start

  defp logic_fields(%LogicProgress{} = logic), do: LogicProgress.fields(logic)
  defp logic_fields(_none), do: nil

  @doc """
  The details of its slot `slot` as JSON: a finished session's from its archive, a running one's from the dashboard kept
  while its tracker hasn't been connected since its start, else its tracker's; `nil`: no such slot.
  """
  @spec detail(atom(), LiveSession.t(), integer()) :: SummaryJson.object() | nil
  def detail(sessions, %LiveSession{} = live, slot) do
    shown =
      if LiveSession.finished?(live), do: archive(sessions, live), else: shown_kept_archive(sessions, live)

    case shown do
      %{"details" => details} -> Enum.find(details, &(&1["slot"] == slot))
      nil -> live_detail(sessions, live.id, slot)
    end
  end

  defp live_detail(sessions, id, slot) do
    case read(sessions, id, &Output.player_detail(&1, slot)) do
      nil -> nil
      detail -> detail |> ViewJson.player_detail() |> SummaryJson.with_kept_detail(LiveSessions.kept(sessions, id))
    end
  end

  @doc """
  Each world's checked locations, by its name: the tracker's; a finished session's (or a kept dashboard's) the locations
  its archive has items of.
  """
  @spec checked(atom(), LiveSession.t()) :: %{optional(String.t()) => IdSet.t()}
  def checked(sessions, %LiveSession{} = live) do
    case archive(sessions, live) || shown_kept_archive(sessions, live) do
      %{"details" => details} ->
        for detail <- details, into: %{} do
          {world_name(detail["name"]), IdSet.new(Enum.map(detail["sentItems"] || [], & &1["location"]))}
        end

      nil ->
        sessions
        |> read(live.id, &Queries.checked_locations/1)
        |> Map.new(fn {world, names} -> {world, IdSet.new(names)} end)
    end
  end

  @doc "The worlds each World Key opens, by the key's name (an archive has one key a world: the one found)."
  @spec keys(atom(), LiveSession.t()) :: %{optional(String.t()) => [String.t()]}
  def keys(sessions, %LiveSession{} = live) do
    case archive(sessions, live) || shown_kept_archive(sessions, live) do
      %{"summary" => summary} ->
        for(%{"lock" => %{"key" => key}, "name" => name} <- summary["players"] || [], do: {key, world_name(name)})
        |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))

      nil ->
        read(sessions, live.id, &Map.new(&1.locks))
    end
  end

  # An archive has a world as the feed shows it: with an alias `Alias (Name)`
  defp world_name(shown) do
    case Regex.run(~r/ \(([^()]+)\)$/, shown) do
      [_all, name] -> name
      nil -> shown
    end
  end

  @typedoc "What the feed is filtered by (`Ranges.feed/4`)."
  @type feed_filter :: %{slots: [integer()] | nil, kind: String.t(), query: String.t()}

  @doc """
  A range of its feed's lines, newest first, those `filter` takes: how many there are, where the range starts (`from`,
  kept within them), the lines. Those the database has (`FeedLines`: all from the session's start) after the ones not
  written there yet; without any there those of `events/2`.
  """
  @spec feed(atom(), LiveSession.t(), feed_filter(), integer() | nil, integer() | nil) ::
          {non_neg_integer(), non_neg_integer(), [SummaryJson.object()]}
  def feed(sessions, %LiveSession{id: id} = live, filter, from, count) do
    events = events(sessions, live)
    lines = LiveSessions.settings(sessions).lines
    last = if lines, do: lines.last(id)
    newer = if last, do: Enum.filter(events, &(&1["id"] > last)), else: events
    newer = Ranges.feed(newer, filter.slots, filter.kind, filter.query)

    {types, progression} = Ranges.kind(filter.kind)
    kept = %{slots: filter.slots, types: types, progression: progression, query: filter.query}
    memory = length(newer)
    total = memory + if(last, do: lines.count(id, last, kept), else: 0)
    {start, wanted} = Ranges.window(total, from, count)
    rows = Enum.slice(newer, start, wanted)
    left = min(wanted, total - start) - length(rows)
    older = if left > 0, do: lines.page(id, last, kept, max(start - memory, 0), left), else: []
    {total, start, rows ++ Enum.map(older, &JSON.decode!/1)}
  end

  @doc """
  Every event its feed has in memory as JSON, oldest first: a finished session's from its archive, a running one's from
  the dashboard kept while its tracker hasn't been connected since its start, else its tracker's.
  """
  @spec events(atom(), LiveSession.t()) :: [SummaryJson.object()]
  def events(sessions, %LiveSession{} = live) do
    case archive(sessions, live) || shown_kept_archive(sessions, live) do
      %{"summary" => summary} -> Map.get(summary, "events", [])
      nil -> sessions |> read(live.id, &Output.feed_events/1) |> Enum.map(&ViewJson.feed_event/1)
    end
  end

  @doc "Its slots still locked (their key isn't found yet), by name, as its summary has them."
  @spec locked_slots(atom(), LiveSession.t()) :: [String.t()]
  def locked_slots(sessions, %LiveSession{} = live) do
    players = Map.get(shown(sessions, live).summary, "players", [])
    for %{"lock" => %{"unlocked" => false}, "name" => name} <- players, do: name
  end

  @doc "The dashboard kept of it while its tracker hasn't been connected since its start; `nil`: the live state."
  @spec shown_kept_archive(atom(), LiveSession.t()) :: SummaryJson.object() | nil
  def shown_kept_archive(sessions, %LiveSession{} = live) do
    kept = LiveSessions.kept(sessions, live.id)
    if kept != nil and not status(sessions, live.id).connected_once, do: kept
  end

  @doc """
  Whether `user` may change which logic counts the available checks of the slot of `detail`: a slot with both counts, in
  a running session shown live, that they choose for.
  """
  @spec may_change_available_by?(atom(), LiveSession.t(), User.t(), SummaryJson.object()) :: boolean()
  def may_change_available_by?(sessions, live, %User{} = user, detail) do
    with true <- detail["availableBy"] != nil,
         false <- LiveSession.finished?(live),
         nil <- shown_kept_archive(sessions, live),
         name when is_binary(name) <- read(sessions, live.id, &Logic.slot_name(&1, detail["slot"])) do
      LiveSession.chooses_available_by?(live, user, name)
    else
      _no -> false
    end
  end

  @doc """
  What `fun` makes of session `id`'s state: its tracker's; an empty state's while none runs (or it just stopped).
  """
  @spec read(atom(), String.t(), (SessionState.t() -> result)) :: result when result: term()
  def read(sessions, id, fun) do
    case LiveSessions.settings(sessions).trackers.whereis(id) do
      nil -> fun.(SessionState.new())
      pid -> read_tracker(pid, fun)
    end
  end

  defp read_tracker(pid, fun) do
    TrackerService.read(pid, fun)
  catch
    :exit, _gone -> fun.(SessionState.new())
  end

  @doc "Why session `id`'s tracker isn't connected, and whether it ever was (none running: never)."
  @spec status(atom(), String.t()) :: TrackerService.status()
  def status(sessions, id) do
    case LiveSessions.settings(sessions).trackers.whereis(id) do
      nil -> @no_status
      pid -> tracker_status(pid)
    end
  end

  defp tracker_status(pid) do
    TrackerService.status(pid)
  catch
    :exit, _gone -> @no_status
  end
end
