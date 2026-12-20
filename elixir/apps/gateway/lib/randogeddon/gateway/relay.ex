defmodule Randogeddon.Gateway.Relay do
  @moduledoc """
  The players' way in (Relay.kt, and Application.kt's part on `PORT`, 38281): game clients' WebSockets, each checked
  and passed on to its session's game server (MultiServer), and answered by the gateway itself while that server
  sleeps. A Bandit of its own (`bandit_options/3`) with `Randogeddon.Gateway.Relay.Endpoint` as its plug, which upgrades
  every WebSocket request to a `Randogeddon.Gateway.Relay.Connection` (one process per client) and answers anything
  else with a 404.

  **Routing and waking go through a seam**: the option `route` gets each connection's `t:request/0` (the host it
  connected to, the path's parts, the client's address) and gives its session as a `Randogeddon.Gateway.Relay.Session`
  (the functions the relay calls: the upstream URL, which wakes a sleeping game server; the passwords, the locks, the
  room password, the kept room, the slot's clients), or why there is none (the client is closed with it, "try again
  later"). `session_id_of/3` is Application.kt's way from host and path to the session's ID. The gateway's sessions
  (a later step) give the route; the tests give stand-ins.

  **Minecraft tunnels.** A WebSocket request on `…/minecraft/<slot>` (after the session's path, if it has one) is
  Randogeddon Bridge's tunnel to a Minecraft Dig slot's server, not a game client: the option `minecraft_tunnel`
  decides whether it is let in, and a `Randogeddon.Gateway.MinecraftTunnel.Connection` serves it.

  **What a client may send.** At most `Randogeddon.Gateway.ConnectionLimits.client_frame_limit/0` (1 MiB) on the
  wire (`client_wire_limit/0`: a frame, or a fragmented message's frames together), as Kotlin's gateway; and at most
  1 MiB unpacked, which the connection checks itself once Bandit has unpacked a message (closed with 1009, "Frame too
  large"). permessage-deflate stays offered, as Kotlin's gateway did (MultiServer's frames are large, the client's
  small; RFC 7692 has no way to compress one direction only). Bandit unpacks a compressed message whole before anyone
  can look at it, and bounds that only by its packed size: it inflates in zlib's chunks while less than
  `max_inflate_ratio/0` (25, Bandit's default) times the packed bytes have come out
  (`Bandit.WebSocket.PerMessageDeflate.inflate/2`), and checks neither `max_frame_size` nor
  `max_fragmented_message_size` on the result (`Bandit.WebSocket.Connection`'s `do_inflate/3`). So a compressed
  message may unpack to wire × ratio, about 25 MiB (and one of zlib's chunks), before Bandit closes it with 1009, or
  before the connection's check does at over 1 MiB; Kotlin stopped at 1 MiB while unpacking. This was chosen over a
  lower wire limit (64 KiB × 16 would have kept the unpacked size at 1 MiB) to keep Kotlin's 1 MiB for clients that
  don't compress. The connections that aren't in a slot yet are counted (`Randogeddon.Gateway.ConnectionLimits`), each
  one's frames and packets too, and its time.

  **Pings.** Every `ping_interval` (30 s, Ktor's `pingPeriod`) the relay pings the client; a client that sends nothing
  for that long and 15 s more (not even the pong) is closed (the WebSocket's `timeout`, Bandit's read timeout for it;
  Ktor waited 15 s for the pong).
  MultiServer's pings are answered (`Randogeddon.Gateway.WsClient.pong/2`); the relay doesn't ping MultiServer, which
  runs on the same host (Kotlin's client pinged it every 30 s).

  **The client's address** is the one the last trusted proxy saw (`Randogeddon.Core.AddressRange.client_address/3`,
  `TRUSTED_PROXIES`: none set, every peer is believed), as is the host it connected to (`X-Forwarded-Host`, its last
  value; else `Host`). Ktor believed `X-Forwarded-Host` from every peer; a host only picks a session, which the path
  can as well.
  """

  alias Randogeddon.Core.AddressRange
  alias Randogeddon.Core.SessionIds
  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.MinecraftTunnel
  alias Randogeddon.Gateway.Relay.Endpoint
  alias Randogeddon.Gateway.Relay.Session

  @ping_interval 30_000
  # How long a client may stay silent after a ping (Ktor's default timeout for its pong)
  @pong_timeout 15_000
  # Bandit's inflate ratio: a compressed message unpacks to at most this many times its packed size (its default)
  @max_inflate_ratio 25

  @typedoc "A connection as the route gets it: the host it connected to (no port), the path's parts, its address."
  @type request :: %{host: String.t() | nil, path: [String.t()], address: String.t()}

  @typedoc "A connection's session, or why there is none (said to the client)."
  @type route :: (request() -> {:ok, Session.t()} | {:error, String.t()})

  @typedoc """
  A Minecraft tunnel's request (`…/minecraft/<slot>`) to whether it is let in (`MinecraftTunnel.admit/2` with its
  options, the switch's).
  """
  @type minecraft_tunnel ::
          (MinecraftTunnel.request() -> {:ok, MinecraftTunnel.tunnel()} | {:refused, non_neg_integer(), String.t()})

  @typedoc """
  The relay's options: `route` and `connections` (the gateway's `Randogeddon.Gateway.ConnectionLimits`) required,
  `trusted_proxies` (`TRUSTED_PROXIES`, default none: every peer is believed), `ping_interval` (ms), `minecraft_tunnel`
  (default none: every tunnel is closed, 1013 "No Minecraft server here").
  """
  @type option ::
          {:route, route()}
          | {:connections, GenServer.server()}
          | {:trusted_proxies, [AddressRange.t()]}
          | {:ping_interval, pos_integer()}
          | {:minecraft_tunnel, minecraft_tunnel() | nil}

  @typedoc "The options as the endpoint holds them."
  @type options :: %{
          route: route(),
          connections: GenServer.server(),
          trusted_proxies: [AddressRange.t()],
          ping_interval: pos_integer(),
          minecraft_tunnel: minecraft_tunnel() | nil
        }

  @doc """
  The relay's Bandit on `port` (the gateway's `PORT`; 0: any free one) with the relay's `opts`, plus `bandit`'s own
  options (e.g. `ip`, `thousand_island_options`): for `{Bandit, Relay.bandit_options(...)}` in a supervisor.

  Its `websocket_options` hold what Bandit reads only from there: `max_inflate_ratio` and `compress` (the handshake's
  `PerMessageDeflate.negotiate/2` gets these, not the upgrade's options), and `validate_text_frames`.
  """
  @spec bandit_options(non_neg_integer(), [option()], keyword()) :: keyword()
  def bandit_options(port, opts, bandit \\ []) do
    [
      plug: {Endpoint, opts},
      port: port,
      startup_log: false,
      websocket_options: [
        max_frame_size: client_wire_limit(),
        max_fragmented_message_size: client_wire_limit(),
        max_inflate_ratio: @max_inflate_ratio,
        validate_text_frames: true,
        compress: true
      ]
    ]
    |> Keyword.merge(bandit)
  end

  @doc "At most this many bytes of a client's message on the wire (1 MiB: a frame, or a fragmented message's frames)."
  @spec client_wire_limit() :: pos_integer()
  def client_wire_limit, do: ConnectionLimits.client_frame_limit()

  @doc "Bandit's `max_inflate_ratio` (its default): a compressed message unpacks to at most its packed size times this."
  @spec max_inflate_ratio() :: pos_integer()
  def max_inflate_ratio, do: @max_inflate_ratio

  @doc "`opts` checked and with their defaults."
  @spec options([option()]) :: options()
  def options(opts) do
    %{
      route: Keyword.fetch!(opts, :route),
      connections: Keyword.fetch!(opts, :connections),
      trusted_proxies: Keyword.get(opts, :trusted_proxies, []),
      ping_interval: Keyword.get(opts, :ping_interval, @ping_interval),
      minecraft_tunnel: Keyword.get(opts, :minecraft_tunnel)
    }
  end

  @doc """
  The WebSocket's options at each upgrade (`WebSockAdapter.upgrade/4` gives them to Bandit as they are; Bandit's
  handler merges them over its `websocket_options`). `compress` must be here as well for the handshake to offer
  permessage-deflate; `max_frame_size` too, or WebSockAdapter puts in its own 10 MB; `timeout` is the WebSocket's
  read timeout (and its closing's).
  """
  @spec upgrade_options(options()) :: keyword()
  def upgrade_options(%{ping_interval: ping_interval}) do
    [
      compress: true,
      timeout: ping_interval + @pong_timeout,
      max_frame_size: client_wire_limit(),
      max_fragmented_message_size: client_wire_limit()
    ]
  end

  @doc """
  The session a game client wants (Sessions.kt's `sessionIdOf`): the first label of the host it connected to
  (`<id>.<base_domain>`, behind Traefik), or the first part of the path (`ws://localhost:38281/<id>`, locally); `nil`:
  neither names one.
  """
  @spec session_id_of(String.t() | nil, [String.t()], String.t()) :: String.t() | nil
  def session_id_of(host, path, base_domain) do
    from_host(host, String.downcase(base_domain)) || from_path(path)
  end

  defp from_host(host, domain) when is_binary(host) and domain != "" do
    name = host |> String.split(":", parts: 2) |> hd() |> String.downcase()

    if String.ends_with?(name, "." <> domain) do
      id = String.replace_suffix(name, "." <> domain, "")
      if not String.contains?(id, ".") and SessionIds.valid?(id), do: id
    end
  end

  defp from_host(_host, _domain), do: nil

  defp from_path(path) do
    case Enum.find(path, &(&1 != "")) do
      nil ->
        nil

      first ->
        id = String.downcase(first)
        if SessionIds.valid?(id), do: id
    end
  end

  @doc """
  The host a client connected to (without its port): the last `X-Forwarded-Host` (`forwarded`, the headers' values)
  when `peer` is a trusted proxy (or none are set), else the request's own `host`.
  """
  @spec host(String.t(), [String.t()], String.t(), [AddressRange.t()]) :: String.t() | nil
  def host(host, forwarded, peer, trusted) do
    believed = trusted == [] or Enum.any?(trusted, &AddressRange.member?(&1, peer))

    forwarded_host =
      forwarded
      |> Enum.flat_map(&String.split(&1, ","))
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))
      |> List.last()

    without_port(if believed and forwarded_host != nil, do: forwarded_host, else: host)
  end

  defp without_port(nil), do: nil
  defp without_port(""), do: nil
  defp without_port(host), do: host |> String.split(":", parts: 2) |> hd()
end
