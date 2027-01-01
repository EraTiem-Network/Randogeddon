defmodule Randogeddon.Gateway.Logic.Run do
  @moduledoc """
  One session's logic run: a process of its own, started by `Randogeddon.Gateway.Logic` (linked to it) for a session
  whose seed's inputs are kept.

  **Its build** (in `handle_continue/2`, the process busy meanwhile: nothing asks it before it runs): the seed's
  inputs (`SpoilerStages`), its seed, its release's directory, the APWorlds it was generated with
  (`WorldHashes`), `logic_run.py` there; then a build place from `Logic` (`at_once` builds together), and while it
  holds the release's APWorld library as it is (the `apworlds` seam's `holding/2`) the script is started and its
  ready line waited for (`build_time`, 30 min). Its output folder is a new temporary one (`ProcessTemp`), removed
  when this process ends.

  **How it is started** (Logic's `spawner`): `{:zygote, zygote_of}` forks it from the release's logic zygote
  (`zygote_of.(release)`, a `Randogeddon.Gateway.Zygote` of kind `:logic`), its standard input and output a Unix
  socket of its own (`Randogeddon.Gateway.ForkConsole`), a guard ending its process group should this process end
  (`Processes.guard/3`), its exit status the zygote's word for it (`nil` where none comes within 2 s of its socket's
  close: its zygote had ended); `{:command, prefix}` runs `prefix ++ ["logic_run.py" | arguments]` as a port
  (`Processes.start/3` with `worlds: true`; the tests' `sh`).

  **Its lines** are read as they come (`Randogeddon.Gateway.LineReader`, each cut at 64 M characters: an answer with
  the maps of a large world is some MB). A line with the script's prefix is an answer (what a world printed before it
  on the same line is the log's); every other line is its log (sent to `Logic`, each cut to
  `Processes.max_log_line/0`). An answer that can't be read is said in the log and, once it runs, counts as a failed
  answer (`{"error": ...}`), so its question isn't left waiting.

  **Its questions** (`ask/3`) are served one at a time, in order, each within its own wait (counted from when it is
  written): written with its number (`id`); an answer that gives it back is taken for it alone, a late one of a question
  before is dropped. One that waited longer than that for its turn isn't asked any more. A chain resolved fully can be
  stopped (`stop_full/1`): the script is told its number and answers without one. Answers without a number come in
  order: those still owed to questions whose wait ran out are dropped first. An answer that comes while nothing is asked
  waits for the next question.

  **Its end**: the script's end fails it (`:failed`, with its exit code and the killed hint), said in its log, and
  this process ends; `Logic` ends it by a kill (its tree ended by the port's watcher or the guard, its folders by a
  watcher of their own).
  """

  use GenServer

  require Logger

  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.Confine
  alias Randogeddon.Gateway.ForkConsole
  alias Randogeddon.Gateway.Generation
  alias Randogeddon.Gateway.LineReader
  alias Randogeddon.Gateway.Logic.Questions
  alias Randogeddon.Gateway.OwnWorlds
  alias Randogeddon.Gateway.Processes
  alias Randogeddon.Gateway.ProcessTemp
  alias Randogeddon.Gateway.ProcessUser
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SpoilerStages
  alias Randogeddon.Gateway.WorldHashes
  alias Randogeddon.Gateway.Zygote

  # The script next to Generate.py in the image (and the logic zygote's module)
  @logic_run "logic_run.py"
  # What the script's answers start with; every other line is its log
  @prefix "[randogeddon-logic] "
  # The longest line of its output that is read (characters)
  @max_logic_line 64 * 1024 * 1024
  # How long a forked run has to connect to its socket
  @connect_timeout 30_000
  # How long the zygote's word on an ended run is waited for after its socket closed
  @exit_grace 2_000
  # How long a question may wait to be taken
  @send_timeout 5_000
  @unreadable "its answer can't be read"

  @typedoc "What `Logic` starts it with: the session, `Logic`'s pid and its configuration."
  @type args :: %{id: String.t(), logic: pid(), config: map()}

  @doc "The script's name in the release's directory."
  @spec logic_run() :: String.t()
  def logic_run, do: @logic_run

  @doc "The longest line of the script's output that is read (characters)."
  @spec max_logic_line() :: pos_integer()
  def max_logic_line, do: @max_logic_line

  @doc "Its process, linked to the caller (`Logic`); the build starts at once."
  @spec start_link(args()) :: GenServer.on_start()
  def start_link(args), do: GenServer.start_link(__MODULE__, args)

  @doc """
  `pairs` (`Questions.pairs/1`) asked with the next number, after the questions before it; the answer's object, or
  `nil` where none came within `wait` ms of its writing, its turn didn't within as long, it couldn't be written, or the
  run ended. `full`: a chain resolved fully, which `stop_full/1` stops.
  """
  @spec ask(pid(), Questions.pairs(), pos_integer(), boolean()) :: map() | nil
  def ask(run, pairs, wait, full \\ false) do
    question = %{pairs: pairs, wait: wait, full: full, since: System.monotonic_time(:millisecond)}

    case GenServer.call(run, {:ask, question}, :infinity) do
      {:ok, message} -> message
      nil -> nil
    end
  catch
    :exit, _ -> nil
  end

  @doc "Stops the chains resolved fully, the one worked out and those waiting: they are answered without one."
  @spec stop_full(pid()) :: :ok
  def stop_full(run), do: GenServer.cast(run, :stop_full)

  # The server

  @impl GenServer
  @spec init(args()) :: {:ok, map(), {:continue, :build}}
  def init(%{id: id, logic: logic, config: config}) do
    # A port that ends abnormally is an exit signal: its end, not this process's; Logic's end is this one's
    Process.flag(:trap_exit, true)

    run = %{
      id: id,
      logic: logic,
      config: config,
      mode: nil,
      proc: nil,
      os_pid: nil,
      os_started: nil,
      socket: nil,
      status: :unknown,
      reader: LineReader.new(@max_logic_line),
      ready: false,
      mismatches: %{},
      out: [],
      asked: 0,
      owed: 0,
      asking: nil,
      questions: :queue.new(),
      waiting: :queue.new()
    }

    {:ok, run, {:continue, :build}}
  end

  @impl GenServer
  @spec handle_continue(:build, map()) :: {:noreply, map()} | {:stop, :normal, map()}
  def handle_continue(:build, run) do
    case build(run) do
      {:ok, run} ->
        run = run |> log("[gateway] Running: it answers how many checks each slot can make now") |> flush()
        Logger.info("Logic of #{run.id} running")
        tell_status(run, :running, nil)
        {:noreply, run}

      {:error, why, run} ->
        failed(run, why)
    end
  end

  @impl GenServer
  @spec handle_call({:ask, map()}, GenServer.from(), map()) :: {:noreply, map()}
  def handle_call({:ask, question}, from, run) do
    {:noreply, next(%{run | questions: :queue.in(Map.put(question, :from, from), run.questions)})}
  end

  @impl GenServer
  @spec handle_cast(:stop_full, map()) :: {:noreply, map()}
  def handle_cast(:stop_full, run) do
    _ =
      if match?(%{full: true}, run.asking), do: write(run, [~s({"stop":), Integer.to_string(run.asking.number), "}\n"])

    {stopped, questions} = run.questions |> :queue.to_list() |> Enum.split_with(& &1.full)
    Enum.each(stopped, &GenServer.reply(&1.from, nil))
    {:noreply, %{run | questions: :queue.from_list(questions)}}
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()} | {:stop, term(), map()}
  def handle_info({port, {:data, data}}, %{proc: %Processes{port: port}} = run), do: {:noreply, feed(run, data)}

  def handle_info({port, {:exit_status, status}}, %{proc: %Processes{port: port}} = run) do
    run |> flush_reader() |> ended(status)
  end

  def handle_info({:EXIT, port, _reason}, %{proc: %Processes{port: port} = proc} = run) do
    _ = Processes.end_tree(proc)
    run |> flush_reader() |> ended(nil)
  end

  def handle_info({:tcp, socket, data}, %{socket: socket} = run) do
    _ = :inet.setopts(socket, active: :once)
    {:noreply, feed(run, data)}
  end

  def handle_info({:tcp_closed, socket}, %{socket: socket} = run), do: run |> socket_closed() |> ended_with_status()

  def handle_info({:tcp_error, socket, _reason}, %{socket: socket} = run) do
    _ = :gen_tcp.close(socket)
    run |> socket_closed() |> ended_with_status()
  end

  def handle_info({:zygote_exit, _zygote, os_pid, status}, %{os_pid: os_pid} = run) do
    {:noreply, child_exited(run, status)}
  end

  def handle_info({:wait_over, number}, %{asking: %{number: number, from: from}} = run) do
    GenServer.reply(from, nil)
    {:noreply, next(%{run | asking: nil, owed: run.owed + 1})}
  end

  def handle_info({:EXIT, logic, reason}, %{logic: logic} = run), do: {:stop, reason, run}
  def handle_info(_message, run), do: {:noreply, run}

  # The build

  defp build(run) do
    config = run.config

    with {:ok, state} <- inputs(config, run.id),
         {:ok, seed} <- seed(config, run.id),
         {:ok, home} <- home(config, state.release),
         {:ok, versions} <- versions(config, state, home),
         :ok <- script_in(home) do
      run = run |> log("[gateway] Waiting for its turn to be built") |> flush()
      :ok = GenServer.call(run.logic, :place, :infinity)

      try do
        # The library stays as it is while the worlds are loaded
        config.apworlds.holding(state.release, fn -> launch_and_wait(run, state, seed, {home, versions}) end)
      after
        GenServer.cast(run.logic, {:place_done, self()})
      end
    else
      {:error, why} -> {:error, why, run}
    end
  rescue
    error -> {:error, Exception.message(error), run}
  end

  defp inputs(config, id) do
    case SpoilerStages.read(config.dirs, id) do
      nil -> {:error, "its seed's inputs aren't kept"}
      state -> {:ok, state}
    end
  end

  defp seed(config, id) do
    case SessionDirs.seed(config.dirs, id) do
      nil -> {:error, "it has no seed"}
      seed -> {:ok, seed}
    end
  end

  defp home(config, release) do
    case Archipelago.home(config.ap_root, release) do
      {:ok, home} -> {:ok, home}
      {:error, _} -> {:error, "Archipelago #{release} is gone from the gateway"}
    end
  end

  # Only with the very APWorlds the seed was generated with: another version would build other worlds
  defp versions(config, state, home) do
    case WorldHashes.chosen(config.apworlds, state.release, home, state.apworlds) do
      {:ok, versions} -> {:ok, versions}
      {:error, changed} -> {:error, "#{changed} changed since the seed was generated"}
    end
  end

  defp script_in(home) do
    if File.regular?(Path.join(home, @logic_run)) do
      :ok
    else
      {:error, "#{@logic_run} isn't in this gateway's image"}
    end
  end

  defp launch_and_wait(run, state, seed, {home, versions}) do
    config = run.config

    case ProcessTemp.make("logic", parent: config.temp_parent, user: config.user) do
      {:ok, output} ->
        _ = when_ended(fn -> ProcessTemp.remove(output) end)
        players = Path.join(SessionDirs.generation_dir(config.dirs, run.id), "players")
        files = ["--player_files_path", Path.expand(players), "--outputpath", Path.expand(output)]
        argv = [Path.expand(seed) | files] ++ ["--seed", Integer.to_string(state.seed), "--spoiler", "1"]
        argv = argv ++ state.arguments
        env = OwnWorlds.environment(config.apworlds, state.release, versions, output)
        # The zygote has the newest APWorlds imported: a run with others is a Python of its own
        own = {:command, [Archipelago.python(home, config.python)]}
        run = if versions == [], do: run, else: %{run | config: %{config | spawner: own}}

        run =
          run
          |> log("[gateway] Building: the seed's worlds up to the fill#{OwnWorlds.said(versions)}")
          |> log("$ cd #{Path.expand(home)}")
          |> log("$ #{shown(run.config.spawner, argv)}")
          |> flush()

        confine = %Confine{network: Confine.network_of(players), write: [output], read: [seed, players]}
        launch = %{argv: argv, home: home, env: env, confine: Confine.with_logs(confine, home)}
        launched(start(run, state.release, launch), config.build_time)

      {:error, why} ->
        {:error, why, run}
    end
  end

  defp launched({:ok, run}, build_time), do: await_ready(run, System.monotonic_time(:millisecond) + build_time)
  defp launched({:error, why, run}, _build_time), do: {:error, why, run}

  defp shown({:command, prefix}, argv), do: Generation.shown(prefix ++ [@logic_run | argv])
  defp shown({:zygote, _zygote_of}, argv), do: Generation.shown([@logic_run | argv]) <> " (forked by the logic zygote)"

  # Its questions go to its standard input
  defp start(run, release, launch) do
    case run.config.spawner do
      {:command, prefix} -> start_command(run, prefix, launch)
      {:zygote, zygote_of} -> start_forked(run, zygote_of.(release), launch)
    end
  end

  defp start_command(run, prefix, launch) do
    opts = [input: true, worlds: true, user: run.config.user, confine: launch.confine, extra: launch.env]

    case Processes.start(prefix ++ [@logic_run | launch.argv], launch.home, opts) do
      {:ok, proc} ->
        started = proc.os_pid && Processes.start_time(proc.os_pid)
        {:ok, %{run | mode: :port, proc: proc, os_pid: proc.os_pid, os_started: started}}

      {:error, reason} ->
        {:error, "it can't be started: #{inspect(reason)}", run}
    end
  end

  defp start_forked(run, nil, _launch), do: {:error, "its release has no logic zygote", run}

  defp start_forked(run, zygote, launch) do
    config = run.config

    case ForkConsole.open(config.socket_parent, config.user, "randogeddon-logic-") do
      {:ok, console} ->
        _ = when_ended(fn -> ForkConsole.close(console) end)
        request = %{argv: launch.argv, env: %{}, cwd: launch.home, socket: console.path, confine: launch.confine}
        request = Map.put(request, :oom_score, ProcessUser.oom_first())
        forked(Zygote.spawn(zygote, request, notify: self()), console, run)

      {:error, reason} ->
        {:error, "its console can't be made: #{inspect(reason)}", run}
    end
  end

  defp forked({:ok, os_pid}, console, run) do
    started = Processes.start_time(os_pid)
    _ = Processes.guard(self(), os_pid, started)
    run = %{run | mode: :socket, os_pid: os_pid, os_started: started}
    deadline = System.monotonic_time(:millisecond) + @connect_timeout
    accepted = ForkConsole.accept(console, os_pid, deadline, fn -> exited?(os_pid) end)
    _ = ForkConsole.close(console)

    case accepted do
      {:ok, socket} ->
        _ = :inet.setopts(socket, active: :once, send_timeout: @send_timeout)
        {:ok, %{run | socket: socket}}

      {:error, reason} ->
        _ = Processes.end_tree(os_pid, started)
        {:error, "it didn't connect to its socket (#{inspect(reason)})", run}
    end
  end

  defp forked({:error, reason}, console, run) do
    _ = ForkConsole.close(console)
    {:error, "the logic zygote didn't fork it: #{inspect(reason)}", run}
  end

  # Whether the zygote said the fork's end (the message stays for later)
  defp exited?(os_pid) do
    receive do
      {:zygote_exit, _zygote, ^os_pid, _status} = message ->
        _ = send(self(), message)
        true
    after
      0 -> false
    end
  end

  # fun run once this process ended, however (also by a kill)
  defp when_ended(fun) do
    owner = self()

    spawn(fn ->
      ref = Process.monitor(owner)

      receive do
        {:DOWN, ^ref, :process, _owner, _reason} -> fun.()
      end
    end)
  end

  # Its lines until its ready line, its end or the build's time
  defp await_ready(%{ready: true} = run, _deadline), do: {:ok, run}

  defp await_ready(run, deadline) do
    left = max(deadline - System.monotonic_time(:millisecond), 0)

    case next_event(run, left) do
      {:data, data} ->
        run |> feed(data) |> await_ready(deadline)

      {:zygote_exit, status} ->
        run |> child_exited(status) |> await_ready(deadline)

      {:ended, status} ->
        run = flush_reader(run)
        why = ended_why(status)
        {:error, why, run |> log("[gateway] " <> capitalized(why)) |> flush()}

      :closed ->
        run = socket_closed(run)
        why = ended_why(run.status)
        {:error, why, run |> log("[gateway] " <> capitalized(why)) |> flush()}

      {:parent, reason} ->
        exit(reason)

      :timeout ->
        _ = end_tree(run)
        {:error, "it wasn't built within #{minutes(run.config.build_time)}", run}
    end
  end

  defp next_event(%{mode: :port, proc: %Processes{port: port}, logic: logic}, timeout) do
    receive do
      {^port, {:data, data}} -> {:data, data}
      {^port, {:exit_status, status}} -> {:ended, status}
      {:EXIT, ^port, _reason} -> {:ended, nil}
      {:EXIT, ^logic, reason} -> {:parent, reason}
    after
      timeout -> :timeout
    end
  end

  defp next_event(%{mode: :socket, socket: socket, os_pid: os_pid, logic: logic}, timeout) do
    receive do
      {:tcp, ^socket, data} ->
        _ = :inet.setopts(socket, active: :once)
        {:data, data}

      {:tcp_closed, ^socket} ->
        :closed

      {:tcp_error, ^socket, _reason} ->
        _ = :gen_tcp.close(socket)
        :closed

      {:zygote_exit, _zygote, ^os_pid, status} ->
        {:zygote_exit, status}

      {:EXIT, ^logic, reason} ->
        {:parent, reason}
    after
      timeout -> :timeout
    end
  end

  defp minutes(ms) when rem(ms, 60_000) == 0, do: "#{div(ms, 60_000)} min"
  defp minutes(ms), do: "#{ms / 1000} s"

  # Its output

  defp feed(run, data) do
    {lines, reader} = LineReader.feed(run.reader, data)
    lines |> Enum.reduce(%{run | reader: reader}, &line(&2, &1)) |> flush()
  end

  defp flush_reader(run) do
    lines = LineReader.finish(run.reader)
    lines |> Enum.reduce(%{run | reader: LineReader.new(@max_logic_line)}, &line(&2, &1)) |> flush()
  end

  # The script writes an empty line before each answer (so no answer is glued to what a world printed): not kept
  defp line(run, text) do
    if blank?(text), do: run, else: text_line(run, text)
  end

  defp text_line(run, text) do
    case :binary.match(text, @prefix) do
      :nomatch -> log(run, cut(text))
      {at, _length} -> answer_line(run, text, at)
    end
  end

  # What a world printed before the answer on the same line (without a line end) is the log's
  defp answer_line(run, text, at) do
    before = binary_part(text, 0, at)
    run = if blank?(before), do: run, else: log(run, cut(before))
    from = at + byte_size(@prefix)

    case JSON.decode(binary_part(text, from, byte_size(text) - from)) do
      {:ok, %{"ready" => _} = message} -> ready(run, message)
      {:ok, message} when is_map(message) -> run |> failed_answer(message) |> deliver(message)
      _ -> unreadable(run, binary_part(text, at, byte_size(text) - at))
    end
  end

  defp unreadable(run, text) do
    run = log(run, "[gateway] An answer that can't be read (cut at 64 M characters, or no JSON): " <> cut(text))
    # Its question gets no answer at once, not after its whole wait
    if run.ready, do: deliver(run, %{"error" => @unreadable}), else: run
  end

  # The ready line: the slots whose rebuild doesn't fit the seed, each said once in the log
  defp ready(run, message) do
    mismatches = Questions.mismatches_of(message)

    mismatches
    |> Enum.sort()
    |> Enum.reduce(%{run | mismatches: mismatches, ready: true}, fn {slot, why}, acc ->
      what = "its rebuilt worlds don't fit the seed's order (its numbers and map may be wrong)"
      log(acc, "[gateway] Slot #{slot}: #{what}: #{why}")
    end)
  end

  defp failed_answer(run, %{"error" => error}) when is_binary(error) or is_number(error) or is_boolean(error) do
    log(run, "[gateway] An answer failed: " <> cut(to_string(error)))
  end

  defp failed_answer(run, _message), do: run

  defp blank?(text), do: String.trim_leading(text) == ""

  defp cut(text), do: String.slice(text, 0, Processes.max_log_line())

  # Its end

  # Its socket closed: its status is the zygote's word, waited for a moment; what is left of its group goes too
  defp socket_closed(run) do
    run = flush_reader(%{run | socket: nil})
    os_pid = run.os_pid

    status =
      case run.status do
        :unknown ->
          receive do
            {:zygote_exit, _zygote, ^os_pid, status} -> status
          after
            @exit_grace -> nil
          end

        status ->
          status
      end

    _ = end_tree(run)
    %{run | status: status}
  end

  defp ended_with_status(run), do: ended(run, run.status)

  defp child_exited(run, status) do
    _ = Processes.end_tree(run.os_pid, run.os_started)
    %{run | status: status}
  end

  # After its build: it failed (whatever ended it, nothing waits for its answers any more)
  defp ended(run, status) do
    why = ended_why(status)
    run = run |> log("[gateway] " <> capitalized(why)) |> flush()
    Logger.warning("Logic of #{run.id}: #{why}")
    tell_status(run, :failed, why)
    {:stop, :normal, answer_none(run)}
  end

  defp failed(run, why) do
    run = run |> log("[gateway] Failed: #{why}") |> flush()
    tell_status(run, :failed, why)
    _ = end_tree(run)
    {:stop, :normal, answer_none(run)}
  end

  defp ended_why(status) when is_integer(status) do
    "it ended with exit code #{status}#{Generation.killed_hint(status)}"
  end

  defp ended_why(_status), do: "it ended with an exit code that isn't known"

  defp capitalized(<<first::utf8, rest::binary>>), do: String.upcase(<<first::utf8>>) <> rest
  defp capitalized(text), do: text

  defp end_tree(%{proc: %Processes{} = proc}), do: Processes.end_tree(proc)
  defp end_tree(%{os_pid: os_pid, os_started: started}) when is_integer(os_pid), do: Processes.end_tree(os_pid, started)
  defp end_tree(_run), do: :ok

  defp answer_none(run) do
    _ = run.asking && GenServer.reply(run.asking.from, nil)
    Enum.each(:queue.to_list(run.questions), &GenServer.reply(&1.from, nil))
    %{run | asking: nil, questions: :queue.new()}
  end

  # Its questions

  # The next question asked, if none is: written with its number, its wait started; then the answers that came before
  defp next(%{asking: nil} = run) do
    case :queue.out(run.questions) do
      {{:value, question}, questions} -> ask_next(%{run | questions: questions}, question)
      {:empty, _questions} -> run
    end
  end

  defp next(run), do: run

  defp ask_next(run, question) do
    late = System.monotonic_time(:millisecond) - question.since > question.wait
    number = run.asked + 1

    # Waited too long for its turn: who asked has given up
    if not late and write(run, [Questions.line(question.pairs, number), "\n"]) == :ok do
      timer = Process.send_after(self(), {:wait_over, number}, question.wait)
      asking = %{number: number, from: question.from, timer: timer, full: question.full}
      drain(%{run | asked: number, asking: asking})
    else
      GenServer.reply(question.from, nil)
      next(run)
    end
  end

  defp write(%{mode: :port, proc: proc}, data), do: Processes.send_input(proc, data)
  defp write(%{mode: :socket, socket: socket}, data) when socket != nil, do: :gen_tcp.send(socket, data)
  defp write(_run, _data), do: {:error, :closed}

  # The answers that came while nothing was asked, for the question asked now
  defp drain(%{asking: nil} = run), do: run

  defp drain(run) do
    case :queue.out(run.waiting) do
      {{:value, message}, waiting} -> drain(match(%{run | waiting: waiting}, message))
      {:empty, _waiting} -> run
    end
  end

  defp deliver(%{asking: nil} = run, message), do: %{run | waiting: :queue.in(message, run.waiting)}
  defp deliver(run, message), do: match(run, message)

  # An answer with the question's number is its; one with another number is a late one's; without a number they
  # come in order: the late ones owed first
  defp match(%{asking: nil} = run, message), do: deliver(run, message)

  defp match(%{asking: asking} = run, message) do
    case answered(message) do
      nil when run.owed > 0 -> %{run | owed: run.owed - 1}
      nil -> reply(run, message)
      number when number == asking.number -> reply(run, message)
      _other -> run
    end
  end

  defp answered(%{"id" => id}) when is_integer(id), do: id

  defp answered(%{"id" => id}) when is_binary(id) do
    case Integer.parse(id) do
      {number, ""} -> number
      _ -> nil
    end
  end

  defp answered(_message), do: nil

  defp reply(%{asking: %{from: from, timer: timer}} = run, message) do
    _ = Process.cancel_timer(timer)
    GenServer.reply(from, {:ok, message})
    next(%{run | asking: nil})
  end

  # What Logic hears

  defp log(run, text), do: %{run | out: [text | run.out]}

  defp flush(%{out: []} = run), do: run

  defp flush(run) do
    GenServer.cast(run.logic, {:lines, run.id, Enum.reverse(run.out)})
    %{run | out: []}
  end

  defp tell_status(run, status, problem) do
    GenServer.cast(run.logic, {:status, run.id, self(), status, problem, run.mismatches})
  end
end
