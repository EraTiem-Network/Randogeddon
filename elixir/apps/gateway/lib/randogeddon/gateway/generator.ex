defmodule Randogeddon.Gateway.Generator do
  @moduledoc """
  Generates seeds with Archipelago's Generate.py: the uploaded YAMLs, plus a Lockageddon slot for the slots that start
  locked. The new seed goes into its session's directory, which must not have one yet. When it fails, the games that may
  be the cause come with the log. Each one's whole output is kept a while (`log/4`, `log_text/2`: the last 20 000 lines,
  an hour after its end); one can be cancelled (`cancel/2`), also while it waits for its turn.

  **Places.** At most `at_once` Generate.py run together (`GENERATIONS_AT_ONCE`, `Config.generations_at_once/2`): new
  sessions' seeds and the spoiler logs' later levels. A session generates once at a time (a second request is a
  conflict). Who waits for a place waits in the order they came; a cancel ends the wait at once.

  **The spoiler logs** (`Randogeddon.Gateway.SpoilerStages`): a seed is generated with a spoiler log without its
  playthrough, so its session starts at once; every `look_every` ms the generator looks for one to complete (level 2,
  then 3) and runs Generate.py again for it in a place of its own, at most `at_once - 1` of them (at least one), none
  started while a new session waits for a place. A new session that finds no place pauses a level-3 run (`SIGSTOP`,
  its time limit held too), which goes on (`SIGCONT`) once there is room; a run that can't be paused ends and starts
  over later. `yield_background/1` (the library is about to change) ends the level-3 runs, to start over after.

  **Processes.** This GenServer keeps the places, the logs and who runs; each generation and each spoiler log's run is
  a task (`Randogeddon.Gateway.Generator.Run`) that owns its Generate.py's port and tells the generator its lines, its
  stage and its process as they come. Ending or holding one goes through its task (`ProcessRun.end_run/2`,
  `ProcessRun.pause/2`) and signals to its process (`Processes.signal/2`). The tasks are this process's: its end ends
  them, and with them their processes' trees (`Processes`' watchers).

  **The APWorld library** (`Randogeddon.Gateway.Apworlds`): what the generator needs of it comes through `apworlds`,
  a module of the behaviour `Randogeddon.Gateway.Generator.Apworlds` (`Randogeddon.Gateway.Generator.NoApworlds` by
  default: no library).

  `Randogeddon.Gateway.Running` starts it.
  """

  use GenServer

  require Logger

  alias Randogeddon.Core.Models.GenerateRequest
  alias Randogeddon.Core.Models.GenerateResult
  alias Randogeddon.Core.Models.GenerationProgress
  alias Randogeddon.Core.Models.SpoilerProgress
  alias Randogeddon.Core.SessionIds
  alias Randogeddon.Gateway.Config
  alias Randogeddon.Gateway.GenerationLog
  alias Randogeddon.Gateway.Generator.NoApworlds
  alias Randogeddon.Gateway.Generator.Run
  alias Randogeddon.Gateway.KeptFiles
  alias Randogeddon.Gateway.LogBuffer
  alias Randogeddon.Gateway.Processes
  alias Randogeddon.Gateway.ProcessRun
  alias Randogeddon.Gateway.ProcessTemp
  alias Randogeddon.Gateway.ProcessUser
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SpoilerStages

  # Clock ticks of a process's CPU time (Processes.cpu_ticks/1) in nanoseconds: USER_HZ is 100 on Linux
  @tick_nanos 10_000_000
  # How long a question may wait for the generator (it reads a session's state file for some)
  @call_timeout 60_000

  @typedoc """
  `start_link/1`'s options: `ap_root` and `data_dir` (required), `dirs` (the sessions' files), `python` (`PYTHON`),
  `minutes` (how long one may take, `GENERATION_MINUTES`: 60), `at_once` (default: the cores less one), `look_every`
  (ms, 5 s), `apworlds`, `user` (Archipelago's; default the application's `:process_user`), `temp_parent`
  (`ProcessTemp`'s), `name`.
  """
  @type option ::
          {:ap_root, Path.t()}
          | {:data_dir, Path.t()}
          | {:dirs, SessionDirs.t()}
          | {:python, String.t()}
          | {:minutes, pos_integer()}
          | {:at_once, pos_integer()}
          | {:look_every, pos_integer()}
          | {:apworlds, module()}
          | {:user, ProcessUser.t() | nil}
          | {:temp_parent, Path.t()}
          | {:name, GenServer.name()}

  @typedoc "Why a generation has no result: another of the session's runs, or it has a seed (`:conflict`); a crash."
  @type error :: {:conflict, String.t()} | {:failed, String.t()}

  @doc "The generator's process."
  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts) do
    case Keyword.fetch(opts, :name) do
      {:ok, name} -> GenServer.start_link(__MODULE__, opts, name: name)
      :error -> GenServer.start_link(__MODULE__, opts)
    end
  end

  @doc """
  Generates session `id`'s seed now, or once a place is free (it waits meanwhile); takes as long as Generate.py does.
  A conflict where the session generates already or has a seed.
  """
  @spec generate(GenServer.server(), String.t(), GenerateRequest.t()) :: {:ok, GenerateResult.t()} | {:error, error()}
  def generate(server, id, %GenerateRequest{} = request) do
    GenServer.call(server, {:generate, id, request}, :infinity)
  end

  @doc """
  How far session `id`'s generation is; `nil`: none runs. With Generate.py's share of one core since the last ask, so
  the panel can tell a working one from a stuck one while it says nothing.
  """
  @spec progress(GenServer.server(), String.t()) :: GenerationProgress.t() | nil
  def progress(server, id), do: GenServer.call(server, {:progress, id}, @call_timeout)

  @doc "Session `id`'s spoiler log while it is completed in the background; `nil`: complete (or from before 0.19.3)."
  @spec spoiler(GenServer.server(), String.t()) :: SpoilerProgress.t() | nil
  def spoiler(server, id), do: GenServer.call(server, {:spoiler, id}, @call_timeout)

  @doc "The lines of session `id`'s last spoiler log run numbered above `since`, at most `max`; `nil`: none."
  @spec spoiler_log(GenServer.server(), String.t(), non_neg_integer(), pos_integer()) :: LogBuffer.lines() | nil
  def spoiler_log(server, id, since, max), do: GenServer.call(server, {:log, {:spoiler, id}, since, max}, @call_timeout)

  @doc "Session `id`'s last generation's lines numbered above `since`, at most `max`; `nil`: none (or long ago)."
  @spec log(GenServer.server(), String.t(), non_neg_integer(), pos_integer()) :: LogBuffer.lines() | nil
  def log(server, id, since, max), do: GenServer.call(server, {:log, id, since, max}, @call_timeout)

  @doc "Session `id`'s last generation's whole log as text; `nil`: none."
  @spec log_text(GenServer.server(), String.t()) :: String.t() | nil
  def log_text(server, id), do: GenServer.call(server, {:log_text, id}, @call_timeout)

  @doc "Ends session `id`'s generation (also one that waits for its turn); `false`: none runs."
  @spec cancel(GenServer.server(), String.t()) :: boolean()
  def cancel(server, id), do: GenServer.call(server, {:cancel, id}, @call_timeout)

  @doc """
  Session `id`'s spoiler log is tried again from where it stopped (a run that failed or took too long; the gateway
  may run something else now than then); `false`: it didn't stop.
  """
  @spec retry_spoiler(GenServer.server(), String.t()) :: boolean()
  def retry_spoiler(server, id), do: GenServer.call(server, {:retry_spoiler, id}, @call_timeout)

  @doc """
  Session `id` goes (deleted): its generation (also one that waits) and its spoiler log's run end, and its logs are
  forgotten, so a new session of the same ID doesn't get them. Its progress goes once its generation has ended (until
  then another generation of the ID is refused).
  """
  @spec drop_spoiler(GenServer.server(), String.t()) :: :ok
  def drop_spoiler(server, id), do: GenServer.call(server, {:drop, id}, @call_timeout)

  @doc """
  The library is about to change: the level-3 runs (the paths, the longest; paused ones too) end and start over
  after, so the change doesn't wait for them. Level-2 runs and new sessions' generations are waited for.
  """
  @spec yield_background(GenServer.server()) :: :ok
  def yield_background(server), do: GenServer.call(server, :yield_background, @call_timeout)

  # The server. A generation: its caller, request, progress, task and process (once started). A background run: its
  # level, whether it holds a place, is paused or yields (ends to start over), its task's pid and process

  @impl GenServer
  @spec init([option()]) :: {:ok, map()}
  def init(opts) do
    config = %{
      ap_root: Keyword.fetch!(opts, :ap_root),
      dirs: Keyword.get_lazy(opts, :dirs, fn -> SessionDirs.new(Keyword.fetch!(opts, :data_dir)) end),
      python: Keyword.get(opts, :python, "python"),
      minutes: Keyword.get(opts, :minutes, 60),
      at_once: Keyword.get_lazy(opts, :at_once, fn -> Config.generations_at_once(0, System.schedulers_online()) end),
      look_every: Keyword.get(opts, :look_every, 5_000),
      apworlds: Keyword.get(opts, :apworlds, NoApworlds),
      user: Keyword.get_lazy(opts, :user, fn -> Application.get_env(:gateway, :process_user) end),
      temp_parent: Keyword.get_lazy(opts, :temp_parent, &ProcessTemp.default_parent/0)
    }

    {:ok, tasks} = Task.Supervisor.start_link()
    _ = Process.send_after(self(), :look, config.look_every)

    {:ok,
     %{
       config: config,
       task_supervisor: tasks,
       places: config.at_once,
       queue: :queue.new(),
       generations: %{},
       background: %{},
       logs: %{},
       cpu_seen: %{},
       tasks: %{}
     }}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()} | {:noreply, map()}
  def handle_call({:generate, id, request}, from, state) do
    cond do
      Map.has_key?(state.generations, id) ->
        {:reply, {:error, {:conflict, "Session #{id} is generating already"}}, state}

      # Refused before its log is made: the log of the generation that made its seed stays
      SessionIds.valid?(id) and SessionDirs.seed(state.config.dirs, id) != nil ->
        {:reply, {:error, {:conflict, "Session #{id} has a seed already"}}, state}

      true ->
        {:noreply, enqueue(state, id, from, request)}
    end
  end

  def handle_call({:progress, id}, _from, state) do
    case Map.get(state.generations, id) do
      nil ->
        {:reply, nil, state}

      generation ->
        {cpu, state} = cpu_share(state, id, generation.proc)
        {:reply, %{generation.progress | cpu: cpu}, state}
    end
  end

  def handle_call({:spoiler, id}, _from, state) do
    with true <- SessionIds.valid?(id),
         %{level: level} = stage when level < 3 <- SpoilerStages.read(state.config.dirs, id) do
      run = Map.get(state.background, id)
      {cpu, state} = if run && not run.paused, do: cpu_share(state, {:spoiler, id}, run.proc), else: {nil, state}
      running = if run, do: run.level
      paused = run != nil and run.paused
      progress = %SpoilerProgress{level: level, running: running, cpu: cpu, stopped: stage.stopped, paused: paused}
      {:reply, progress, state}
    else
      _ -> {:reply, nil, state}
    end
  end

  def handle_call({:log, key, since, max}, _from, state) do
    case Map.get(state.logs, key) do
      nil -> {:reply, nil, state}
      %{log: log} -> {:reply, LogBuffer.since(log.lines, since, max), state}
    end
  end

  def handle_call({:log_text, id}, _from, state) do
    case Map.get(state.logs, id) do
      nil -> {:reply, nil, state}
      %{log: log} -> {:reply, GenerationLog.text(log, id), state}
    end
  end

  def handle_call({:cancel, id}, _from, state) do
    {cancelled, state} = cancel_generation(state, id)
    {:reply, cancelled, state}
  end

  def handle_call({:retry_spoiler, id}, _from, state) do
    {:reply, retry(state.config.dirs, id), state}
  end

  def handle_call({:drop, id}, _from, state) do
    {_cancelled, state} = cancel_generation(state, id)
    state = if Map.has_key?(state.background, id), do: end_background(state, id), else: state
    {:reply, :ok, %{state | logs: state.logs |> Map.delete(id) |> Map.delete({:spoiler, id})}}
  end

  def handle_call(:yield_background, _from, state) do
    yielding = for {id, run} <- state.background, run.level >= SpoilerStages.complete(), do: id
    {:reply, :ok, Enum.reduce(yielding, state, &end_background(&2, &1))}
  end

  @impl GenServer
  @spec handle_cast(term(), map()) :: {:noreply, map()}
  def handle_cast({:line, key, ref, text}, state) do
    case Map.get(state.logs, key) do
      %{ref: ^ref} -> {:noreply, add_line(state, key, text)}
      _other -> {:noreply, state}
    end
  end

  def handle_cast({:progress, id, progress}, state) do
    case Map.get(state.generations, id) do
      nil -> {:noreply, state}
      generation -> {:noreply, put_in(state.generations[id], %{generation | progress: progress})}
    end
  end

  def handle_cast({:started, key, proc}, state), do: {:noreply, put_proc(state, key, proc)}

  def handle_cast({:new_log, key, ref, version}, state) do
    {:noreply, %{state | logs: Map.put(state.logs, key, %{ref: ref, log: GenerationLog.new(version)})}}
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info(:look, state) do
    _ = Process.send_after(self(), :look, state.config.look_every)
    {:noreply, look(state)}
  end

  def handle_info({ref, result}, %{tasks: tasks} = state) when is_reference(ref) and is_map_key(tasks, ref) do
    Process.demonitor(ref, [:flush])
    {what, tasks} = Map.pop!(tasks, ref)
    {:noreply, finished(what, result, %{state | tasks: tasks})}
  end

  def handle_info({:DOWN, ref, :process, _pid, reason}, %{tasks: tasks} = state) when is_map_key(tasks, ref) do
    {what, tasks} = Map.pop!(tasks, ref)
    Logger.warning("#{describe(what)} ended: #{inspect(reason)}")
    {:noreply, finished(what, {:error, {:failed, "it ended: #{inspect(reason)}"}}, %{state | tasks: tasks})}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp describe({:generate, id}), do: "Generating #{id}"
  defp describe({:spoiler, id}), do: "Completing #{id}'s spoiler log"

  # A task's end: its place given back, its log ended, the next one that waits started
  defp finished({:generate, id}, result, state) do
    {generation, generations} = Map.pop(state.generations, id)
    GenServer.reply(generation.from, result)
    state = %{state | generations: generations, places: state.places + 1, cpu_seen: Map.delete(state.cpu_seen, id)}
    state |> end_log(id) |> dispatch()
  end

  defp finished({:spoiler, id}, _result, state) do
    {run, background} = Map.pop(state.background, id)
    places = if run && run.place, do: state.places + 1, else: state.places
    cpu_seen = Map.delete(state.cpu_seen, {:spoiler, id})
    state = %{state | background: background, places: places, cpu_seen: cpu_seen}
    state |> end_log({:spoiler, id}) |> dispatch()
  end

  # A new generation: it says that it waits until a place is free; a spoiler's level-3 run is paused to make one
  defp enqueue(state, id, from, request) do
    generation = %{
      from: from,
      request: request,
      progress: %GenerationProgress{stage: "WAITING", percent: 0},
      task: nil,
      proc: nil
    }

    state
    |> prune_logs()
    |> new_log(id, request.ap_version)
    |> Map.update!(:generations, &Map.put(&1, id, generation))
    |> Map.update!(:queue, &:queue.in(id, &1))
    |> make_room()
    |> dispatch()
  end

  # The generations that wait, in their order, as long as there are places
  defp dispatch(state) do
    with true <- state.places > 0,
         {{:value, id}, queue} <- :queue.out(state.queue) do
      dispatch(start_generation(%{state | queue: queue, places: state.places - 1}, id))
    else
      _ -> state
    end
  end

  defp start_generation(state, id) do
    generation = Map.fetch!(state.generations, id)
    ref = log_ref(state, id)
    context = %{server: self(), config: state.config, key: id, ref: ref}
    task = Task.Supervisor.async_nolink(state.task_supervisor, fn -> Run.generate(context, generation.request) end)
    generations = Map.put(state.generations, id, %{generation | task: task})
    %{state | generations: generations, tasks: Map.put(state.tasks, task.ref, {:generate, id})}
  end

  # One waiting for its place is answered at once; a running one is ended through its task
  defp cancel_generation(state, id) do
    case Map.get(state.generations, id) do
      nil ->
        {false, state}

      %{task: nil} = generation ->
        Logger.info("Generating #{id}: cancelled")
        GenServer.reply(generation.from, {:ok, %GenerateResult{cancelled: true}})

        state =
          state
          |> add_line(id, "[gateway] Cancelled before its turn")
          |> end_log(id)

        {true, %{state | queue: :queue.delete(id, state.queue), generations: Map.delete(state.generations, id)}}

      %{task: task} ->
        Logger.info("Generating #{id}: cancelled")
        ProcessRun.end_run(task.pid, :cancelled)
        {true, state}
    end
  end

  defp retry(dirs, id) do
    with true <- SessionIds.valid?(id),
         %{stopped: stopped, level: level} = stage when stopped != nil and level < 3 <- SpoilerStages.read(dirs, id),
         :ok <- SpoilerStages.save(dirs, id, %{stage | stopped: nil}) do
      :ok = KeptFiles.keep(dirs, id, [SpoilerStages.path()])
      Logger.info("Spoiler log of #{id}: tried again from level #{level}")
      true
    else
      _ -> false
    end
  end

  # The background: paused runs go on first, then new ones start, while no new session waits for a place
  defp look(state) do
    if :queue.is_empty(state.queue) do
      state |> resume_paused() |> start_background()
    else
      state
    end
  end

  defp background_places(state), do: max(state.config.at_once - 1, 1)

  defp running_background(state), do: Enum.count(state.background, fn {_id, run} -> not run.paused end)

  defp resume_paused(state) do
    state.background
    |> Enum.filter(fn {_id, run} -> run.paused and not run.yields end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.reduce(state, fn id, state ->
      if running_background(state) < background_places(state), do: resume(state, id), else: state
    end)
  end

  defp start_background(state) do
    if running_background(state) < background_places(state) and state.places > 0 do
      case next_stage(state) do
        nil -> state
        {id, stage} -> state |> launch_background(id, stage) |> start_background()
      end
    else
      state
    end
  end

  defp next_stage(state) do
    SpoilerStages.next(state.config.dirs, Map.keys(state.background))
  rescue
    error ->
      Logger.warning("Looking for a spoiler log to complete: #{Exception.message(error)}")
      nil
  end

  defp launch_background(state, id, stage) do
    level = stage.level + 1
    context = %{server: self(), config: state.config, key: {:spoiler, id}, ref: make_ref()}
    task = Task.Supervisor.async_nolink(state.task_supervisor, fn -> Run.complete_spoiler(context, stage, level) end)
    run = %{level: level, place: true, paused: false, yields: false, pid: task.pid, proc: nil}

    %{
      state
      | places: state.places - 1,
        background: Map.put(state.background, id, run),
        tasks: Map.put(state.tasks, task.ref, {:spoiler, id})
    }
  end

  # No place is free for a new session: a spoiler's level-3 run (the paths) is paused and gives its place
  defp make_room(%{places: places} = state) when places > 0, do: state

  defp make_room(state) do
    complete = SpoilerStages.complete()

    found =
      Enum.find(state.background, fn {_id, run} ->
        run.level >= complete and run.place and not run.paused and not run.yields
      end)

    case found do
      nil -> state
      {id, run} -> pause(state, id, run)
    end
  end

  defp pause(state, id, run) do
    ProcessRun.pause(run.pid, true)
    state = put_run(state, id, %{run | place: false, paused: true})

    state =
      if signal(run.proc, "STOP") do
        Logger.info("Spoiler log of #{id}: its level #{run.level} run is paused for a new session")
        add_line(state, {:spoiler, id}, "[gateway] Paused: a new session's generation goes first")
      else
        # Pausing doesn't hold: it ends, and starts over later
        end_background(state, id)
      end

    %{state | places: state.places + 1}
  end

  # A paused run goes on, if a place is free
  defp resume(%{places: 0} = state, _id), do: state

  defp resume(state, id) do
    run = Map.fetch!(state.background, id)
    ProcessRun.pause(run.pid, false)
    state = %{put_run(state, id, %{run | place: true, paused: false}) | places: state.places - 1}

    if signal(run.proc, "CONT") do
      Logger.info("Spoiler log of #{id}: its level #{run.level} run goes on")
      add_line(state, {:spoiler, id}, "[gateway] Goes on")
    else
      end_background(state, id)
    end
  end

  # The run ends now, and starts over later (if its session is still there)
  defp end_background(state, id) do
    run = Map.fetch!(state.background, id)
    ProcessRun.end_run(run.pid, :yields)
    put_run(state, id, %{run | yields: true})
  end

  defp put_run(state, id, run), do: %{state | background: Map.put(state.background, id, run)}

  defp put_proc(state, {:spoiler, id}, proc) do
    case Map.get(state.background, id) do
      nil -> state
      run -> put_run(state, id, %{run | proc: proc})
    end
  end

  defp put_proc(state, id, proc) do
    case Map.get(state.generations, id) do
      nil -> state
      generation -> %{state | generations: Map.put(state.generations, id, %{generation | proc: proc})}
    end
  end

  # Sends the run's Generate.py a signal (STOP holds it, CONT lets it go on); false: it didn't get it
  defp signal(%Processes{port: port, os_pid: os_pid}, name) when is_integer(os_pid) do
    Port.info(port) != nil and Processes.signal(os_pid, name)
  end

  defp signal(_proc, _name), do: false

  # The process's (and its descendants') share of one core since the last ask; nil: none runs, or asked first
  defp cpu_share(state, key, %Processes{port: port, os_pid: os_pid}) when is_integer(os_pid) do
    if Port.info(port) == nil do
      {nil, %{state | cpu_seen: Map.delete(state.cpu_seen, key)}}
    else
      cpu = Enum.sum_by([os_pid | Processes.descendants(os_pid)], &Processes.cpu_ticks/1)
      at = System.monotonic_time(:nanosecond)
      {share(Map.get(state.cpu_seen, key), cpu, at), %{state | cpu_seen: Map.put(state.cpu_seen, key, {cpu, at})}}
    end
  end

  defp cpu_share(state, key, _proc), do: {nil, %{state | cpu_seen: Map.delete(state.cpu_seen, key)}}

  defp share(nil, _cpu, _at), do: nil
  defp share({_cpu, before}, _now, at) when at <= before, do: nil

  defp share({cpu_before, before}, cpu, at) do
    percent = div((cpu - cpu_before) * @tick_nanos * 100, at - before)
    percent |> max(0) |> min(999)
  end

  # The logs: by a session's ID (its generation) or {:spoiler, id} (its spoiler log's run), each with the reference
  # its task's lines come with (a line of an earlier run, or of one whose log was forgotten, goes)

  defp new_log(state, key, version) do
    %{state | logs: Map.put(state.logs, key, %{ref: make_ref(), log: GenerationLog.new(version)})}
  end

  defp log_ref(state, key) do
    case Map.get(state.logs, key) do
      %{ref: ref} -> ref
      nil -> make_ref()
    end
  end

  defp add_line(state, key, text) do
    case Map.get(state.logs, key) do
      nil -> state
      entry -> %{state | logs: Map.put(state.logs, key, %{entry | log: GenerationLog.add(entry.log, text)})}
    end
  end

  defp end_log(state, key) do
    case Map.get(state.logs, key) do
      nil -> state
      entry -> %{state | logs: Map.put(state.logs, key, %{entry | log: GenerationLog.ended(entry.log)})}
    end
  end

  defp prune_logs(state) do
    now = System.system_time(:millisecond)
    %{state | logs: Map.reject(state.logs, fn {_key, %{log: log}} -> GenerationLog.old?(log, now) end)}
  end
end
