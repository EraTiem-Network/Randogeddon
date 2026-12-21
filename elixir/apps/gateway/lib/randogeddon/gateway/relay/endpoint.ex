defmodule Randogeddon.Gateway.Relay.Endpoint do
  @moduledoc """
  The relay's plug (`Randogeddon.Gateway.Relay`): a WebSocket request, on any path, becomes a
  `Randogeddon.Gateway.Relay.Connection` once its session is looked up (the relay's `route`, in this process, which
  goes on as the connection's); one without a session is upgraded all the same and closed with the reason ("try again
  later"), as Ktor's route did. One on `…/minecraft/<slot>` is a Minecraft tunnel: let in or not by the relay's
  `minecraft_tunnel`, it becomes a `Randogeddon.Gateway.MinecraftTunnel.Connection` (one that isn't let in is upgraded
  and closed with its code and reason). Anything that isn't a WebSocket request is a 404 with nothing in it; a broken
  upgrade request a 400.
  """

  @behaviour Plug

  import Plug.Conn

  alias Randogeddon.Core.AddressRange
  alias Randogeddon.Gateway.MinecraftTunnel
  alias Randogeddon.Gateway.Relay
  alias Randogeddon.Gateway.Relay.Connection
  alias Randogeddon.Gateway.Relay.Session

  @try_again_later 1013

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

    {handler, state} =
      case conn.path_info |> Enum.map(&decoded/1) |> MinecraftTunnel.minecraft_path() do
        {path, slot} -> tunnel(conn, options, %{host: host, path: path, slot: slot, address: address})
        nil -> {Connection, client(options, host, conn.path_info, address)}
      end

    conn |> WebSockAdapter.upgrade(handler, state, Relay.upgrade_options(options)) |> halt()
  rescue
    WebSockAdapter.UpgradeError -> conn |> send_resp(400, "") |> halt()
  end

  defp client(options, host, path, address) do
    case options.route.(%{host: host, path: path, address: address}) do
      {:ok, %Session{} = session} ->
        {:serve, %{session: session, connections: options.connections, address: address, ping: options.ping_interval}}

      {:error, reason} ->
        {:refused, reason}
    end
  end

  # A Minecraft tunnel, with its key (the header's first value), let in or closed
  defp tunnel(conn, options, request) do
    key = conn |> get_req_header(MinecraftTunnel.tunnel_key_header()) |> List.first()

    admitted =
      case options.minecraft_tunnel do
        nil -> {:refused, @try_again_later, "No Minecraft server here"}
        admit -> admit.(Map.put(request, :key, key))
      end

    case admitted do
      {:ok, tunnel} -> {MinecraftTunnel.Connection, {:tunnel, Map.put(tunnel, :ping, options.ping_interval)}}
      {:refused, code, reason} -> {MinecraftTunnel.Connection, {:refused, code, reason}}
    end
  end

  # A path's part as Ktor gave it (decoded: a slot's name may have spaces); one that doesn't decode as it is
  defp decoded(part) do
    URI.decode(part)
  rescue
    ArgumentError -> part
  end
end
