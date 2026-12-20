defmodule Randogeddon.Gateway.Relay.Endpoint do
  @moduledoc """
  The relay's plug (`Randogeddon.Gateway.Relay`): a WebSocket request, on any path, becomes a
  `Randogeddon.Gateway.Relay.Connection` once its session is looked up (the relay's `route`, in this process, which
  goes on as the connection's); one without a session is upgraded all the same and closed with the reason ("try again
  later"), as Ktor's route did. Anything that isn't a WebSocket request is a 404 with nothing in it; a broken upgrade
  request a 400.
  """

  @behaviour Plug

  import Plug.Conn

  alias Randogeddon.Core.AddressRange
  alias Randogeddon.Gateway.Relay
  alias Randogeddon.Gateway.Relay.Connection
  alias Randogeddon.Gateway.Relay.Session

  @impl Plug
  @spec init([Relay.option()]) :: Relay.options()
  def init(opts), do: Relay.options(opts)

  @impl Plug
  @spec call(Plug.Conn.t(), Relay.options()) :: Plug.Conn.t()
  def call(conn, options) do
    if websocket?(conn), do: upgrade(conn, options), else: conn |> send_resp(404, "") |> halt()
  end

  defp websocket?(conn) do
    conn |> get_req_header("upgrade") |> Enum.any?(&(&1 |> String.downcase() |> String.contains?("websocket")))
  end

  defp upgrade(conn, options) do
    peer = conn.remote_ip |> :inet.ntoa() |> to_string()
    trusted = options.trusted_proxies
    address = AddressRange.client_address(peer, get_req_header(conn, "x-forwarded-for"), trusted)
    host = Relay.host(conn.host, get_req_header(conn, "x-forwarded-host"), peer, trusted)

    state =
      case options.route.(%{host: host, path: conn.path_info, address: address}) do
        {:ok, %Session{} = session} ->
          {:serve, %{session: session, connections: options.connections, address: address, ping: options.ping_interval}}

        {:error, reason} ->
          {:refused, reason}
      end

    conn |> WebSockAdapter.upgrade(Connection, state, Relay.upgrade_options(options)) |> halt()
  rescue
    WebSockAdapter.UpgradeError -> conn |> send_resp(400, "") |> halt()
  end
end
