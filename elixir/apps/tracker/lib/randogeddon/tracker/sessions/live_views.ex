defmodule Randogeddon.Tracker.Sessions.LiveViews do
  @moduledoc """
  What a live session shows (LiveSessions.kt's `LiveSession`: `build`, `summary`, `json`, `publicJson`, `version`;
  RangeRoutes.kt's `detailOf` and `feedEvents`): its summary, built at most once per change and kept in the live
  sessions' summaries table with its three JSON texts (with the logic's reasons, without them, a share link's), frozen
  at its finish (its archive); a slot's details; its feed's events; its locked slots; whether a viewer may choose which
  logic counts a slot's available checks.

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
  alias Randogeddon.Tracker.Sessions.SummaryJson
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.Output
  alias Randogeddon.Tracker.State.Player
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
      do: {:archived, live.finish.finished_at, live.setup && live.setup.deleted},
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
  What changes with its summary: its state's version, its people and options, its time's count, its finishing, a
  Session-Manager kept out, its game server's sleep, its spoiler log and its logic (LiveSessions.kt's `version`).
  """
  @spec version(atom(), LiveSession.t()) :: term()
  def version(sessions, %LiveSession{} = live) do
    own = {
      LiveSession.people(live),
      live.time,
      LiveSession.options(live),
      live.finish,
      live.setup && live.setup.deleted,
      LiveSession.manager_unavailable?(live),
      LiveSession.asleep?(live),
      LiveSession.spoiler_completing?(live),
      LiveSession.playthrough_ready?(live),
      LiveSession.logic(live)
    }

    {read(sessions, live.id, & &1.version), :erlang.phash2(own)}
  end

  @doc """
  The live summary, built now (LiveSessions.kt's `build`): the tracker's state's, or the dashboard kept while the
  tracker hasn't been connected since its start; the available checks not counted since then from the kept one.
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
      auto_hints: options.auto_hints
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
  The details of its slot `slot` as JSON (RangeRoutes.kt's `detailOf`): a finished session's from its archive, a
  running one's from the dashboard kept while its tracker hasn't been connected since its start, else its tracker's;
  `nil`: no such slot.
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
      detail -> ViewJson.player_detail(detail)
    end
  end

  @doc """
  Every event its feed keeps as JSON, oldest first (RangeRoutes.kt's `feedEvents`): a finished session's from its
  archive, a running one's from the dashboard kept while its tracker hasn't been connected since its start, else its
  tracker's.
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
  Whether `user` may change which logic counts the available checks of the slot of `detail` (AvailableByRoutes.kt's
  `mayChangeAvailableBy`): a slot with both counts, in a running session shown live, that they choose for.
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
