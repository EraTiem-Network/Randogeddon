defmodule Randogeddon.Gateway.Relay.SlotClients do
  @moduledoc """
  A session's game clients in a slot, by slot (Relay.kt's `SlotClients`): closed together when someone is taken off
  the slot. A client is its relay connection's process; one that ends is taken off by itself (it is watched).

  A connection is filed under a slot only after its `Connect` was checked, maybe with the password from before a
  `close/3`; so it takes a `mark/1` before the check, and `add/4` tells it when its slot was closed since: then it
  closes itself.
  """

  use GenServer

  @doc "A session's (no clients yet)."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    case Keyword.fetch(opts, :name) do
      {:ok, name} -> GenServer.start_link(__MODULE__, :ok, name: name)
      :error -> GenServer.start_link(__MODULE__, :ok)
    end
  end

  @doc "The `close/3`s so far: given to `add/4` by a client that is about to be checked."
  @spec mark(GenServer.server()) :: non_neg_integer()
  def mark(server), do: GenServer.call(server, :mark)

  @doc """
  Files `client` under `slot`; `nil` when it is, else the reason `slot` was closed with since `since` (the client's
  `mark/1` before its `Connect` was checked): then it is closed by the caller.
  """
  @spec add(GenServer.server(), String.t(), pid(), non_neg_integer()) :: String.t() | nil
  def add(server, slot, client, since), do: GenServer.call(server, {:add, slot, client, since})

  @doc "Takes `client` off `slot`."
  @spec remove(GenServer.server(), String.t(), pid()) :: :ok
  def remove(server, slot, client), do: GenServer.call(server, {:remove, slot, client})

  @doc """
  Closes every connection in `slot` (`reason` to the client, as a policy violation), also one still being let in; how
  many there were. Each gets `{Randogeddon.Gateway.Relay.SlotClients, :close, reason}`.
  """
  @spec close(GenServer.server(), String.t(), String.t()) :: non_neg_integer()
  def close(server, slot, reason), do: GenServer.call(server, {:close, slot, reason})

  @impl GenServer
  @spec init(:ok) :: {:ok, map()}
  def init(:ok), do: {:ok, %{by_slot: %{}, closed: %{}, closes: 0, watched: %{}}}

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()}
  def handle_call(:mark, _from, state), do: {:reply, state.closes, state}

  def handle_call({:add, slot, client, since}, _from, state) do
    case Map.fetch(state.closed, slot) do
      {:ok, {n, reason}} when n > since ->
        {:reply, reason, state}

      _ ->
        by_slot = Map.update(state.by_slot, slot, MapSet.new([client]), &MapSet.put(&1, client))
        {:reply, nil, watch(%{state | by_slot: by_slot}, client)}
    end
  end

  def handle_call({:remove, slot, client}, _from, state) do
    {:reply, :ok, %{state | by_slot: without(state.by_slot, slot, client)}}
  end

  def handle_call({:close, slot, reason}, _from, state) do
    closes = state.closes + 1
    {clients, by_slot} = Map.pop(state.by_slot, slot, MapSet.new())
    Enum.each(clients, &send(&1, {__MODULE__, :close, reason}))
    state = %{state | closes: closes, closed: Map.put(state.closed, slot, {closes, reason}), by_slot: by_slot}
    {:reply, MapSet.size(clients), state}
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info({:DOWN, _ref, :process, client, _reason}, state) do
    by_slot = Enum.reduce(Map.keys(state.by_slot), state.by_slot, &without(&2, &1, client))
    {:noreply, %{state | by_slot: by_slot, watched: Map.delete(state.watched, client)}}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp watch(state, client) do
    if Map.has_key?(state.watched, client),
      do: state,
      else: %{state | watched: Map.put(state.watched, client, Process.monitor(client))}
  end

  defp without(by_slot, slot, client) do
    case Map.fetch(by_slot, slot) do
      {:ok, clients} ->
        clients = MapSet.delete(clients, client)
        if MapSet.size(clients) == 0, do: Map.delete(by_slot, slot), else: Map.put(by_slot, slot, clients)

      :error ->
        by_slot
    end
  end
end
