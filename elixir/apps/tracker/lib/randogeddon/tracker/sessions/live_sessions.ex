defmodule Randogeddon.Tracker.Sessions.LiveSessions do
  @moduledoc """
  Every session, as the database knows them, with their game servers as the gateway reports them (LiveSessions.kt):
  read every 10 s, and right away after something changed (`refresh/1`). A session is one the gateway has the files
  of, or a finished one with its archive (`Randogeddon.Tracker.Sessions.Archives`); without an answer from the
  gateway the sessions stay as they were. The sessions that aren't finished get a tracker of their own
  (`Randogeddon.Tracker.Live.TrackerService` under `Randogeddon.Tracker.Live.Trackers`); a finished one's stops.

  Each session (`Randogeddon.Tracker.Sessions.LiveSession`) is in a public table: the routes and the login read it
  without asking the process (`get/2`, `all/1`); what is shown of it is `Randogeddon.Tracker.Sessions.LiveViews`'.
  The process itself refreshes them and runs their background rounds, each in a process of its own so that it stays
  free for a refresh (`Randogeddon.Tracker.Sessions.LiveRounds`): every 3 s their logic is asked about what changed
  and the Lockageddon keys due are handed out; about every 3 s (at least 0.5 s apart) the pack's own logic of every
  slot with a tracker pack in use is asked, a minute's pause after the gateway said it has no PopTracker; every 15 s
  each dashboard is kept when its connection ended, or every 5 min while something changed. At a stop every
  dashboard is kept first (10 s at most for all). A session that finishes or goes ends its full Blocked lookup
  (`Randogeddon.Tracker.Sessions.FullBlocked`).

  Its options: `name` (the process's and its table's; `__MODULE__` by default), `config` (`Randogeddon.Tracker.Config`:
  the title, the data and state directories, the gateway's host), `game_server` (the gateway's client), `archives`
  (the archives' process), `trackers` (a module like `Trackers`: `start_tracker/1`, `whereis/1`, `stop_tracker/1`),
  `tracker_options` (added to each tracker's: its `events`, `snapshots`; a test's waits), `stores` (a map of the
  reads of every session, their times, setups and finish states: `records`, `times`, `setups`, `finishes`, functions
  without arguments, the database's by default), `snapshots` (a module like `SessionSnapshots`: `of/1`,
  `save_live/5`; `nil`: nothing kept), `files` and `pack_logics` (the processes that keep the tracker packs' files,
  `SharedFiles`, and ask the gateway's PopTrackers, `PackLogics`; by their names by default), and the rounds' pauses in
  ms (`refresh_ms`, `logic_ms`, `pack_ms`, `keep_ms`; 0: that round doesn't run, a test's).
  """

  use GenServer, shutdown: 11_000

  require Logger

  alias Randogeddon.Core.SessionIds
  alias Randogeddon.Core.Stores.SessionFinish
  alias Randogeddon.Core.Stores.Sessions
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.SessionTime
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Live.Trackers
  alias Randogeddon.Tracker.Live.TrackerService
  alias Randogeddon.Tracker.Sessions.Archives
  alias Randogeddon.Tracker.Sessions.Dashboards
  alias Randogeddon.Tracker.Sessions.Directory
  alias Randogeddon.Tracker.Sessions.FullBlocked
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.KnownSession
  alias Randogeddon.Tracker.Sessions.LiveRounds
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.PackFiles
  alias Randogeddon.Tracker.Sessions.PackLogics
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Sessions.SharedFiles
  alias Randogeddon.Tracker.Sessions.SummaryJson

  @config_key :"$config"
  @on_gateway_key :"$on_gateway"

  @typedoc "What the shown parts ask of the live sessions (kept in their table)."
  @type settings :: %{
          title: String.t(),
          trackers: module(),
          archives: atom(),
          gateway_host: String.t(),
          snapshots: module() | nil
        }

  @doc "Starts the live sessions (see the options above)."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    name = Keyword.get(opts, :name, __MODULE__)
    # Between its rounds it gives back the memory a round took
    GenServer.start_link(__MODULE__, Keyword.put(opts, :name, name), name: name, hibernate_after: 1_000)
  end

  @doc "Session `id`; `nil`: none."
  @spec get(atom(), String.t()) :: LiveSession.t() | nil
  def get(sessions \\ __MODULE__, id) do
    case :ets.lookup(sessions, id) do
      [{^id, %LiveSession{} = live}] -> live
      _none -> nil
    end
  rescue
    ArgumentError -> nil
  end

  @doc """
  What was kept of session `id`'s dashboard for while its tracker isn't connected (an archive's form); `nil`: nothing.
  It is big and read without a copy (`Randogeddon.Tracker.Sessions.Dashboards`).
  """
  @spec kept(atom(), String.t()) :: SummaryJson.object() | nil
  def kept(sessions \\ __MODULE__, id), do: Dashboards.get(sessions, id)

  @doc "Every session, the newest first."
  @spec all(atom()) :: [LiveSession.t()]
  def all(sessions \\ __MODULE__) do
    sessions
    |> :ets.select([{{:"$1", :"$2"}, [{:is_binary, :"$1"}], [:"$2"]}])
    |> Enum.sort_by(&LiveSession.epoch_ms(&1.record.created_at), :desc)
  rescue
    ArgumentError -> []
  end

  @doc "Session `id`; a `SessionProblemError` (404, `NO_SESSION`) if there is none (Kotlin's `require`)."
  @spec require!(atom(), String.t() | nil) :: LiveSession.t()
  def require!(sessions \\ __MODULE__, id) do
    case is_binary(id) and SessionIds.valid?(id) and get(sessions, id) do
      %LiveSession{} = live -> live
      _none -> SessionProblemError.no_session!(id)
    end
  end

  @doc """
  The IDs of the sessions the gateway had files of the last time it answered (also those this tracker doesn't follow).
  """
  @spec on_gateway(atom()) :: [String.t()]
  def on_gateway(sessions \\ __MODULE__) do
    case :ets.lookup(sessions, @on_gateway_key) do
      [{_key, ids}] -> ids
      [] -> []
    end
  rescue
    ArgumentError -> []
  end

  @doc "Where the gateway writes session `id`'s room.json, in the data directory of `config`."
  @spec room_json(Config.t(), String.t()) :: Path.t()
  def room_json(%Config{data_dir: data_dir}, id), do: Path.join([data_dir, "sessions", id, "room.json"])

  @doc "What the shown parts ask of them (the title, the trackers, the archives, the gateway's host)."
  @spec settings(atom()) :: settings()
  def settings(sessions \\ __MODULE__), do: :ets.lookup_element(sessions, @config_key, 2)

  @doc """
  The sessions are read again now (the admin panel or a session's people changed); as LiveSessions.kt's `refresh`,
  with the gateway's listing (it can take the gateway's time).
  """
  @spec refresh(atom()) :: :ok
  def refresh(sessions \\ __MODULE__), do: GenServer.call(sessions, :refresh, 60_000)

  @doc "The sessions as the login and the people's routes ask them (`Directory`), backed by these."
  @spec directory(atom()) :: Directory.t()
  def directory(sessions \\ __MODULE__) do
    %Directory{
      get: fn id -> known(get(sessions, id)) end,
      all: fn -> Enum.map(all(sessions), &LiveSession.known/1) end,
      refresh: fn -> refresh(sessions) end
    }
  end

  defp known(nil), do: nil
  defp known(%LiveSession{} = live), do: LiveSession.known(live)

  @doc "Where session `id`'s tracker reaches its game server (`TrackerService.server_url/2`); `nil`: none runs."
  @spec server_url(atom(), String.t()) :: String.t() | nil
  def server_url(sessions, id) do
    case get(sessions, id) do
      %LiveSession{} = live -> url(settings(sessions).gateway_host, LiveSession.port(live))
      nil -> nil
    end
  end

  defp url(_host, nil), do: nil
  defp url(host, port), do: TrackerService.server_url(host, port)

  @doc "The room password of session `id`'s game server's current start; `nil`: none."
  @spec room_password(atom(), String.t()) :: String.t() | nil
  def room_password(sessions, id) do
    case get(sessions, id) do
      %LiveSession{} = live -> LiveSession.room_password(live)
      nil -> nil
    end
  end

  @doc """
  `seed`'s value from a read of every session (`{:ok, seed name -> value}`): what was read (`nil`: it has none), or
  `last`, what was known before, if the read failed (`:error`).
  """
  @spec for_seed({:ok, map()} | :error, String.t(), value) :: value | nil when value: term()
  def for_seed({:ok, read}, seed, _last), do: Map.get(read, seed)
  def for_seed(:error, _seed, last), do: last

  # ------------------------------------------------------------------------------------------------- the process

  @impl GenServer
  @spec init(keyword()) :: {:ok, map(), {:continue, :watch}}
  def init(opts) do
    Process.flag(:trap_exit, true)
    name = Keyword.fetch!(opts, :name)
    %Config{} = config = Keyword.fetch!(opts, :config)
    table = :ets.new(name, [:named_table, :set, :public, read_concurrency: true])
    _summaries = :ets.new(LiveViews.table(name), [:named_table, :set, :public, read_concurrency: true])
    snapshots = Keyword.get(opts, :snapshots)

    settings = %{
      title: config.title,
      trackers: Keyword.get(opts, :trackers, Trackers),
      archives: Keyword.get(opts, :archives, Archives),
      gateway_host: config.gateway_host,
      snapshots: snapshots
    }

    true = :ets.insert(table, {@config_key, settings})

    state = %{
      name: name,
      table: table,
      settings: settings,
      config: config,
      game_server: Keyword.get_lazy(opts, :game_server, fn -> GameServerClient.of(config) end),
      tracker_options: Keyword.get(opts, :tracker_options, []),
      stores: Map.merge(default_stores(), Map.new(Keyword.get(opts, :stores, []))),
      pauses: %{
        refresh: Keyword.get(opts, :refresh_ms, 10_000),
        logic: Keyword.get(opts, :logic_ms, 3_000),
        pack: Keyword.get(opts, :pack_ms, 3_000),
        keep: Keyword.get(opts, :keep_ms, 15_000)
      },
      rounds: %{},
      logic_since: %{},
      keepers: %{},
      no_poptracker_until: 0,
      files: Keyword.get(opts, :files, SharedFiles),
      pack_logics: Keyword.get(opts, :pack_logics, PackLogics)
    }

    {:ok, state, {:continue, :watch}}
  end

  defp default_stores do
    %{
      records: &Sessions.all/0,
      times: &SessionTime.all/0,
      setups: &SessionSetup.all/0,
      finishes: &SessionFinish.all/0
    }
  end

  @impl GenServer
  @spec handle_continue(:watch, map()) :: {:noreply, map()}
  def handle_continue(:watch, state) do
    :ok = refresh_logged(state)
    _ = for kind <- [:refresh, :logic, :pack, :keep], do: schedule(state, kind, Map.fetch!(state.pauses, kind))
    {:noreply, state}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()}
  def handle_call(:refresh, _from, state), do: {:reply, refresh_logged(state), state}

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info({:round, :refresh}, state) do
    :ok = refresh_logged(state)
    schedule(state, :refresh, state.pauses.refresh)
    {:noreply, state}
  end

  def handle_info({:round, kind}, state), do: {:noreply, start_round(state, kind)}

  def handle_info({:round_done, kind, result}, state), do: {:noreply, round_done(state, kind, result)}

  def handle_info({:DOWN, ref, :process, _pid, reason}, state) do
    case Enum.find(state.rounds, fn {_kind, {round, _started}} -> round == ref end) do
      {kind, {_ref, started}} -> {:noreply, round_ended(state, kind, started, reason)}
      nil -> {:noreply, state}
    end
  end

  def handle_info(_message, state), do: {:noreply, state}

  @impl GenServer
  @spec terminate(term(), map()) :: :ok
  def terminate(_reason, state) do
    task = Task.async(fn -> LiveRounds.keep_all(state.name, all(state.name)) end)
    _ = Task.yield(task, 10_000) || Task.shutdown(task, :brutal_kill)
    :ok
  end

  # ------------------------------------------------------------------------------------------------------ rounds

  defp schedule(_state, _kind, 0), do: :ok

  defp schedule(_state, kind, pause) do
    _ = Process.send_after(self(), {:round, kind}, pause)
    :ok
  end

  # Each round in a process of its own, one of each kind at a time; it says what it changed before it ends
  defp start_round(state, kind) do
    me = self()
    work = round_work(state, kind)
    {_pid, ref} = spawn_monitor(fn -> send(me, {:round_done, kind, work.()}) end)
    %{state | rounds: Map.put(state.rounds, kind, {ref, System.monotonic_time(:millisecond)})}
  end

  defp round_work(state, :logic) do
    sessions = all(state.name)
    fn -> LiveRounds.logic_round(state.name, sessions, state.game_server, state.logic_since) end
  end

  defp round_work(state, :pack) do
    %{name: name, pack_logics: logics} = state
    sessions = all(name)
    packs = PackFiles.in_data(state.files, state.config.data_dir)
    paused = System.system_time(:millisecond) < state.no_poptracker_until
    fn -> not paused and LiveRounds.pack_round(name, sessions, logics, packs) end
  end

  defp round_work(state, :keep) do
    %{name: name, keepers: keepers} = state
    sessions = all(name)

    # The dashboards stay in the round's process, not sent on (they are big)
    fn ->
      {keepers, kept} = LiveRounds.keep_round(name, sessions, keepers)
      _ = for {id, snapshot} <- kept, get(name, id) != nil, do: :ok = Dashboards.put(name, id, snapshot)
      keepers
    end
  end

  defp round_done(state, :logic, since), do: %{state | logic_since: since}

  defp round_done(state, :pack, false), do: state

  defp round_done(state, :pack, true) do
    Logger.debug("The gateway has no PopTracker: the pack's logic is asked again in 1 min")
    %{state | no_poptracker_until: System.system_time(:millisecond) + 60_000}
  end

  defp round_done(state, :keep, keepers), do: %{state | keepers: keepers}

  defp round_ended(state, kind, started, reason) do
    _ = if reason != :normal, do: Logger.debug("A round of the live sessions (#{kind}) failed: #{inspect(reason)}")
    elapsed = System.monotonic_time(:millisecond) - started
    pause = state.pauses[kind]
    # The pack's round about every few seconds, at least half a second apart; the others a pause after each
    next = if kind == :pack and pause > 0, do: max(pause - elapsed, 500), else: pause
    schedule(state, kind, next)
    %{state | rounds: Map.delete(state.rounds, kind)}
  end

  # ----------------------------------------------------------------------------------------------------- refresh

  defp refresh_logged(state) do
    refresh_now(state)
  rescue
    problem ->
      Logger.warning("Could not read the sessions: #{Exception.message(problem)}")
      :ok
  end

  defp refresh_now(state) do
    records = state.stores.records.()
    servers = listing(state.game_server)
    _ = if servers, do: :ets.insert(state.table, {@on_gateway_key, Enum.map(servers, & &1.id)})
    ids = MapSet.new(for record <- records, followed?(state, record.id, servers), do: record.id)
    :ok = drop_gone(state, ids)
    reads = %{times: read_all(state, :times), setups: read_all(state, :setups), finishes: read_all(state, :finishes)}
    _ = for record <- records, MapSet.member?(ids, record.id), do: :ok = refresh_one(state, record, servers, reads)
    :ok
  end

  defp listing(client) do
    GameServerClient.sessions(client)
  rescue
    problem ->
      Logger.debug("The gateway's sessions couldn't be read: #{Exception.message(problem)}")
      nil
  end

  # A session the gateway has the files of, or a finished one with its archive; without the gateway's answer, the ones
  # known before
  defp followed?(state, id, nil), do: get(state.name, id) != nil

  defp followed?(state, id, servers),
    do: Enum.any?(servers, &(&1.id == id)) or Archives.read(state.settings.archives, id) != nil

  defp drop_gone(state, ids) do
    _ = for %LiveSession{id: id} <- all(state.name), not MapSet.member?(ids, id), do: drop(state, id)
    :ok
  end

  defp drop(state, id) do
    :ok = FullBlocked.cancel(id)
    :ok = state.settings.trackers.stop_tracker(id)
    true = :ets.delete(state.table, id)
    :ok = Dashboards.forget(state.name, id)
    LiveViews.forget(state.name, id)
  end

  defp read_all(state, store) do
    {:ok, Map.fetch!(state.stores, store).()}
  rescue
    problem ->
      Logger.warning("Could not read the sessions' #{store}: #{Exception.message(problem)}")
      :error
  end

  defp refresh_one(state, record, servers, reads) do
    live = get(state.name, record.id) || new_live(state, record)
    seed = record.seed_name
    archive = Archives.read(state.settings.archives, record.id)

    live = %{
      live
      | record: record,
        time: for_seed(reads.times, seed, live.time),
        setup: for_seed(reads.setups, seed, live.setup),
        finish: for_seed(reads.finishes, seed, live.finish),
        server: if(servers, do: Enum.find(servers, &(&1.id == record.id)), else: live.server),
        archived_people: if(archive, do: KnownSession.people_of_archive(archive["summary"]), else: [])
    }

    true = :ets.insert(state.table, {record.id, live})
    follow(state, live)
  end

  # A finished session's tracker stops, and its full lookup; one that runs gets its tracker (one that runs already is
  # the one)
  defp follow(state, %LiveSession{id: id} = live) do
    if LiveSession.finished?(live) do
      :ok = FullBlocked.cancel(id)
      state.settings.trackers.stop_tracker(id)
    else
      start_tracker(state, id)
    end
  end

  defp start_tracker(state, id) do
    case state.settings.trackers.start_tracker(tracker_options(state, id)) do
      {:ok, _pid} -> :ok
      {:error, reason} -> Logger.warning("Could not start #{id}'s tracker: #{inspect(reason)}")
    end
  end

  defp tracker_options(state, id) do
    name = state.name

    [
      session_id: id,
      room_json: room_json(state.config, id),
      history: Archives.history(state.config.state_dir, id),
      server_url: fn -> server_url(name, id) end,
      room_password: fn -> room_password(name, id) end
    ] ++ state.tracker_options
  end

  # A session it didn't know, with what was kept of it, read in a process of its own (it takes a multiple of its size)
  defp new_live(%{name: name, settings: %{snapshots: snapshots}}, record) do
    task = Task.async(fn -> Dashboards.put(name, record.id, stored_dashboard(snapshots, record.id)) end)
    :ok = Task.await(task, :infinity)
    %LiveSession{id: record.id, record: record}
  end

  # What was kept, for until its tracker is connected (not a finished one's archive)
  defp stored_dashboard(nil, _id), do: nil

  defp stored_dashboard(snapshots, id) do
    with %{final: false, json: json} <- snapshots.of(id),
         {:ok, archive, _items} <- SummaryJson.read_archived(json) do
      SummaryJson.without_locked_packs(archive)
    else
      _none -> nil
    end
  rescue
    _problem -> nil
  end
end
