defmodule Randogeddon.Tracker.Live.WsClient do
  @moduledoc """
  The tracker's WebSocket client to a game server (MultiServer, on the gateway's host): Mint's, one connection each
  (`Randogeddon.Tracker.Live.Connection`). A copy of the gateway's `Randogeddon.Gateway.WsClient` (the tracker can't
  use the gateway's code), without its hand-over: the process that connects is the one that reads.

  It connects and upgrades in passive mode (`connect/2`) and reads the handshake itself (`recv/2`); then it gets the
  socket's messages (`activate/1`, `stream/2`). Frames come whole (Mint joins a fragmented message), with no limit on
  their size: the data package is several MB. No compression: MultiServer runs on the gateway's host.

  A ping of MultiServer's is answered by whoever reads the frames (`pong/2`): Mint doesn't answer it by itself.
  """

  alias Mint.HTTP
  alias Mint.Types
  alias Mint.WebSocket

  @enforce_keys [:conn, :ref, :websocket]
  defstruct [:conn, :ref, :websocket]

  @type t :: %__MODULE__{conn: HTTP.t(), ref: Types.request_ref(), websocket: WebSocket.t()}

  @typedoc "A frame as Mint gives and takes it."
  @type frame :: WebSocket.frame() | WebSocket.shorthand_frame()

  @typedoc "`connect/2`'s options: `timeout` (ms, for the connection and the upgrade), `headers`."
  @type option :: {:timeout, timeout()} | {:headers, Types.headers()}

  @doc """
  A WebSocket to `url` (`ws://` or `wss://`), in passive mode; with the frames that came with the upgrade's answer
  (MultiServer sends its `RoomInfo` at once).
  """
  @spec connect(String.t(), [option()]) :: {:ok, t(), [frame()]} | {:error, term()}
  def connect(url, opts \\ []) do
    timeout = Keyword.get(opts, :timeout, 30_000)
    deadline = System.monotonic_time(:millisecond) + timeout

    with {:ok, http, ws, uri} <- target(url),
         {:ok, conn} <- HTTP.connect(http, uri.host, uri.port, connect_options(timeout)) do
      upgrade(conn, ws, request_path(uri), deadline, Keyword.get(opts, :headers, []))
    end
  end

  defp connect_options(timeout), do: [mode: :passive, protocols: [:http1], transport_opts: [timeout: timeout]]

  defp target(url) do
    case URI.parse(url) do
      %URI{scheme: "ws", host: host} = uri when is_binary(host) -> {:ok, :http, :ws, uri}
      %URI{scheme: "wss", host: host} = uri when is_binary(host) -> {:ok, :https, :wss, uri}
      _other -> {:error, {:bad_url, url}}
    end
  end

  defp request_path(%URI{path: path, query: query}) do
    path = if path in [nil, ""], do: "/", else: path
    if query, do: path <> "?" <> query, else: path
  end

  defp upgrade(conn, ws, path, deadline, headers) do
    # Mint's mode for the WebSocket stays :active (its default): `stream/2` re-arms the socket in active mode only
    # then, and `recv/2` doesn't look at it
    with {:ok, conn, ref} <- WebSocket.upgrade(ws, conn, path, headers),
         {:ok, conn, responses} <- await_upgrade(conn, ref, deadline, []),
         {status, answer_headers, data} = answer(responses, ref),
         {:ok, conn, websocket} <- new_websocket(conn, ref, status, answer_headers) do
      client = %__MODULE__{conn: conn, ref: ref, websocket: websocket}

      case decode(client, Enum.map(data, &{:data, ref, &1})) do
        {:ok, client, frames} -> {:ok, client, frames}
        {:error, client, reason} -> fail(client.conn, reason)
      end
    else
      {:error, conn, reason} -> fail(conn, reason)
    end
  end

  # `WebSocket.new/4` through `apply/3`, as the gateway's: Dialyzer (OTP 29) reads mint_web_socket 1.0.6 as never
  # returning `{:ok, ...}` from it, and would take every successful connection after it for unreachable
  defp new_websocket(conn, ref, status, headers) do
    args = [conn, ref, status, headers]
    apply(WebSocket, :new, args)
  end

  defp fail(conn, reason) do
    _ = HTTP.close(conn)
    {:error, reason}
  end

  # The upgrade's answer, all of it up to its `:done` (`responses`: the ones before, newest first)
  defp await_upgrade(conn, ref, deadline, responses) do
    remaining = max(deadline - System.monotonic_time(:millisecond), 0)

    case HTTP.recv(conn, 0, remaining) do
      {:ok, conn, new} ->
        responses = Enum.reverse(new, responses)

        cond do
          Enum.any?(new, &match?({:done, ^ref}, &1)) -> {:ok, conn, Enum.reverse(responses)}
          System.monotonic_time(:millisecond) >= deadline -> {:error, conn, :timeout}
          true -> await_upgrade(conn, ref, deadline, responses)
        end

      {:error, conn, reason, _responses} ->
        {:error, conn, reason}
    end
  end

  # The answer's status, headers and the data that came with it (after a 101 the WebSocket's first bytes)
  defp answer(responses, ref) do
    status = Enum.find_value(responses, fn response -> status_of(response, ref) end)
    headers = for {:headers, ^ref, part} <- responses, header <- part, do: header
    data = for {:data, ^ref, part} <- responses, do: part
    {status, headers, data}
  end

  defp status_of({:status, ref, status}, ref), do: status
  defp status_of(_response, _ref), do: nil

  @doc "The socket's data as messages to its owner from here (`stream/2` reads them)."
  @spec activate(t()) :: {:ok, t()} | {:error, term()}
  def activate(%__MODULE__{conn: conn} = client) do
    case HTTP.set_mode(conn, :active) do
      {:ok, conn} -> {:ok, %{client | conn: conn}}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  The frames in a message of the socket (active mode); `:unknown`: the message isn't the socket's. An error (the
  connection ended among them) with the frames that came before it.
  """
  @spec stream(t(), term()) :: {:ok, t(), [frame()]} | {:error, t(), term(), [frame()]} | :unknown
  def stream(%__MODULE__{conn: conn} = client, message) do
    case WebSocket.stream(conn, message) do
      {:ok, conn, responses} -> decoded(decode(%{client | conn: conn}, responses))
      {:error, conn, reason, responses} -> failed(decode(%{client | conn: conn}, responses), reason)
      :unknown -> :unknown
    end
  end

  @doc """
  The frames that came within `timeout` ms (passive mode); none at all is `{:error, client, :timeout, []}`. The
  socket's own `recv`, its data as the WebSocket's (as the gateway's: `WebSocket.recv/3`'s spec misleads Dialyzer).
  """
  @spec recv(t(), timeout()) :: {:ok, t(), [frame()]} | {:error, t(), term(), [frame()]}
  def recv(%__MODULE__{conn: conn} = client, timeout) do
    transport = if HTTP.get_private(conn, :scheme) == :wss, do: :ssl, else: :gen_tcp

    case transport.recv(HTTP.get_socket(conn), 0, timeout) do
      {:ok, data} -> decoded(decode(client, [{:data, client.ref, data}]))
      {:error, reason} -> {:error, client, reason, []}
    end
  end

  defp decoded({:ok, client, frames}), do: {:ok, client, frames}
  defp decoded({:error, client, reason}), do: {:error, client, reason, []}

  defp failed({:ok, client, frames}, reason), do: {:error, client, reason, frames}
  defp failed({:error, client, decode_reason}, _reason), do: {:error, client, decode_reason, []}

  # The frames of the data among `responses`; a frame Mint couldn't decode ends them
  defp decode(client, responses) do
    responses
    |> Enum.reduce_while({:ok, client, []}, &decode_response/2)
    |> case do
      {:ok, client, frames} -> {:ok, client, Enum.reverse(frames)}
      error -> error
    end
  end

  defp decode_response({:data, ref, data}, {:ok, %{ref: ref} = client, frames}) do
    case WebSocket.decode(client.websocket, data) do
      {:ok, websocket, new} -> frames(%{client | websocket: websocket}, frames, new)
      {:error, websocket, reason} -> {:halt, {:error, %{client | websocket: websocket}, reason}}
    end
  end

  defp decode_response(_response, acc), do: {:cont, acc}

  defp frames(client, frames, new) do
    case Enum.find(new, &match?({:error, _}, &1)) do
      {:error, reason} -> {:halt, {:error, client, reason}}
      nil -> {:cont, {:ok, client, Enum.reverse(new, frames)}}
    end
  end

  @doc "Sends `frame`."
  @spec send_frame(t(), frame()) :: {:ok, t()} | {:error, t(), term()}
  def send_frame(%__MODULE__{} = client, frame) do
    case WebSocket.encode(client.websocket, frame) do
      {:ok, websocket, data} ->
        case WebSocket.stream_request_body(client.conn, client.ref, data) do
          {:ok, conn} -> {:ok, %{client | conn: conn, websocket: websocket}}
          {:error, conn, reason} -> {:error, %{client | conn: conn, websocket: websocket}, reason}
        end

      {:error, websocket, reason} ->
        {:error, %{client | websocket: websocket}, reason}
    end
  end

  @doc "Sends a text frame."
  @spec send_text(t(), String.t()) :: {:ok, t()} | {:error, t(), term()}
  def send_text(client, text), do: send_frame(client, {:text, text})

  @doc "Answers a ping (its `data`)."
  @spec pong(t(), binary()) :: {:ok, t()} | {:error, t(), term()}
  def pong(client, data), do: send_frame(client, {:pong, data})

  @doc "Closes the WebSocket (`code`, 1000: normal) and its connection; whatever fails of it, it is closed."
  @spec close(t(), non_neg_integer()) :: :ok
  def close(%__MODULE__{} = client, code \\ 1000) do
    client =
      case send_frame(client, {:close, code, ""}) do
        {:ok, client} -> client
        {:error, client, _reason} -> client
      end

    _ = HTTP.close(client.conn)
    :ok
  end
end
