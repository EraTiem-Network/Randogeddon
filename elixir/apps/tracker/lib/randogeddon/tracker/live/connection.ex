defmodule Randogeddon.Tracker.Live.Connection do
  @moduledoc """
  One of a tracker's connections to its game server (TrackerService.kt's `ApConnection` and the WebSocket session
  around it): a process of its own, linked to its tracker (`owner`), which it tells everything in messages
  `{:tracker_connection, pid, message}`.

  It connects to `url`, waits for `RoomInfo`, connects as the slot `name` with the room's `password` and `tags` (no
  game, every item: from other worlds, its own and the starting inventory; no slot data) and waits for `Connected`:
  then `{:connected, room_info, connected}`. From there each frame's packets come as `{:packets, packets}`, in their
  order (the server sends JSON arrays of packets, often several in one frame). `send_packets/2` sends packets as one
  frame. It pings every 30 s and answers the server's pings.

  It ends when the connection does, with `{:shutdown, reason}`: `{:refused, errors}` where the server turned it away
  (`ConnectionRefused`), `{:closed, code, reason}` where it closed it, else Mint's reason. `close/1` ends it.
  """

  use GenServer, restart: :temporary

  alias Randogeddon.Tracker.Live.WsClient
  alias Randogeddon.Tracker.State.Model

  # Receive all items: from other worlds, from the own world and the starting inventory
  @items_all 0b111
  @ping_ms 30_000
  @default_version %{"major" => 0, "minor" => 6, "build" => 0, "class" => "Version"}

  @typedoc """
  Its options: its tracker (`owner`), the server's `url`, the slot it connects as (`name`), its `tags`, the room's
  `password`, the `timeout` of the connection and its handshake (ms, 30 s by default).
  """
  @type option ::
          {:owner, pid()}
          | {:url, String.t()}
          | {:name, String.t()}
          | {:tags, [String.t()]}
          | {:password, String.t()}
          | {:timeout, timeout()}

  @typedoc "A packet of the protocol, decoded (`Randogeddon.Tracker.State.Model.decode/1`)."
  @type packet :: %{optional(String.t()) => term()}

  @doc "Starts a connection for `opts`; it connects after its start."
  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts) do
    # After its big packets (the data packages, the slots) little comes: it gives back the memory they took
    GenServer.start_link(__MODULE__, opts, hibernate_after: 5_000)
  end

  @doc "Sends `packets` in one frame."
  @spec send_packets(pid(), [packet()]) :: :ok
  def send_packets(pid, packets), do: GenServer.cast(pid, {:send, packets})

  @doc "Closes the connection; the process ends normally."
  @spec close(pid()) :: :ok
  def close(pid), do: GenServer.cast(pid, :close)

  @impl GenServer
  @spec init([option()]) :: {:ok, map(), {:continue, :connect}}
  def init(opts), do: {:ok, %{opts: Map.new(opts), client: nil}, {:continue, :connect}}

  @impl GenServer
  @spec handle_continue(:connect, map()) :: {:noreply, map()} | {:stop, {:shutdown, term()}, map()}
  def handle_continue(:connect, state) do
    case open(state.opts) do
      {:ok, client, room_info, connected, pending} ->
        tell(state, {:connected, room_info, connected})
        forward(state, pending)
        _ = Process.send_after(self(), :ping, @ping_ms)
        {:noreply, %{state | client: client}}

      {:error, reason} ->
        {:stop, {:shutdown, reason}, state}
    end
  end

  @impl GenServer
  @spec handle_cast({:send, [packet()]} | :close, map()) :: {:noreply, map()} | {:stop, term(), map()}
  def handle_cast({:send, packets}, state) do
    case WsClient.send_text(state.client, JSON.encode!(packets)) do
      {:ok, client} -> {:noreply, %{state | client: client}}
      {:error, client, reason} -> {:stop, {:shutdown, reason}, %{state | client: client}}
    end
  end

  def handle_cast(:close, state), do: {:stop, :normal, state}

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()} | {:stop, term(), map()}
  def handle_info(:ping, state) do
    case WsClient.send_frame(state.client, {:ping, ""}) do
      {:ok, client} ->
        _ = Process.send_after(self(), :ping, @ping_ms)
        {:noreply, %{state | client: client}}

      {:error, client, reason} ->
        {:stop, {:shutdown, reason}, %{state | client: client}}
    end
  end

  def handle_info(_message, %{client: nil} = state), do: {:noreply, state}

  def handle_info(message, state) do
    case WsClient.stream(state.client, message) do
      {:ok, client, frames} ->
        frames(%{state | client: client}, frames)

      {:error, client, reason, frames} ->
        state = %{state | client: client}

        case frames(state, frames) do
          {:noreply, state} -> {:stop, {:shutdown, reason}, state}
          stop -> stop
        end

      :unknown ->
        {:noreply, state}
    end
  end

  @impl GenServer
  @spec terminate(term(), map()) :: :ok
  def terminate(_reason, %{client: nil}), do: :ok
  def terminate(_reason, %{client: client}), do: WsClient.close(client)

  # The frames' packets to the tracker, in their order; a ping answered, a close the end
  defp frames(state, frames) do
    Enum.reduce_while(frames, {:noreply, state}, fn frame, {:noreply, state} -> frame(state, frame) end)
  end

  defp frame(state, {:text, _text} = frame) do
    forward(state, packets([frame]))
    {:cont, {:noreply, state}}
  end

  defp frame(state, {:ping, data}) do
    case WsClient.pong(state.client, data) do
      {:ok, client} -> {:cont, {:noreply, %{state | client: client}}}
      {:error, client, reason} -> {:halt, {:stop, {:shutdown, reason}, %{state | client: client}}}
    end
  end

  defp frame(state, {:close, code, reason}), do: {:halt, {:stop, {:shutdown, {:closed, code, reason}}, state}}
  defp frame(state, _frame), do: {:cont, {:noreply, state}}

  defp tell(state, message) do
    _ = send(state.opts.owner, {:tracker_connection, self(), message})
    :ok
  end

  defp forward(_state, []), do: :ok
  defp forward(state, packets), do: tell(state, {:packets, packets})

  # Connected and through the handshake: the client (active from here), RoomInfo, Connected and the packets after it
  defp open(opts) do
    timeout = Map.get(opts, :timeout, 30_000)
    deadline = System.monotonic_time(:millisecond) + timeout

    with {:ok, client, frames} <- WsClient.connect(opts.url, timeout: timeout),
         {:ok, client, room_info, rest} <- expect(client, packets(frames), "RoomInfo", deadline),
         {:ok, client} <- send_connect(client, opts, room_info),
         {:ok, client, connected, pending} <- expect(client, rest, "Connected", deadline) do
      activate(client, room_info, connected, pending)
    end
  end

  defp activate(client, room_info, connected, pending) do
    case WsClient.activate(client) do
      {:ok, client} -> {:ok, client, room_info, connected, pending}
      {:error, reason} -> closed(client, reason)
    end
  end

  defp send_connect(client, opts, room_info) do
    case WsClient.send_text(client, JSON.encode!([connect_packet(opts, room_info)])) do
      {:ok, client} -> {:ok, client}
      {:error, client, reason} -> closed(client, reason)
    end
  end

  # The room's password (the gateway's and the tracker's alone); trackers may connect without a game
  defp connect_packet(opts, room_info) do
    %{
      "cmd" => "Connect",
      "password" => Map.get(opts, :password) || "",
      "game" => "",
      "name" => opts.name,
      "uuid" => "randogeddon-" <> opts.name,
      "version" => Map.get(room_info, "version") || @default_version,
      "items_handling" => @items_all,
      "tags" => Map.get(opts, :tags, []),
      "slot_data" => false
    }
  end

  # The packet `cmd` with the ones after it; a refusal ends the connection
  defp expect(client, [%{"cmd" => cmd} = packet | rest], cmd, _deadline), do: {:ok, client, packet, rest}

  defp expect(client, [%{"cmd" => "ConnectionRefused"} = packet | _rest], _cmd, _deadline) do
    errors = packet |> Model.array("errors") |> List.wrap() |> Enum.map(&to_string/1)
    closed(client, {:refused, errors})
  end

  defp expect(client, [_other | rest], cmd, deadline), do: expect(client, rest, cmd, deadline)

  defp expect(client, [], cmd, deadline) do
    remaining = max(deadline - System.monotonic_time(:millisecond), 0)

    case WsClient.recv(client, remaining) do
      {:ok, client, frames} -> expect(client, packets(frames), cmd, deadline)
      {:error, client, reason, _frames} -> closed(client, reason)
    end
  end

  defp closed(client, reason) do
    :ok = WsClient.close(client)
    {:error, reason}
  end

  # The packets of the text frames: each a JSON array of objects
  defp packets(frames), do: Enum.flat_map(frames, &frame_packets/1)

  defp frame_packets({:text, text}) do
    case Model.decode(text) do
      {:ok, list} when is_list(list) -> Enum.filter(list, &is_map/1)
      _other -> []
    end
  end

  defp frame_packets(_frame), do: []
end
