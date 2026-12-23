defmodule Randogeddon.Gateway.WsClient do
  @moduledoc """
  The gateway's own WebSocket client to a game server (MultiServer): Mint's, one connection each. The relay's
  connection for a player (`Randogeddon.Gateway.Relay`, to the player URL), the room's capture
  (`Randogeddon.Gateway.KeptRoom`, to the gateway's own URL).

  It connects and upgrades in passive mode (`connect/2`), so a task can do it and hand the connection to the process
  that uses it (`hand_over/2`), which then gets the socket's messages (`activate/1`, `stream/2`); or that process reads
  itself (`recv/2`). Frames come whole (Mint joins a fragmented message), with no limit on their size: the data package
  is several MB.

  Compressed only where asked for (`compress: true`, the relay's: MultiServer warns each player whose connection to it
  isn't, and it sees the relay's), and little: both run on one host, so it saves nothing. The gateway's own
  connections go without.

  A ping of MultiServer's is answered by whoever reads the frames (`pong/2`): Mint doesn't answer it by itself.
  """

  alias Mint.HTTP
  alias Mint.Types
  alias Mint.WebSocket
  alias Mint.WebSocket.PerMessageDeflate

  # permessage-deflate as `compress: true` offers it: the server may choose the window (MultiServer: 11 bits, 2 KiB),
  # zlib at its quickest and with little memory
  @deflate {PerMessageDeflate, [client_max_window_bits: true], [zlib_level: 1, zlib_memory_level: 4]}

  @enforce_keys [:conn, :ref, :websocket]
  defstruct [:conn, :ref, :websocket]

  @type t :: %__MODULE__{conn: HTTP.t(), ref: Types.request_ref(), websocket: WebSocket.t()}

  @typedoc "A frame as Mint gives and takes it."
  @type frame :: WebSocket.frame() | WebSocket.shorthand_frame()

  @typedoc """
  `connect/2`'s options: `timeout` (ms, for the connection and the upgrade), `headers`, `compress` (offer to compress),
  `extensions` (Mint's, in place of `compress`).
  """
  @type option ::
          {:timeout, timeout()} | {:headers, Types.headers()} | {:compress, boolean()} | {:extensions, list()}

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
      upgrade(conn, ws, request_path(uri), deadline, opts)
    end
  end

  defp connect_options(timeout), do: [mode: :passive, protocols: [:http1], transport_opts: [timeout: timeout]]

  defp target(url) do
    case URI.parse(url) do
      %URI{scheme: "ws", host: host} = uri when is_binary(host) -> {:ok, :http, :ws, uri}
      %URI{scheme: "wss", host: host} = uri when is_binary(host) -> {:ok, :https, :wss, uri}
      _ -> {:error, {:bad_url, url}}
    end
  end

  defp request_path(%URI{path: path, query: query}) do
    path = if path in [nil, ""], do: "/", else: path
    if query, do: path <> "?" <> query, else: path
  end

  defp upgrade(conn, ws, path, deadline, opts) do
    headers = Keyword.get(opts, :headers, [])
    extensions = Keyword.get(opts, :extensions, if(Keyword.get(opts, :compress, false), do: [@deflate], else: []))

    # Mint's mode for the WebSocket stays :active (its default): `stream/2` re-arms the socket in active mode only
    # then, and `recv/2` doesn't look at it
    with {:ok, conn, ref} <- WebSocket.upgrade(ws, conn, path, headers, extensions: extensions),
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

  # `WebSocket.new/4`, called through `apply/3` with a list built here: Dialyzer (OTP 29) reads mint_web_socket 1.0.6
  # as never returning `{:ok, ...}` from it, even for a 101 with literal headers, and would take every successful
  # connection after it for unreachable. Through `apply/3` it sees any result (the tests show both come)
  defp new_websocket(conn, ref, status, headers) do
    args = [conn, ref, status, headers]
    apply(WebSocket, :new, args)
  end

  defp fail(conn, reason) do
    _ = HTTP.close(conn)
    {:error, reason}
  end

  # The upgrade's answer, all of it up to its `:done` (`responses`: the ones before, newest first). Before the
  # WebSocket exists `WebSocket.recv/3` is `HTTP.recv/3`; this calls the latter, whose spec names the connection in
  # its error (Mint.WebSocket's names its WebSocket there)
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

  # The answer's status, headers and the data that came with it. After a 101 the data is the WebSocket's first bytes:
  # Mint 1.12 gives them as the answer's body, before its `:done` (http1.ex, `decode_body(:single, ...)`); after any
  # other status it is a refusal's body, which `WebSocket.new/4` refuses
  defp answer(responses, ref) do
    status = Enum.find_value(responses, fn response -> status_of(response, ref) end)
    headers = for {:headers, ^ref, part} <- responses, header <- part, do: header
    data = for {:data, ^ref, part} <- responses, do: part
    {status, headers, data}
  end

  defp status_of({:status, ref, status}, ref), do: status
  defp status_of(_response, _ref), do: nil

  @doc """
  Hands the connection to `pid` (called by its owner): it gets the socket's messages once `activate/1`d, and the
  compression's zlib streams, which only their owner may use.
  """
  @spec hand_over(t(), pid()) :: {:ok, t()} | {:error, term()}
  def hand_over(%__MODULE__{conn: conn, websocket: websocket} = client, pid) do
    for %{state: %PerMessageDeflate{inflate: inflate, deflate: deflate}} <- websocket.extensions do
      :ok = :zlib.set_controlling_process(inflate, pid)
      :ok = :zlib.set_controlling_process(deflate, pid)
    end

    case HTTP.controlling_process(conn, pid) do
      {:ok, conn} -> {:ok, %{client | conn: conn}}
      {:error, reason} -> {:error, reason}
    end
  end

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
  The frames that came within `timeout` ms (passive mode); none at all is `{:error, client, :timeout, []}`.

  What `WebSocket.recv/3` does for HTTP/1 (`recv_http1/4`: the socket's own `recv`, its data as the WebSocket's), done
  here: that function's spec names the WebSocket in its error instead of the connection, so Dialyzer takes the error
  for impossible.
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
    Enum.reduce_while(responses, {:ok, client, []}, fn
      {:data, ref, data}, {:ok, %{ref: ref} = client, frames} ->
        case WebSocket.decode(client.websocket, data) do
          {:ok, websocket, new} -> frames(%{client | websocket: websocket}, frames, new)
          {:error, websocket, reason} -> {:halt, {:error, %{client | websocket: websocket}, reason}}
        end

      _response, acc ->
        {:cont, acc}
    end)
    |> case do
      {:ok, client, frames} -> {:ok, client, Enum.reverse(frames)}
      error -> error
    end
  end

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
