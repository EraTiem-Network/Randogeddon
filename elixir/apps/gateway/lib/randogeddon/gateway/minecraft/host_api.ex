defmodule Randogeddon.Gateway.Minecraft.HostApi do
  @moduledoc """
  The gateway's calls to the minecraft service's API (`archipelago/minecraft_host.py`, `MINECRAFT_API`): one request
  each on a connection of its own (Mint, HTTP/1.1, passive), with the service's own token (`Authorization: Bearer
  <MINECRAFT_TOKEN>`, as Ktor's `bearerAuth`), and what it says of its servers (`HostServer`).

  A request waits at most `timeout` ms (`request_timeout/0` by default: Ktor CIO's request timeout) for the whole
  answer; an answer's body is read up to `max_body/0` bytes (Kotlin read any).
  """

  alias Mint.HTTP
  alias Randogeddon.Core.ApiJson

  @request_timeout 15_000
  @max_body 32 * 1024 * 1024

  @typedoc """
  What the minecraft service says of one server (`HostServer`): its key, its `status` (`"starting"`, `"running"`,
  `"crashed"`, `"stopped"`), since when, its Minecraft port, its relay's port, the players on it, when a player was
  last on it (epoch ms; its start counts).
  """
  @type server :: %{
          key: String.t(),
          status: String.t(),
          since: integer() | nil,
          port: integer(),
          relay: integer(),
          players: [String.t()],
          last_player: integer() | nil
        }

  @type answer :: {:ok, non_neg_integer(), binary()} | {:error, term()}

  @doc "How long a request waits for its answer by default (ms)."
  @spec request_timeout() :: pos_integer()
  def request_timeout, do: @request_timeout

  @doc "The most of an answer's body that is read."
  @spec max_body() :: pos_integer()
  def max_body, do: @max_body

  @doc """
  `method` (`"GET"`, ...) on `api` (`http://minecraft:8002`) and `path` (`/servers/...`, with its query) with `token`;
  `body` JSON (`nil`: none). The answer's status and body, whatever the status; `{:error, reason}`: no answer.
  """
  @spec request(String.t(), String.t(), String.t(), String.t(), iodata() | nil, timeout()) :: answer()
  def request(api, token, method, path, body \\ nil, timeout \\ @request_timeout) do
    deadline = System.monotonic_time(:millisecond) + timeout
    uri = URI.parse(api <> path)

    with {:ok, scheme} <- scheme(uri),
         {:ok, conn} <- HTTP.connect(scheme, uri.host, uri.port, connect_options(timeout)) do
      case HTTP.request(conn, method, request_path(uri), headers(token, body), body) do
        {:ok, conn, ref} -> conn |> await(ref, deadline, %{status: nil, body: [], size: 0}) |> closed()
        {:error, conn, reason} -> closed({:error, conn, reason})
      end
    end
  end

  defp connect_options(timeout), do: [mode: :passive, protocols: [:http1], transport_opts: [timeout: timeout]]

  defp scheme(%URI{scheme: "http", host: host}) when is_binary(host) and host != "", do: {:ok, :http}
  defp scheme(%URI{scheme: "https", host: host}) when is_binary(host) and host != "", do: {:ok, :https}
  defp scheme(uri), do: {:error, {:bad_url, URI.to_string(uri)}}

  defp request_path(%URI{path: path, query: query}) do
    path = if path in [nil, ""], do: "/", else: path
    if query, do: path <> "?" <> query, else: path
  end

  defp headers(token, nil), do: [{"authorization", "Bearer " <> token}]
  defp headers(token, _body), do: [{"authorization", "Bearer " <> token}, {"content-type", "application/json"}]

  defp closed({:ok, conn, status, body}) do
    _ = HTTP.close(conn)
    {:ok, status, body}
  end

  defp closed({:error, conn, reason}) do
    _ = HTTP.close(conn)
    {:error, reason}
  end

  # The answer up to its end, or the deadline
  defp await(conn, ref, deadline, acc) do
    remaining = deadline - System.monotonic_time(:millisecond)

    if remaining <= 0 do
      {:error, conn, :timeout}
    else
      case HTTP.recv(conn, 0, remaining) do
        {:ok, conn, responses} -> collected(conn, ref, deadline, collect(responses, acc, ref))
        {:error, conn, reason, _responses} -> {:error, conn, reason}
      end
    end
  end

  defp collected(conn, _ref, _deadline, {:done, acc}), do: {:ok, conn, acc.status || 0, IO.iodata_to_binary(acc.body)}
  defp collected(conn, _ref, _deadline, {:error, reason}), do: {:error, conn, reason}
  defp collected(conn, ref, deadline, {:more, acc}), do: await(conn, ref, deadline, acc)

  defp collect([], acc, _ref), do: {:more, acc}
  defp collect([{:status, ref, status} | rest], acc, ref), do: collect(rest, %{acc | status: status}, ref)

  defp collect([{:data, ref, data} | rest], acc, ref) do
    size = acc.size + byte_size(data)
    if size > @max_body, do: {:error, :too_large}, else: collect(rest, %{acc | body: [acc.body, data], size: size}, ref)
  end

  defp collect([{:done, ref} | _rest], acc, ref), do: {:done, acc}
  defp collect([{:error, ref, reason} | _rest], _acc, ref), do: {:error, reason}
  defp collect([_other | rest], acc, ref), do: collect(rest, acc, ref)

  @doc """
  The servers of `GET /servers`'s answer (`HostServers`), as Kotlin reads them: unknown keys ignored, the defaults
  for what isn't there; `{:error, why}` for anything else (one server that doesn't read spoils the answer, as it
  does Kotlin's).
  """
  @spec servers(binary()) :: {:ok, [server()]} | {:error, String.t()}
  def servers(text) do
    with {:ok, object} <- ApiJson.decode_object(text), do: ApiJson.list(object, "servers", [], &server/1)
  end

  defp server(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, key} <- ApiJson.string(object, "key", :required),
         {:ok, status} <- ApiJson.string(object, "status", :required),
         {:ok, since} <- ApiJson.optional_integer(object, "since", 64),
         {:ok, port} <- ApiJson.integer(object, "port", 0),
         {:ok, relay} <- ApiJson.integer(object, "relay", 0),
         {:ok, players} <- ApiJson.list(object, "players", [], &ApiJson.string_value/1),
         {:ok, last_player} <- ApiJson.optional_integer(object, "lastPlayer", 64) do
      server = %{key: key, status: status, since: since, port: port, relay: relay, players: players}
      {:ok, Map.put(server, :last_player, last_player)}
    end
  end

  @doc "A refusal's `message` (the minecraft service's JSON), or `nil`."
  @spec message(binary()) :: String.t() | nil
  def message(body) do
    case ApiJson.decode_object(body) do
      {:ok, %{"message" => message}} when is_binary(message) -> message
      {:ok, %{"message" => message}} when is_number(message) or is_boolean(message) -> to_string(message)
      _other -> nil
    end
  end

  @doc "A status as Ktor's `HttpStatusCode` prints it: `409 Conflict`."
  @spec status_text(non_neg_integer()) :: String.t()
  def status_text(status) do
    "#{status} #{Plug.Conn.Status.reason_phrase(status)}"
  rescue
    ArgumentError -> "#{status} Unknown Status Code"
  end
end
