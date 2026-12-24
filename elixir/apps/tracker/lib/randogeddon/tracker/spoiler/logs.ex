defmodule Randogeddon.Tracker.Spoiler.Logs do
  @moduledoc """
  The spoiler logs of the sessions (Spoilers.kt's `Spoilers`), from the gateway (the seed's, or the one completed after
  it), kept once read until the session is deleted (`forget/2`); read again when the gateway has completed a higher
  level of it.

  How they are kept, and why: a big seed's log has hundreds of thousands of lines. Everything large is a binary (the
  text, where its lines are, its placements, its paths), and a binary of that size is shared between processes, not
  copied: what lies in this process's table (ETS) for a session is a few words that point to it. So a request takes a
  log, or a part of it, out of the table itself and does its own work (its page, its search) in its own process:
  nobody waits for this one, whose only work is to say who fetches what.

  A log is fetched, and each of its parts worked out (`part/4`: its playthrough, settings, slots, placements, paths),
  when it is first asked for, in a process of its own: whoever asks meanwhile waits for that one, others of another
  session or another part don't. If it fails (the gateway away), each of those who wait gets that failure and nothing
  is kept: the next one tries again. A part belongs to the log it was made of and goes with it.
  """

  use GenServer

  alias Randogeddon.Core.Models.SpoilerProgress
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Spoiler.Log

  # A complete log's level
  @complete 3

  @doc "Starts it; `name:` its name and its table's (this module's by default)."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, name, name: name)
  end

  @doc """
  The spoiler log of the session `live`, from the gateway of `client` if it isn't kept as the gateway has it now (as
  far as it said at its last look); `nil`: it has none. Raises what the client raises.
  """
  @spec of(atom(), GameServerClient.t(), LiveSession.t()) :: Log.t() | nil
  def of(logs, %GameServerClient{} = client, %LiveSession{id: id} = live) do
    level = level(live)
    seed = live.record.seed_name
    kept(logs, {id, :log}, level, fn -> fetched(client, id, seed, level) end)
  end

  # Complete, or how far the gateway is with it
  defp level(%LiveSession{server: %{spoiler: %SpoilerProgress{level: level}}}), do: level
  defp level(%LiveSession{}), do: @complete

  defp fetched(client, id, seed, level) do
    case GameServerClient.spoiler(client, id) do
      nil -> nil
      text -> Log.new(seed, text, level)
    end
  end

  @doc "A part of `log`, session `id`'s (`of/3`), worked out the first time it is asked for (`Log.work_out/2`)."
  @spec part(atom(), String.t(), Log.t(), Log.part()) :: Log.worked_out()
  def part(logs, id, %Log{} = log, part),
    do: kept(logs, {id, kind(part)}, {log.stamp, part}, fn -> Log.work_out(log, part) end)

  # The placements told apart by other slots than the seed's: only the last ones (the slots the tracker knows)
  defp kind({:placements, _names}), do: :placed
  defp kind(part), do: part

  @doc "Session `id` was deleted: its log goes (also one still being read). Nothing to do where none are kept."
  @spec forget(atom(), String.t()) :: :ok
  def forget(logs \\ __MODULE__, id) do
    case GenServer.whereis(logs) do
      nil -> :ok
      pid -> GenServer.call(pid, {:forget, id})
    end
  end

  # What the table has at `key` with `mark`, else what `make` makes of it, once for all who ask
  defp kept(logs, key, mark, make) do
    case look(logs, key, mark) do
      {:ok, value} -> value
      :none -> made(logs, {:make, key, mark, make})
    end
  end

  defp made(logs, request) do
    case GenServer.call(logs, request, :infinity) do
      {:ok, value} -> value
      {:raised, exception} -> raise exception
    end
  end

  defp look(table, key, mark) do
    case :ets.lookup(table, key) do
      [{^key, ^mark, value}] -> {:ok, value}
      _other -> :none
    end
  end

  # ------------------------------------------------------------------------------------------------- the process

  # `works`: what is being made, by the token its process answers with: its key and mark, who waits for it, the
  # process's monitor, and whether it is kept (not once its session was deleted)
  @impl GenServer
  @spec init(atom()) :: {:ok, map()}
  def init(name) do
    {:ok, %{table: :ets.new(name, [:named_table, :set, :protected, read_concurrency: true]), works: %{}}}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()} | {:noreply, map()}
  def handle_call({:make, key, mark, make}, from, state) do
    # It may have been made since the caller looked
    case look(state.table, key, mark) do
      {:ok, value} -> {:reply, {:ok, value}, state}
      :none -> {:noreply, %{state | works: wait(state.works, key, mark, make, from)}}
    end
  end

  def handle_call({:forget, id}, _from, state) do
    :ok = drop(state.table, id)
    works = Map.new(state.works, fn {token, work} -> {token, %{work | keep: work.keep and not of?(work, id)}} end)
    {:reply, :ok, %{state | works: works}}
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()} | {:noreply, map(), :hibernate}
  def handle_info({:made, token, outcome}, state), do: ended(state, token, outcome)

  # It ended without an answer
  def handle_info({:DOWN, monitor, :process, _pid, _reason}, state) do
    case Enum.find(state.works, fn {_token, work} -> work.monitor == monitor end) do
      {token, _work} -> ended(state, token, {:raised, RuntimeError.exception("The spoiler log couldn't be read")})
      nil -> {:noreply, state}
    end
  end

  def handle_info(_other, state), do: {:noreply, state}

  defp wait(works, key, mark, make, from) do
    case Enum.find(works, fn {_token, work} -> work.keep and work.key == key and work.mark == mark end) do
      {token, work} ->
        Map.put(works, token, %{work | waiting: [from | work.waiting]})

      nil ->
        {token, monitor} = start(make)
        Map.put(works, token, %{key: key, mark: mark, waiting: [from], monitor: monitor, keep: true})
    end
  end

  defp start(make) do
    logs = self()
    token = make_ref()
    {_pid, monitor} = spawn_monitor(fn -> send(logs, {:made, token, outcome(make)}) end)
    {token, monitor}
  end

  defp outcome(make) do
    {:ok, make.()}
  rescue
    exception -> {:raised, exception}
  end

  defp ended(state, token, outcome) do
    case Map.pop(state.works, token) do
      {nil, _works} ->
        {:noreply, state}

      {work, works} ->
        true = Process.demonitor(work.monitor, [:flush])
        :ok = keep(state.table, work, outcome)
        Enum.each(work.waiting, &GenServer.reply(&1, outcome))
        # The process lets go of the binaries that went through it: only the table holds them
        {:noreply, %{state | works: works}, :hibernate}
    end
  end

  defp keep(table, %{keep: true, key: {id, :log} = key, mark: level}, {:ok, %Log{} = log}) do
    # The parts of the log before go with it
    :ok = drop(table, id)
    true = :ets.insert(table, {key, level, log})
    :ok
  end

  defp keep(table, %{keep: true, key: {id, _kind} = key, mark: {stamp, _part} = mark}, {:ok, value}) do
    case :ets.lookup(table, {id, :log}) do
      [{_key, _level, %Log{stamp: ^stamp}}] ->
        true = :ets.insert(table, {key, mark, value})
        :ok

      # Of a log that was read again meanwhile (or forgotten)
      _other ->
        :ok
    end
  end

  # A failure, no log, or a deleted session's
  defp keep(_table, _work, _outcome), do: :ok

  defp drop(table, id) do
    true = :ets.match_delete(table, {{id, :_}, :_, :_})
    :ok
  end

  defp of?(%{key: {of, _kind}}, id), do: of == id
end
