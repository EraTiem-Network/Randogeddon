defmodule Randogeddon.Gateway.Logic do
  @moduledoc """
  Each session's logic: its seed's worlds generated again up to the fill (`logic_run.py`, with the seed's number and
  inputs, as for its spoiler log), kept running to answer how many of each slot's locations its items reach now (the
  available checks), the map's regions, what a blocked region needs, whether its goal is in reach, what blocks a check
  and where an item lies. Only for seeds generated here since 0.19.3 (their inputs are kept: `SpoilerStages`); not for
  races or seeds from elsewhere.

  **When it runs**: it starts with the session's game server (`server_running/2`, a game server's `on_running`) and ends
  as long after that one ended as the game servers wait before they sleep, at least 10 minutes (`server_ended/2`, a game
  server's `on_ended`; `sweep/2` every minute with the idle minutes). A failed build stays failed until it is built
  again (`rebuild/2`, also from the panel); a deleted session's logic is stopped and its log forgotten (`stop/2`,
  `forget/2`), the gateway's end ends them all.

  **This process** keeps each session's run (`Randogeddon.Gateway.Logic.Run`, one process each, linked here), its
  progress (`progress/2`, for the session listing), its log (the last 5 000 lines, `log/3`, kept across rebuilds until
  forgotten) and the build places (`at_once`: at most that many built together; who waits, waits in the order they
  came, and a run that ends gives its place back). Ending a run is a kill: its build place, its hold of the APWorld
  library (`Randogeddon.Gateway.Apworlds` gives back the hold of a process that ended), its process tree and its
  folders are free at once. The questions go from the caller to the run itself (`available/3`, `blocked/3`,
  `blocked_item/3`): this process only says which run answers, so a long one (a chain resolved fully) holds up nobody
  else's.

  Options (`start_link/1`): `ap_root`, `data_dir` (required), `dirs` (the sessions' files), `python` (`python`),
  `spawner` (`{:zygote, zygote_of}`: each run forked from its release's logic zygote, `zygote_of.(release)` giving that
  `Randogeddon.Gateway.Zygote` of kind `:logic` or `nil`; `{:command, prefix}`: `prefix ++ ["logic_run.py" | arguments]`
  started as a port; the default `{:command, [python]}`), `apworlds` (the APWorld library's seam,
  `Randogeddon.Gateway.Generator.Apworlds`: `holding/2` and `file_of/2`; `Randogeddon.Gateway.Generator.NoApworlds` by
  default), `user` (Archipelago's; default the application's `:process_user`), `temp_parent` (`ProcessTemp`'s),
  `socket_parent` (where a fork's socket is made: the system's temporary directory), `at_once` (2), the times in ms:
  `answer_time` (60 s), `blocked_time` (`answer_time` + 30 s: the script's own 20 s and the slots' states),
  `full_blocked_time` (`blocked_time` + 280 s: the script's 300 s for a chain resolved fully), `build_time` (30 min);
  `name`. `Randogeddon.Gateway.Running` starts it.
  """

  use GenServer

  require Logger

  alias Randogeddon.Core.Models.AvailableAnswer
  alias Randogeddon.Core.Models.AvailableRequest
  alias Randogeddon.Core.Models.BlockedCheck
  alias Randogeddon.Core.Models.BlockedItemFound
  alias Randogeddon.Core.Models.BlockedItemRequest
  alias Randogeddon.Core.Models.BlockedRequest
  alias Randogeddon.Core.Models.LogicProgress
  alias Randogeddon.Gateway.Generator.NoApworlds
  alias Randogeddon.Gateway.LogBuffer
  alias Randogeddon.Gateway.Logic.Questions
  alias Randogeddon.Gateway.Logic.Run
  alias Randogeddon.Gateway.ProcessTemp
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SpoilerStages

  # How many lines of each session's logic log are kept
  @log_lines 5_000
  # How many lines one look at the log gets at most
  @log_page 1_000
  # How long it stays after its game server ended, at least (minutes)
  @linger_minutes 10
  # How long a question may wait for this process (it reads a session's state file for some)
  @call_timeout 60_000

  @typedoc "How a run is started: forked by its release's logic zygote, or a command as a port."
  @type spawner :: {:zygote, (String.t() -> GenServer.server() | nil)} | {:command, [String.t(), ...]}

  @typedoc "`start_link/1`'s options (see the module's description)."
  @type option ::
          {:ap_root, Path.t()}
          | {:data_dir, Path.t()}
          | {:dirs, SessionDirs.t()}
          | {:python, String.t()}
          | {:spawner, spawner()}
          | {:apworlds, module()}
          | {:user, Randogeddon.Gateway.ProcessUser.t() | nil}
          | {:temp_parent, Path.t()}
          | {:socket_parent, Path.t()}
          | {:at_once, pos_integer()}
          | {:answer_time, pos_integer()}
          | {:blocked_time, pos_integer()}
          | {:full_blocked_time, pos_integer()}
          | {:build_time, pos_integer()}
          | {:name, GenServer.name()}

  @doc "The logic's process."
  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts) do
    case Keyword.fetch(opts, :name) do
      {:ok, name} -> GenServer.start_link(__MODULE__, opts, name: name)
      :error -> GenServer.start_link(__MODULE__, opts)
    end
  end

  @doc "Session `id`'s logic; `nil`: it can have none (its seed's inputs aren't kept)."
  @spec progress(GenServer.server(), String.t()) :: LogicProgress.t() | nil
  def progress(server, id), do: GenServer.call(server, {:progress, id}, @call_timeout)

  @doc "Session `id`'s logic log: its lines numbered above `since` (1 000 at most); `nil`: it has none yet."
  @spec log(GenServer.server(), String.t(), non_neg_integer()) :: LogBuffer.lines() | nil
  def log(server, id, since), do: GenServer.call(server, {:log, id, since}, @call_timeout)

  @doc "Its game server runs: its logic too (built unless it is there; not again after a failed build)."
  @spec server_running(GenServer.server(), String.t()) :: :ok
  def server_running(server, id), do: GenServer.call(server, {:server_running, id}, @call_timeout)

  @doc "Its game server ended: its logic ends a while later (`sweep/2`), unless the game server runs again first."
  @spec server_ended(GenServer.server(), String.t()) :: :ok
  def server_ended(server, id), do: GenServer.call(server, {:server_ended, id}, @call_timeout)

  @doc """
  Ends the logic of the game servers that ended long enough ago (`idle_minutes`: when a game server sleeps; at least
  10 minutes); the sessions whose logic ended.
  """
  @spec sweep(GenServer.server(), non_neg_integer()) :: [String.t()]
  def sweep(server, idle_minutes), do: GenServer.call(server, {:sweep, idle_minutes}, @call_timeout)

  @doc """
  Built again from the start (by a Session-Manager or an Administrator, also after a failed build); `false`: it can
  have none.
  """
  @spec rebuild(GenServer.server(), String.t()) :: boolean()
  def rebuild(server, id), do: GenServer.call(server, {:rebuild, id}, @call_timeout)

  @doc "Ends session `id`'s logic (its session sleeps long enough, is deleted, or the gateway stops)."
  @spec stop(GenServer.server(), String.t()) :: :ok
  def stop(server, id), do: GenServer.call(server, {:stop, id}, @call_timeout)

  @doc "Ends every session's logic."
  @spec stop_all(GenServer.server()) :: :ok
  def stop_all(server), do: GenServer.call(server, :stop_all, @call_timeout)

  @doc "Session `id` is deleted: its log and its game server's end are forgotten (after `stop/2`), for a new one."
  @spec forget(GenServer.server(), String.t()) :: :ok
  def forget(server, id), do: GenServer.call(server, {:forget, id}, @call_timeout)

  @doc """
  How many of each asked slot's unchecked locations its logic reaches (and the rest of `AvailableAnswer`); `nil`: it
  isn't running, or no answer came within `answer_time`. The question is passed on as it is, the keys found too.
  """
  @spec available(GenServer.server(), String.t(), AvailableRequest.t()) :: AvailableAnswer.t() | nil
  def available(server, id, %AvailableRequest{} = request) do
    case running(server, id) do
      {:ok, run, mismatches, times} ->
        case Run.ask(run, Questions.pairs(request), times.answer) do
          nil -> nil
          reply -> Questions.available(reply, request, mismatches)
        end

      nil ->
        nil
    end
  end

  @doc """
  What blocks the check: the chain to what would open it, as the logic works it out within its own time; `nil`: it
  isn't running, it has no answer for that slot, or none came within `blocked_time` (`full_blocked_time` for one
  resolved fully). The questions after it wait meanwhile, a full one's minutes too.
  """
  @spec blocked(GenServer.server(), String.t(), BlockedRequest.t()) :: BlockedCheck.t() | nil
  def blocked(server, id, %BlockedRequest{} = request) do
    case ask_blocked(server, id, request) do
      nil -> nil
      reply -> Questions.blocked(reply)
    end
  end

  @doc """
  Where the item still lies: the checks that hold its copies not found yet, each with what blocks it, and how many
  copies the seed places for the slot; `nil` and the time waited as for `blocked/3`.
  """
  @spec blocked_item(GenServer.server(), String.t(), BlockedItemRequest.t()) :: BlockedItemFound.t() | nil
  def blocked_item(server, id, %BlockedItemRequest{} = request) do
    case ask_blocked(server, id, request) do
      nil -> nil
      reply -> Questions.blocked_item(reply)
    end
  end

  defp ask_blocked(server, id, request) do
    case running(server, id) do
      {:ok, run, _mismatches, times} ->
        wait = if request.full, do: times.full_blocked, else: times.blocked
        Run.ask(run, Questions.pairs(request), wait, request.full)

      nil ->
        nil
    end
  end

  @doc "Stops what session `id`'s logic resolves fully (`blocked/3`, `blocked_item/3`): `nil` for who asked it."
  @spec stop_full(GenServer.server(), String.t()) :: :ok
  def stop_full(server, id) do
    case running(server, id) do
      {:ok, run, _mismatches, _times} -> Run.stop_full(run)
      nil -> :ok
    end
  end

  defp running(server, id), do: GenServer.call(server, {:running, id}, @call_timeout)

  # The server

  @impl GenServer
  @spec init([option()]) :: {:ok, map()}
  def init(opts) do
    # The runs are linked: their ends are messages here
    Process.flag(:trap_exit, true)
    python = Keyword.get(opts, :python, "python")
    answer = Keyword.get(opts, :answer_time, 60_000)
    blocked = Keyword.get(opts, :blocked_time, answer + 30_000)
    full_blocked = Keyword.get(opts, :full_blocked_time, blocked + 280_000)

    config = %{
      dirs: Keyword.get_lazy(opts, :dirs, fn -> SessionDirs.new(Keyword.fetch!(opts, :data_dir)) end),
      ap_root: Keyword.fetch!(opts, :ap_root),
      spawner: Keyword.get(opts, :spawner, {:command, [python]}),
      python: python,
      apworlds: Keyword.get(opts, :apworlds, NoApworlds),
      user: Keyword.get_lazy(opts, :user, fn -> Application.get_env(:gateway, :process_user) end),
      temp_parent: Keyword.get_lazy(opts, :temp_parent, &ProcessTemp.default_parent/0),
      socket_parent: Keyword.get_lazy(opts, :socket_parent, fn -> System.tmp_dir() || "/tmp" end),
      build_time: Keyword.get(opts, :build_time, 30 * 60_000)
    }

    state = %{
      config: config,
      times: %{answer: answer, blocked: blocked, full_blocked: full_blocked},
      at_once: Keyword.get(opts, :at_once, 2),
      runs: %{},
      logs: %{},
      ended_at: %{},
      holders: %{},
      waiting: :queue.new()
    }

    {:ok, state}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()} | {:noreply, map()}
  def handle_call({:progress, id}, _from, state), do: {:reply, progress_of(state, id), state}

  def handle_call({:log, id, since}, _from, state) do
    lines =
      case Map.fetch(state.logs, id) do
        {:ok, log} -> LogBuffer.since(log, since, @log_page)
        :error -> nil
      end

    {:reply, lines, state}
  end

  def handle_call({:server_running, id}, _from, state) do
    {:reply, :ok, start_run(%{state | ended_at: Map.delete(state.ended_at, id)}, id)}
  end

  def handle_call({:server_ended, id}, _from, state) do
    ended_at = if Map.has_key?(state.runs, id), do: Map.put(state.ended_at, id, now()), else: state.ended_at
    {:reply, :ok, %{state | ended_at: ended_at}}
  end

  def handle_call({:sweep, idle_minutes}, _from, state) do
    linger = max(idle_minutes, @linger_minutes) * 60_000
    at = now()
    ended = for {id, since} <- state.ended_at, at - since >= linger, do: id
    ended = Enum.sort(ended)

    state =
      Enum.reduce(ended, state, fn id, acc ->
        acc = %{acc | ended_at: Map.delete(acc.ended_at, id)}
        acc |> add_lines(id, ["[gateway] Ended: its game server hasn't run for #{idle_minutes} min"]) |> stop_run(id)
      end)

    {:reply, ended, state}
  end

  def handle_call({:rebuild, id}, _from, state) do
    if SpoilerStages.read(state.config.dirs, id) == nil do
      {:reply, false, state}
    else
      {:reply, true, state |> stop_run(id) |> start_run(id)}
    end
  end

  def handle_call({:stop, id}, _from, state), do: {:reply, :ok, stop_run(state, id)}

  def handle_call(:stop_all, _from, state) do
    {:reply, :ok, state.runs |> Map.keys() |> Enum.reduce(state, &stop_run(&2, &1))}
  end

  def handle_call({:forget, id}, _from, state) do
    {:reply, :ok, %{state | logs: Map.delete(state.logs, id), ended_at: Map.delete(state.ended_at, id)}}
  end

  def handle_call({:running, id}, _from, state) do
    case Map.fetch(state.runs, id) do
      {:ok, %{status: :running, pid: pid, mismatches: mismatches}} when is_pid(pid) ->
        {:reply, {:ok, pid, mismatches, state.times}, state}

      _ ->
        {:reply, nil, state}
    end
  end

  # A build place, for a run: given at once, or once one is free (in the order asked)
  def handle_call(:place, {pid, _tag} = from, state) do
    ref = Process.monitor(pid)

    if map_size(state.holders) < state.at_once do
      {:reply, :ok, %{state | holders: Map.put(state.holders, pid, ref)}}
    else
      {:noreply, %{state | waiting: :queue.in({pid, from, ref}, state.waiting)}}
    end
  end

  @impl GenServer
  @spec handle_cast(term(), map()) :: {:noreply, map()}
  def handle_cast({:place_done, pid}, state) do
    case Map.pop(state.holders, pid) do
      {nil, _holders} ->
        {:noreply, state}

      {ref, holders} ->
        _ = Process.demonitor(ref, [:flush])
        {:noreply, grant(%{state | holders: holders})}
    end
  end

  def handle_cast({:lines, id, texts}, state), do: {:noreply, add_lines(state, id, texts)}

  def handle_cast({:status, id, pid, status, problem, mismatches}, state) do
    case Map.fetch(state.runs, id) do
      {:ok, %{pid: ^pid} = run} ->
        run = %{run | status: status, since: now(), problem: problem, mismatches: mismatches}
        {:noreply, %{state | runs: Map.put(state.runs, id, run)}}

      _ ->
        {:noreply, state}
    end
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info({:DOWN, ref, :process, pid, _reason}, state) do
    case Map.fetch(state.holders, pid) do
      {:ok, ^ref} ->
        {:noreply, grant(%{state | holders: Map.delete(state.holders, pid)})}

      _ ->
        waiting = :queue.filter(fn {_pid, _from, waiting_ref} -> waiting_ref != ref end, state.waiting)
        {:noreply, %{state | waiting: waiting}}
    end
  end

  def handle_info({:EXIT, pid, reason}, state), do: {:noreply, run_ended(state, pid, reason)}
  def handle_info(_message, state), do: {:noreply, state}

  @impl GenServer
  @spec terminate(term(), map()) :: :ok
  def terminate(_reason, state) do
    # Their trees and folders go with them
    Enum.each(state.runs, fn {_id, run} -> kill(run.pid) end)
  end

  # Runs

  defp progress_of(state, id) do
    if SpoilerStages.read(state.config.dirs, id) == nil do
      nil
    else
      case Map.fetch(state.runs, id) do
        {:ok, run} -> %LogicProgress{status: run.status, since: run.since, problem: run.problem}
        :error -> %LogicProgress{status: :stopped}
      end
    end
  end

  # Built or being built; a failed build stays failed until it is built again by hand (`rebuild` ends it first)
  defp start_run(state, id) do
    if Map.has_key?(state.runs, id) do
      state
    else
      logs = Map.put_new_lazy(state.logs, id, fn -> LogBuffer.new(@log_lines) end)
      {:ok, pid} = Run.start_link(%{id: id, logic: self(), config: state.config})
      run = %{pid: pid, status: :starting, since: now(), problem: nil, mismatches: %{}}
      %{state | logs: logs, runs: Map.put(state.runs, id, run)}
    end
  end

  defp stop_run(state, id) do
    case Map.pop(state.runs, id) do
      {nil, _runs} ->
        state

      {run, runs} ->
        kill(run.pid)
        %{state | runs: runs}
    end
  end

  # Its build place and the APWorld library are free at once: nothing of it waits for anything
  defp kill(pid) when is_pid(pid) do
    Process.unlink(pid)
    Process.exit(pid, :kill)
    :ok
  end

  defp kill(_pid), do: :ok

  # A run's process ended: by itself after its script's end (its status said so), or by a crash
  defp run_ended(state, pid, reason) do
    case Enum.find(state.runs, fn {_id, run} -> run.pid == pid end) do
      {id, run} -> state |> crashed(id, run, reason) |> without_pid(id)
      nil -> state
    end
  end

  defp crashed(state, _id, %{status: :failed}, _reason), do: state

  defp crashed(state, id, run, reason) do
    why = "its run ended: #{inspect(reason)}"
    Logger.warning("Logic of #{id}: #{why}")
    state = add_lines(state, id, ["[gateway] Failed: #{why}"])
    %{state | runs: Map.put(state.runs, id, %{run | status: :failed, since: now(), problem: why})}
  end

  defp without_pid(state, id), do: %{state | runs: Map.update!(state.runs, id, &%{&1 | pid: nil})}

  defp grant(state) do
    if map_size(state.holders) < state.at_once do
      case :queue.out(state.waiting) do
        {{:value, {pid, from, ref}}, waiting} ->
          GenServer.reply(from, :ok)
          grant(%{state | holders: Map.put(state.holders, pid, ref), waiting: waiting})

        {:empty, _waiting} ->
          state
      end
    else
      state
    end
  end

  defp add_lines(state, id, texts) do
    case Map.fetch(state.logs, id) do
      {:ok, log} -> %{state | logs: Map.put(state.logs, id, Enum.reduce(texts, log, &LogBuffer.add(&2, &1)))}
      :error -> state
    end
  end

  defp now, do: System.system_time(:millisecond)
end
