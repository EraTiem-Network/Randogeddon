defmodule Randogeddon.Gateway.Running do
  @moduledoc """
  Everything the gateway runs once its database answers, started in this order under one supervisor (rest for one: a
  part that fails is started again with everything after it). The steps done once in between (clearing the processes'
  temp, moving the files of before, the APWorld library brought up to date, the open counts dropped, the game servers
  put to sleep) are children of their own that do their work and are gone (`:ignore`):

    1. the shared folders' helper (`Randogeddon.Gateway.SharedFolder`), the processes' temp cleared, the files of before
       moved (`Randogeddon.Gateway.SessionDirs.migrate/2`), the sessions' files brought together with the database's
       (`Randogeddon.Gateway.KeptFiles.sync/1`), the data directory given to Archipelago's user
    2. the cached settings, the counts' and the background's task supervisors, the events
       (`Randogeddon.Gateway.SessionEvents`)
    3. the APWorld library (`Randogeddon.Gateway.Apworlds`, `sync_all/1`; the releases' games listed in the
       background), then the zygotes (`Randogeddon.Gateway.Zygotes`: they import the worlds once, from there)
    4. the logic, the PopTrackers (their folders made anew), the sessions (`Randogeddon.Gateway.Sessions`), the open
       counts dropped, the ticks and sweeps (`Randogeddon.Gateway.Running.Ticker`)
    5. Minecraft, the generator, the uploaded seeds, the tracker packs (prepared again), the connections'
       limits
    6. every session's game server asleep, their `stop`s written; then the relay (`PORT`), the internal API
       (`INTERNAL_PORT`) and the PopTrackers' entry (127.0.0.1, only with PopTracker), the start logged
    7. `Randogeddon.Gateway.Running.Stopper`, the last: at a stop the first to end, while the rest still runs, the logic
       and the PopTrackers are ended, every game server saved and stopped, the last events and counts written

  Every process has its module's name; the wiring between them is here.
  """

  use Supervisor

  require Logger

  alias Randogeddon.Core.Stores.SessionFinish
  alias Randogeddon.Core.Stores.Sessions, as: SessionStore
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.SessionSetup.IdleRules
  alias Randogeddon.Core.Stores.SessionTime
  alias Randogeddon.Gateway.Apworlds
  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.Config
  alias Randogeddon.Gateway.Confine
  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.GameServer
  alias Randogeddon.Gateway.Generator
  alias Randogeddon.Gateway.KeptFiles
  alias Randogeddon.Gateway.KeptRoom
  alias Randogeddon.Gateway.Launcher
  alias Randogeddon.Gateway.Logic
  alias Randogeddon.Gateway.Minecraft
  alias Randogeddon.Gateway.MinecraftTunnel
  alias Randogeddon.Gateway.PackSprites
  alias Randogeddon.Gateway.PopTrackerEntry
  alias Randogeddon.Gateway.PopTrackers
  alias Randogeddon.Gateway.ProcessTemp
  alias Randogeddon.Gateway.ProcessUser
  alias Randogeddon.Gateway.Relay
  alias Randogeddon.Gateway.RoomJson
  alias Randogeddon.Gateway.SeedFiles
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SessionEvents
  alias Randogeddon.Gateway.Sessions
  alias Randogeddon.Gateway.Sessions.Session
  alias Randogeddon.Gateway.Settings
  alias Randogeddon.Gateway.SharedFolder
  alias Randogeddon.Gateway.SlotPasswordCache
  alias Randogeddon.Gateway.SpoilerStages
  alias Randogeddon.Gateway.Starter
  alias Randogeddon.Gateway.TrackerPacks
  alias Randogeddon.Gateway.UploadedSeeds
  alias Randogeddon.Gateway.Zygotes

  @sessions Randogeddon.Gateway.Sessions
  @events Randogeddon.Gateway.SessionEvents
  @apworlds Randogeddon.Gateway.Apworlds
  @zygotes Randogeddon.Gateway.Zygotes
  @logic Randogeddon.Gateway.Logic
  @pop_trackers Randogeddon.Gateway.PopTrackers
  @minecraft Randogeddon.Gateway.Minecraft
  @generator Randogeddon.Gateway.Generator
  @seeds Randogeddon.Gateway.UploadedSeeds
  @tracker_packs Randogeddon.Gateway.TrackerPacks
  @connections Randogeddon.Gateway.ConnectionLimits
  @counts Randogeddon.Gateway.Running.Counts
  @background Randogeddon.Gateway.Running.Background

  # How long the relay's and the PopTrackers' entry's open connections may take to close at a stop
  @connections_shutdown 5_000
  @no_release "No Archipelago release in the gateway"

  @typedoc "What the wiring needs of the settings, worked out once at the start."
  @type context :: %{
          config: Config.t(),
          version: String.t(),
          dirs: SessionDirs.t(),
          user: ProcessUser.t() | nil,
          pop_tracker_port: non_neg_integer(),
          pop_tracker_dir: Path.t(),
          homes: Path.t(),
          copies: Path.t()
        }

  @doc "Everything, for `config` and this build's `version`."
  @spec start_link({Config.t(), String.t()}) :: Supervisor.on_start()
  def start_link({%Config{} = config, version}) do
    Supervisor.start_link(__MODULE__, {config, version}, name: __MODULE__)
  end

  @doc "The port a Bandit of it listens on (`:relay`, `:internal_api`, `:poptracker_entry`); `nil`: it doesn't run."
  @spec port(:relay | :internal_api | :poptracker_entry) :: :inet.port_number() | nil
  def port(id) do
    case List.keyfind(Supervisor.which_children(__MODULE__), id, 0) do
      {^id, pid, _type, _modules} when is_pid(pid) -> listening_port(ThousandIsland.listener_info(pid))
      _none -> nil
    end
  end

  defp listening_port({:ok, {_ip, port}}), do: port
  defp listening_port(_error), do: nil

  @doc """
  A session's rules for its sleep: kept running, its hosted slots, those hosted directly. Unknown (the database didn't
  answer): it keeps running; no seed or no session: nothing kept.
  """
  @spec rules_of(Session.t()) :: IdleRules.t()
  def rules_of(session) do
    case Sessions.seed_name(session) do
      nil -> Sessions.no_rules()
      seed -> idle_rules(seed)
    end
  end

  defp idle_rules(seed) do
    case SessionSetup.idle_rules(seed) do
      %IdleRules{} = rules -> rules
      nil -> Sessions.no_rules()
    end
  rescue
    _error -> %{Sessions.no_rules() | keep_running: true}
  end

  @doc "Counts a session's time in a process of its own (the stop waits for the last ones); what fails is logged."
  @spec count((-> any())) :: :ok
  def count(fun) do
    case Task.Supervisor.start_child(@counts, fn -> counted(fun) end) do
      {:ok, _pid} -> :ok
      {:error, reason} -> Logger.warning("Could not count the session time: #{inspect(reason)}")
    end
  end

  defp counted(fun) do
    _ = fun.()
    :ok
  rescue
    error -> Logger.warning("Could not count the session time: #{Exception.message(error)}")
  end

  @doc false
  @spec run_step((-> any())) :: :ignore
  def run_step(fun) do
    _ = fun.()
    :ignore
  end

  @doc false
  @spec start_shared_folder() :: GenServer.on_start() | :ignore
  def start_shared_folder do
    case SharedFolder.start_link([]) do
      {:error, {:already_started, _pid}} -> :ignore
      started -> started
    end
  end

  @doc false
  @spec start_poptracker_entry(keyword()) :: Supervisor.on_start() | :ignore
  def start_poptracker_entry(bandit) do
    if PopTrackers.enabled?(@pop_trackers), do: Bandit.start_link(bandit), else: :ignore
  end

  @impl Supervisor
  @spec init({Config.t(), String.t()}) :: {:ok, {Supervisor.sup_flags(), [Supervisor.child_spec()]}}
  def init({config, version}) do
    context = context(config, version)

    children =
      before(context) ++
        Settings.child_specs() ++
        library(context) ++ game_servers(context) ++ services(context) ++ endpoints(context)

    Supervisor.init(children, strategy: :rest_for_one, max_restarts: 3, max_seconds: 10)
  end

  defp context(config, version) do
    data_dir = config.game_server.data_dir
    pop_tracker = config.game_server.pop_tracker
    pop_tracker_dir = Path.join(data_dir, "poptracker")

    %{
      config: config,
      version: version,
      dirs: SessionDirs.new(data_dir, true),
      user: Application.get_env(:gateway, :process_user),
      pop_tracker_port: pop_tracker_port(pop_tracker),
      pop_tracker_dir: pop_tracker_dir,
      homes: Path.join(pop_tracker_dir, "homes"),
      copies: Path.join(pop_tracker_dir, "packs")
    }
  end

  # The PopTrackers' entry's port: as set, else a free one of 127.0.0.1 (none without PopTracker)
  defp pop_tracker_port(%Config.PopTracker{port: port}) when port > 0, do: port

  defp pop_tracker_port(%Config.PopTracker{binary: binary}) do
    if String.trim(binary) == "" do
      0
    else
      {:ok, socket} = :gen_tcp.listen(0, ip: {127, 0, 0, 1})
      {:ok, port} = :inet.port(socket)
      :ok = :gen_tcp.close(socket)
      port
    end
  end

  defp step(id, fun), do: %{id: id, start: {__MODULE__, :run_step, [fun]}, restart: :temporary}

  # 1: before anything of Archipelago's runs
  defp before(context) do
    [
      %{id: SharedFolder, start: {__MODULE__, :start_shared_folder, []}},
      step(:clear_temp, fn -> ProcessTemp.clear() end),
      step(:data_dir, fn -> prepare_data_dir(context) end)
    ]
  end

  defp prepare_data_dir(context) do
    File.mkdir_p!(context.config.game_server.data_dir)
    :ok = SessionDirs.migrate(context.dirs, &session_id_of/1)
    :ok = KeptFiles.sync(context.dirs)
    _ = context.user && ProcessUser.prepare(context.user, context.config.game_server.data_dir)
    :ok
  end

  # A seed's session ID, from the database; the one of before where it doesn't answer or has none
  defp session_id_of(seed) do
    SessionStore.id_of(seed) || SessionStore.legacy_session_id(seed)
  rescue
    _error -> SessionStore.legacy_session_id(seed)
  end

  # 2 and 3: the events, the APWorld library, the zygotes
  defp library(context) do
    game_server = context.config.game_server

    apworlds = [
      ap_root: game_server.ap_root,
      library: Path.join(game_server.data_dir, "apworlds"),
      used: fn -> used_apworlds(context.dirs) end,
      kept: true,
      manual: game_server.custom_worlds,
      python: game_server.python,
      user: context.user,
      before_change: fn -> yield_background() end,
      after_change: fn release ->
        Zygotes.restart(@zygotes, release)
        read_guides(game_server.ap_root)
      end,
      name: @apworlds
    ]

    [
      {Task.Supervisor, name: @counts},
      {Task.Supervisor, name: @background},
      {SessionEvents, name: @events},
      {Apworlds, apworlds},
      step(:apworlds_synced, fn -> sync_apworlds(game_server.ap_root) end),
      {Zygotes, ap_root: game_server.ap_root, python: game_server.python, user: context.user, name: @zygotes}
    ]
  end

  # The sessions by each APWorld their seeds were generated with (its SHA-256)
  defp used_apworlds(dirs) do
    uses =
      for id <- SessionDirs.ids(dirs),
          %{apworlds: apworlds} <- [SpoilerStages.read(dirs, id)],
          {_name, hash} <- apworlds,
          do: {hash, id}

    Enum.group_by(uses, &elem(&1, 0), &elem(&1, 1))
  end

  # A long background run makes way for a change of the library (none while the generator isn't there yet)
  defp yield_background do
    Generator.yield_background(@generator)
  catch
    :exit, _reason -> :ok
  end

  # MultiServer and Generate.py load the APWorlds from each release's custom_worlds/; the games of each release are
  # listed ahead (it loads every world), so the admin panel doesn't wait for it, and the newest one's guides read, so
  # the games' pages don't
  defp sync_apworlds(ap_root) do
    :ok = Apworlds.sync_all(@apworlds)

    background(fn ->
      Enum.each(Archipelago.versions(ap_root), fn release -> _ = Apworlds.release(@apworlds, release) end)
      warm_guides(ap_root)
    end)
  end

  defp read_guides(ap_root), do: background(fn -> warm_guides(ap_root) end)

  defp warm_guides(ap_root) do
    with [newest | _older] <- Archipelago.versions(ap_root),
         {:error, why} <- Apworlds.guides(@apworlds, newest) do
      Logger.warning("The games' guides: #{why}")
    end
  end

  defp background(fun) do
    case Task.Supervisor.start_child(@background, fun) do
      {:ok, _pid} -> :ok
      {:error, reason} -> Logger.warning("Could not start a background task: #{inspect(reason)}")
    end
  end

  # 4: the logic, the PopTrackers, the sessions, their ticks
  defp game_servers(context) do
    game_server = context.config.game_server

    logic = [
      ap_root: game_server.ap_root,
      data_dir: game_server.data_dir,
      dirs: context.dirs,
      python: game_server.python,
      spawner: {:zygote, fn release -> Zygotes.whereis(@zygotes, release, :logic) end},
      apworlds: Apworlds,
      user: context.user,
      name: @logic
    ]

    pop_trackers = [
      config: %{game_server.pop_tracker | port: context.pop_tracker_port},
      homes: context.homes,
      user: context.user,
      name: @pop_trackers
    ]

    sessions = [
      dirs: context.dirs,
      limit: &Settings.game_servers/0,
      game_server: fn id, dir, port -> game_server_options(context, id, dir, port) end,
      name: @sessions
    ]

    [
      {Logic, logic},
      step(:poptracker_folders, fn -> prepare_pop_tracker_folders(context) end),
      {PopTrackers, pop_trackers},
      {Sessions, sessions},
      step(:open_counts, &drop_open_counts/0),
      {__MODULE__.Ticker, sessions: @sessions, logic: @logic}
    ]
  end

  # PopTracker's folders: their homes (its to write) and the packs' copies (its to read), made anew at each start
  # (nothing runs then); Archipelago's user passes through
  defp prepare_pop_tracker_folders(context) do
    if String.trim(context.config.game_server.pop_tracker.binary) != "" do
      Enum.each([context.homes, context.copies], fn folder ->
        _ = SharedFolder.delete_tree(folder)
        File.mkdir_p!(folder)
      end)

      pass_through(context.user, [context.pop_tracker_dir, context.homes, context.copies])
    end
  rescue
    error -> Logger.warning("Could not prepare PopTracker's folders in #{context.pop_tracker_dir}: #{inspect(error)}")
  end

  defp pass_through(nil, _folders), do: :ok
  defp pass_through(user, folders), do: Enum.each(folders, fn folder -> _ = ProcessUser.pass_through(user, folder) end)

  # Counted before a kill of the gateway stays; the stretch after the last count is unknown and dropped
  defp drop_open_counts do
    SessionTime.drop_open_counts()
  rescue
    error -> Logger.warning("Could not drop the open counts: #{Exception.message(error)}")
  end

  # A session's game server
  defp game_server_options(context, id, dir, port) do
    game_server = context.config.game_server
    room = Path.join(dir, "room.json")
    launcher = [ap_root: game_server.ap_root, python: game_server.python, user: context.user]

    [
      data_dir: dir,
      launch: fn seed ->
        with :ok <- KeptFiles.ready(context.dirs, id), do: Launcher.launch(seed, room, port.(), launcher)
      end,
      prepare: fn seed -> prepare_room(context, id, seed, room, launcher) end,
      refuse: &refused/1,
      on_running: fn seed -> running(id, dir, room, port.(), seed) end,
      on_ended: fn _seed -> ended(context.dirs, id, room) end,
      keep: fn -> KeptFiles.keep_save(context.dirs, id) end,
      spawner: {:zygote, fn launch -> Zygotes.whereis(@zygotes, launch.release, :game_servers) end},
      user: context.user
    ]
  end

  # Its room.json, kept for the tracker
  defp prepare_room(context, id, seed, room, launcher) do
    :ok = Launcher.prepare(seed, room, launcher)
    KeptFiles.keep(context.dirs, id, [Path.basename(room)])
  end

  # A finished session stays stopped, also after a gateway restart, until it is reopened
  defp refused(seed) do
    if finished?(SeedFiles.seed_name_of(seed)), do: "its session is finished (reopen it in the admin panel)"
  end

  defp finished?(nil), do: false

  defp finished?(seed_name) do
    case SessionFinish.of(seed_name) do
      %{finished_at: at} -> at != nil
      nil -> false
    end
  rescue
    _error -> false
  end

  # It accepts clients: counted under the seed's name from room.json (written right before the start), listened to,
  # its logic started; what a client needs before its Connect kept, for the next time it sleeps
  defp running(id, dir, room, port, seed) do
    seed_name = room_seed(room)
    _ = seed_name && count(fn -> SessionTime.started(seed_name) end)
    server = Sessions.get(@sessions, id)
    password = fn -> server && Sessions.room_password(server) end
    :ok = SessionEvents.started(@events, id, port, room, password)
    _ = Logic.server_running(@logic, id)
    background(fn -> KeptRoom.capture(KeptRoom.of(dir), GameServer.own_url(port), seed) end)
  end

  # It ended (it sleeps, stops or crashed): counted, nobody is connected any more, its logic and its PopTrackers end
  # (they never keep it running); its save kept, here so it is before a deletion of its session goes on
  defp ended(dirs, id, room) do
    seed_name = room_seed(room)
    _ = seed_name && count(fn -> SessionTime.stopped(seed_name) end)
    :ok = SessionEvents.ended(@events, id)
    _ = Logic.server_ended(@logic, id)
    _ = PopTrackers.stop_session(@pop_trackers, id)
    KeptFiles.keep_save(dirs, id)
  end

  defp room_seed(room) do
    {seed, _room} = RoomJson.seed_name(RoomJson.new(room))
    seed
  end

  # 5: Minecraft, seeds, packs, limits
  defp services(context) do
    game_server = context.config.game_server

    minecraft = [
      api: game_server.minecraft_api,
      token: game_server.minecraft_token,
      dirs: context.dirs,
      eula: fn -> game_server.minecraft_eula end,
      passwords: &passwords_of/1,
      idle_minutes: &Settings.minecraft_idle_minutes/0,
      rules: &rules_of_id/1,
      played: &Sessions.played(@sessions, &1),
      finished: fn id -> session_finished?(id) end,
      name: @minecraft
    ]

    generator = [
      ap_root: game_server.ap_root,
      data_dir: game_server.data_dir,
      dirs: context.dirs,
      python: game_server.python,
      minutes: max(game_server.generation_minutes, 1),
      at_once: game_server.generations_at_once,
      apworlds: Apworlds,
      user: context.user,
      name: @generator
    ]

    seeds = [
      ap_root: game_server.ap_root,
      data_dir: game_server.data_dir,
      dirs: context.dirs,
      python: game_server.python,
      user: context.user,
      name: @seeds
    ]

    [
      {Minecraft, minecraft},
      {Generator, generator},
      {UploadedSeeds, seeds},
      {TrackerPacks, tracker_packs(context)},
      {ConnectionLimits, name: @connections}
    ]
  end

  # The tracker packs (the games' maps), matched with the locations of the games of the newest release: the one new
  # sessions are made with; their item images put on sheets by Archipelago's Python
  defp tracker_packs(context) do
    game_server = context.config.game_server
    ap_root = game_server.ap_root

    [
      dir: Path.join(game_server.data_dir, "trackerpacks"),
      games: fn -> pack_games(ap_root) end,
      locations: fn game -> locations(ap_root, game) end,
      sprites: PackSprites.baker(%{ap_root: ap_root, python: game_server.python, user: context.user}),
      refresh_at_start: true,
      kept: true,
      name: @tracker_packs
    ]
  end

  defp pack_games(ap_root) do
    case Archipelago.versions(ap_root) do
      [] -> %{release: nil, games: [], problem: @no_release}
      [release | _older] -> release_games(release)
    end
  end

  defp release_games(release) do
    case Apworlds.release(@apworlds, release) do
      {:ok, info} -> %{release: release, games: Enum.map(info.games, & &1.game), problem: info.error}
      {:error, why} -> %{release: release, games: [], problem: why}
    end
  end

  defp locations(ap_root, game) do
    case Archipelago.newest(ap_root) do
      {:ok, release} -> Apworlds.locations(@apworlds, release, game)
      :error -> {:error, @no_release}
    end
  end

  defp passwords_of(id) do
    case Sessions.get(@sessions, id) do
      nil -> %{}
      session -> SlotPasswordCache.current(session.passwords)
    end
  end

  defp rules_of_id(id) do
    case Sessions.get(@sessions, id) do
      nil -> Map.from_struct(Sessions.no_rules())
      session -> Map.from_struct(rules_of(session))
    end
  end

  defp session_finished?(id) do
    case Sessions.get(@sessions, id) do
      nil -> false
      session -> finished?(Sessions.seed_name(session))
    end
  end

  # 6: the game servers asleep, then the ports; 7: the stop
  defp endpoints(context) do
    config = context.config

    [
      step(:asleep, &asleep/0),
      Supervisor.child_spec({Bandit, relay(context)}, id: :relay),
      Supervisor.child_spec({Bandit, Starter.api_options(config, context.version, api(context))}, id: :internal_api),
      %{id: :poptracker_entry, start: {__MODULE__, :start_poptracker_entry, [pop_tracker_entry(context)]}},
      step(:confine, fn -> context.user && Confine.log_kernel() end),
      step(:started, fn -> Starter.log_started(config, context.version) end),
      Supervisor.child_spec({__MODULE__.Stopper, sessions: @sessions, events: @events, counts: @counts},
        shutdown: __MODULE__.Stopper.shutdown()
      )
    ]
  end

  # Every session asleep until its first player connects; the stops a killed gateway didn't write (its players would
  # show as connected until their session's next start), none for a folder whose session the database no longer has
  defp asleep do
    :ok = Sessions.sleep_all(@sessions)
    ids = @sessions |> Sessions.all() |> Enum.map(& &1.id)
    SessionEvents.stopped_all(@events, ids, fn -> Enum.map(SessionStore.all(), & &1.id) end)
  end

  defp relay(context) do
    config = context.config

    relay = [
      route: fn request -> route(request, config.base_domain) end,
      connections: @connections,
      trusted_proxies: config.trusted_proxies,
      minecraft_tunnel: fn request -> MinecraftTunnel.admit(request, tunnel_options(config)) end
    ]

    Relay.bandit_options(config.port, relay, thousand_island_options: [shutdown_timeout: @connections_shutdown])
  end

  defp tunnel_options(config), do: %{minecraft: @minecraft, session: &tunnel_session/1, base_domain: config.base_domain}

  # Randogeddon Bridge's tunnel to a Minecraft Dig slot's server: its session's passwords, locks and direct slots
  defp tunnel_session(id) do
    case Sessions.get(@sessions, id) do
      nil ->
        nil

      session ->
        %{
          id: session.id,
          passwords: fn -> SlotPasswordCache.current(session.passwords) end,
          locked: fn -> locked_slots(session) end,
          direct: fn -> rules_of(session).direct end
        }
    end
  end

  # Every slot where the locks can't be read
  defp locked_slots(session) do
    case SlotPasswordCache.locked(session.passwords) do
      :all -> session.passwords |> SlotPasswordCache.current() |> Map.keys()
      locked -> locked
    end
  end

  # A game client's session: by the host, or the path without a domain; with one session running, a client that names
  # none gets that one
  defp route(request, base_domain) do
    id = Relay.session_id_of(request.host, request.path, base_domain)
    session = if id, do: Sessions.get(@sessions, id), else: Sessions.only_active(@sessions)
    not_running = if id, do: "Session #{id} isn't running", else: "Which session? Connect to <session>.<domain>"

    case session do
      nil -> {:error, not_running}
      session -> {:ok, relay_session(session, not_running)}
    end
  end

  # A player keeps it awake; a hosted slot's connection doesn't
  defp relay_session(session, not_running) do
    %Relay.Session{
      id: session.id,
      upstream: fn -> upstream(session, not_running) end,
      passwords: fn -> SlotPasswordCache.current(session.passwords) end,
      locked: fn -> SlotPasswordCache.locked(session.passwords) end,
      room_password: fn -> Sessions.room_password(session) end,
      kept: fn -> Sessions.kept_while_asleep(session) end,
      joined: fn slot -> joined(session, slot) end,
      clients: session.clients
    }
  end

  defp joined(session, slot) do
    if MapSet.member?(rules_of(session).hosted, slot), do: nil, else: Sessions.joined(@sessions, session.id)
  end

  # A sleeping game server starts for its player (if there's room), who waits meanwhile; the gateway listens before a
  # player is in, so the tracker hears of this one too
  defp upstream(session, not_running) do
    with :ok <- woken(session), do: upstream_of(session.id, not_running)
  end

  defp upstream_of(id, not_running) do
    case Sessions.get(@sessions, id) do
      %Session{port: port} = current when is_integer(port) ->
        if Sessions.active?(current), do: listened(id, port), else: {:error, not_running}

      _gone ->
        {:error, not_running}
    end
  end

  defp listened(id, port) do
    :ok = SessionEvents.await_listening(@events, id)
    {:ok, GameServer.player_url(port)}
  end

  defp woken(session) do
    if Sessions.state(session).status in [:idle, :starting] do
      case Sessions.wake(@sessions, session.id) do
        true -> :ok
        false -> {:error, "The game server didn't start: try again in a moment"}
        {:busy, _why} -> {:error, "Every game server is in use: try again later"}
      end
    else
      :ok
    end
  end

  # The internal API's options beyond the token and the versions
  defp api(context) do
    [
      generator: @generator,
      seeds: @seeds,
      session_added: fn id -> session_added(id) end,
      apworlds: @apworlds,
      tracker_packs: @tracker_packs,
      logic: @logic,
      remove_session: fn id, purge -> Sessions.remove(@sessions, id, purge) end,
      poptracker_reports: [
        session: &report_session/1,
        trackers: @pop_trackers,
        packs: @tracker_packs,
        copies: context.copies
      ],
      minecraft: @minecraft,
      slot_disconnect: fn id, slot -> Sessions.slot_disconnect(@sessions, id, slot) end,
      sessions: @sessions,
      dirs: context.dirs
    ]
  end

  defp session_added(id) do
    _ = Sessions.added(@sessions, id)
    :ok
  end

  defp report_session(id) do
    case Sessions.get(@sessions, id) do
      nil -> nil
      session -> %{room: RoomJson.new(session.room), running: running?(session)}
    end
  end

  defp running?(%Session{port: port} = session), do: port != nil and Sessions.state(session).status == :running

  # A PopTracker of the gateway's, with its run's key: on to its slot's game server while it runs
  defp pop_tracker_entry(context) do
    entry = [trackers: @pop_trackers, game_server: &entry_game_server/1]

    PopTrackerEntry.bandit_options(context.pop_tracker_port, entry,
      thousand_island_options: [shutdown_timeout: @connections_shutdown]
    )
  end

  defp entry_game_server(id) do
    case Sessions.get(@sessions, id) do
      %Session{port: port} = session when is_integer(port) ->
        if running?(session), do: %{url: GameServer.own_url(port), room_password: Sessions.room_password(session)}

      _none ->
        nil
    end
  end
end
