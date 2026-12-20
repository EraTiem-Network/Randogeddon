defmodule Randogeddon.Gateway.Test.Client do
  @moduledoc """
  A game client for the relay's tests: a real WebSocket (`Randogeddon.Gateway.WsClient`, Mint) in a process of its
  own, linked to the test. It answers pings, keeps what comes, and tells it frame by frame (`next/2`), or how the
  connection was closed (`closed/2`).
  """

  use GenServer

  alias Randogeddon.Gateway.WsClient

  @doc "A connection to `url` (`WsClient.connect/2`'s options: `headers`, `extensions`)."
  @spec open(String.t(), keyword()) :: pid()
  def open(url, opts \\ []) do
    {:ok, pid} = GenServer.start_link(__MODULE__, {url, opts})
    pid
  end

  @doc """
  The next data frame's text (a binary frame: `{:binary, data}`); `{:closed, how}` when the connection was closed
  first; `:timeout` when nothing came within `timeout` ms.
  """
  @spec next(pid(), non_neg_integer()) :: String.t() | {:binary, binary()} | {:closed, term()} | :timeout
  def next(client, timeout \\ 5_000), do: GenServer.call(client, {:wait, :next, timeout}, timeout + 5_000)

  @doc """
  How the connection was closed (waits for it; frames before it are passed over): `{code, reason}` from the relay's
  close frame, `:closed` without one; `:timeout` when it is still open after `timeout` ms.
  """
  @spec closed(pid(), non_neg_integer()) :: {non_neg_integer() | nil, String.t() | nil} | :closed | :timeout
  def closed(client, timeout \\ 10_000), do: GenServer.call(client, {:wait, :closed, timeout}, timeout + 5_000)

  @doc "Sends a text frame (`:ok`, or why it couldn't)."
  @spec send_text(pid(), String.t()) :: :ok | {:error, term()}
  def send_text(client, text), do: GenServer.call(client, {:send, {:text, text}})

  @doc "Closes the connection and ends the client."
  @spec close(pid()) :: :ok
  def close(client), do: GenServer.stop(client)

  @impl GenServer
  @spec init({String.t(), keyword()}) :: {:ok, map()}
  def init({url, opts}) do
    {:ok, ws, frames} = WsClient.connect(url, opts)
    {:ok, ws} = WsClient.activate(ws)
    {:ok, take(%{ws: ws, frames: :queue.new(), closed: nil, waiter: nil}, frames)}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()} | {:noreply, map()}
  def handle_call({:wait, kind, timeout}, from, state) do
    timer = Process.send_after(self(), {:waited, from}, timeout)
    {:noreply, serve(%{state | waiter: {kind, from, timer}})}
  end

  def handle_call({:send, frame}, _from, state) do
    case WsClient.send_frame(state.ws, frame) do
      {:ok, ws} -> {:reply, :ok, %{state | ws: ws}}
      {:error, ws, reason} -> {:reply, {:error, reason}, %{state | ws: ws}}
    end
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info({:waited, from}, %{waiter: {_kind, from, _timer}} = state) do
    GenServer.reply(from, :timeout)
    {:noreply, %{state | waiter: nil}}
  end

  def handle_info({:waited, _from}, state), do: {:noreply, state}

  def handle_info(message, %{closed: nil} = state) do
    case WsClient.stream(state.ws, message) do
      {:ok, ws, frames} -> {:noreply, serve(take(%{state | ws: ws}, frames))}
      {:error, ws, _reason, frames} -> {:noreply, serve(ended(take(%{state | ws: ws}, frames), :closed))}
      :unknown -> {:noreply, state}
    end
  end

  def handle_info(_message, state), do: {:noreply, state}

  @impl GenServer
  @spec terminate(term(), map()) :: :ok
  def terminate(_reason, %{closed: nil, ws: ws}), do: WsClient.close(ws)
  def terminate(_reason, _state), do: :ok

  defp take(state, frames), do: Enum.reduce(frames, state, &frame/2)

  defp frame(_frame, %{closed: closed} = state) when closed != nil, do: state
  defp frame({:text, text}, state), do: %{state | frames: :queue.in(text, state.frames)}
  defp frame({:binary, data}, state), do: %{state | frames: :queue.in({:binary, data}, state.frames)}
  defp frame({:close, code, reason}, state), do: ended(state, {code, reason})

  defp frame({:ping, data}, state) do
    case WsClient.pong(state.ws, data) do
      {:ok, ws} -> %{state | ws: ws}
      {:error, ws, _reason} -> %{state | ws: ws}
    end
  end

  defp frame(_frame, state), do: state

  defp ended(%{closed: nil} = state, how) do
    :ok = WsClient.close(state.ws)
    %{state | closed: how}
  end

  defp ended(state, _how), do: state

  defp serve(%{waiter: nil} = state), do: state

  defp serve(%{waiter: {:next, from, timer}} = state) do
    case :queue.out(state.frames) do
      {{:value, frame}, frames} -> answer(%{state | frames: frames}, from, timer, frame)
      {:empty, _frames} when state.closed != nil -> answer(state, from, timer, {:closed, state.closed})
      {:empty, _frames} -> state
    end
  end

  defp serve(%{waiter: {:closed, from, timer}, closed: closed} = state) when closed != nil,
    do: answer(state, from, timer, closed)

  defp serve(state), do: state

  defp answer(state, from, timer, reply) do
    _ = Process.cancel_timer(timer)
    GenServer.reply(from, reply)
    %{state | waiter: nil}
  end
end
