defmodule Randogeddon.Gateway.ConnectionLimits do
  @moduledoc """
  Counts the game clients' connections that aren't in a slot yet against their `Limits` (ConnectionLimits.kt): one
  count for the whole gateway, and one per address (`Randogeddon.Core.AddressRange.address_key/1`: an IPv6 /64 as
  one). Anyone on the internet reaches the gateway, and each connection opens one to MultiServer, so the ones that
  haven't shown a slot's password are kept short and few.

  A connection's place is a ticket (`enter/2`): it no longer counts once its `Connect` passed (`joined/2`), and is
  given back with `leave/2`, or when the process that entered ends (it is watched: a connection that crashed doesn't
  keep its place, where Kotlin relied on its `finally`).
  """

  use GenServer

  alias Randogeddon.Core.AddressRange

  # The largest frame a game client may send, on the wire and unpacked: its packets are small, the big ones come from
  # the server
  @client_frame_limit 1024 * 1024

  defmodule Limits do
    @moduledoc """
    What a game client may take of the gateway before it is in a slot (ConnectionLimits.kt's `Limits`):

      * `waiting` - connections not in a slot yet, of everyone; the ones in a slot aren't limited
      * `per_address` - of those, from one address (an IPv6 /64 as one): so a few addresses can't take every place.
        Generous, since behind a VPN, a carrier's or a shared gateway's address are many households; a real client is
        in its slot within a second
      * `connect_within` - how long (ms) a connection may wait for its `Connect` (a text client asks for the slot's
        name first), counted from its arrival: the wake of a sleeping game server is part of it
      * `frames_before_connect` - frames a connection may send before its `Connect` (the data package is asked first)
      * `packets_before_connect` - packets in those frames, in all: each `GetDataPackage` makes MultiServer encode the
        data package (several MB for a large multiworld), or the gateway read it (`Randogeddon.Gateway.KeptRoom`), so a
        frame full of them isn't let through. A real client asks once
    """

    defstruct waiting: 1024,
              per_address: 32,
              connect_within: 300_000,
              frames_before_connect: 32,
              packets_before_connect: 32

    @type t :: %__MODULE__{
            waiting: non_neg_integer(),
            per_address: non_neg_integer(),
            connect_within: non_neg_integer(),
            frames_before_connect: non_neg_integer(),
            packets_before_connect: non_neg_integer()
          }
  end

  @typedoc "A connection's place among the waiting ones."
  @type ticket :: reference()

  @typedoc "`start_link/1`'s options: the `limits` (default `%Limits{}`) and a `name`."
  @type option :: {:limits, Limits.t()} | {:name, GenServer.name()}

  @doc "The largest frame a game client may send, on the wire and unpacked (bytes)."
  @spec client_frame_limit() :: pos_integer()
  def client_frame_limit, do: @client_frame_limit

  @doc "The counts, empty."
  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts \\ []) do
    case Keyword.fetch(opts, :name) do
      {:ok, name} -> GenServer.start_link(__MODULE__, opts, name: name)
      :error -> GenServer.start_link(__MODULE__, opts)
    end
  end

  @doc "The limits counted against."
  @spec limits(GenServer.server()) :: Limits.t()
  def limits(server), do: GenServer.call(server, :limits)

  @doc """
  A place for a new connection from `address`, for the calling process; or why there's none: too many wait for their
  `Connect`, of everyone (`:all`) or from this address (`:address`).
  """
  @spec enter(GenServer.server(), String.t()) :: {:ok, ticket()} | {:full, :all | :address}
  def enter(server, address), do: GenServer.call(server, {:enter, address})

  @doc "Its `Connect` passed: it no longer counts as waiting (once; nothing after `leave/2`)."
  @spec joined(GenServer.server(), ticket()) :: :ok
  def joined(server, ticket), do: GenServer.call(server, {:joined, ticket})

  @doc "Whether the ticket's `Connect` passed (`false` once it left)."
  @spec joined?(GenServer.server(), ticket()) :: boolean()
  def joined?(server, ticket), do: GenServer.call(server, {:joined?, ticket})

  @doc "The place given back (once: a second leave gives nothing back)."
  @spec leave(GenServer.server(), ticket()) :: :ok
  def leave(server, ticket), do: GenServer.call(server, {:leave, ticket})

  @doc "How many from `address` (its key) wait now."
  @spec waiting_from(GenServer.server(), String.t()) :: non_neg_integer()
  def waiting_from(server, address), do: GenServer.call(server, {:waiting_from, address})

  @doc """
  `text` for a log line: at most 80 characters, no control characters (a name a client sent could bring line breaks).
  """
  @spec printable(String.t() | nil) :: String.t()
  def printable(nil), do: ""

  def printable(text) when is_binary(text),
    do: text |> String.replace_invalid() |> String.slice(0, 80) |> without_controls("?")

  @doc "`text` with each control character (C0, DEL and C1, a line break among them) made `replacement`."
  @spec without_controls(String.t(), String.t()) :: String.t()
  def without_controls(text, replacement), do: String.replace(text, ~r/[\x{0}-\x{1F}\x{7F}-\x{9F}]/u, replacement)

  @impl GenServer
  @spec init([option()]) :: {:ok, map()}
  def init(opts) do
    {:ok, %{limits: Keyword.get(opts, :limits, %Limits{}), waiting: 0, by_address: %{}, tickets: %{}}}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()}
  def handle_call(:limits, _from, state), do: {:reply, state.limits, state}

  def handle_call({:enter, address}, {owner, _tag}, state) do
    key = AddressRange.address_key(address)

    cond do
      state.waiting >= state.limits.waiting ->
        {:reply, {:full, :all}, state}

      Map.get(state.by_address, key, 0) >= state.limits.per_address ->
        {:reply, {:full, :address}, state}

      true ->
        ticket = Process.monitor(owner)
        tickets = Map.put(state.tickets, ticket, %{key: key, in_slot: false})
        by_address = Map.update(state.by_address, key, 1, &(&1 + 1))
        {:reply, {:ok, ticket}, %{state | waiting: state.waiting + 1, by_address: by_address, tickets: tickets}}
    end
  end

  def handle_call({:joined, ticket}, _from, state) do
    case Map.fetch(state.tickets, ticket) do
      {:ok, %{in_slot: false, key: key} = entry} ->
        tickets = Map.put(state.tickets, ticket, %{entry | in_slot: true})
        {:reply, :ok, free(%{state | tickets: tickets}, key)}

      _ ->
        {:reply, :ok, state}
    end
  end

  def handle_call({:joined?, ticket}, _from, state) do
    {:reply, match?({:ok, %{in_slot: true}}, Map.fetch(state.tickets, ticket)), state}
  end

  def handle_call({:leave, ticket}, _from, state), do: {:reply, :ok, left(state, ticket)}

  def handle_call({:waiting_from, address}, _from, state) do
    {:reply, Map.get(state.by_address, AddressRange.address_key(address), 0), state}
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info({:DOWN, ticket, :process, _owner, _reason}, state), do: {:noreply, left(state, ticket)}
  def handle_info(_message, state), do: {:noreply, state}

  defp left(state, ticket) do
    case Map.pop(state.tickets, ticket) do
      {nil, _tickets} ->
        state

      {entry, tickets} ->
        _ = Process.demonitor(ticket, [:flush])
        state = %{state | tickets: tickets}
        if entry.in_slot, do: state, else: free(state, entry.key)
    end
  end

  # Gone at 0, so the map holds only the addresses that wait
  defp free(state, key) do
    by_address =
      case Map.get(state.by_address, key, 0) do
        n when n <= 1 -> Map.delete(state.by_address, key)
        n -> Map.put(state.by_address, key, n - 1)
      end

    %{state | waiting: state.waiting - 1, by_address: by_address}
  end
end
