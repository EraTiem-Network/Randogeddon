defmodule Randogeddon.Gateway.GameServer do
  @moduledoc """
  One session's game server: runs MultiServer (serve.py) on the newest seed in the session's directory and keeps it
  running. A crashed server starts again after a growing pause (`backoff`, doubling up to `max_backoff`; from the short
  one again after a run of twice that); after `give_up_after` crashes in a row, each within `quick_crash` of its start,
  it isn't started again by itself (`:failed`); a save serve.py can't read (its last line starts with `save_refused/0`,
  or a new copy `<save>.broken-<time>` is there) fails it at once. A stop by an admin stays until the next start
  (`/exit` on its console, killed after `stop_timeout`); a sleep ends it the same way as `:idle`, which a player's
  connection starts again. Its output goes into a buffer of the last 10 000 lines (`Randogeddon.Gateway.LogBuffer`, for
  the panel) and the gateway's log; console lines go to its standard input. Every line is cut to
  `Processes.max_log_line/0` as it is read and masked (`LogSecrets`, and this start's room password wherever it stands).

  **One process per session.** `start/2`, `stop/1`, `sleep/3` and `command/2` are served one at a time, and while a game
  server is being ended they wait for that end; `state/1`, `log/3` and `room_password/1` answer at once. What takes long
  (`prepare`, which runs room_info.py; `launch`; the zygote's spawn; the game server's connection) runs in a task, so
  the panel's questions are answered meanwhile. A stop while one of those runs ends it.

  **How a game server is started** (`spawner`):

    * `{:zygote, zygote}`: forked by the release's `Randogeddon.Gateway.Zygote` (one Python process that imported
      Archipelago once). Its standard input, output and errors are a Unix socket the gateway listens on for this start
      alone (`:gen_tcp` with `{:ifaddr, {:local, path}}`): a directory of its own is made under `socket_parent` (the
      system's temporary directory by default) with `mkdir`, which fails rather than use one that is there (another
      user's, or a link), named at random. Only its owner (the gateway) and, where there is a `user` (Archipelago's),
      that user's group get in: the directory `0710` and the socket `0660`, in that group (the gateway is one of it);
      without a user `0700` and `0600`. Being in that group isn't enough either: a connection is taken only from the
      process the zygote forked for it, by its pid as the kernel recorded it at `connect()` (`SO_PEERCRED`), so another
      of that user's processes (an APWorld's code in a generation) can't take the console and its first line, the room
      password. Once connected, the socket and its directory are removed. The child's lines are read as they come
      (`{:active, :once}`, `Randogeddon.Gateway.LineReader`); its end is its connection's close; its exit status is the
      zygote's word for it (`{:zygote_exit, ...}`), `nil` where none comes within 2 s (its zygote had ended). A guard
      (`Processes.guard/3`) ends its tree should this process end before it.
    * `{:command, prefix}`: `prefix ++ argv` started as a port (`Processes.start/3`): the tests' stand-ins for
      MultiServer, or `[python, "serve.py"]`.

  Ending a game server (`/exit` not answered in time) kills its process, its process group and every descendant
  (`Processes.end_tree/1,3`, the gateway's `CAP_KILL`). Once its main process has ended, what is left of its process
  group is ended too.
  """

  use GenServer

  require Logger

  alias Randogeddon.Gateway.GameServer.Launch
  alias Randogeddon.Gateway.GameServerState
  alias Randogeddon.Gateway.LineReader
  alias Randogeddon.Gateway.LogBuffer
  alias Randogeddon.Gateway.LogSecrets
  alias Randogeddon.Gateway.Processes
  alias Randogeddon.Gateway.ProcessUser
  alias Randogeddon.Gateway.SeedFiles
  alias Randogeddon.Gateway.Zygote

  # How many lines of a game server's output are kept (the panel pages through them)
  @log_lines 10_000
  # What serve.py's last line starts with when the save can't be read: it keeps the save as it is (and a copy,
  # <seed>.apsave.broken-<time>) and ends, not starting a new game over it
  @save_refused "[randogeddon-save] "
  # The path of the WebSocket request of Randogeddon's own connections (serve.py's OWN_PATH)
  @own_connection_path "/randogeddon-own"
  # How long a forked game server has to connect to its socket
  @connect_timeout 30_000
  # How long the zygote's word on an ended game server is waited for after its connection closed
  @exit_grace 2_000
  # How long a console line may wait to be taken
  @send_timeout 5_000
  @stays_stopped "it stays stopped until it is started again"
  @own_cheats "the panel has its own cheats"

  @typedoc """
  How a game server is started: forked by a release's zygote (the zygote itself, or a function of the launch giving
  the one of its release, `Launch`'s `release`: `nil` where there is none), or a command (`prefix ++ argv`) as a port.
  """
  @type spawner ::
          {:zygote, GenServer.server() | (Launch.t() -> GenServer.server() | nil)} | {:command, [String.t(), ...]}

  @typedoc """
  `start_link/1`'s options (GameServerConfig's): `data_dir` (the session's directory, required), `launch` (a seed's
  `Launch`, required: `{:ok, launch}` or `{:error, why}`; may fail, e.g. for an Archipelago version the gateway
  doesn't have), `prepare` (before each start: writes room.json), `refuse` (why a seed must not be served, `nil`: it
  may; asked before every start), `on_running` and `on_ended` (the seed's file name: it accepts clients now; it ended
  after it had been running), `keep` (every `keep_every` while it accepts clients, in a task that is over before
  `on_ended`: keeps the save), `spawner` (required), `socket_parent`, `user` (Archipelago's, for the socket's group;
  default the application's `:process_user`), the times in ms (`seed_poll` 15 s, `backoff` 1 s, `max_backoff` 30 s,
  `quick_crash` 60 s, `stop_timeout` 10 s, `keep_every` 5 min), `give_up_after` (5) and `name`.
  """
  @type option ::
          {:data_dir, Path.t()}
          | {:launch, (Path.t() -> {:ok, Launch.t()} | {:error, String.t()})}
          | {:prepare, (Path.t() -> any())}
          | {:refuse, (Path.t() -> String.t() | nil)}
          | {:on_running, (String.t() -> any())}
          | {:on_ended, (String.t() -> any())}
          | {:keep, (-> any())}
          | {:keep_every, pos_integer()}
          | {:spawner, spawner()}
          | {:socket_parent, Path.t()}
          | {:user, ProcessUser.t() | nil}
          | {:seed_poll, pos_integer()}
          | {:backoff, pos_integer()}
          | {:max_backoff, pos_integer()}
          | {:give_up_after, pos_integer()}
          | {:quick_crash, pos_integer()}
          | {:stop_timeout, pos_integer()}
          | {:name, GenServer.name()}

  defstruct [
    :config,
    :log,
    state: %GameServerState{},
    # nil: never started (or ended by an admin); :active: supervising; :done: it gave up or was refused by itself
    supervisor: nil,
    # Counts the supervisions: a timer of an earlier one is ignored
    gen: 0,
    timer: nil,
    # {:prepare | :spawn | :accept, task}
    task: nil,
    run: nil,
    backoff: 0,
    quick_crashes: 0,
    # A stop or a sleep waiting for its game server's end: %{from: from, then: :stop | {:sleep, why, seed}}
    ending: nil,
    # The calls waiting for that end, in order
    queue: :queue.new(),
    # Ends the zygote said before its spawn's answer came: os_pid => status
    exits: %{},
    # The task that keeps the save, while it does
    keeper: nil
  ]

  @type t :: %__MODULE__{}

  @doc "A game server's process (nothing started until `start/2`)."
  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts) do
    case Keyword.fetch(opts, :name) do
      {:ok, name} -> GenServer.start_link(__MODULE__, opts, name: name)
      :error -> GenServer.start_link(__MODULE__, opts)
    end
  end

  @doc """
  Starts it (again) if it isn't running; resets the restart count. A refused seed (its session is finished) stays
  stopped right away. `only_idle`: only if it sleeps, as looked at in its turn (a player's wake: a stop by an admin
  while the wake waited keeps it stopped).
  """
  @spec start(GenServer.server(), boolean()) :: :ok
  def start(server, only_idle \\ false), do: GenServer.call(server, {:start, only_idle}, :infinity)

  @doc """
  Asks MultiServer to save and end (`/exit`), kills it if it doesn't, and keeps it stopped. One that sleeps stays
  stopped too: a player's connection doesn't start it then.
  """
  @spec stop(GenServer.server()) :: :ok
  def stop(server), do: GenServer.call(server, :stop, :infinity)

  @doc """
  Ends it like `stop/1` (if it runs), as `:idle`: nobody plays, and a player's connection starts it again (`why` in
  its log). A session that has no seed yet or must not be served (finished) doesn't sleep, nor one whose state, as
  looked at in its turn, isn't `only_if` (the sweep's: still running, still without players). `true`: it sleeps now.
  """
  @spec sleep(GenServer.server(), String.t(), (GameServerState.t() -> boolean())) :: boolean()
  def sleep(server, why, only_if \\ fn _state -> true end),
    do: GenServer.call(server, {:sleep, why, only_if}, :infinity)

  @doc "`stop/1`, then `start/2`."
  @spec restart(GenServer.server()) :: :ok
  def restart(server) do
    :ok = stop(server)
    start(server)
  end

  @doc """
  Writes `line` to the console; `false` if no server is running. One that would set its room or server password
  (`LogSecrets.sets_password?/1`) or turn the item cheat on isn't passed on: the log says so.
  """
  @spec command(GenServer.server(), String.t()) :: boolean()
  def command(server, line), do: GenServer.call(server, {:command, line}, :infinity)

  @doc "The log's lines numbered above `since` (`LogBuffer.since/3`)."
  @spec log(GenServer.server(), non_neg_integer(), non_neg_integer() | :infinity) :: LogBuffer.lines()
  def log(server, since, limit \\ :infinity), do: GenServer.call(server, {:log, since, limit})

  @doc "How it is now."
  @spec state(GenServer.server()) :: GameServerState.t()
  def state(server), do: GenServer.call(server, :state)

  @doc """
  The room password of the MultiServer that runs (or starts) now (`Launch`'s), for the relay, the gateway's listener
  and the tracker; `nil` while none runs.
  """
  @spec room_password(GenServer.server()) :: String.t() | nil
  def room_password(server), do: GenServer.call(server, :room_password)

  @doc "What serve.py's last line starts with when the save can't be read."
  @spec save_refused() :: String.t()
  def save_refused, do: @save_refused

  @doc """
  Where a connection of the gateway's own (its listener, its PopTrackers', its room capture) reaches the game server
  running on `port`: on the own connections' path, so MultiServer tells the clients nothing of its joining or leaving.
  """
  @spec own_url(pos_integer()) :: String.t()
  def own_url(port), do: "ws://localhost:#{port}#{@own_connection_path}"

  @doc "Where the relay takes a player's connection to the game server running on `port`: without a path."
  @spec player_url(pos_integer()) :: String.t()
  def player_url(port), do: "ws://localhost:#{port}"

  # The server

  @impl GenServer
  @spec init([option()]) :: {:ok, t()}
  def init(opts) do
    # A port that ends abnormally, and the tasks' ends, are exit signals: seen here, not this server's end
    Process.flag(:trap_exit, true)

    config = %{
      data_dir: Keyword.fetch!(opts, :data_dir),
      launch: Keyword.fetch!(opts, :launch),
      prepare: Keyword.get(opts, :prepare, fn _seed -> :ok end),
      refuse: Keyword.get(opts, :refuse, fn _seed -> nil end),
      on_running: Keyword.get(opts, :on_running, fn _seed -> :ok end),
      on_ended: Keyword.get(opts, :on_ended, fn _seed -> :ok end),
      keep: Keyword.get(opts, :keep, fn -> :ok end),
      keep_every: Keyword.get(opts, :keep_every, 300_000),
      spawner: Keyword.fetch!(opts, :spawner),
      socket_parent: Keyword.get_lazy(opts, :socket_parent, fn -> System.tmp_dir() || "/tmp" end),
      user: Keyword.get_lazy(opts, :user, fn -> Application.get_env(:gateway, :process_user) end),
      seed_poll: Keyword.get(opts, :seed_poll, 15_000),
      backoff: Keyword.get(opts, :backoff, 1_000),
      max_backoff: Keyword.get(opts, :max_backoff, 30_000),
      give_up_after: Keyword.get(opts, :give_up_after, 5),
      quick_crash: Keyword.get(opts, :quick_crash, 60_000),
      stop_timeout: Keyword.get(opts, :stop_timeout, 10_000)
    }

    {:ok, %__MODULE__{config: config, log: LogBuffer.new(@log_lines), backoff: config.backoff}}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), t()) :: {:reply, term(), t()} | {:noreply, t()}
  def handle_call(:state, _from, gs), do: {:reply, gs.state, gs}
  def handle_call(:room_password, _from, gs), do: {:reply, room_password_of(gs), gs}
  def handle_call({:log, since, limit}, _from, gs), do: {:reply, LogBuffer.since(gs.log, since, limit), gs}

  def handle_call(request, from, %__MODULE__{ending: ending} = gs) when ending != nil do
    {:noreply, %{gs | queue: :queue.in({request, from}, gs.queue)}}
  end

  def handle_call(request, from, gs), do: locked(request, from, gs)

  @impl GenServer
  @spec handle_info(term(), t()) :: {:noreply, t()}
  def handle_info({:step, gen}, %__MODULE__{gen: gen, supervisor: :active} = gs),
    do: {:noreply, step(%{gs | timer: nil})}

  def handle_info({ref, result}, %__MODULE__{task: {kind, %Task{ref: ref}}} = gs) do
    Process.demonitor(ref, [:flush])
    {:noreply, task_done(kind, result, %{gs | task: nil})}
  end

  def handle_info({:DOWN, ref, :process, _pid, reason}, %__MODULE__{task: {kind, %Task{ref: ref}}} = gs) do
    {:noreply, task_done(kind, task_failure(kind, reason), %{gs | task: nil})}
  end

  def handle_info({port, {:data, data}}, %__MODULE__{run: %{proc: %Processes{port: port}}} = gs) do
    {:noreply, feed(gs, data)}
  end

  def handle_info({port, {:exit_status, status}}, %__MODULE__{run: %{proc: %Processes{port: port}}} = gs) do
    {:noreply, gs |> flush_reader() |> finish_run(status)}
  end

  def handle_info({:EXIT, port, _reason}, %__MODULE__{run: %{proc: %Processes{port: port} = proc}} = gs) do
    # Its port ended without an exit status (a broken pipe): its tree is ended, its status unknown
    _ = Processes.end_tree(proc)
    {:noreply, gs |> flush_reader() |> finish_run(nil)}
  end

  def handle_info({:tcp, socket, data}, %__MODULE__{run: %{socket: socket}} = gs) do
    _ = :inet.setopts(socket, active: :once)
    {:noreply, feed(gs, data)}
  end

  def handle_info({:tcp_closed, socket}, %__MODULE__{run: %{socket: socket}} = gs), do: {:noreply, console_closed(gs)}

  def handle_info({:tcp_error, socket, _reason}, %__MODULE__{run: %{socket: socket}} = gs) do
    _ = :gen_tcp.close(socket)
    {:noreply, console_closed(gs)}
  end

  def handle_info({:zygote_exit, _zygote, os_pid, status}, %__MODULE__{run: %{os_pid: os_pid}} = gs)
      when is_integer(os_pid) do
    {:noreply, child_exited(gs, status)}
  end

  def handle_info({:zygote_exit, _zygote, os_pid, status}, %__MODULE__{task: {:spawn, _task}} = gs) do
    {:noreply, %{gs | exits: Map.put(gs.exits, os_pid, status)}}
  end

  def handle_info({:exit_grace, os_pid}, %__MODULE__{run: %{os_pid: os_pid, status: :unknown, closed: true}} = gs) do
    {:noreply, gs |> kill_run() |> finish_run(nil)}
  end

  def handle_info({:stop_timeout, gen}, %__MODULE__{gen: gen, ending: ending, run: run} = gs)
      when ending != nil and run != nil do
    gs = note(gs, "The game server didn't end within #{duration(gs.config.stop_timeout)}; killing it")
    {:noreply, gs |> kill_run() |> maybe_finish()}
  end

  def handle_info({:keep, run_ref}, %__MODULE__{run: %{ref: run_ref}, keeper: nil} = gs) do
    _ = keep_later(gs)
    {:noreply, %{gs | keeper: Task.async(fn -> attempt(gs.config.keep) end)}}
  end

  def handle_info({:keep, run_ref}, %__MODULE__{run: %{ref: run_ref}} = gs) do
    _ = keep_later(gs)
    {:noreply, gs}
  end

  def handle_info({ref, _kept}, %__MODULE__{keeper: %Task{ref: ref}} = gs) do
    Process.demonitor(ref, [:flush])
    {:noreply, %{gs | keeper: nil}}
  end

  def handle_info({:DOWN, ref, :process, _pid, _reason}, %__MODULE__{keeper: %Task{ref: ref}} = gs),
    do: {:noreply, %{gs | keeper: nil}}

  def handle_info(_message, gs), do: {:noreply, gs}

  @impl GenServer
  @spec terminate(term(), t()) :: :ok
  def terminate(_reason, %__MODULE__{run: run} = gs) when run != nil do
    # Its game server is ended by its port's watcher or its guard; its socket's directory goes here
    _ = close_console(gs)
    :ok
  end

  def terminate(_reason, _gs), do: :ok

  # The calls served one at a time

  defp locked({:start, only_idle}, _from, gs), do: {:reply, :ok, start_supervisor(gs, only_idle)}

  defp locked(:stop, from, gs) do
    if gs.supervisor == nil and gs.state.status != :idle do
      {:reply, :ok, gs}
    else
      {:noreply, begin_end(gs, from, :stop)}
    end
  end

  defp locked({:sleep, why, only_if}, from, gs) do
    if asks?(only_if, gs.state), do: sleep_on(newest_seed(gs), why, from, gs), else: {:reply, false, gs}
  end

  defp locked({:command, line}, _from, gs) do
    if live?(gs.run), do: {:reply, true, console_line(gs, line)}, else: {:reply, false, gs}
  end

  defp sleep_on(nil, _why, _from, gs), do: {:reply, false, gs}

  defp sleep_on(seed, why, from, gs) do
    name = Path.basename(seed)

    case refusal_of(gs, seed) do
      nil ->
        {:noreply, begin_end(gs, from, {:sleep, why, name})}

      _refusal ->
        gs = if gs.supervisor == nil, do: put_state(gs, status: :stopped, seed: name, since: nil), else: gs
        {:reply, false, gs}
    end
  end

  defp console_line(gs, line) do
    shown = LogSecrets.one_line(line)
    gs = note(gs, "> " <> shown)

    cond do
      LogSecrets.sets_password?(line) ->
        note(gs, "Not passed on: the game server's passwords are the gateway's (remote commands: this console)")

      LogSecrets.sets_item_cheat?(line) ->
        note(gs, "Not passed on: Archipelago's item cheat (!getitem) is off on every game server (#{@own_cheats})")

      true ->
        write_console(gs, shown)
    end
  end

  # Waiting calls served once the end is done, in order, until one waits again
  defp drain(%__MODULE__{ending: nil} = gs) do
    case :queue.out(gs.queue) do
      {{:value, {request, from}}, queue} -> gs |> Map.put(:queue, queue) |> serve_queued(request, from) |> drain()
      {:empty, _queue} -> gs
    end
  end

  defp drain(gs), do: gs

  defp serve_queued(gs, request, from) do
    case locked(request, from, gs) do
      {:reply, reply, gs} ->
        GenServer.reply(from, reply)
        gs

      {:noreply, gs} ->
        gs
    end
  end

  # Starting and supervising

  defp start_supervisor(%__MODULE__{supervisor: :active} = gs, _only_idle), do: gs
  defp start_supervisor(%__MODULE__{state: %{status: status}} = gs, true) when status != :idle, do: gs

  defp start_supervisor(gs, _only_idle) do
    # A refused seed (its session is finished) stays stopped right away: not starting even for a moment, it takes no
    # port from a session that runs (the gateway starts them all at once)
    seed = newest_seed(gs)

    case seed && refusal_of(gs, seed) do
      refusal when is_binary(refusal) ->
        name = Path.basename(seed)
        gs |> note("Not starting #{name}: #{refusal}") |> put_state(status: :stopped, seed: name, since: nil)

      _may ->
        # Right away, so the answer to a start says so; the supervision goes on to running (or waiting for a seed)
        gen = gs.gen + 1
        send(self(), {:step, gen})
        gs = %{gs | gen: gen, supervisor: :active, backoff: gs.config.backoff, quick_crashes: 0}
        put_state(gs, status: :starting, restarts: 0)
    end
  end

  # One turn: waits for a seed, or starts the newest
  defp step(gs) do
    dir = gs.config.data_dir

    case newest_seed(gs) do
      nil ->
        gs = if gs.state.status != :no_seed, do: note(gs, "No seed in #{dir} yet"), else: gs
        gs |> put_state(status: :no_seed, seed: nil, since: nil) |> schedule_step(gs.config.seed_poll)

      seed ->
        step_on(gs, seed)
    end
  end

  defp step_on(gs, seed) do
    name = Path.basename(seed)

    case refusal_of(gs, seed) do
      nil ->
        gs |> put_state(status: :starting, seed: name, since: System.system_time(:millisecond)) |> begin_run(seed)

      refusal ->
        # Stays stopped, as after a stop by an admin; a start asks again
        gs = gs |> note("Not starting #{name}: #{refusal}") |> put_state(status: :stopped, seed: name, since: nil)
        %{gs | supervisor: :done}
    end
  end

  defp schedule_step(gs, after_ms), do: %{gs | timer: Process.send_after(self(), {:step, gs.gen}, after_ms)}

  # One run: the broken copies of saves pruned to the newest few, prepared and launched in a task
  defp begin_run(gs, seed) do
    config = gs.config
    task = Task.async(fn -> prepare_and_launch(config, seed) end)

    run = %{
      ref: make_ref(),
      seed: seed,
      name: Path.basename(seed),
      started: System.monotonic_time(:millisecond),
      broken_before: MapSet.new(),
      mode: nil,
      proc: nil,
      os_pid: nil,
      os_started: nil,
      guard: nil,
      room_password: nil,
      reader: LineReader.new(Processes.max_log_line()),
      socket: nil,
      listen: nil,
      dir: nil,
      input: [],
      closed: false,
      status: :unknown,
      save_refused: false,
      stop_timer: nil,
      grace_timer: nil
    }

    %{gs | run: run, task: {:prepare, task}}
  end

  defp prepare_and_launch(config, seed) do
    dir = config.data_dir
    _ = attempt(fn -> SeedFiles.prune_broken_saves(dir) end)

    before =
      case attempt(fn -> SeedFiles.broken_saves(dir) end) do
        {:ok, set} -> set
        {:error, _} -> MapSet.new()
      end

    prepared =
      case attempt(fn -> config.prepare.(seed) end) do
        {:ok, _} -> :ok
        {:error, _} = error -> error
      end

    %{broken_before: before, prepared: prepared, launch: launch_of(config, seed)}
  end

  defp launch_of(config, seed) do
    case attempt(fn -> config.launch.(seed) end) do
      {:ok, {:ok, %Launch{} = launch}} -> {:ok, launch}
      {:ok, {:error, why}} -> {:error, text(why)}
      {:ok, other} -> {:error, "no launch: #{inspect(other)}"}
      {:error, _} = error -> error
    end
  end

  defp task_failure(:prepare, reason) do
    %{broken_before: MapSet.new(), prepared: :ok, launch: {:error, "its preparation ended: #{inspect(reason)}"}}
  end

  defp task_failure(_kind, reason), do: {:error, {:ended, reason}}

  defp task_done(:prepare, result, gs) do
    gs = put_run(gs, broken_before: result.broken_before)
    name = gs.run.name

    gs =
      case result.prepared do
        :ok -> gs
        {:error, why} -> note(gs, "Could not prepare #{name}: #{why}")
      end

    case result.launch do
      {:ok, launch} -> gs |> note("Starting the game server on #{name}") |> spawn_run(launch)
      {:error, why} -> gs |> note("Can't start #{name}: #{why}") |> finish_run(-1)
    end
  end

  defp task_done(:spawn, {:ok, os_pid}, gs) do
    started = Processes.start_time(os_pid)
    gs = put_run(gs, os_pid: os_pid, os_started: started, guard: Processes.guard(self(), os_pid, started))
    owner = self()
    listen = gs.run.listen
    deadline = System.monotonic_time(:millisecond) + @connect_timeout
    gs = %{gs | task: {:accept, Task.async(fn -> accept(listen, os_pid, owner, deadline) end)}}

    case Map.fetch(gs.exits, os_pid) do
      {:ok, status} -> child_exited(%{gs | exits: %{}}, status)
      :error -> %{gs | exits: %{}}
    end
  end

  defp task_done(:spawn, error, gs), do: cant_start(gs, error_reason(error))

  defp task_done(:accept, {:ok, socket}, gs), do: connected(gs, socket)

  defp task_done(:accept, _error, gs) do
    gs =
      if gs.run.status == :unknown do
        gs |> note("The game server didn't connect within #{duration(@connect_timeout)}; ending it") |> kill_run()
      else
        gs
      end

    gs |> close_console() |> put_run(closed: true) |> maybe_finish()
  end

  defp error_reason({:error, reason}), do: reason
  defp error_reason(other), do: other

  defp spawn_run(gs, %Launch{} = launch) do
    gs = put_run(gs, room_password: launch.room_password)

    case gs.config.spawner do
      {:command, prefix} -> start_command(gs, prefix, launch)
      {:zygote, zygote_of} when is_function(zygote_of, 1) -> start_forked_of(gs, zygote_of, launch)
      {:zygote, zygote} -> start_forked(gs, zygote, launch)
    end
  end

  # The zygote of the launch's release; none (no such release, or none started for it) counts as a crash
  defp start_forked_of(gs, zygote_of, launch) do
    case attempt(fn -> zygote_of.(launch) end) do
      {:ok, nil} -> cant_start(gs, "no zygote for Archipelago #{launch.release || "(no release)"}")
      {:ok, zygote} -> start_forked(gs, zygote, launch)
      {:error, why} -> cant_start(gs, why)
    end
  end

  # One that can't be started (no memory for it, Python missing) counts as a crash: its pauses, then :failed
  defp start_command(gs, prefix, launch) do
    own = [oom_score: ProcessUser.oom_game_server(), user: gs.config.user, confine: launch.confine]
    opts = [extra: launch.env, input: true] ++ own

    case Processes.start(prefix ++ launch.argv, launch.cwd, opts) do
      {:ok, proc} ->
        started = proc.os_pid && Processes.start_time(proc.os_pid)
        gs = put_run(gs, mode: :port, proc: proc, os_pid: proc.os_pid, os_started: started)
        first_lines(gs, proc, launch.first_lines)

      {:error, reason} ->
        cant_start(gs, reason)
    end
  end

  # What the server is told before anything else (it reads them once it is up); not noted in the log
  defp first_lines(gs, _proc, []), do: gs

  defp first_lines(gs, proc, lines) do
    case Processes.send_input(proc, Enum.map(lines, &[LogSecrets.one_line(&1), "\n"])) do
      :ok -> gs
      {:error, why} -> note(gs, "Could not pass the first console lines: #{why}")
    end
  end

  defp start_forked(gs, zygote, launch) do
    case open_console(gs.config) do
      {:ok, dir, path, listen} ->
        owner = self()
        request = %{argv: launch.argv, env: launch.env, cwd: launch.cwd, socket: path, confine: launch.confine}
        task = Task.async(fn -> Zygote.spawn(zygote, request, notify: owner) end)
        # The first lines wait for its connection, as console lines given before it does
        input = Enum.map(launch.first_lines, &LogSecrets.one_line/1)
        gs = put_run(gs, mode: :socket, dir: dir, listen: listen, input: input)
        %{gs | task: {:spawn, task}, exits: %{}}

      {:error, reason} ->
        cant_start(gs, reason)
    end
  end

  defp cant_start(gs, reason) do
    gs
    |> put_run(room_password: nil)
    |> note("Can't start the game server on #{gs.run.name}: #{text(reason)}")
    |> finish_run(-1)
  end

  # The console's socket: a directory of its own, the socket in it, only for the gateway and Archipelago's group

  defp open_console(config) do
    case make_dir(config.socket_parent, 5) do
      {:ok, dir} -> listen_in(dir, config.user)
      {:error, _} = error -> error
    end
  end

  defp make_dir(parent, tries) do
    dir = Path.join(parent, "randogeddon-gs-" <> Base.encode16(:crypto.strong_rand_bytes(8), case: :lower))

    case File.mkdir(dir) do
      :ok -> private_dir(dir)
      {:error, :eexist} when tries > 1 -> make_dir(parent, tries - 1)
      {:error, _} = error -> error
    end
  end

  defp private_dir(dir) do
    case File.chmod(dir, 0o700) do
      :ok ->
        {:ok, dir}

      {:error, _} = error ->
        _ = File.rmdir(dir)
        error
    end
  end

  defp listen_in(dir, user) do
    path = Path.join(dir, "console")
    opts = [:binary, active: false, packet: :raw, backlog: 8, ifaddr: {:local, path}]

    case :gen_tcp.listen(0, opts) do
      {:ok, listen} ->
        permitted(permit(dir, path, user), dir, path, listen)

      {:error, _} = error ->
        _ = File.rm_rf(dir)
        error
    end
  end

  defp permitted(:ok, dir, path, listen), do: {:ok, dir, path, listen}

  defp permitted(error, dir, _path, listen) do
    _ = :gen_tcp.close(listen)
    _ = File.rm_rf(dir)
    error
  end

  defp permit(_dir, path, nil), do: File.chmod(path, 0o600)

  defp permit(dir, path, %ProcessUser{group: group}) do
    with {:ok, gid} <- ProcessUser.gid(group),
         :ok <- File.chgrp(path, gid),
         :ok <- File.chmod(path, 0o660),
         :ok <- File.chgrp(dir, gid) do
      File.chmod(dir, 0o710)
    else
      :error -> {:error, {:unknown_group, group}}
      {:error, _} = error -> error
    end
  end

  # In a task: the forked game server's connection, from its pid alone (as the kernel recorded it at connect())
  defp accept(listen, os_pid, owner, deadline) do
    case :gen_tcp.accept(listen, 200) do
      {:ok, socket} -> take(socket, listen, os_pid, owner, deadline)
      {:error, :timeout} -> accept_later(listen, os_pid, owner, deadline)
      {:error, _} = error -> error
    end
  end

  defp take(socket, listen, os_pid, owner, deadline) do
    if peer_pid(socket) == os_pid do
      hand_over(socket, owner)
    else
      _ = :gen_tcp.close(socket)
      accept(listen, os_pid, owner, deadline)
    end
  end

  defp hand_over(socket, owner) do
    case :gen_tcp.controlling_process(socket, owner) do
      :ok ->
        {:ok, socket}

      {:error, _} = error ->
        _ = :gen_tcp.close(socket)
        error
    end
  end

  # The game server ended (:exited): one more look for a connection it made before, then no more waiting
  defp accept_later(listen, os_pid, owner, deadline) do
    receive do
      :exited -> accept(listen, os_pid, owner, System.monotonic_time(:millisecond))
    after
      0 ->
        if System.monotonic_time(:millisecond) > deadline,
          do: {:error, :timeout},
          else: accept(listen, os_pid, owner, deadline)
    end
  end

  # SO_PEERCRED (SOL_SOCKET 1, option 17 on Linux): struct ucred {pid, uid, gid}, as the peer was at connect()
  defp peer_pid(socket) do
    case :inet.getopts(socket, [{:raw, 1, 17, 12}]) do
      {:ok, [{:raw, 1, 17, <<pid::native-signed-integer-size(32), _rest::binary>>}]} -> pid
      _ -> nil
    end
  end

  defp connected(gs, socket) do
    _ = :inet.setopts(socket, active: :once, send_timeout: @send_timeout)
    input = gs.run.input
    _ = input != [] and :gen_tcp.send(socket, Enum.map(input, &[&1, "\n"]))
    # Nobody else connects now: the socket and its directory go
    gs |> put_run(socket: socket, input: []) |> close_console()
  end

  defp close_console(%__MODULE__{run: %{listen: listen, dir: dir}} = gs) do
    _ = listen && :gen_tcp.close(listen)
    _ = dir && File.rm_rf(dir)
    put_run(gs, listen: nil, dir: nil)
  end

  defp close_console(gs), do: gs

  # Its output and its end

  defp feed(gs, data) do
    {lines, reader} = LineReader.feed(gs.run.reader, data)
    Enum.reduce(lines, put_run(gs, reader: reader), &output(&2, &1))
  end

  defp flush_reader(gs) do
    lines = LineReader.finish(gs.run.reader)
    Enum.reduce(lines, put_run(gs, reader: LineReader.new(Processes.max_log_line())), &output(&2, &1))
  end

  # A line of the server itself (cut as it was read); "server listening" means it accepts clients now
  defp output(gs, line) do
    gs = if String.starts_with?(line, @save_refused), do: put_run(gs, save_refused: true), else: gs

    gs = if gs.state.status == :starting and String.contains?(line, "server listening"), do: running(gs), else: gs

    shown = line |> LogSecrets.without_passwords() |> without_room_password(gs)
    Logger.info("[ap] " <> shown)
    %{gs | log: LogBuffer.add(gs.log, shown)}
  end

  defp running(gs) do
    gs = put_state(gs, status: :running)
    _ = gs.state.seed && callback(gs.config.on_running, gs.state.seed)
    _ = keep_later(gs)
    gs
  end

  # A timer left over from a run before is ignored by its ref
  defp keep_later(gs), do: Process.send_after(self(), {:keep, gs.run.ref}, gs.config.keep_every)

  defp console_closed(gs) do
    gs |> flush_reader() |> put_run(socket: nil, closed: true) |> maybe_finish()
  end

  # The zygote said the game server's end: what is left of its process group goes too
  defp child_exited(gs, status) do
    _ = Processes.end_tree(gs.run.os_pid, gs.run.os_started)

    case gs.task do
      {:accept, task} -> send(task.pid, :exited)
      _other -> :ok
    end

    gs |> put_run(status: status) |> maybe_finish()
  end

  # A forked game server's end: its connection closed and its status known (or not said within the grace)
  defp maybe_finish(%__MODULE__{run: %{mode: :socket, closed: true} = run} = gs) do
    cond do
      run.status != :unknown -> finish_run(gs, run.status)
      run.grace_timer != nil -> gs
      true -> put_run(gs, grace_timer: Process.send_after(self(), {:exit_grace, run.os_pid}, @exit_grace))
    end
  end

  defp maybe_finish(gs), do: gs

  defp kill_run(%__MODULE__{run: %{proc: %Processes{} = proc}} = gs) do
    _ = Processes.end_tree(proc)
    gs
  end

  defp kill_run(%__MODULE__{run: %{os_pid: os_pid, os_started: started}} = gs) when is_integer(os_pid) do
    _ = Processes.end_tree(os_pid, started)
    gs
  end

  defp kill_run(gs), do: gs

  # The run is over (with exit code `code`; -1: it never started; nil: not known): what depends on it running hears
  # of it, however it ended, then the stop or sleep that waited for it, or the supervision, goes on
  defp finish_run(%__MODULE__{run: run} = gs, code) do
    release_run(run)
    _ = gs.keeper && Task.shutdown(gs.keeper, :brutal_kill)
    gs = %{close_console(gs) | run: nil, keeper: nil}
    _ = gs.state.status == :running and callback(gs.config.on_ended, run.name)

    cond do
      gs.ending != nil -> complete_ending(gs)
      gs.supervisor == :active -> after_run(gs, run, code)
      true -> gs
    end
  end

  # What a run held: its timers, its guard, its connection and what is left of its process group
  defp release_run(run) do
    _ = run.stop_timer && Process.cancel_timer(run.stop_timer)
    _ = run.grace_timer && Process.cancel_timer(run.grace_timer)
    _ = run.guard && send(run.guard, :done)
    _ = run.socket && :gen_tcp.close(run.socket)
    _ = run.os_pid && Processes.end_tree(run.os_pid, run.os_started)
    :ok
  end

  # After a run
  defp after_run(gs, run, code) do
    refused = run.save_refused

    case broken_copy(gs.config.data_dir, run.broken_before) do
      nil when not refused -> crashed(gs, run, code)
      copy -> save_failed(gs, code, copy)
    end
  end

  # Its save can't be read (serve.py kept a copy and ended, its last line says why): starting it again wouldn't help.
  # Not started again: no restart to count, and its exit code tells the panel
  defp save_failed(gs, code, copy) do
    kept = if copy, do: " (a copy is kept as #{copy})", else: ""

    gs
    |> put_state(status: :failed, since: nil, last_exit_code: code)
    |> note("Game server ended with #{code_text(code)}: its save can't be read#{kept}; #{@stays_stopped}")
    |> Map.put(:supervisor, :done)
  end

  defp crashed(gs, run, code) do
    config = gs.config
    ran = System.monotonic_time(:millisecond) - run.started
    # A run that lasted a while was no crash loop: the next crash starts with the short pause again
    backoff = if ran > config.max_backoff * 2, do: config.backoff, else: gs.backoff
    quick = if ran < config.quick_crash, do: gs.quick_crashes + 1, else: 0
    gs = %{gs | quick_crashes: quick}

    if quick >= config.give_up_after do
      what = "#{code_text(code)}, #{quick} times in a row within #{duration(config.quick_crash)} of its start"

      gs
      |> put_state(status: :failed, since: nil, last_exit_code: code)
      |> note("Game server ended with #{what}; #{@stays_stopped}")
      |> Map.put(:supervisor, :done)
    else
      gs
      |> put_state(status: :crashed, since: nil, last_exit_code: code, restarts: gs.state.restarts + 1)
      |> note("Game server ended with #{code_text(code)}; starting again in #{duration(backoff)}")
      |> Map.put(:backoff, min(backoff * 2, config.max_backoff))
      |> schedule_step(backoff)
    end
  end

  # A copy of a save that can't be read which serve.py made in this run's end (one that wasn't there before it)
  defp broken_copy(dir, before) do
    dir |> SeedFiles.broken_saves() |> MapSet.difference(before) |> Enum.max(fn -> nil end)
  end

  # Ending (a stop, a sleep)

  defp begin_end(gs, from, then) do
    gs = cancel_timer(%{gs | supervisor: nil, gen: gs.gen + 1, ending: %{from: from, then: then}})
    gs = stop_task(gs)

    cond do
      gs.ending == nil -> gs
      gs.run == nil -> complete_ending(gs)
      true -> ask_to_end(gs)
    end
  end

  defp cancel_timer(%__MODULE__{timer: nil} = gs), do: gs

  defp cancel_timer(gs) do
    _ = Process.cancel_timer(gs.timer)
    %{gs | timer: nil}
  end

  defp stop_task(%__MODULE__{task: nil} = gs), do: gs

  defp stop_task(%__MODULE__{task: {kind, task}} = gs) do
    result = Task.shutdown(task, :brutal_kill)
    task_stopped(kind, result, %{gs | task: nil})
  end

  # A preparation or a spawn cut off: no game server to ask (one forked meanwhile finds no socket and ends)
  defp task_stopped(:spawn, {:ok, {:ok, os_pid}}, gs) do
    _ = Processes.end_tree(os_pid, Processes.start_time(os_pid))
    finish_run(gs, nil)
  end

  defp task_stopped(:accept, {:ok, {:ok, socket}}, gs), do: connected(gs, socket)

  defp task_stopped(:accept, _result, gs) do
    # Not connected yet: nothing it has loaded to save
    gs |> kill_run() |> close_console() |> put_run(closed: true)
  end

  defp task_stopped(_kind, _result, gs), do: finish_run(gs, nil)

  # /exit on its console, and a kill after stop_timeout
  defp ask_to_end(gs) do
    gs = write_console(gs, "/exit")
    timer = Process.send_after(self(), {:stop_timeout, gs.gen}, gs.config.stop_timeout)
    gs |> put_run(stop_timer: timer) |> maybe_finish()
  end

  defp complete_ending(%__MODULE__{ending: %{from: from, then: then}} = gs) do
    gs = %{gs | ending: nil}

    {reply, gs} =
      case then do
        :stop -> {:ok, gs |> put_state(status: :stopped, since: nil) |> note("Stopped by an admin")}
        {:sleep, why, name} -> {true, gs |> put_state(status: :idle, seed: name, since: nil) |> note(why)}
      end

    GenServer.reply(from, reply)
    drain(gs)
  end

  # The console

  defp live?(nil), do: false
  defp live?(%{proc: %Processes{}}), do: true
  defp live?(%{mode: :socket, os_pid: os_pid, closed: closed}), do: is_integer(os_pid) and not closed
  defp live?(_run), do: false

  defp write_console(%__MODULE__{run: run} = gs, line) do
    cond do
      run.proc != nil ->
        _ = Processes.send_input(run.proc, [line, "\n"])
        gs

      run.socket != nil ->
        _ = :gen_tcp.send(run.socket, [line, "\n"])
        gs

      run.mode == :socket and not run.closed ->
        put_run(gs, input: run.input ++ [line])

      true ->
        gs
    end
  end

  # Helpers

  defp newest_seed(gs), do: SeedFiles.newest_seed(gs.config.data_dir)

  # Why seed must not be served now; nil: it may (also when that can't be asked)
  defp refusal_of(gs, seed) do
    case attempt(fn -> gs.config.refuse.(seed) end) do
      {:ok, refusal} when is_binary(refusal) -> refusal
      _ -> nil
    end
  end

  defp asks?(only_if, state), do: attempt(fn -> only_if.(state) end) == {:ok, true}

  defp callback(fun, seed) do
    _ = attempt(fn -> fun.(seed) end)
    :ok
  end

  defp attempt(fun) do
    {:ok, fun.()}
  rescue
    error -> {:error, Exception.message(error)}
  catch
    kind, reason -> {:error, Exception.format_banner(kind, reason)}
  end

  # A line about the server, from the gateway (cut like the server's, then masked)
  defp note(gs, text) do
    shown =
      text
      |> String.slice(0, Processes.max_log_line())
      |> LogSecrets.without_passwords()
      |> without_room_password(gs)

    Logger.info(shown)
    %{gs | log: LogBuffer.add(gs.log, "[gateway] " <> shown)}
  end

  # The line without this start's room password, wherever MultiServer (or a world) might print it
  defp without_room_password(line, gs) do
    case room_password_of(gs) do
      password when is_binary(password) and password != "" -> String.replace(line, password, "***")
      _ -> line
    end
  end

  defp room_password_of(%__MODULE__{run: %{room_password: password}}), do: password
  defp room_password_of(_gs), do: nil

  defp put_state(gs, fields), do: %{gs | state: struct!(gs.state, fields)}
  defp put_run(gs, fields), do: %{gs | run: Map.merge(gs.run, Map.new(fields))}

  defp code_text(nil), do: "an exit code that isn't known"
  defp code_text(code), do: "exit code #{code}"

  defp text(why) when is_binary(why), do: why
  defp text(why), do: inspect(why)

  defp duration(ms) when ms > 0 and rem(ms, 60_000) == 0, do: "#{div(ms, 60_000)}m"
  defp duration(ms) when ms >= 1000 and rem(ms, 1000) == 0, do: "#{div(ms, 1000)}s"
  defp duration(ms) when ms < 1000, do: "#{ms}ms"
  defp duration(ms), do: "#{ms / 1000}s"
end
