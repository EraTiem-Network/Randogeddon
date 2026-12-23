defmodule Randogeddon.Gateway.Relay.Connection do
  @moduledoc """
  One game client's connection (Relay.kt's `serve`, `lobby` and `relay`): a `WebSock` handler, one process per
  client (Bandit's), which also owns its connection to MultiServer (`Randogeddon.Gateway.WsClient`, Mint).

  1. **Its place** among the connections not in a slot yet (`Randogeddon.Gateway.ConnectionLimits`); none free: closed
     ("try again in a moment"). From its arrival it has `connect_within` until its `Connect` passed, its frames and
     packets before that counted.
  2. **A sleeping game server's kept room** (the session's `kept`): the gateway answers the client itself, as
     MultiServer would before a `Connect` (the `RoomInfo` at once, each `GetDataPackage` from the kept data packages),
     until a `Connect` passes; only that wakes the game server. Without one, the connection itself wakes it.
  3. **The game server** (the session's `upstream`, in a task: the wake, then Mint's connection and upgrade; the
     client is served meanwhile, its frames kept until the server is there, at most `frames_before_connect`). Frames
     from MultiServer pass unchanged but its first `RoomInfo` (`Randogeddon.Gateway.ConnectCheck.room_info_asking/1`;
     for a client answered from the kept room `Randogeddon.Gateway.KeptRoom.replayed_room_info/2`: it has one).
     Frames from the client are checked first (`Randogeddon.Gateway.ConnectCheck.check/4`); every `Connect` that passes
     reaches MultiServer with the room's password, and puts the client into its slot: no longer counted as waiting,
     filed under the slot (`Randogeddon.Gateway.Relay.SlotClients`), and the session hears of it (`joined`).
  4. **The end**: whichever side ends first ends the other. A client taken off its slot is closed with the reason.

  Close codes as Ktor's: 1013 (try again later: no place, no `Connect` in time, no game server, a connection that
  ended), 1008 (too many frames before the `Connect`, taken off the slot), 1003 (not the Archipelago protocol, a binary
  frame), 1009 (a message too large); 1000 when MultiServer ended the connection.

  **Sizes.** A client's message is at most 1 MiB on the wire (Bandit's `max_frame_size`). A compressed one is unpacked
  by Bandit before this handler sees it, bounded only by wire × ratio (`Randogeddon.Gateway.Relay.max_inflate_ratio/0`,
  25): about 25 MiB at most, Bandit closing with 1009 beyond that; this handler then closes anything over 1 MiB
  unpacked with 1009. The user chose this over a lower wire limit, to keep Kotlin's 1 MiB for clients that don't
  compress (see `Randogeddon.Gateway.Relay`).
  """

  @behaviour WebSock

  require Logger

  alias Randogeddon.Gateway.ConnectCheck
  alias Randogeddon.Gateway.ConnectCheck.Before
  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.KeptRoom
  alias Randogeddon.Gateway.ProtocolJson
  alias Randogeddon.Gateway.Relay.SlotClients
  alias Randogeddon.Gateway.WsClient

  @try_again_later 1013
  @violated_policy 1008
  @cannot_accept 1003
  @too_big 1009
  @no_connect "No Connect: connect again when you are ready"
  @connect_first "Connect to a slot first"
  @protocol "Archipelago protocol expected"
  @ended "Connection ended: connect again"
  @unreachable "Game server not reachable"

  defstruct [
    :session,
    :connections,
    :limits,
    :ticket,
    :address,
    :before,
    :ping,
    # :lobby (answered from the kept room), :waiting (for the game server), :relaying
    phase: :waiting,
    kept: nil,
    # The Connect that passed in the lobby, for MultiServer first of all: {text, verdict, mark}
    pending: nil,
    # The client's frames while the game server is awaited, newest first
    queue: [],
    task: nil,
    upstream: nil,
    # Whether MultiServer's RoomInfo was passed on (it sends it once, first of all)
    asked: false,
    in_slot: false,
    # Every slot it passed a Connect for: MultiServer keeps a client in its slot when a later Connect is refused there
    slots: MapSet.new(),
    # In a slot that counts as a player's: called when it leaves (or connects again)
    left: nil,
    # Frames for the client, newest first
    out: []
  ]

  @type t :: %__MODULE__{}

  @typedoc "What a step leads to: on, or the client closed (`code`, `reason`)."
  @type step :: {:cont, t()} | {:close, non_neg_integer(), String.t(), t()}

  @impl WebSock
  @spec init({:refused, String.t()} | {:serve, map()}) :: WebSock.handle_result()
  def init({:refused, reason}), do: {:stop, :normal, {@try_again_later, reason}, nil}

  def init({:serve, %{session: session, connections: connections, address: address, ping: ping}}) do
    case ConnectionLimits.enter(connections, address) do
      {:ok, ticket} ->
        limits = ConnectionLimits.limits(connections)
        _ = Process.send_after(self(), :connect_within, limits.connect_within)
        _ = Process.send_after(self(), :ping, ping)

        state = %__MODULE__{
          session: session,
          connections: connections,
          limits: limits,
          ticket: ticket,
          address: address,
          before: Before.new(limits.packets_before_connect),
          ping: ping
        }

        finish(arrived(state))

      {:full, :address} ->
        Logger.info("Refused #{address}: too many of its connections wait for their Connect")
        {:stop, :normal, {@try_again_later, "Too many connections from your address: try again in a moment"}, nil}

      {:full, :all} ->
        Logger.info("Refused #{address}: too many connections wait for their Connect")
        {:stop, :normal, {@try_again_later, "Too many connections: try again in a moment"}, nil}
    end
  end

  # A sleeping game server's room, kept from its last run: the gateway answers until a Connect passes
  defp arrived(state) do
    case state.session.kept.() do
      nil -> {:cont, wake(state)}
      kept -> {:cont, push(%{state | kept: kept, phase: :lobby}, KeptRoom.room_info_frame(kept))}
    end
  end

  @impl WebSock
  @spec handle_in({binary(), [opcode: :text | :binary]}, t()) :: WebSock.handle_result()
  def handle_in({data, opcode: opcode}, state), do: finish(incoming(opcode, data, state))

  @impl WebSock
  @spec handle_info(term(), t()) :: WebSock.handle_result()
  def handle_info({ref, result}, %__MODULE__{task: %Task{ref: ref}} = state) do
    _ = Process.demonitor(ref, [:flush])
    finish(opened(result, %{state | task: nil}))
  end

  def handle_info(:connect_within, %__MODULE__{in_slot: false} = state) do
    Logger.info("Closed #{state.address}: no Connect or no game server within #{state.limits.connect_within} ms")
    finish({:close, @try_again_later, @no_connect, state})
  end

  def handle_info(:connect_within, state), do: {:ok, state}

  def handle_info(:ping, state) do
    _ = Process.send_after(self(), :ping, state.ping)
    finish({:cont, push(state, {:ping, ""})})
  end

  def handle_info({SlotClients, :close, reason}, state), do: finish({:close, @violated_policy, reason, state})

  def handle_info(message, %__MODULE__{upstream: %WsClient{} = client} = state) do
    case WsClient.stream(client, message) do
      {:ok, client, frames} ->
        finish(downstream(%{state | upstream: client}, frames))

      {:error, client, reason, frames} ->
        %{state | upstream: client} |> downstream(frames) |> continue(&upstream_ended(&1, reason)) |> finish()

      :unknown ->
        {:ok, state}
    end
  end

  def handle_info(_message, state), do: {:ok, state}

  @impl WebSock
  @spec terminate(term(), t() | nil) :: :ok
  def terminate(_reason, %__MODULE__{} = state) do
    _ = if state.task, do: Task.shutdown(state.task, :brutal_kill)
    _ = if state.upstream, do: WsClient.close(state.upstream)
    call_left(state.left)
    Enum.each(state.slots, fn slot -> quietly(fn -> SlotClients.remove(state.session.clients, slot, self()) end) end)
    quietly(fn -> ConnectionLimits.leave(state.connections, state.ticket) end)
  end

  def terminate(_reason, _state), do: :ok

  # The frames for the client, then on or closed
  defp finish({:cont, %__MODULE__{out: []} = state}), do: {:ok, state}
  defp finish({:cont, state}), do: {:push, Enum.reverse(state.out), %{state | out: []}}
  defp finish({:close, code, reason, %__MODULE__{out: []} = state}), do: {:stop, :normal, {code, reason}, state}

  defp finish({:close, code, reason, state}),
    do: {:stop, :normal, {code, reason}, Enum.reverse(state.out), %{state | out: []}}

  defp continue({:cont, state}, next), do: next.(state)
  defp continue(closing, _next), do: closing

  defp push(state, {_opcode, _data} = frame), do: %{state | out: [frame | state.out]}
  defp push(state, text) when is_binary(text), do: push(state, {:text, text})

  # A frame of the client: its size, its count before the Connect, text only, then as the phase wants it
  defp incoming(opcode, data, state) do
    with :ok <- within_limit(data, state),
         {:ok, state} <- count_frame(state),
         :ok <- text_only(opcode, state) do
      case state.phase do
        :lobby -> lobby(data, state)
        :waiting -> keep_for_later(data, state)
        :relaying -> relay(data, state)
      end
    end
  end

  defp within_limit(data, state) do
    if byte_size(data) > ConnectionLimits.client_frame_limit() do
      Logger.info("Closed #{state.address}: a frame of #{byte_size(data)} bytes")
      {:close, @too_big, "Frame too large", state}
    else
      :ok
    end
  end

  defp count_frame(%__MODULE__{in_slot: true} = state), do: {:ok, state}
  defp count_frame(%__MODULE__{pending: {_text, _verdict, _mark}} = state), do: {:ok, state}

  defp count_frame(state) do
    frames = state.before.frames + 1

    if frames > state.limits.frames_before_connect do
      Logger.info("Closed #{state.address}: #{frames} frames without a Connect")
      {:close, @violated_policy, @connect_first, state}
    else
      {:ok, %{state | before: %{state.before | frames: frames}}}
    end
  end

  # Archipelago clients send text only; MultiServer would parse binary frames too, so they never get there
  defp text_only(:text, _state), do: :ok

  defp text_only(_opcode, state) do
    Logger.info("Closed #{state.address}: binary frame")
    {:close, @cannot_accept, @protocol, state}
  end

  # Answered from the kept room: only what MultiServer serves a client outside a slot is left (the data package
  # requests, and Connects, which make a join or a refusal)
  defp lobby(text, state) do
    since = mark(state)
    {verdict, before} = ConnectCheck.check(text, state.session.passwords, state.session.locked, state.before)
    state = %{state | before: before}

    case verdict do
      {:join, _slot} -> {:cont, wake(%{state | pending: {text, verdict, since}})}
      {:refuse, slot, why} -> refuse(state, slot, why)
      {:close, reason} -> not_the_protocol(state, reason)
      :forward -> answer_data_packages(text, state)
      {:only, nil} -> {:cont, state}
      {:only, asks} -> answer_data_packages(asks, state)
    end
  end

  defp answer_data_packages(text, state) do
    {:ok, packets} = ProtocolJson.decode(text)

    packets
    |> Enum.filter(&(ProtocolJson.string(&1, "cmd") == "GetDataPackage"))
    |> Enum.reduce_while({:cont, state}, fn packet, {:cont, state} ->
      games = packet |> ProtocolJson.get("games") |> strings()

      case KeptRoom.data_package(state.kept, games) do
        nil ->
          Logger.warning("Closed #{state.address}: a kept data package can't be read")
          {:halt, {:close, @try_again_later, @ended, state}}

        answer ->
          {:cont, {:cont, push(state, answer)}}
      end
    end)
  end

  defp strings(list) when is_list(list), do: Enum.filter(list, &is_binary/1)
  defp strings(_value), do: []

  # While the game server is awaited: kept for it, a few
  defp keep_for_later(text, state) do
    if length(state.queue) >= state.limits.frames_before_connect do
      Logger.info("Closed #{state.address}: too many frames while its game server starts")
      {:close, @violated_policy, @connect_first, state}
    else
      {:cont, %{state | queue: [text | state.queue]}}
    end
  end

  # The game server woken and connected to, in a task; its answer comes as a message (opened/2)
  defp wake(state) do
    parent = self()
    upstream = state.session.upstream
    %{state | phase: :waiting, task: Task.async(fn -> open_upstream(upstream, parent) end)}
  end

  defp open_upstream(upstream, parent) do
    case upstream.() do
      {:ok, url} -> handed_over(WsClient.connect(url, compress: true), parent)
      {:error, reason} -> {:no_server, reason}
    end
  rescue
    error -> {:unreachable, Exception.message(error)}
  catch
    kind, reason -> {:unreachable, inspect({kind, reason})}
  end

  defp handed_over({:ok, client, frames}, parent) do
    case WsClient.hand_over(client, parent) do
      {:ok, client} ->
        {:opened, client, frames}

      {:error, reason} ->
        :ok = WsClient.close(client)
        {:unreachable, reason}
    end
  end

  defp handed_over({:error, reason}, _parent), do: {:unreachable, reason}

  defp opened({:opened, client, frames}, state) do
    case WsClient.activate(client) do
      {:ok, client} ->
        {:cont, %{state | upstream: client, phase: :relaying}}
        |> continue(&downstream(&1, frames))
        |> continue(&admit_pending/1)
        |> continue(&replay_queue/1)

      {:error, reason} ->
        :ok = WsClient.close(client)
        opened({:unreachable, reason}, state)
    end
  end

  defp opened({:no_server, reason}, state) do
    Logger.info("Closed #{state.address}: #{reason}")
    {:close, @try_again_later, reason, state}
  end

  defp opened({:unreachable, reason}, state) do
    Logger.warning("MultiServer not reachable for #{state.address}: #{inspect(reason)}")
    {:close, @try_again_later, @unreachable, state}
  end

  defp admit_pending(%__MODULE__{pending: {text, verdict, since}} = state),
    do: admit(text, verdict, since, %{state | pending: nil})

  defp admit_pending(state), do: {:cont, state}

  defp replay_queue(state) do
    state.queue
    |> Enum.reverse()
    |> Enum.reduce_while({:cont, %{state | queue: []}}, fn text, {:cont, state} ->
      case relay(text, state) do
        {:cont, state} -> {:cont, {:cont, state}}
        closing -> {:halt, closing}
      end
    end)
  end

  # Decoded once; what was checked is what MultiServer gets (a Connect with the room's password)
  defp relay(text, state) do
    since = mark(state)

    if state.in_slot do
      {verdict, _none} = ConnectCheck.check(text, state.session.passwords, state.session.locked, nil)
      admit(text, verdict, since, state)
    else
      {verdict, before} = ConnectCheck.check(text, state.session.passwords, state.session.locked, state.before)
      admit(text, verdict, since, %{state | before: before})
    end
  end

  # What of a client's frame goes to MultiServer, after its verdict (`since`: the slots' mark before the check)
  defp admit(text, :forward, _since, state), do: to_upstream(state, text)
  defp admit(_text, {:only, nil}, _since, state), do: {:cont, state}
  defp admit(_text, {:only, allowed}, _since, state), do: to_upstream(state, allowed)
  defp admit(text, {:join, slot}, since, state), do: join(text, slot, since, state)
  defp admit(_text, {:refuse, slot, why}, _since, state), do: refuse(state, slot, why)
  defp admit(_text, {:close, reason}, _since, state), do: not_the_protocol(state, reason)

  defp join(text, slot, since, state) do
    :ok = ConnectionLimits.joined(state.connections, state.ticket)
    call_left(state.left)
    left = joined(state.session, slot)
    state = %{state | in_slot: true, left: left, slots: MapSet.put(state.slots, slot)}

    # Known as the slot's, so taking someone off it can close their connection; taken off since the check began:
    # closed now, with the password it had
    case add_client(state, slot, since) do
      nil ->
        # The one place a Connect is changed: MultiServer gets the room's password, never a slot's
        to_upstream(state, with_room_password(text, state))

      closed ->
        Logger.info(
          "Closed #{state.address} as #{ConnectionLimits.printable(slot)}: taken off the slot while connecting"
        )

        {:close, @violated_policy, closed, state}
    end
  end

  defp joined(session, slot) do
    case session.joined.(slot) do
      left when is_function(left, 0) -> left
      _ -> nil
    end
  rescue
    error ->
      Logger.warning("A join couldn't be told: #{Exception.message(error)}")
      nil
  end

  defp with_room_password(text, state) do
    case state.session.room_password.() do
      nil -> text
      room -> ConnectCheck.with_room_password(text, room)
    end
  end

  defp mark(%__MODULE__{session: %{clients: nil}}), do: 0
  defp mark(state), do: SlotClients.mark(state.session.clients)

  defp add_client(%__MODULE__{session: %{clients: nil}}, _slot, _since), do: nil
  defp add_client(state, slot, since), do: SlotClients.add(state.session.clients, slot, self(), since)

  defp call_left(nil), do: :ok
  defp call_left(left), do: quietly(left)

  # A Connect that didn't pass: the client is told why
  defp refuse(state, slot, why) do
    Logger.info("Refused #{state.address} as #{ConnectionLimits.printable(slot)}: #{ConnectCheck.logged(why)}")
    {:cont, push(state, ConnectCheck.answer(why))}
  end

  # Not the Archipelago protocol: the connection is closed
  defp not_the_protocol(state, reason) do
    Logger.info("Closed #{state.address}: #{reason}")
    {:close, @cannot_accept, @protocol, state}
  end

  defp to_upstream(state, text) do
    case WsClient.send_text(state.upstream, text) do
      {:ok, client} ->
        {:cont, %{state | upstream: client}}

      {:error, client, reason} ->
        Logger.info("Ended #{state.address}: #{inspect(reason)}")
        {:close, @try_again_later, @ended, %{state | upstream: client}}
    end
  end

  # MultiServer's frames for the client
  defp downstream(state, frames) do
    Enum.reduce_while(frames, {:cont, state}, fn frame, {:cont, state} ->
      case down(frame, state) do
        {:cont, state} -> {:cont, {:cont, state}}
        closing -> {:halt, closing}
      end
    end)
  end

  defp down({:text, text}, state), do: {:cont, down_text(text, state)}
  defp down({:binary, data}, state), do: {:cont, push(state, {:binary, data})}
  defp down({:pong, _data}, state), do: {:cont, state}

  defp down({:ping, data}, state) do
    case WsClient.pong(state.upstream, data) do
      {:ok, client} -> {:cont, %{state | upstream: client}}
      {:error, client, reason} -> upstream_ended(%{state | upstream: client}, reason)
    end
  end

  defp down({:close, _code, _reason}, state) do
    :ok = WsClient.close(state.upstream)
    {:close, 1000, "", %{state | upstream: nil}}
  end

  defp down(other, state), do: upstream_ended(state, other)

  # The room asks for a password: the slot's. MultiServer sends its RoomInfo once, first of all: the frames after it
  # aren't searched. A client the gateway answered has the kept one already
  defp down_text(text, %__MODULE__{asked: true} = state), do: push(state, text)

  defp down_text(text, %__MODULE__{kept: %KeptRoom.Kept{} = kept} = state) do
    state = %{state | asked: true}

    case KeptRoom.replayed_room_info(text, kept.room_info) do
      nil -> state
      replayed -> push(state, replayed)
    end
  end

  defp down_text(text, state) do
    case ConnectCheck.room_info_asking(text) do
      {:changed, asking} -> push(%{state | asked: true}, asking)
      :unchanged -> push(state, text)
    end
  end

  defp upstream_ended(state, %Mint.TransportError{reason: :closed}) do
    :ok = WsClient.close(state.upstream)
    {:close, 1000, "", %{state | upstream: nil}}
  end

  # Mostly the client's own end, or MultiServer's
  defp upstream_ended(state, reason) do
    Logger.info("Ended #{state.address}: #{inspect(reason)}")
    :ok = WsClient.close(state.upstream)
    {:close, @try_again_later, @ended, %{state | upstream: nil}}
  end

  defp quietly(fun) do
    _ = fun.()
    :ok
  rescue
    _ -> :ok
  catch
    _, _ -> :ok
  end
end
