defmodule Randogeddon.Gateway.PopTrackers do
  @moduledoc """
  The PopTrackers running, one per slot, by a key of the caller's, `<session>/<slot>`: `view/4` starts one where none
  runs and gives what it reported last; `stop_idle/1` ends those not asked for for the idle time, `stop_session/2` a
  session's (its game server ended or sleeps). The packs' own logic from PopTracker itself: a pinned, unchanged release
  of PopTracker (GPL-3.0-only, fetched by the gateway's image), run as a program of its own without a screen, on a copy
  of the pack with our Lua file before the pack's own `init.lua` (`Randogeddon.Gateway.PackRunCopy`), connected as a
  tracker of the slot to the gateway's forwarding entry (`Randogeddon.Gateway.PopTrackerEntry`), printing each section's
  state, the item grids' items and the tabs it switches to on its output, which is read here
  (`Randogeddon.Gateway.PopTrackers.State`).

  This GenServer owns every run's port (`Randogeddon.Gateway.Processes`): it reads their output as it comes, one line
  at a time, and sees their ends.

  **Its key.** Each run has a key of its own, made at its start: PopTracker connects with it in its entry's path
  (`entry_url`), and the entry lets in one connection with it (`enter/2`), for the run's slot alone. When that
  connection ends the run ends too (`left/3`), and its key is forgotten with it: a key works once, and only while its
  run lasts.

  **Failures.** A run failed where it ended by itself (its process, or its connection while its game server runs on),
  didn't connect and report within `start_millis/0`, reported and then fell silent for `stale_millis/0`, wasn't let in
  by the game server, or asked a question on its console (`asks_on_console?/1`: ended as its line is read, and counted
  right there): the failure is logged as a warning with why, and with the run's last lines of output
  (`Randogeddon.Gateway.PopTrackers.Output`). Its slot's failures in a row are counted, and its next run waits
  `retry_wait/1` (longer after each), for a viewer's question as well; a run that worked (`worked_millis/0`) ends the
  count, and so does another launch for the slot (another pack, variant or preparation of it starts at once). A run
  the gateway ends itself (`stop/2`, `stop_session/2`, `stop_idle/1`, `stop_all/1`, another launch, room at the cap)
  or whose game server went away didn't fail, and nothing of its output is logged.

  Options (`t:option/0`): `config` (`Randogeddon.Gateway.Config.PopTracker`, required), `homes` (the runs' homes'
  folder, required), `clock` (ms), `entry_url` (a run's key to its entry's address; default the configured port's on
  127.0.0.1, which the gateway gives once its entry listens), `warn` (where a failure's lines go, each one line;
  default `Logger.warning/1`), `start` (starts the program: `(command, home) -> {:ok, Processes.t()} | {:error, why}`;
  default `start_pop_tracker/3`; the tests give stand-ins), `user` (Archipelago's user, who runs it and gets its home;
  default the application's `:process_user`), `sweep_every` (ms between the `stop_idle/1` sweeps; default 60 000; `nil`:
  none), `name`.

  A stop ends the process's tree at once (`Processes.end_tree/1`: SIGKILL).
  """

  use GenServer

  require Logger

  alias Randogeddon.Gateway.Config
  alias Randogeddon.Gateway.Confine
  alias Randogeddon.Gateway.LineReader
  alias Randogeddon.Gateway.PopTrackers.Output
  alias Randogeddon.Gateway.PopTrackers.State
  alias Randogeddon.Gateway.Processes
  alias Randogeddon.Gateway.ProcessUser

  # How long a run may take to connect and report first (PopTracker loads the pack, then connects)
  @start_millis 60_000
  # The wait after a slot's first failure in a row, doubled after each further one up to the cap
  @retry_millis 60_000
  @retry_cap_millis 1_800_000
  # A run that still reported this long after its start worked: its failure after it is the first in a row again
  @worked_millis 600_000
  # A slot's failures in a row are forgotten this long after the last one
  @failures_kept_millis 2 * @retry_cap_millis
  # A run that reported is stale (failed) once it wrote no state line for this long (our Lua writes one at least
  # every QUIET_FRAMES frames, 30 s at 4 fps)
  @stale_millis 120_000
  # How long a failed run's output is read on after its end, for its last lines
  @drain_millis 300
  # A viewer's question within this long keeps a run from being stopped for another slot's
  @busy_millis 30_000
  # The background starts none while this many runs are still starting
  @background_starts 2
  # A line longer than this is cut (characters); an RG-ITEMS line of 4 000 items stays whole
  @max_line 2_000_000
  @console_questions ["y/n:", "[O]kay/[C]ancel:", "[Y]es/[N]o/[C]ancel:"]
  @max_question_line 40
  @asked_on_console "it asked a question on its console (nobody answers there)"
  @no_certificates "/nonexistent"
  @path "poptracker"

  @typedoc """
  What a slot's PopTracker runs with: its session, the slot's name, the pack's ID, the pack's copy and variant, and its
  preparation's `stamp` (another one starts it anew).
  """
  @type launch :: %{
          session: String.t(),
          slot: String.t(),
          pack: String.t(),
          copy: Path.t(),
          variant: String.t(),
          stamp: String.t()
        }

  @typedoc "What a status of a slot's PopTracker is (of those `view/4` gives)."
  @type status :: :running | :starting | :no_poptracker | :busy | :failed

  @typedoc "A slot's PopTracker as it is now: its status, its pack, and what it reported last (running only)."
  @type view :: %{status: status(), pack: String.t() | nil, state: State.t() | nil}

  @typedoc "The slot a run's key lets in (`enter/2`)."
  @type entered :: %{key: String.t(), session: String.t(), slot: String.t()}

  @type option ::
          {:config, Config.PopTracker.t()}
          | {:homes, Path.t()}
          | {:clock, (-> integer())}
          | {:entry_url, (String.t() -> String.t())}
          | {:warn, (String.t() -> any())}
          | {:start, (nonempty_list(String.t()), Path.t() -> {:ok, Processes.t()} | {:error, term()})}
          | {:user, ProcessUser.t() | nil}
          | {:sweep_every, pos_integer() | nil}
          | {:name, GenServer.name()}

  @doc "How long a run may take to connect and report first (ms)."
  @spec start_millis() :: pos_integer()
  def start_millis, do: @start_millis

  @doc "The wait after a slot's first failure in a row (ms)."
  @spec retry_millis() :: pos_integer()
  def retry_millis, do: @retry_millis

  @doc "The longest wait after failures in a row (ms)."
  @spec retry_cap_millis() :: pos_integer()
  def retry_cap_millis, do: @retry_cap_millis

  @doc "How long after its start a run that still reports worked (ms)."
  @spec worked_millis() :: pos_integer()
  def worked_millis, do: @worked_millis

  @doc "How long a slot's failures in a row are kept after the last one (ms)."
  @spec failures_kept_millis() :: pos_integer()
  def failures_kept_millis, do: @failures_kept_millis

  @doc "How long a run that reported may write no state line (ms)."
  @spec stale_millis() :: pos_integer()
  def stale_millis, do: @stale_millis

  @doc "How long a viewer's question keeps a run from being stopped for another slot's (ms)."
  @spec busy_millis() :: pos_integer()
  def busy_millis, do: @busy_millis

  @doc "How many runs still starting hold off the background's starts."
  @spec background_starts() :: pos_integer()
  def background_starts, do: @background_starts

  @doc "The failure of a run that asked a question on its console."
  @spec asked_on_console() :: String.t()
  def asked_on_console, do: @asked_on_console

  @doc "A path that is nothing: where PopTracker is told its certificates are (`environment/1`)."
  @spec no_certificates() :: String.t()
  def no_certificates, do: @no_certificates

  @doc "The first part of the entry's path; the run's key is the second."
  @spec path() :: String.t()
  def path, do: @path

  @doc """
  The wait before a slot's next run after `failures` in a row: a minute after the first, doubled after each further
  one, half an hour at most.
  """
  @spec retry_wait(integer()) :: pos_integer()
  def retry_wait(failures) do
    shift = failures |> Kernel.-(1) |> max(0) |> min(20)
    min(Bitwise.bsl(@retry_millis, shift), @retry_cap_millis)
  end

  @doc """
  Whether `line` of PopTracker's output is a question on its console, which nobody answers (its input is closed): one
  of PopTracker's prompts alone on its line. PopTracker 0.36.0 asked again and again, at once, without end.
  """
  @spec asks_on_console?(String.t()) :: boolean()
  def asks_on_console?(line) do
    not longer?(line, @max_question_line) and String.trim(line) in @console_questions
  end

  defp longer?(text, 0), do: text != ""
  defp longer?(<<_c::utf8, rest::binary>>, n), do: longer?(rest, n - 1)
  defp longer?(_text, _n), do: false

  @doc """
  What PopTracker's environment gets besides `Randogeddon.Gateway.Processes.start/3`'s: its own `home`, SDL without a
  screen or sound, and no certificates (`SSL_CERT_FILE`, `SSL_CERT_DIR` naming `no_certificates/0`). Without its own
  bundle (removed in the image) it would take the system's, read its community pack list and each pack's updates at
  every start, and where it finds one ask on its console, without end; with none, no HTTPS request gets through and it
  runs on. It needs none: its one connection is the forwarding entry's, `ws://127.0.0.1`.
  """
  @spec environment(Path.t()) :: %{optional(String.t()) => String.t()}
  def environment(home) do
    %{
      "HOME" => home,
      "SDL_VIDEODRIVER" => "dummy",
      "SDL_AUDIODRIVER" => "dummy",
      "SSL_CERT_FILE" => @no_certificates,
      "SSL_CERT_DIR" => @no_certificates
    }
  end

  @doc """
  PopTracker as Archipelago's processes run (`Processes.start/3`: as `user`, no secret in its environment; the
  variables it adds pass that filter), in its program's folder, with `environment/1`, first to go when memory is full;
  it reaches its home, the pack's copy (the command's last) and the entry's port (`--ap-host`), nothing else.
  """
  @spec start_pop_tracker(nonempty_list(String.t()), Path.t(), ProcessUser.t() | nil) ::
          {:ok, Processes.t()} | {:error, term()}
  def start_pop_tracker([program | _] = command, home, user) do
    confine = %Confine{network: network(command), write: [home], read: [List.last(command)]}
    opts = [extra: environment(home), oom_score: ProcessUser.oom_first(), user: user, confine: confine]
    Processes.start(command, Path.dirname(program), opts)
  end

  defp network(command) do
    at = Enum.find_index(command, &(&1 == "--ap-host"))

    case at && URI.parse(Enum.at(command, at + 1)) do
      %URI{port: port} when is_integer(port) -> {:connect, port}
      _none -> :none
    end
  end

  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts), do: GenServer.start_link(__MODULE__, opts, Keyword.take(opts, [:name]))

  @doc "Whether a program is set: without one no pack's logic is run."
  @spec enabled?(GenServer.server()) :: boolean()
  def enabled?(server), do: GenServer.call(server, :enabled)

  @doc "The command a slot's PopTracker runs with: its pack's copy, variant, and the entry with its run's `secret`."
  @spec command(GenServer.server(), launch(), String.t()) :: [String.t()]
  def command(server, launch, secret), do: GenServer.call(server, {:command, launch, secret})

  @doc """
  `key`'s PopTracker as it is now: running (connected, and reported since: its state), starting, or why not; started
  first where none runs, or anew where its `launch` changed, its slot's wait after its last failure is over
  (`retry_wait/1`; at once for another launch than the one that failed), and there is room (the config's `at_once`).
  One that failed by now is ended and counted.

  `background`: the tracker's own regular question, nobody looking (it keeps the dashboard's available checks). It
  never stops another run: at the cap it is `:busy`, and while `background_starts/0` runs are still starting it starts
  none either (`:starting`). A viewer's question (the web app's map) at the cap stops a run no viewer asked for within
  `busy_millis/0` (one only the background asked for first, else the one a viewer asked for longest ago); where every
  run had a viewer that lately, it is `:busy`.
  """
  @spec view(GenServer.server(), String.t(), launch(), boolean()) :: view()
  def view(server, key, launch, background \\ false),
    do: GenServer.call(server, {:view, key, launch, background}, 30_000)

  @doc """
  The run whose key `secret` is, for its one connection (the forwarding entry's): its slot; `nil` where no run has that
  key (any more), its process ended, or its connection came in already.
  """
  @spec enter(GenServer.server(), String.t()) :: entered() | nil
  def enter(server, secret), do: GenServer.call(server, {:enter, secret})

  @doc "The connection of the run whose key `secret` is was let in by the game server (`Connected`)."
  @spec connected(GenServer.server(), String.t()) :: :ok
  def connected(server, secret), do: GenServer.call(server, {:connected, secret})

  @doc "The game server refused the connection of the run whose key `secret` is (`why`): it failed."
  @spec refused(GenServer.server(), String.t(), String.t()) :: :ok
  def refused(server, secret, why), do: GenServer.call(server, {:refused, secret, why}, 30_000)

  @doc """
  The connection of the run whose key `secret` is ended: so does the run. `failure`: why it failed (it ended by itself:
  PopTracker's side, or the game server's while that runs on); `nil`: not the run's doing (its game server went away,
  or didn't run), it is started anew at the next look; but one that asked a question on its console failed for that.
  Nothing where the run was ended already (by the gateway: its connection ends after that).
  """
  @spec left(GenServer.server(), String.t(), String.t() | nil) :: :ok
  def left(server, secret, failure), do: GenServer.call(server, {:left, secret, failure}, 30_000)

  @doc "Ends `key`'s PopTracker, if one runs (not a failure); its key is forgotten."
  @spec stop(GenServer.server(), String.t()) :: :ok
  def stop(server, key), do: GenServer.call(server, {:stop, key})

  @doc """
  Ends session `session`'s PopTrackers (its game server ended, or sleeps): not their failure. Their slots' failures in
  a row stay (a pack that fails fails again once the game server is woken).
  """
  @spec stop_session(GenServer.server(), String.t()) :: :ok
  def stop_session(server, session), do: GenServer.call(server, {:stop_session, session})

  @doc """
  Ends those not asked for (by a viewer or the background, the later of the two) for the idle time; of the others,
  those that failed by now (ended by themselves, starting too long, silent too long) fail. Forgets the failures in a
  row of slots without a new one for `failures_kept_millis/0`.
  """
  @spec stop_idle(GenServer.server()) :: :ok
  def stop_idle(server), do: GenServer.call(server, :stop_idle, 60_000)

  @doc "Ends all of them (the gateway's stop)."
  @spec stop_all(GenServer.server()) :: :ok
  def stop_all(server), do: GenServer.call(server, :stop_all, 60_000)

  @doc "How many run now (their processes alive)."
  @spec running(GenServer.server()) :: non_neg_integer()
  def running(server), do: GenServer.call(server, :running)

  # ------------------------------------------------------------------------------------------------------- server

  @impl GenServer
  @spec init([option()]) :: {:ok, map()}
  def init(opts) do
    config = Keyword.fetch!(opts, :config)
    user = Keyword.get_lazy(opts, :user, fn -> Application.get_env(:gateway, :process_user) end)
    sweep_every = Keyword.get(opts, :sweep_every, 60_000)
    _ = if sweep_every, do: Process.send_after(self(), :sweep, sweep_every)

    state = %{
      config: config,
      homes: Path.expand(Keyword.fetch!(opts, :homes)),
      clock: Keyword.get(opts, :clock, fn -> System.system_time(:millisecond) end),
      entry_url: Keyword.get(opts, :entry_url, fn secret -> "ws://127.0.0.1:#{config.port}/#{@path}/#{secret}" end),
      warn: Keyword.get(opts, :warn, fn line -> Logger.warning(line) end),
      start: Keyword.get(opts, :start, fn command, home -> start_pop_tracker(command, home, user) end),
      user: user,
      sweep_every: sweep_every,
      runs: %{},
      by_secret: %{},
      ports: %{},
      failed: %{}
    }

    {:ok, state}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()}
  def handle_call(:enabled, _from, state), do: {:reply, enabled(state), state}
  def handle_call({:command, launch, secret}, _from, state), do: {:reply, run_command(state, launch, secret), state}

  def handle_call({:view, key, launch, background}, _from, state) do
    if enabled(state) do
      {view, state} = look(state, key, launch, background)
      {:reply, view, state}
    else
      {:reply, %{status: :no_poptracker, pack: nil, state: nil}, state}
    end
  end

  def handle_call({:enter, secret}, _from, state) do
    case run_of(state, secret) do
      %{alive: true, entered: false} = run ->
        state = put_run(state, %{run | entered: true})
        {:reply, %{key: run.key, session: run.launch.session, slot: run.launch.slot}, state}

      _other ->
        {:reply, nil, state}
    end
  end

  def handle_call({:connected, secret}, _from, state) do
    case run_of(state, secret) do
      nil -> {:reply, :ok, state}
      run -> {:reply, :ok, put_run(state, %{run | connected_at: state.clock.()})}
    end
  end

  def handle_call({:refused, secret, why}, _from, state) do
    case run_of(state, secret) do
      nil -> {:reply, :ok, state}
      run -> {:reply, :ok, state |> fail(run, "the game server refused it: #{why}", true) |> elem(1)}
    end
  end

  def handle_call({:left, secret, failure}, _from, state) do
    case run_of(state, secret) do
      nil -> {:reply, :ok, state}
      %{asked_on_console: false} = run when failure == nil -> {:reply, :ok, end_run(state, run.key)}
      run -> {:reply, :ok, state |> fail(run, failure || @asked_on_console, true) |> elem(1)}
    end
  end

  def handle_call({:stop, key}, _from, state), do: {:reply, :ok, end_run(state, key)}

  def handle_call({:stop_session, session}, _from, state) do
    keys = for {key, run} <- state.runs, run.launch.session == session, do: key
    {:reply, :ok, Enum.reduce(keys, state, &end_run(&2, &1))}
  end

  def handle_call(:stop_idle, _from, state), do: {:reply, :ok, sweep(state)}
  def handle_call(:stop_all, _from, state), do: {:reply, :ok, stop_every(state)}
  def handle_call(:running, _from, state), do: {:reply, Enum.count(state.runs, fn {_key, run} -> run.alive end), state}

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info({port, {:data, data}}, state) when is_port(port) do
    case run_at(state, port) do
      nil -> {:noreply, state}
      run -> {:noreply, output(state, run, data)}
    end
  end

  def handle_info({port, {:exit_status, status}}, state) when is_port(port) do
    case run_at(state, port) do
      nil -> {:noreply, state}
      run -> {:noreply, ended(state, run, status)}
    end
  end

  def handle_info(:sweep, state) do
    _ = Process.send_after(self(), :sweep, state.sweep_every)
    {:noreply, sweep(state)}
  end

  def handle_info(_message, state), do: {:noreply, state}

  # --------------------------------------------------------------------------------------------------------- view

  defp enabled(state), do: String.trim(state.config.binary) != ""

  defp run_command(state, launch, secret) do
    variant = if launch.variant == "", do: [], else: ["--pack-variant", launch.variant]
    [state.config.binary | variant] ++ ["--ap-host", state.entry_url.(secret), "--ap-slot", launch.slot, launch.copy]
  end

  defp look(state, key, launch, background) do
    now = state.clock.()

    state =
      case state.failed[key] do
        %{launch: failed} when failed != launch -> %{state | failed: Map.delete(state.failed, key)}
        _same -> state
      end

    case state.runs[key] do
      nil -> look_anew(state, key, launch, background, now)
      %{launch: running} = run when running == launch -> look_at(state, run, background, now)
      _other -> state |> end_run(key) |> look_anew(key, launch, background, now)
    end
  end

  defp look_at(state, run, background, now) do
    run = asked(run, background, now)
    state = put_run(state, run)

    case failure(run, now) do
      nil -> {seen_view(run), state}
      why -> fail(state, run, why, true)
    end
  end

  defp seen_view(run) do
    if reported?(run),
      do: %{status: :running, pack: run.launch.pack, state: run.state},
      else: %{status: :starting, pack: run.launch.pack, state: nil}
  end

  defp look_anew(state, key, launch, background, now) do
    cap = max(state.config.at_once, 1)
    starting = Enum.count(state.runs, fn {_key, run} -> not reported?(run) end)

    cond do
      waits?(state.failed[key], now) -> {status(:failed, launch), state}
      background and map_size(state.runs) >= cap -> {status(:busy, launch), state}
      background and starting >= @background_starts -> {status(:starting, launch), state}
      true -> room_then_start(state, key, launch, background, now, cap)
    end
  end

  defp waits?(%{until: until}, now), do: now < until
  defp waits?(nil, _now), do: false

  defp status(status, launch), do: %{status: status, pack: launch.pack, state: nil}

  defp room_then_start(state, key, launch, background, now, cap) do
    case room(state, now, cap) do
      {:ok, state} -> start_run(state, key, launch, background, now)
      :busy -> {status(:busy, launch), state}
    end
  end

  # Room at the cap: the run no viewer asked for lately, one only the background asked for first, else the one a
  # viewer asked for longest ago, stopped
  defp room(state, now, cap) do
    if map_size(state.runs) < cap do
      {:ok, state}
    else
      candidates = for {_key, run} <- state.runs, not viewed_lately?(run, now), do: run

      case candidates do
        [] -> :busy
        _some -> state |> end_run(Enum.min_by(candidates, &idleness/1).key) |> room(now, cap)
      end
    end
  end

  defp idleness(%{viewed: nil} = run), do: {0, 0, seen(run)}
  defp idleness(run), do: {1, run.viewed, seen(run)}

  defp start_run(state, key, launch, background, now) do
    case launch_run(state, key, launch, now) do
      {:ok, run} ->
        Logger.info("PopTracker started for #{key} (pack #{launch.pack})")
        run = asked(run, background, now)
        port = run.process.port

        state = %{
          state
          | runs: Map.put(state.runs, key, run),
            by_secret: Map.put(state.by_secret, run.secret, key),
            ports: Map.put(state.ports, port, key)
        }

        {status(:starting, launch), state}

      {:error, why} ->
        {status(:failed, launch), counted(state, key, launch, "it didn't start: #{why}", nil)}
    end
  end

  defp asked(run, true, now), do: %{run | asked: now}
  defp asked(run, false, now), do: %{run | viewed: now}

  # Its home made anew (PopTracker's settings: no update check, its frame rate), its key, its process
  defp launch_run(state, key, launch, now) do
    home = Path.join(state.homes, Regex.replace(~r/[^A-Za-z0-9_.-]/, key, "_"))
    _ = File.rm_rf(home)
    settings = Path.join(home, ".config/PopTracker")
    File.mkdir_p!(settings)
    fps = state.config.fps

    File.write!(
      Path.join(settings, "PopTracker.json"),
      ~s({"format_version": 1, "check_for_updates": false, "fps_limit": #{fps}, "software_fps_limit": #{fps}})
    )

    _ = if state.user, do: Enum.each([settings, Path.dirname(settings), home], &ProcessUser.share(state.user, &1))
    secret = 32 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)

    case state.start.(run_command(state, launch, secret), home) do
      {:ok, %Processes{} = process} -> {:ok, new_run(key, launch, secret, process, now)}
      {:error, reason} -> {:error, reason_text(reason)}
    end
  rescue
    error -> {:error, Exception.message(error)}
  end

  defp reason_text(reason) when is_binary(reason), do: reason
  defp reason_text(reason), do: inspect(reason)

  defp new_run(key, launch, secret, process, now) do
    %{
      key: key,
      launch: launch,
      secret: secret,
      process: process,
      started: now,
      state: %State{},
      output: Output.new(secret),
      reader: LineReader.new(@max_line),
      alive: process.os_pid != nil,
      exit_status: nil,
      entered: false,
      asked_on_console: false,
      connected_at: 0,
      viewed: nil,
      asked: nil
    }
  end

  # --------------------------------------------------------------------------------------------------- run states

  defp run_of(state, secret) do
    case state.by_secret[secret] do
      nil -> nil
      key -> state.runs[key]
    end
  end

  defp run_at(state, port) do
    case state.ports[port] do
      nil -> nil
      key -> state.runs[key]
    end
  end

  defp put_run(state, run), do: %{state | runs: Map.put(state.runs, run.key, run)}

  defp seen(run), do: max(run.viewed || run.started, run.asked || run.started)

  # It connected and reported since: not starting any more
  defp reported?(run), do: run.connected_at > 0 and run.state.updated >= run.connected_at

  # It connected, reported, and still reported `@worked_millis` after its start
  defp worked?(run), do: reported?(run) and run.state.updated - run.started >= @worked_millis

  defp viewed_lately?(%{viewed: nil}, _now), do: false
  defp viewed_lately?(run, now), do: now - run.viewed < @busy_millis

  # Why `run` failed by `now`; nil: it didn't (yet)
  defp failure(run, now) do
    cond do
      run.asked_on_console -> @asked_on_console
      not run.alive -> "it ended by itself (exit code #{inspect(run.exit_status)})"
      reported?(run) -> stale(now - run.state.updated)
      now - run.started > @start_millis -> not_started(run)
      true -> nil
    end
  end

  defp stale(silent) when silent > @stale_millis, do: "no report for #{div(silent, 1000)} s"
  defp stale(_silent), do: nil

  defp not_started(%{connected_at: 0}), do: "it didn't connect within #{div(@start_millis, 1000)} s"
  defp not_started(_run), do: "no report since it connected"

  # ------------------------------------------------------------------------------------------------------- output

  defp output(state, run, data) do
    {lines, reader} = LineReader.feed(run.reader, data)
    taken(state, take(%{run | reader: reader}, lines, state.clock))
  end

  defp ended(state, run, status) do
    case take(run, LineReader.finish(run.reader), state.clock) do
      {:asked, run} -> taken(state, {:asked, %{run | alive: false, exit_status: status}})
      {:cont, run} -> put_run(state, %{run | alive: false, exit_status: status})
    end
  end

  # It asked a question on its console: it failed, counted at once (no look has to find it)
  defp taken(state, {:asked, run}), do: state |> put_run(run) |> fail(run, @asked_on_console, false) |> elem(1)
  defp taken(state, {:cont, run}), do: put_run(state, run)

  # Its lines read, up to a question on its console and no further (its tree ended there)
  defp take(%{asked_on_console: true} = run, _lines, _clock), do: {:asked, run}

  defp take(run, lines, clock) do
    Enum.reduce_while(lines, {:cont, run}, fn line, {:cont, run} -> take_line(run, line, clock) end)
  end

  defp take_line(run, line, clock) do
    run = %{run | output: Output.add(run.output, line)}

    if asks_on_console?(line) do
      :ok = Processes.end_tree(run.process)
      {:halt, {:asked, %{run | asked_on_console: true}}}
    else
      case State.read_line(line, run.state, clock.()) do
        nil -> {:cont, {:cont, run}}
        read -> {:cont, {:cont, %{run | state: read}}}
      end
    end
  end

  # ------------------------------------------------------------------------------------------------- ends, failures

  # `key`'s run ended and forgotten with its key (first, so its connection's end finds it gone), if one runs; one that
  # worked ends its slot's failures in a row
  defp end_run(state, key), do: state |> end_and_drain(key, false) |> elem(1)

  defp end_and_drain(state, key, drain) do
    case Map.pop(state.runs, key) do
      {nil, _runs} ->
        {nil, state}

      {run, runs} ->
        :ok = Processes.end_tree(run.process)
        run = if drain, do: drain(run, System.monotonic_time(:millisecond) + @drain_millis, state.clock), else: run
        _ = close(run.process.port)
        Logger.info("PopTracker stopped for #{key}")
        failed = if worked?(run), do: Map.delete(state.failed, key), else: state.failed

        state = %{
          state
          | runs: runs,
            by_secret: Map.delete(state.by_secret, run.secret),
            ports: Map.delete(state.ports, run.process.port),
            failed: failed
        }

        {run, state}
    end
  end

  # Its last output read on for a moment (up to its end, or a question on its console)
  defp drain(%{alive: false} = run, _deadline, _clock), do: run
  defp drain(%{asked_on_console: true} = run, _deadline, _clock), do: run

  defp drain(run, deadline, clock) do
    port = run.process.port
    remaining = max(deadline - System.monotonic_time(:millisecond), 0)

    receive do
      {^port, {:data, data}} ->
        {lines, reader} = LineReader.feed(run.reader, data)
        {_how, run} = take(%{run | reader: reader}, lines, clock)
        drain(run, deadline, clock)

      {^port, {:exit_status, status}} ->
        {_how, run} = take(run, LineReader.finish(run.reader), clock)
        %{run | alive: false, exit_status: status}
    after
      remaining -> run
    end
  end

  defp close(port) do
    Port.close(port)
  rescue
    ArgumentError -> true
  end

  # `run` failed (`why`; the console's question where it asked one, whatever found it ended first): ended (its last
  # output read on for a moment where `drain`), and counted with its last lines
  defp fail(state, run, why, drain) do
    {ended, state} = end_and_drain(state, run.key, drain)
    ended = ended || run
    why = if ended.asked_on_console, do: @asked_on_console, else: String.replace(why, run.secret, "***")
    {status(:failed, run.launch), counted(state, run.key, run.launch, why, ended.output)}
  end

  # One more failure in a row of `key`'s slot for `launch` (the first where the failures before were another
  # launch's): its next run waits `retry_wait/1`. Logged as warnings: the failure with why, the wait and its place in
  # the row, then what the run wrote (`nil`: it didn't start)
  defp counted(state, key, launch, why, output) do
    now = state.clock.()

    count =
      case state.failed[key] do
        %{launch: failed, count: count} when failed == launch -> count + 1
        _other -> 1
      end

    wait = retry_wait(count)
    failed = Map.put(state.failed, key, %{launch: launch, count: count, last: now, until: now + wait})
    in_row = "failure #{count} in a row"
    again = "tried again in #{div(wait, 1000)} s at the earliest"
    _ = state.warn.("PopTracker for #{key} failed (#{in_row}): #{why}; #{again}")
    _ = if output, do: Enum.each(Output.report(output, key), state.warn)
    %{state | failed: failed}
  end

  defp sweep_run(state, run, now) do
    if now - seen(run) > state.config.idle_millis do
      end_run(state, run.key)
    else
      case failure(run, now) do
        nil -> state
        why -> state |> fail(run, why, true) |> elem(1)
      end
    end
  end

  defp sweep(state) do
    now = state.clock.()
    state = Enum.reduce(Map.keys(state.runs), state, fn key, state -> sweep_run(state, state.runs[key], now) end)
    kept = for {key, failure} <- state.failed, now - failure.last <= @failures_kept_millis, do: {key, failure}
    %{state | failed: Map.new(kept)}
  end

  defp stop_every(state), do: state.runs |> Map.keys() |> Enum.reduce(state, &end_run(&2, &1))
end
