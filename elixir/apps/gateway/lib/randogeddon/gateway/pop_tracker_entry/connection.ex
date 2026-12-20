defmodule Randogeddon.Gateway.PopTrackerEntry.Connection do
  @moduledoc """
  One PopTracker's connection with its run's key (PopTrackerEntry.kt's `popTrackerEntry`): a `WebSock` handler, one
  process per PopTracker (Bandit's), which also owns its connection to the game server (`Randogeddon.Gateway.WsClient`,
  Mint, opened in `init/1`: the game server runs on this host).

  Refused where no run has the key, or its connection came in already (1008, "Unknown key"); the game server not
  running, closed at once (1013, "The game server doesn't run"). Else forwarded to the session's game server as a
  tracker of the run's slot (`PopTrackerEntry.tracker_frame/3` one way, `PopTrackerEntry.for_pop_tracker/1` the
  other); MultiServer's `Connected` tells the run it connected, its `ConnectionRefused` fails it.

  However it ends, its run ends with it (`PopTrackers.left/3`): an end of PopTracker's side (it closed the connection,
  didn't answer the ping in time, or its process ended) fails the run, with why; so does an end of the game server's
  side while that game server runs on `grace` ms later (the same address and room password as at the start: looked at
  in a process of its own, after this one ended). One whose game server went away (ended, sleeps, started again) or
  didn't run doesn't fail, nor one the gateway ended (it is gone from the runs before its connection ends). Either way
  PopTracker is closed with 1013 ("Connection ended").
  """

  @behaviour WebSock

  require Logger

  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.PopTrackerEntry
  alias Randogeddon.Gateway.PopTrackers
  alias Randogeddon.Gateway.WsClient

  @violated_policy 1008
  @try_again_later 1013
  @ended "Connection ended"

  # Close codes by Ktor's names (`CloseReason.Codes`), for the log
  @close_names %{
    1000 => "NORMAL",
    1001 => "GOING_AWAY",
    1002 => "PROTOCOL_ERROR",
    1003 => "CANNOT_ACCEPT",
    1006 => "CLOSED_ABNORMALLY",
    1007 => "NOT_CONSISTENT",
    1008 => "VIOLATED_POLICY",
    1009 => "TOO_BIG",
    1010 => "NO_EXTENSION",
    1011 => "INTERNAL_ERROR",
    1012 => "SERVICE_RESTART",
    1013 => "TRY_AGAIN_LATER"
  }

  defstruct [
    :options,
    :secret,
    :slot,
    :address,
    :upstream,
    # MultiServer let it in (or refused it): what it sends after that passes as it is
    answered: false,
    # The kinds of packets dropped, each said once a connection
    said: MapSet.new(),
    # What ended it first: {:pop_tracker | :game_server, why}
    ending: nil,
    # Its run was told already
    told: false,
    # Frames for PopTracker, newest first
    out: []
  ]

  @type t :: %__MODULE__{}

  @impl WebSock
  @spec init({:refused, non_neg_integer(), String.t()} | {:serve, String.t(), PopTrackerEntry.options()}) ::
          WebSock.handle_result()
  def init({:refused, code, reason}), do: {:stop, :normal, {code, reason}, nil}

  def init({:serve, secret, options}) do
    case PopTrackers.enter(options.trackers, secret) do
      nil ->
        Logger.info(
          "Refused a PopTracker's connection: no run has its key (any more), or its connection came in already"
        )

        {:stop, :normal, {@violated_policy, "Unknown key"}, nil}

      slot ->
        connect(%__MODULE__{options: options, secret: secret, slot: slot})
    end
  end

  defp connect(state) do
    case state.options.game_server.(state.slot.session) do
      nil ->
        :ok = PopTrackers.left(state.options.trackers, state.secret, nil)
        {:stop, :normal, {@try_again_later, "The game server doesn't run"}, %{state | told: true}}

      address ->
        state = %{state | address: address}

        case open(address.url) do
          {:ok, client, frames} ->
            _ = Process.send_after(self(), :ping, state.options.ping_interval)
            %{state | upstream: client} |> downstream(frames) |> finish()

          {:error, reason} ->
            Logger.info("PopTracker for #{state.slot.key}: its connection ended (#{reason_of(reason)})")
            # Not reached: its failure only where that game server runs on (told here: the handler ends at once)
            :ok = after_grace(state, "the connection to the game server ended (#{reason_of(reason)})")
            {:stop, :normal, {@try_again_later, @ended}, %{state | told: true}}
        end
    end
  end

  defp open(url) do
    with {:ok, client, frames} <- WsClient.connect(url),
         {:ok, client} <- activate(client) do
      {:ok, client, frames}
    end
  end

  defp activate(client) do
    case WsClient.activate(client) do
      {:ok, client} ->
        {:ok, client}

      {:error, reason} ->
        :ok = WsClient.close(client)
        {:error, reason}
    end
  end

  @impl WebSock
  @spec handle_in({binary(), [opcode: :text | :binary]}, t()) :: WebSock.handle_result()
  def handle_in({text, opcode: :text}, state) do
    room = state.address.room_password || ""
    {frame, dropped} = PopTrackerEntry.tracker_frame(text, state.slot.slot, room)
    state = say_dropped(state, dropped)

    case frame do
      nil -> {:ok, state}
      frame -> state |> to_upstream(frame) |> finish()
    end
  end

  def handle_in(_frame, state), do: {:ok, state}

  @impl WebSock
  @spec handle_info(term(), t()) :: WebSock.handle_result()
  def handle_info(:ping, state) do
    _ = Process.send_after(self(), :ping, state.options.ping_interval)
    {:push, {:ping, ""}, state}
  end

  def handle_info(message, %__MODULE__{upstream: %WsClient{} = client} = state) do
    case WsClient.stream(client, message) do
      {:ok, client, frames} ->
        %{state | upstream: client} |> downstream(frames) |> finish()

      {:error, client, reason, frames} ->
        case downstream(%{state | upstream: client}, frames) do
          {:cont, state} -> state |> upstream_ended(reason) |> finish()
          closing -> finish(closing)
        end

      :unknown ->
        {:ok, state}
    end
  end

  def handle_info(_message, state), do: {:ok, state}

  @impl WebSock
  @spec terminate(term(), t() | nil) :: :ok
  def terminate(reason, %__MODULE__{told: false} = state) do
    _ = if state.upstream, do: WsClient.close(state.upstream)

    case state.ending || ending_of(reason) do
      nil -> left(state, nil)
      {:pop_tracker, why} -> left(state, why)
      {:game_server, why} -> after_grace(state, why)
    end
  end

  def terminate(_reason, _state), do: :ok

  # PopTracker's side ended first (Bandit's reason); `:normal` and `:shutdown`: this handler or the gateway ended it
  defp ending_of(:remote), do: {:pop_tracker, "it closed its connection"}
  defp ending_of(:timeout), do: {:pop_tracker, "its connection ended (Ping timeout)"}
  defp ending_of({:error, reason}), do: {:pop_tracker, "its connection ended (#{reason_of(reason)})"}
  defp ending_of(reason) when reason in [:normal, :shutdown], do: nil
  defp ending_of(reason), do: {:pop_tracker, "its connection ended (#{reason_of(reason)})"}

  defp left(state, failure) do
    _ = PopTrackers.left(state.options.trackers, state.secret, failure)
    :ok
  catch
    :exit, _reason -> :ok
  end

  # The game server's side ended first: its failure only where the game server that ran at the start runs on a moment
  # later (the gateway sees a game server's end a moment after its connections end)
  defp after_grace(state, why) do
    %{options: options, address: address, slot: slot} = state

    _ =
      spawn(fn ->
        Process.sleep(options.grace)
        gone = options.game_server.(slot.session) != address
        _ = if gone, do: Logger.info("PopTracker for #{slot.key}: its game server went away")
        left(state, if(gone, do: nil, else: why))
      end)

    :ok
  end

  defp say_dropped(state, dropped) do
    Enum.reduce(dropped, state, fn kind, state ->
      if MapSet.member?(state.said, kind) do
        state
      else
        Logger.info("PopTracker for #{state.slot.key}: #{ConnectionLimits.printable(kind)} not passed on")
        %{state | said: MapSet.put(state.said, kind)}
      end
    end)
  end

  defp to_upstream(state, text) do
    case WsClient.send_text(state.upstream, text) do
      {:ok, client} -> {:cont, %{state | upstream: client}}
      {:error, client, reason} -> upstream_ended(%{state | upstream: client}, reason)
    end
  end

  # The game server's frames for PopTracker
  defp downstream(state, frames) do
    Enum.reduce_while(frames, {:cont, state}, fn frame, {:cont, state} ->
      case down(frame, state) do
        {:cont, state} -> {:cont, {:cont, state}}
        closing -> {:halt, closing}
      end
    end)
  end

  defp down({:text, text}, state), do: {:cont, down_text(text, state)}

  defp down({:ping, data}, state) do
    case WsClient.pong(state.upstream, data) do
      {:ok, client} -> {:cont, %{state | upstream: client}}
      {:error, client, reason} -> upstream_ended(%{state | upstream: client}, reason)
    end
  end

  defp down({:close, code, reason}, state) do
    closed = "the game server closed the connection#{close_of(code, reason)}"
    ended(state, closed)
  end

  defp down({kind, _data}, state) when kind in [:binary, :pong], do: {:cont, state}
  defp down(other, state), do: upstream_ended(state, other)

  # Its RoomInfo comes first of all; what comes once it is in passes as it is
  defp down_text(text, %__MODULE__{answered: true} = state), do: push(state, text)

  defp down_text(text, state) do
    state =
      case PopTrackerEntry.connect_answer(text) do
        :connected ->
          :ok = PopTrackers.connected(state.options.trackers, state.secret)
          Logger.info("PopTracker for #{state.slot.key} connected to its game server")
          %{state | answered: true}

        {:refused, why} ->
          why = if why == "", do: "no reason given", else: why
          :ok = PopTrackers.refused(state.options.trackers, state.secret, why)
          state

        nil ->
          state
      end

    if state.answered, do: push(state, text), else: push(state, PopTrackerEntry.for_pop_tracker(text))
  end

  defp upstream_ended(state, %Mint.TransportError{reason: :closed}),
    do: ended(state, "the game server closed the connection")

  defp upstream_ended(state, reason),
    do: ended(state, "the connection to the game server ended (#{reason_of(reason)})")

  defp ended(state, why) do
    :ok = WsClient.close(state.upstream)
    {:close, %{state | upstream: nil, ending: state.ending || {:game_server, why}}}
  end

  defp push(state, text), do: %{state | out: [{:text, text} | state.out]}

  defp finish({:cont, %__MODULE__{out: []} = state}), do: {:ok, state}
  defp finish({:cont, state}), do: {:push, Enum.reverse(state.out), %{state | out: []}}

  defp finish({:close, %__MODULE__{out: []} = state}), do: {:stop, :normal, {@try_again_later, @ended}, state}

  defp finish({:close, state}),
    do: {:stop, :normal, {@try_again_later, @ended}, Enum.reverse(state.out), %{state | out: []}}

  # A close frame's code and words for a log, ` (NORMAL: its words)`
  defp close_of(code, reason) do
    name = Map.get(@close_names, code, code)
    words = ConnectionLimits.printable(reason)
    if words == "", do: " (#{name})", else: " (#{name}: #{words})"
  end

  defp reason_of(reason) when is_binary(reason), do: ConnectionLimits.printable(reason)
  defp reason_of(%{__exception__: true} = error), do: ConnectionLimits.printable(Exception.message(error))
  defp reason_of(reason), do: ConnectionLimits.printable(inspect(reason))
end
