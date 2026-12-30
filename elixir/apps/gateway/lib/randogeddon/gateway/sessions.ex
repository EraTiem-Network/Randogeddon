defmodule Randogeddon.Gateway.Sessions do
  @moduledoc """
  The game servers of every session with a seed, one MultiServer each, on a port of its own. Only so many run at once as
  `limit` says (the Administrators' setting; 0: no limit). One nobody plays on goes to sleep (`sweep/3`) and starts
  again when a player connects (`wake/3`).

  **A session** (`Randogeddon.Gateway.Sessions.Session`) is three processes under a dynamic supervisor of its own,
  each named in a registry by the session's ID: its `Randogeddon.Gateway.GameServer` (made with the options
  `game_server` gives), its `Randogeddon.Gateway.SlotPasswordCache` (`passwords` gives its options, from its room.json)
  and its game clients in a slot (`Randogeddon.Gateway.Relay.SlotClients`). What changes while it runs (its port, its
  players, since when nobody plays) is in an ETS table named as this process, read by anyone and written here or by a
  player's connection (its count): a look at a session never waits for a start.

  **This process** serves a start (`start/3`, also a player's `wake/3`) and the making of a session's processes one at a
  time, so the limit and the ports are counted right. A stop, a sleep and the questions to a game server go to that game
  server itself (it serves them one at a time).

  Options (`start_link/1`): `dirs` (the `Randogeddon.Gateway.SessionDirs`, required), `game_server` (a session's ID,
  its directory and a function giving its port, which is set before each start, to its game server's options, without
  `name`; required), `limit` (a function: how many may run at once; default none: 0), `passwords` (its room.json's
  path to its password cache's options, without `name`; default `[room: path]`), `port` (its last port and the ports
  of the others running to its port; default `free_port/2`), `name` (`Randogeddon.Gateway.Sessions`: the table's too;
  the registry and the supervisor are named after it).
  """

  use GenServer

  require Logger

  alias Randogeddon.Core.Models.SessionServers
  alias Randogeddon.Core.Stores.SessionSetup.IdleRules
  alias Randogeddon.Gateway.GameServer
  alias Randogeddon.Gateway.GameServerState
  alias Randogeddon.Gateway.KeptRoom
  alias Randogeddon.Gateway.Relay.SlotClients
  alias Randogeddon.Gateway.RoomJson
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SlotPasswordCache

  # How long a player's wake waits for its game server, and how often it looks
  @wake_within 60_000
  @wake_look 250
  @active [:starting, :running, :crashed]
  @closed_slot "Your access to this slot changed"

  defmodule Session do
    @moduledoc """
    One session's game server, its directory, its room.json (`room`, written before each start), its slot password
    cache (`passwords`), its game clients in a slot (`clients`) and, while it runs, its port; its `players` (game
    clients connected to a slot that isn't hosted, through the relay) and since when nobody plays (`idle_since`,
    monotonic ms: its start, or the last player leaving). As it was when it was looked up.
    """

    @enforce_keys [:id, :dir, :room, :server, :passwords, :clients]
    defstruct [:id, :dir, :room, :server, :passwords, :clients, port: nil, players: 0, idle_since: 0]

    @type t :: %__MODULE__{
            id: String.t(),
            dir: Path.t(),
            room: Path.t(),
            server: GenServer.server(),
            passwords: GenServer.server(),
            clients: GenServer.server(),
            port: pos_integer() | nil,
            players: non_neg_integer(),
            idle_since: integer()
          }
  end

  @type option ::
          {:dirs, SessionDirs.t()}
          | {:game_server, (String.t(), Path.t(), (-> pos_integer()) -> keyword())}
          | {:limit, (-> non_neg_integer())}
          | {:passwords, (Path.t() -> keyword())}
          | {:port, (pos_integer() | nil, MapSet.t(pos_integer()) -> pos_integer())}
          | {:name, atom()}

  @typedoc "Why a game server didn't start: no such session, as many run as are allowed, or no port."
  @type start_error :: :not_found | {:busy, String.t()} | {:failed, String.t()}

  @doc "The sessions' processes: the registry, their supervisor and this one."
  @spec child_spec([option()]) :: Supervisor.child_spec()
  def child_spec(opts) do
    %{id: Keyword.get(opts, :name, __MODULE__), start: {__MODULE__, :start_link, [opts]}, type: :supervisor}
  end

  @doc "No session yet (`sleep_all/1` takes those there are, `added/2` a new one)."
  @spec start_link([option()]) :: Supervisor.on_start()
  def start_link(opts) do
    name = Keyword.get(opts, :name, __MODULE__)
    opts = Keyword.put(opts, :name, name)

    children = [
      {Registry, keys: :unique, name: registry(name)},
      {DynamicSupervisor, strategy: :one_for_one, name: processes(name)},
      %{id: __MODULE__, start: {GenServer, :start_link, [__MODULE__, opts, [name: name]]}}
    ]

    Supervisor.start_link(children, strategy: :rest_for_one, name: Module.concat(name, Parts))
  end

  @doc """
  A port for a game server to listen on: `last` (the one it had) if nothing else listens there, else one the system
  gives out; never one of `taken` (those of the others running).
  """
  @spec free_port(pos_integer() | nil, Enumerable.t()) :: pos_integer()
  def free_port(last, taken) do
    if is_integer(last) and not Enum.member?(taken, last) and listenable?(last),
      do: last,
      else: any_free(taken, 20)
  end

  defp listenable?(port) do
    case :gen_tcp.listen(port, reuseaddr: true) do
      {:ok, socket} -> :gen_tcp.close(socket) == :ok
      {:error, _reason} -> false
    end
  end

  defp any_free(_taken, 0), do: raise("No free port for a game server")

  defp any_free(taken, tries) do
    {:ok, socket} = :gen_tcp.listen(0, reuseaddr: true)
    {:ok, port} = :inet.port(socket)
    :ok = :gen_tcp.close(socket)
    if Enum.member?(taken, port), do: any_free(taken, tries - 1), else: port
  end

  @doc """
  Whether a game server goes to sleep: it runs, nobody plays, it has for `idle_ms` at least `idle_minutes` (0: never),
  and an Administrator doesn't keep it running.
  """
  @spec sleeps_now?(GameServerState.status(), non_neg_integer(), integer(), integer(), boolean()) :: boolean()
  def sleeps_now?(status, players, idle_ms, idle_minutes, keep_running) do
    status == :running and players == 0 and idle_minutes > 0 and not keep_running and
      idle_ms >= idle_minutes * 60_000
  end

  @doc "What decides a sleep where nothing is known of the session: nothing kept."
  @spec no_rules() :: IdleRules.t()
  def no_rules, do: %IdleRules{keep_running: false, hosted: MapSet.new(), direct: MapSet.new()}

  @doc "The session `id`, as it is now; `nil`: it has no game server here."
  @spec get(atom(), String.t()) :: Session.t() | nil
  def get(name, id) do
    case :ets.lookup(name, id) do
      [row] -> session(name, row)
      [] -> nil
    end
  rescue
    ArgumentError -> nil
  end

  @doc "Every session, by ID."
  @spec all(atom()) :: [Session.t()]
  def all(name) do
    name |> :ets.tab2list() |> Enum.map(&session(name, &1)) |> Enum.sort_by(& &1.id)
  rescue
    ArgumentError -> []
  end

  @doc """
  Every session's game server, with its port while it is started and the room password of the start that runs (for
  the tracker only); its spoiler log and its logic are the internal API's to fill in.
  """
  @spec list(atom()) :: [SessionServers.server()]
  def list(name) do
    Enum.map(all(name), fn session ->
      state = state(session)

      %{
        id: session.id,
        state: state,
        port: if(state.status in @active, do: session.port),
        spoiler: nil,
        logic: nil,
        room_password: room_password(session)
      }
    end)
  end

  @doc "The only session that runs, for a client that names none (a local test with one session)."
  @spec only_active(atom()) :: Session.t() | nil
  def only_active(name) do
    case Enum.filter(all(name), &active?/1) do
      [session] -> session
      _none_or_more -> nil
    end
  end

  @doc "Its game server's state; stopped where it can't be asked (it is being started again)."
  @spec state(Session.t()) :: GameServerState.t()
  def state(%Session{server: server}) do
    GameServer.state(server)
  catch
    :exit, _reason -> %GameServerState{status: :stopped}
  end

  @doc "The room password of its MultiServer's start that runs; `nil`: none runs."
  @spec room_password(Session.t()) :: String.t() | nil
  def room_password(%Session{server: server}) do
    GameServer.room_password(server)
  catch
    :exit, _reason -> nil
  end

  @doc "Started and not stopped: running, about to, or waiting to start again after a crash."
  @spec active?(Session.t()) :: boolean()
  def active?(session), do: state(session).status in @active

  @doc "Its seed's name, from its room.json; `nil`: none written yet."
  @spec seed_name(Session.t()) :: String.t() | nil
  def seed_name(%Session{room: room}) do
    {seed, _room} = RoomJson.seed_name(RoomJson.new(room))
    seed
  end

  @doc """
  What is kept for the seed it serves when it wakes, while it sleeps; `nil` while it doesn't sleep (it runs, starts,
  is stopped), or nothing is kept for that seed.
  """
  @spec kept_while_asleep(Session.t()) :: KeptRoom.Kept.t() | nil
  def kept_while_asleep(%Session{dir: dir} = session) do
    case state(session) do
      %GameServerState{status: :idle, seed: seed} -> KeptRoom.read(KeptRoom.of(dir), seed)
      _other -> nil
    end
  end

  @doc """
  Takes every session directory that has a seed; none starts: each sleeps until its first player connects (`wake/3`),
  a finished session's stays stopped.
  """
  @spec sleep_all(atom()) :: :ok
  def sleep_all(name) do
    name
    |> GenServer.call(:register_all, :infinity)
    |> Enum.each(fn session -> sleep_at_start(session) end)
  end

  defp sleep_at_start(session) do
    _ = GameServer.sleep(session.server, "Asleep until a player connects (the gateway started)")
    :ok
  catch
    :exit, reason -> Logger.warning("Could not put #{session.id} to sleep: #{inspect(reason)}")
  end

  @doc """
  Puts the game servers nobody played on for `idle_minutes` to sleep (`sleeps_now?/5`), but those `rules` keep
  running; the IDs of those it did. Each is looked at again in its game server's turn: one an Administrator stopped
  meanwhile stays stopped, one a player joined meanwhile runs on.
  """
  @spec sweep(atom(), non_neg_integer(), (Session.t() -> IdleRules.t())) :: [String.t()]
  def sweep(name, idle_minutes, rules) do
    why = "Asleep: nobody played for #{idle_minutes} minutes; it starts when a player connects"

    name
    |> all()
    |> Enum.filter(&idle?(&1, state(&1).status, idle_minutes))
    |> Enum.reject(&rules.(&1).keep_running)
    |> Enum.filter(&put_to_sleep(name, &1, why, idle_minutes))
    |> Enum.map(& &1.id)
  end

  defp put_to_sleep(name, session, why, idle_minutes) do
    GameServer.sleep(session.server, why, fn state -> still_idle?(name, session.id, state.status, idle_minutes) end)
  catch
    :exit, _reason -> false
  end

  # As it is in its game server's turn (a player may have joined)
  defp still_idle?(name, id, status, idle_minutes) do
    case get(name, id) do
      nil -> false
      session -> idle?(session, status, idle_minutes)
    end
  end

  defp idle?(session, status, idle_minutes) do
    sleeps_now?(status, session.players, now() - session.idle_since, idle_minutes, false)
  end

  @doc """
  Starts a sleeping game server for a player who connects and waits up to `within` ms until it accepts clients;
  `false`: it didn't (it failed, or takes longer); `{:busy, why}`: as many run as are allowed. One that doesn't sleep
  stays as it is (`true` when it runs).
  """
  @spec wake(atom(), String.t(), non_neg_integer()) :: boolean() | {:busy, String.t()}
  def wake(name, id, within \\ @wake_within) do
    case get(name, id) do
      nil -> false
      session -> session |> wake_start(name) |> woken(session, now() + within)
    end
  end

  defp wake_start(session, name) do
    if state(session).status == :idle do
      Logger.info("Waking #{session.id}: a player connects")

      # Only if it still sleeps once it is its turn: a stop by an Administrator meanwhile keeps it stopped
      case start(name, session.id, true) do
        {:ok, _state} -> :ok
        {:error, {:busy, why}} -> {:busy, why}
        {:error, _other} -> false
      end
    else
      :ok
    end
  end

  defp woken(:ok, session, until) do
    case state(session).status do
      :running -> true
      status when status in [:starting, :crashed] -> if now() > until, do: false, else: woken_later(session, until)
      _other -> false
    end
  end

  defp woken(not_started, _session, _until), do: not_started

  defp woken_later(session, until) do
    Process.sleep(@wake_look)
    woken(:ok, session, until)
  end

  @doc "A session got its seed (generated, or uploaded): its game server, stopped until `start/3`."
  @spec added(atom(), String.t()) :: Session.t()
  def added(name, id), do: GenServer.call(name, {:register, id}, :infinity)

  @doc """
  Starts the session's game server on a free port; its state then. `only_idle`: only one that sleeps, as looked at in
  this process's turn (a player's wake).
  """
  @spec start(atom(), String.t(), boolean()) :: {:ok, GameServerState.t()} | {:error, start_error()}
  def start(name, id, only_idle \\ false), do: GenServer.call(name, {:start, id, only_idle}, :infinity)

  @doc "Stops the session's game server (`GameServer.stop/1`); its state then."
  @spec stop(atom(), String.t()) :: {:ok, GameServerState.t()} | {:error, :not_found}
  def stop(name, id) do
    case get(name, id) do
      nil ->
        {:error, :not_found}

      session ->
        :ok = GameServer.stop(session.server)
        {:ok, state(session)}
    end
  end

  @doc "`stop/2`, then `start/3`."
  @spec restart(atom(), String.t()) :: {:ok, GameServerState.t()} | {:error, start_error()}
  def restart(name, id) do
    with {:ok, _state} <- stop(name, id), do: start(name, id)
  end

  @doc """
  Stops the session's game server, ends its processes and removes its files (`SessionDirs.remove/3`); `false` if it
  has none.
  """
  @spec remove(atom(), String.t(), boolean()) :: boolean()
  def remove(name, id, purge) do
    {dirs, processes} = GenServer.call(name, {:remove, id}, :infinity)
    _ = processes[:server] && stop_quietly(processes[:server])
    Enum.each(processes, fn {_part, pid} -> _ = DynamicSupervisor.terminate_child(processes(name), pid) end)
    SessionDirs.remove(dirs, id, purge)
  end

  @doc "Every game server saves and ends, all at once (the gateway stops: each may take its stop time to save)."
  @spec stop_all(atom()) :: :ok
  def stop_all(name) do
    sessions = all(name)

    sessions
    |> Task.async_stream(&stop_quietly(&1.server), max_concurrency: max(length(sessions), 1), timeout: :infinity)
    |> Stream.run()
  end

  defp stop_quietly(server) do
    GameServer.stop(server)
  catch
    :exit, _reason -> :ok
  end

  @doc """
  A player connected to one of the session's slots that isn't hosted; what it gives is called when they leave (once:
  a second call does nothing). Nobody playing from then on counts from that moment.
  """
  @spec joined(atom(), String.t()) :: (-> :ok)
  def joined(name, id) do
    _ = :ets.update_counter(name, id, {4, 1})
    once = :atomics.new(1, [])

    fn ->
      _ = :atomics.compare_exchange(once, 1, 0, 1) == :ok and left(name, id)
      :ok
    end
  rescue
    ArgumentError -> fn -> :ok end
  end

  defp left(name, id) do
    case :ets.update_counter(name, id, {4, -1, 0, 0}) do
      0 -> :ets.update_element(name, id, {5, now()})
      _playing -> true
    end
  rescue
    ArgumentError -> false
  end

  @doc "Someone plays on the session's hosted Minecraft server now: it is idle from this moment at the earliest."
  @spec played(atom(), String.t()) :: boolean()
  def played(name, id) do
    :ets.update_element(name, id, {5, now()})
  rescue
    ArgumentError -> false
  end

  @doc "Since when nobody plays on the session (monotonic ms), set by hand: for the tests."
  @spec put_idle_since(atom(), String.t(), integer()) :: boolean()
  def put_idle_since(name, id, at), do: :ets.update_element(name, id, {5, at})

  @doc """
  Someone was taken off `slot` (its password is new): the session's passwords are read again at the next look, the
  slot's connections closed (they connect again with the new one); how many; `nil`: no such session.
  """
  @spec slot_disconnect(atom(), String.t(), String.t()) :: non_neg_integer() | nil
  def slot_disconnect(name, id, slot) do
    case get(name, id) do
      nil ->
        nil

      session ->
        :ok = SlotPasswordCache.invalidate(session.passwords)
        SlotClients.close(session.clients, slot, @closed_slot)
    end
  end

  @doc """
  The tracker wrote the session's locked slots anew (a key was found): read at the next `Connect`; `false`: no such
  session.
  """
  @spec locks_changed(atom(), String.t()) :: boolean()
  def locks_changed(name, id) do
    case get(name, id) do
      nil -> false
      session -> SlotPasswordCache.invalidate(session.passwords) == :ok
    end
  end

  # The process

  @impl GenServer
  @spec init([option()]) :: {:ok, map()}
  def init(opts) do
    name = Keyword.fetch!(opts, :name)
    _table = :ets.new(name, [:named_table, :public, :set, read_concurrency: true])

    config = %{
      name: name,
      dirs: Keyword.fetch!(opts, :dirs),
      game_server: Keyword.fetch!(opts, :game_server),
      limit: Keyword.get(opts, :limit, fn -> 0 end),
      passwords: Keyword.get(opts, :passwords, fn room -> [room: room] end),
      port: Keyword.get(opts, :port, &free_port/2)
    }

    :ok = adopt(config)
    {:ok, config}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()}
  def handle_call(:register_all, _from, config) do
    dirs = config.dirs
    ids = dirs |> SessionDirs.ids() |> Enum.filter(&SessionDirs.seed(dirs, &1))
    {:reply, Enum.map(ids, &register(config, &1)), config}
  end

  def handle_call({:register, id}, _from, config), do: {:reply, register(config, id), config}

  def handle_call({:start, id, only_idle}, _from, config) do
    case get(config.name, id) do
      nil -> {:reply, {:error, :not_found}, config}
      session -> {:reply, start_session(config, session, only_idle), config}
    end
  end

  def handle_call({:remove, id}, _from, config) do
    _ = :ets.delete(config.name, id)

    {:reply, {config.dirs, parts(config.name, id)}, config}
  end

  # A session's processes that run, by their part
  defp parts(name, id) do
    for part <- [:server, :passwords, :clients],
        [{pid, _value}] <- [Registry.lookup(registry(name), {id, part})],
        do: {part, pid}
  end

  # The processes of a session made by a run of this process before (it ended): taken again, without their ports
  defp adopt(config) do
    pattern = [{{{:"$1", :server}, :_, :_}, [], [:"$1"]}]

    config.name
    |> registry()
    |> Registry.select(pattern)
    |> Enum.each(fn id -> true = :ets.insert(config.name, {id, SessionDirs.dir(config.dirs, id), nil, 0, now()}) end)
  end

  # Its processes, made once
  defp register(config, id) do
    name = config.name

    case get(name, id) do
      nil -> make(config, id)
      session -> session
    end
  end

  defp make(config, id) do
    name = config.name
    dir = SessionDirs.dir(config.dirs, id)
    room = Path.join(dir, "room.json")
    true = :ets.insert(name, {id, dir, nil, 0, now()})
    server = config.game_server.(id, dir, fn -> port!(name, id) end)

    specs = [
      Supervisor.child_spec({SlotClients, [name: via(name, id, :clients)]}, id: {id, :clients}),
      Supervisor.child_spec({SlotPasswordCache, config.passwords.(room) ++ [name: via(name, id, :passwords)]},
        id: {id, :passwords}
      ),
      Supervisor.child_spec({GameServer, Keyword.put(server, :name, via(name, id, :server))}, id: {id, :server})
    ]

    Enum.each(specs, fn spec -> {:ok, _pid} = DynamicSupervisor.start_child(processes(name), spec) end)
    get(name, id)
  end

  defp port!(name, id) do
    case get(name, id) do
      %Session{port: port} when is_integer(port) -> port
      _none -> raise "#{id} has no port"
    end
  end

  defp start_session(config, session, only_idle) do
    status = state(session).status

    cond do
      only_idle and status != :idle -> {:ok, state(session)}
      status in @active -> {:ok, state(session)}
      true -> start_now(config, session, only_idle)
    end
  end

  defp start_now(config, session, only_idle) do
    others = config.name |> all() |> Enum.filter(&(&1.id != session.id and active?(&1)))
    max = config.limit.()

    if max > 0 and length(others) >= max do
      {:error, {:busy, "All #{max} game servers are in use; finish or stop a session first"}}
    else
      port = config.port.(session.port, MapSet.new(for %Session{port: port} <- others, port != nil, do: port))
      true = :ets.update_element(config.name, session.id, [{3, port}, {5, now()}])
      :ok = GameServer.start(session.server, only_idle)
      {:ok, state(session)}
    end
  rescue
    error -> {:error, {:failed, Exception.message(error)}}
  end

  defp session(name, {id, dir, port, players, idle_since}) do
    %Session{
      id: id,
      dir: dir,
      room: Path.join(dir, "room.json"),
      server: via(name, id, :server),
      passwords: via(name, id, :passwords),
      clients: via(name, id, :clients),
      port: port,
      players: players,
      idle_since: idle_since
    }
  end

  defp via(name, id, part), do: {:via, Registry, {registry(name), {id, part}}}
  defp registry(name), do: Module.concat(name, Registry)
  defp processes(name), do: Module.concat(name, Processes)
  defp now, do: System.monotonic_time(:millisecond)
end
