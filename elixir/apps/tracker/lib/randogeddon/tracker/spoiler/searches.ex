defmodule Randogeddon.Tracker.Spoiler.Searches do
  @moduledoc """
  Searching a spoiler log costs the server a pass over all of it (Spoilers.kt's `SpoilerSearches`): per user one search
  at a time, and no sooner than 500 ms after their last one (it waits for that), also after one that failed or whose
  request ended. A search asked for while one runs is refused. The search itself runs in the process that asks
  (`paced/3`), so one user's never holds up another's; this one only says when.
  """

  use GenServer

  @spacing_ms 500

  @doc "Starts it. Options: `name` (this module's by default), `spacing_ms` (#{@spacing_ms})."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    spacing = Keyword.get(opts, :spacing_ms, @spacing_ms)
    GenServer.start_link(__MODULE__, spacing, name: Keyword.get(opts, :name, __MODULE__))
  end

  @doc "How long after the end of a user's search their next one starts at the soonest."
  @spec spacing_ms() :: pos_integer()
  def spacing_ms, do: @spacing_ms

  @doc "`search` for `user`, paced; `:busy`: one of theirs is still running (or waits for its turn)."
  @spec paced(GenServer.server(), String.t(), (-> found)) :: {:ok, found} | :busy when found: term()
  def paced(searches, user, search) do
    case GenServer.call(searches, {:begin, user}) do
      {:wait, ms} -> {:ok, run(searches, user, search, ms)}
      :busy -> :busy
    end
  end

  defp run(searches, user, search, wait_ms) do
    Process.sleep(wait_ms)
    search.()
  after
    :ok = GenServer.call(searches, {:ended, user})
  end

  # `running`: whose search runs, with the monitor of the process it runs in; `last`: when each user's last one ended
  @impl GenServer
  @spec init(non_neg_integer()) :: {:ok, map()}
  def init(spacing), do: {:ok, %{spacing: spacing, running: %{}, last: %{}}}

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()}
  def handle_call({:begin, user}, _from, %{running: running} = state) when is_map_key(running, user),
    do: {:reply, :busy, state}

  def handle_call({:begin, user}, {pid, _tag}, state) do
    now = now()
    wait = max(Map.get(state.last, user, now - state.spacing) + state.spacing - now, 0)
    # Only who has to wait still is remembered
    last = Map.filter(state.last, fn {_user, at} -> at + state.spacing > now end)
    {:reply, {:wait, wait}, %{state | running: Map.put(state.running, user, Process.monitor(pid)), last: last}}
  end

  def handle_call({:ended, user}, _from, state) do
    case state.running do
      %{^user => monitor} ->
        true = Process.demonitor(monitor, [:flush])
        {:reply, :ok, ended(state, user)}

      _none ->
        {:reply, :ok, state}
    end
  end

  # The request of a search ended without its end (its client went, it was killed)
  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info({:DOWN, monitor, :process, _pid, _reason}, state) do
    case Enum.find(state.running, fn {_user, of} -> of == monitor end) do
      {user, _monitor} -> {:noreply, ended(state, user)}
      nil -> {:noreply, state}
    end
  end

  def handle_info(_other, state), do: {:noreply, state}

  defp ended(state, user),
    do: %{state | running: Map.delete(state.running, user), last: Map.put(state.last, user, now())}

  defp now, do: System.monotonic_time(:millisecond)
end
