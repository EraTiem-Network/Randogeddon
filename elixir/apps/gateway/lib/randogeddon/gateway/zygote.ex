defmodule Randogeddon.Gateway.Zygote do
  @moduledoc """
  The zygote of one Archipelago release (`archipelago/zygote.py`): a Python process that imported serve.py's module,
  MultiServer and the release's worlds once, froze them (`gc.freeze()`) and forks a game server for each request, so
  that every game server of the release shares those pages in memory instead of importing them again (some hundred
  MB and seconds each). This GenServer owns its port: started through `Randogeddon.Gateway.Processes` as Archipelago's
  user (`ProcessUser`), without the gateway's secrets, in the release's directory.

  **Its kind** (`kind`), one zygote per release and kind:

    * `:game_servers` (the default): serve.py's main in each fork, `worlds: false` (the game servers' dictionaries
      hold what clients send: no fixed hash seed), out-of-memory score `ProcessUser.oom_game_server/0`.
    * `:logic`: logic_run.py's main in each fork (each session's logic, `Randogeddon.Gateway.Logic`), started with
      `worlds: true`: `PYTHONHASHSEED` is `Processes.worlds_hash_seed/0`, which a fork keeps (it is fixed when the
      interpreter starts) and needs to rebuild a seed's worlds as Generate.py built them; zygote.py is told so
      (`--hash-seed`) and ends at once without it. Its forks' environment has it too, and their score is
      `ProcessUser.oom_first/0` (a logic goes before a game server when memory is full).

  A zygote holds the worlds as they were when it started: after a change of a release's APWorlds its logic zygote is
  to be started again (`Randogeddon.Gateway.Logic` builds only seeds whose APWorlds are unchanged, but the worlds it
  forks with are the zygote's).

  **The protocol** (documented in full in zygote.py): one JSON object a line on its standard input (the requests) and
  output (its messages; its errors share that output: a line that isn't one of its messages is logged as its own).

      request  {"op": "spawn", "id": 1, "argv": [...], "env": {...}, "cwd": "...", "socket": "...", "oom_score": 800}
      message  {"event": "ready", "pid": ..., "frozen": ...}
               {"event": "spawned", "id": 1, "pid": ...}
               {"event": "refused", "id": 1, "error": "..."}
               {"event": "exit", "pid": ..., "status": 3}

  `spawn/3` sends a request and answers `{:ok, os_pid}` once the zygote forked (the child is checked to be the
  zygote's: its parent in `/proc`, or gone already), or an error. A game server's end is sent to the process named
  in `notify` (the spawner by default) as `{:zygote_exit, zygote, os_pid, status}`: its exit code, or 128 plus the
  signal that ended it. The environment a fork gets is the one `Processes` gives its processes
  (`Processes.child_environment/2`: the kept variables, Python's own, the request's extra ones).

  **Its end.** A zygote that ends (a crash, a kill) leaves the game servers it forked running: each is in a session of
  its own and holds its own connection to the gateway (the zygote is started with `keep_sessions: true`, so not even
  its port's end reaches them); their ends are then not said here (the game server sees its connection close). Its
  requests waiting for an answer get `{:error, :zygote_ended}`, and it is started again here after a pause (1 s,
  doubling up to 30 s; from 1 s again after a run of a minute). This GenServer itself, if it crashes, is started again
  by its supervisor, the game servers untouched.
  """

  use GenServer

  import Kernel, except: [spawn: 3]

  require Logger

  alias Randogeddon.Gateway.Confine
  alias Randogeddon.Gateway.LineReader
  alias Randogeddon.Gateway.Processes
  alias Randogeddon.Gateway.ProcessUser

  # How long a spawn waits for its answer by default: the first waits for the zygote's imports (Archipelago's worlds)
  @spawn_timeout 300_000
  @restart_first 1_000
  @restart_max 30_000
  # A run this long resets the pause before the next start
  @ran_long 60_000

  # A process ID the zygote may name: never the kernel's (0) or init's (1)
  defguardp is_os_pid(pid) when is_integer(pid) and pid > 1

  @typedoc "What its forks are: game servers (serve.py) or each session's logic (logic_run.py)."
  @type kind :: :game_servers | :logic

  @typedoc """
  `start_link/1`'s options: `python` (the program, required), `home` (the release's directory, required: the
  zygote's working directory and its forks' by default), `kind` (`kind/0`, `:game_servers` by default), `script`
  (zygote.py, relative to `home` or absolute; `"zygote.py"`), `serve` (the module each fork runs: `"serve"`, for the
  logic `"logic_run"`), `preload` (modules imported before the forks, `["worlds"]`), `user` (default: the
  application's `:process_user`; `nil`: the gateway's own), `version` (the release's, for its log and its child
  spec's id), `name`.
  """
  @type option ::
          {:python, String.t()}
          | {:home, Path.t()}
          | {:kind, kind()}
          | {:script, Path.t()}
          | {:serve, String.t()}
          | {:preload, [String.t()]}
          | {:user, ProcessUser.t() | nil}
          | {:version, String.t()}
          | {:name, GenServer.name()}

  @typedoc """
  A game server (or a logic run) to fork: its script's arguments (`argv`), the extra environment variables (`env`),
  its directory (`cwd`; `nil`: the zygote's `home`), what it may reach (`confine`), the Unix socket it connects to (`socket`) and its out-of-memory
  score (`oom_score`; when not given the kind's: `ProcessUser.oom_game_server/0`, for the logic
  `ProcessUser.oom_first/0`).
  """
  @type request :: %{
          required(:argv) => [String.t()],
          required(:socket) => Path.t(),
          optional(:env) => %{optional(String.t()) => String.t()},
          optional(:cwd) => Path.t() | nil,
          optional(:confine) => Confine.t() | nil,
          optional(:oom_score) => integer()
        }

  @doc "The zygote's GenServer (its port started at once)."
  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts) do
    case Keyword.fetch(opts, :name) do
      {:ok, name} -> GenServer.start_link(__MODULE__, opts, name: name)
      :error -> GenServer.start_link(__MODULE__, opts)
    end
  end

  @doc "One per release and kind under a supervisor: its id names both."
  @spec child_spec([option()]) :: Supervisor.child_spec()
  def child_spec(opts) do
    release = Keyword.get(opts, :version, Keyword.get(opts, :home))
    %{id: {__MODULE__, release, Keyword.get(opts, :kind, :game_servers)}, start: {__MODULE__, :start_link, [opts]}}
  end

  @doc """
  Forks a game server (`request/0`); `{:ok, os_pid}` once forked. Its end goes to `notify` (default: the caller) as
  `{:zygote_exit, zygote, os_pid, status}`. Waits `timeout` ms at most (default 5 min: the zygote's imports first).
  """
  @spec spawn(GenServer.server(), request(), keyword()) :: {:ok, pos_integer()} | {:error, term()}
  def spawn(zygote, request, opts \\ []) do
    notify = Keyword.get(opts, :notify, self())
    timeout = Keyword.get(opts, :timeout, @spawn_timeout)
    GenServer.call(zygote, {:spawn, request, notify, timeout}, timeout + 5_000)
  catch
    :exit, {reason, _call} -> {:error, {:zygote_unavailable, reason}}
  end

  @doc "The zygote's OS pid while it runs; `nil` between a crash and its next start."
  @spec os_pid(GenServer.server()) :: pos_integer() | nil
  def os_pid(zygote), do: GenServer.call(zygote, :os_pid)

  @doc "Whether the zygote has done its imports (it takes requests before, and answers them after)."
  @spec ready?(GenServer.server()) :: boolean()
  def ready?(zygote), do: GenServer.call(zygote, :ready?)

  @impl GenServer
  @spec init([option()]) :: {:ok, map(), {:continue, :start}}
  def init(opts) do
    # A port that ends abnormally (its pipe broken) is an exit signal: seen as the zygote's end, not this server's
    Process.flag(:trap_exit, true)
    user = Keyword.get_lazy(opts, :user, fn -> Application.get_env(:gateway, :process_user) end)
    kind = Keyword.get(opts, :kind, :game_servers)

    state = %{
      python: Keyword.fetch!(opts, :python),
      home: Keyword.fetch!(opts, :home),
      kind: kind,
      script: Keyword.get(opts, :script, "zygote.py"),
      serve: Keyword.get(opts, :serve, if(kind == :logic, do: "logic_run", else: "serve")),
      preload: Keyword.get(opts, :preload, ["worlds"]),
      user: user,
      version: Keyword.get(opts, :version, Path.basename(Keyword.fetch!(opts, :home))),
      proc: nil,
      reader: LineReader.new(Processes.max_log_line()),
      ready: false,
      started_at: nil,
      next_id: 1,
      pending: %{},
      children: %{},
      restart: @restart_first
    }

    {:ok, state, {:continue, :start}}
  end

  @impl GenServer
  @spec handle_continue(:start, map()) :: {:noreply, map()}
  def handle_continue(:start, state), do: {:noreply, start_zygote(state)}

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()} | {:noreply, map()}
  def handle_call(:os_pid, _from, state), do: {:reply, state.proc && state.proc.os_pid, state}
  def handle_call(:ready?, _from, state), do: {:reply, state.ready, state}

  def handle_call({:spawn, _request, _notify, _timeout}, _from, %{proc: nil} = state) do
    {:reply, {:error, :zygote_down}, state}
  end

  def handle_call({:spawn, request, notify, timeout}, from, state) do
    id = state.next_id
    state = %{state | next_id: id + 1}

    case Processes.send_input(state.proc, [JSON.encode!(request_message(state, id, request)), "\n"]) do
      :ok ->
        timer = Process.send_after(self(), {:spawn_timeout, id}, timeout)
        {:noreply, put_in(state.pending[id], {from, notify, timer})}

      {:error, :closed} ->
        {:reply, {:error, :zygote_down}, state}
    end
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info({port, {:data, data}}, %{proc: %Processes{port: port}} = state) do
    {lines, reader} = LineReader.feed(state.reader, data)
    {:noreply, Enum.reduce(lines, %{state | reader: reader}, &message/2)}
  end

  def handle_info({port, {:exit_status, status}}, %{proc: %Processes{port: port}} = state) do
    state = Enum.reduce(LineReader.finish(state.reader), state, &message/2)
    {:noreply, ended(state, status)}
  end

  def handle_info({:EXIT, port, reason}, %{proc: %Processes{port: port}} = state), do: {:noreply, ended(state, reason)}

  def handle_info({:spawn_timeout, id}, state) do
    case Map.pop(state.pending, id) do
      {{from, _notify, _timer}, pending} ->
        GenServer.reply(from, {:error, :timeout})
        {:noreply, %{state | pending: pending}}

      {nil, _pending} ->
        {:noreply, state}
    end
  end

  def handle_info(:restart, %{proc: nil} = state), do: {:noreply, start_zygote(state)}
  def handle_info(_message, state), do: {:noreply, state}

  @impl GenServer
  @spec terminate(term(), map()) :: :ok
  def terminate(_reason, %{proc: %Processes{port: port}}) do
    # Its input closed: the zygote ends by itself, its game servers run on
    _ = Port.info(port) && Port.close(port)
    :ok
  catch
    :error, _ -> :ok
  end

  def terminate(_reason, _state), do: :ok

  defp start_zygote(state) do
    preload = Enum.flat_map(state.preload, &["--preload", &1])
    command = [state.python, state.script, "--serve", state.serve | preload] ++ kind_arguments(state.kind)
    worlds = state.kind == :logic
    own = [oom_score: oom_score(state.kind), user: state.user, confine: Confine.zygote(state.kind)]
    opts = [input: true, keep_sessions: true, worlds: worlds] ++ own

    case Processes.start(command, state.home, opts) do
      {:ok, proc} ->
        Logger.info("#{label(state)} started (#{proc.os_pid})")
        reader = LineReader.new(Processes.max_log_line())
        %{state | proc: proc, reader: reader, ready: false, started_at: System.monotonic_time(:millisecond)}

      {:error, reason} ->
        Logger.error("#{label(state)} not started: #{inspect(reason)}")
        schedule_restart(state)
    end
  end

  # The logic's zygote must have the worlds' hash seed (zygote.py ends without it), its forks are named so
  defp kind_arguments(:logic), do: ["--hash-seed", Processes.worlds_hash_seed(), "--what", "logic"]
  defp kind_arguments(_kind), do: []

  defp oom_score(:logic), do: ProcessUser.oom_first()
  defp oom_score(_kind), do: ProcessUser.oom_game_server()

  defp label(%{kind: :logic, version: version}), do: "Logic zygote of Archipelago #{version}"
  defp label(%{version: version}), do: "Zygote of Archipelago #{version}"

  defp schedule_restart(state) do
    _ = Process.send_after(self(), :restart, state.restart)
    %{state | restart: min(state.restart * 2, @restart_max)}
  end

  defp ended(state, how) do
    Logger.warning("#{label(state)} ended (#{inspect(how)}); its forks run on")

    Enum.each(state.pending, fn {_id, {from, _notify, timer}} ->
      _ = Process.cancel_timer(timer)
      GenServer.reply(from, {:error, :zygote_ended})
    end)

    ran = state.started_at && System.monotonic_time(:millisecond) - state.started_at
    restart = if ran && ran >= @ran_long, do: @restart_first, else: state.restart
    schedule_restart(%{state | proc: nil, ready: false, pending: %{}, children: %{}, restart: restart})
  end

  defp request_message(state, id, request) do
    extra = Map.get(request, :env, %{})
    # As its own user only, like `Processes.start/3`
    confine = if state.user, do: Map.get(request, :confine)
    env_opts = [user: state.user, extra: extra, worlds: state.kind == :logic, confine: confine]

    %{
      "op" => "spawn",
      "id" => id,
      "argv" => request.argv,
      "env" => Processes.child_environment(System.get_env(), env_opts),
      "cwd" => Map.get(request, :cwd) || state.home,
      "socket" => request.socket,
      "oom_score" => Map.get(request, :oom_score, oom_score(state.kind)),
      "confine" => confine && Confine.spec(confine)
    }
  end

  defp message(line, state) do
    case decode(line) do
      {:ready, pid, frozen} ->
        Logger.info("#{label(state)} ready (#{pid}, #{inspect(frozen)} objects frozen)")
        %{state | ready: true}

      {:spawned, id, pid} ->
        answer(state, id, pid)

      {:refused, id, error} ->
        refused(state, id, error)

      {:exit, pid, status} ->
        child_ended(state, pid, status)

      :other ->
        Logger.info("[zygote #{state.version}] #{line}")
        state
    end
  end

  defp decode("{" <> _ = line) do
    case JSON.decode(line) do
      {:ok, %{"event" => event} = message} -> event(event, message)
      _ -> :other
    end
  end

  defp decode(_line), do: :other

  defp event("ready", %{"pid" => pid, "frozen" => frozen}) when is_os_pid(pid), do: {:ready, pid, frozen}
  defp event("spawned", %{"id" => id, "pid" => pid}) when is_integer(id) and is_os_pid(pid), do: {:spawned, id, pid}
  defp event("refused", %{"id" => id, "error" => error}), do: {:refused, id, error}
  defp event("exit", %{"pid" => pid, "status" => status}) when is_os_pid(pid), do: {:exit, pid, status_of(status)}
  defp event(_event, _message), do: :other

  defp status_of(status) when is_integer(status), do: status
  defp status_of(_status), do: nil

  # The answer to request id: the child is the zygote's (its parent), or gone already (its end is said next)
  defp answer(state, id, pid) do
    case Map.pop(state.pending, id) do
      {{from, notify, timer}, pending} ->
        _ = Process.cancel_timer(timer)
        state = %{state | pending: pending}

        if own_child?(state, pid) do
          GenServer.reply(from, {:ok, pid})
          put_in(state.children[pid], notify)
        else
          Logger.warning("#{label(state)}: #{pid} said to be forked isn't its child")
          GenServer.reply(from, {:error, {:not_a_child, pid}})
          state
        end

      {nil, _pending} ->
        state
    end
  end

  defp own_child?(%{proc: %Processes{os_pid: zygote}}, pid) do
    case Processes.parent_of(pid) do
      {:ok, ^zygote} -> true
      {:ok, _other} -> false
      :error -> true
    end
  end

  defp refused(state, id, error) do
    case Map.pop(state.pending, id) do
      {{from, _notify, timer}, pending} ->
        _ = Process.cancel_timer(timer)
        GenServer.reply(from, {:error, {:refused, to_string(error)}})
        %{state | pending: pending}

      {nil, _pending} ->
        Logger.warning("#{label(state)} refused a request: #{inspect(error)}")
        state
    end
  end

  defp child_ended(state, pid, status) do
    case Map.pop(state.children, pid) do
      {nil, _children} ->
        state

      {notify, children} ->
        send(notify, {:zygote_exit, self(), pid, status})
        %{state | children: children}
    end
  end
end
