defmodule Randogeddon.Gateway.MinecraftTunnel.Connection do
  @moduledoc """
  One tunnel of Randogeddon Bridge's for a Minecraft Dig slot (MinecraftTunnel.kt's `minecraftTunnel` and `pass`): a
  `WebSock` handler, one process per tunnel (Bandit's), which also owns its TCP connection to the Minecraft server.

  Kotlin read the client's first packets one after the other; here they are taken from the binary messages as they
  come, in phases: the handshake; for the server list's look (state 1) the status request, answered with the server's
  state while it doesn't run, then the ping within `status_wait` (answered too); for a join (state 2) the login start,
  then the start of the server, the wait (`keep_waiting` requests every `keep_waiting` ms, looked every `look_every`
  ms, at most `start_wait`), the client's answers to those requests (each a login plugin response, dropped); then the
  server takes over (`:passing`): the held packets and what came after them first, then every byte both ways until
  either side ends. Each end closes the tunnel with 1000 and no reason, as Kotlin's `finally` did.

  A text message before the server took over ends the tunnel (Kotlin read binary frames only), one after it is passed
  over. Before the server takes over at most `max_held/0` bytes wait to be read (Kotlin held what its channel held);
  more ends the tunnel. The tunnel is pinged as the relay's clients are.
  """

  @behaviour WebSock

  require Logger

  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.Minecraft
  alias Randogeddon.Gateway.MinecraftTunnel

  @normal 1000
  @max_held 64 * 1024
  @connect_timeout 30_000
  @asleep "Randogeddon: asleep, join to wake it"
  @starting "Randogeddon: starting…"
  @too_late "Randogeddon: the Minecraft server didn't start in time. Join again in a moment."

  defstruct [
    :minecraft,
    :id,
    :slot,
    :timings,
    :ping,
    # :handshake, :status_request, :status_ping, :login, :waiting, :passing
    phase: :handshake,
    # The bytes read and not taken yet
    buffer: "",
    # The packets for the server, newest first
    held: [],
    starting: false,
    # The keep-waiting requests sent, and the client's answers to them taken
    asked: 0,
    answered: 0,
    last_asked: nil,
    ready: false,
    socket: nil,
    # Frames for the client, newest first
    out: []
  ]

  @type t :: %__MODULE__{}

  @doc "The most bytes that wait to be read before the server takes over."
  @spec max_held() :: pos_integer()
  def max_held, do: @max_held

  @impl WebSock
  @spec init({:refused, non_neg_integer(), String.t()} | {:tunnel, map()}) :: WebSock.handle_result()
  def init({:refused, code, reason}), do: {:stop, :normal, {code, reason}, nil}

  def init({:tunnel, tunnel}) do
    _ = Process.send_after(self(), :ping, tunnel.ping)

    state = %__MODULE__{
      minecraft: tunnel.minecraft,
      id: tunnel.id,
      slot: tunnel.slot,
      timings: tunnel.timings,
      ping: tunnel.ping
    }

    {:ok, state}
  end

  @impl WebSock
  @spec handle_in({binary(), [opcode: :text | :binary]}, t()) :: WebSock.handle_result()
  def handle_in({data, opcode: :binary}, %__MODULE__{phase: :passing} = state) do
    case :gen_tcp.send(state.socket, data) do
      :ok -> {:ok, state}
      {:error, reason} -> finish(ended(state, reason))
    end
  end

  def handle_in({_data, opcode: :text}, %__MODULE__{phase: :passing} = state), do: {:ok, state}
  def handle_in({_data, opcode: :text}, state), do: finish({:close, state})

  def handle_in({data, opcode: :binary}, state) do
    buffer = state.buffer <> data

    if byte_size(buffer) > @max_held do
      finish(ended(state, "more than #{@max_held} bytes before the server took over"))
    else
      finish(step(%{state | buffer: buffer}))
    end
  end

  @impl WebSock
  @spec handle_info(term(), t()) :: WebSock.handle_result()
  def handle_info(:ping, state) do
    _ = Process.send_after(self(), :ping, state.ping)
    finish({:cont, push(state, {:ping, ""})})
  end

  def handle_info({:tcp, socket, data}, %__MODULE__{socket: socket} = state) do
    _ = :inet.setopts(socket, active: :once)
    finish({:cont, push(state, {:binary, data})})
  end

  def handle_info({:tcp_closed, socket}, %__MODULE__{socket: socket} = state), do: finish({:close, state})

  def handle_info({:tcp_error, socket, reason}, %__MODULE__{socket: socket} = state),
    do: finish(ended(state, reason))

  def handle_info(:status_wait, %__MODULE__{phase: :status_ping} = state), do: finish({:close, state})
  def handle_info(:tick, %__MODULE__{phase: :waiting, ready: false} = state), do: finish(tick(state))

  def handle_info(:too_late, %__MODULE__{phase: :waiting, ready: false} = state) do
    finish({:close, push(state, {:binary, MinecraftTunnel.login_disconnect(@too_late)})})
  end

  def handle_info(_message, state), do: {:ok, state}

  @impl WebSock
  @spec terminate(term(), t() | nil) :: :ok
  def terminate(_reason, %__MODULE__{socket: socket}) when socket != nil do
    _ = :gen_tcp.close(socket)
    :ok
  end

  def terminate(_reason, _state), do: :ok

  # The frames for the client, then on or closed (1000, no reason)
  defp finish({:cont, %__MODULE__{out: []} = state}), do: {:ok, state}
  defp finish({:cont, state}), do: {:push, Enum.reverse(state.out), %{state | out: []}}
  defp finish({:close, %__MODULE__{out: []} = state}), do: {:stop, :normal, {@normal, ""}, state}
  defp finish({:close, state}), do: {:stop, :normal, {@normal, ""}, Enum.reverse(state.out), %{state | out: []}}

  defp push(state, frame), do: %{state | out: [frame | state.out]}

  # A tunnel that ends for a reason of its own (the client sent what it shouldn't, a connection broke)
  defp ended(state, reason) do
    Logger.debug("A tunnel for #{state.id}'s #{ConnectionLimits.printable(state.slot)}: #{reason_text(reason)}")
    {:close, state}
  end

  defp reason_text(reason) when is_binary(reason), do: reason
  defp reason_text(reason), do: inspect(reason)

  # The next packet of the buffer, for the phase: on with it, or wait for more
  defp next_packet(state, taken) do
    case MinecraftTunnel.take_packet(state.buffer) do
      {:ok, packet, rest} -> taken.(packet, %{state | buffer: rest})
      :more -> {:cont, state}
      {:error, why} -> ended(state, why)
    end
  end

  defp step(%__MODULE__{phase: :handshake} = state), do: next_packet(state, &handshake/2)
  defp step(%__MODULE__{phase: :status_request} = state), do: next_packet(state, &status_request/2)
  defp step(%__MODULE__{phase: :status_ping} = state), do: next_packet(state, &status_ping/2)
  defp step(%__MODULE__{phase: :login} = state), do: next_packet(state, &login/2)
  defp step(%__MODULE__{phase: :waiting} = state), do: answers(state)

  defp handshake(packet, state) do
    case MinecraftTunnel.next_state(packet) do
      1 -> status(packet, state)
      2 -> step(%{state | phase: :login, held: [packet.raw]})
      _other -> {:close, state}
    end
  rescue
    error in ArgumentError -> ended(state, Exception.message(error))
  end

  # The server list's look: running, the server answers itself
  defp status(packet, state) do
    if Minecraft.address(state.minecraft, state.id, state.slot) != nil do
      pass(%{state | held: [packet.raw]})
    else
      view = Enum.find(Minecraft.servers(state.minecraft, state.id).servers, &(&1.slot == state.slot))
      step(%{state | phase: :status_request, starting: match?(%{status: :starting}, view)})
    end
  end

  # The status request, whatever it is, answered with the server's state; then the ping is awaited
  defp status_request(_request, state) do
    text = if state.starting, do: @starting, else: @asleep
    _ = Process.send_after(self(), :status_wait, state.timings.status_wait)
    state = push(state, {:binary, MinecraftTunnel.status_response(text)})
    step(%{state | phase: :status_ping})
  end

  defp status_ping(%{id: 0x01} = ping, state) do
    {:close, push(state, {:binary, MinecraftTunnel.packet(0x01, ping.body)})}
  end

  defp status_ping(_packet, state), do: {:close, state}

  # A join: the server takes over at once where it runs, else it is started and the join waits
  defp login(packet, state) do
    state = %{state | held: [packet.raw | state.held]}

    if Minecraft.address(state.minecraft, state.id, state.slot) != nil do
      pass(state)
    else
      start(state)
    end
  end

  defp start(state) do
    case Minecraft.start(state.minecraft, state.id, state.slot) do
      :ok ->
        slot = ConnectionLimits.printable(state.slot)
        Logger.info("A join for #{state.id}'s #{slot}: its Minecraft server starts, the join waits")
        _ = Process.send_after(self(), :too_late, state.timings.start_wait)
        last_asked = System.monotonic_time(:millisecond) - state.timings.keep_waiting
        tick(%{state | phase: :waiting, last_asked: last_asked})

      {:error, why} ->
        {:close, push(state, {:binary, MinecraftTunnel.login_disconnect("Randogeddon: " <> why)})}
    end
  end

  # While it waits: ready once the server runs, else a request now and then
  defp tick(state) do
    if Minecraft.address(state.minecraft, state.id, state.slot) != nil do
      answers(%{state | ready: true})
    else
      _ = Process.send_after(self(), :tick, state.timings.look_every)
      {:cont, ask_again(state, System.monotonic_time(:millisecond))}
    end
  end

  defp ask_again(state, now) do
    if now - state.last_asked >= state.timings.keep_waiting do
      asked = state.asked + 1
      push(%{state | asked: asked, last_asked: now}, {:binary, MinecraftTunnel.keep_waiting(asked)})
    else
      state
    end
  end

  # The client's answers to the requests (login plugin responses, nothing else comes while it waits), each read whole
  # and dropped: the server never asked. Once all are there and the server runs, it takes over
  defp answers(%__MODULE__{answered: answered, asked: asked} = state) when answered < asked do
    next_packet(state, &answer/2)
  end

  defp answers(%__MODULE__{ready: true} = state), do: pass(state)
  defp answers(state), do: {:cont, state}

  defp answer(%{id: 0x02}, state), do: answers(%{state | answered: state.answered + 1})
  defp answer(packet, state), do: ended(state, "a packet #{packet.id} while waiting")

  # The server takes over: the held packets and what came after them first, then every byte both ways
  defp pass(state) do
    case Minecraft.address(state.minecraft, state.id, state.slot) do
      nil -> {:close, state}
      {host, port} -> connect(state, host, port)
    end
  end

  defp connect(state, host, port) do
    options = [:binary, active: false, packet: :raw, nodelay: true]

    with {:ok, socket} <- :gen_tcp.connect(String.to_charlist(host), port, options, @connect_timeout),
         :ok <- :gen_tcp.send(socket, [Enum.reverse(state.held), state.buffer]),
         :ok <- :inet.setopts(socket, active: :once) do
      {:cont, %{state | phase: :passing, socket: socket, held: [], buffer: ""}}
    else
      {:error, reason} -> ended(state, reason)
    end
  end
end
