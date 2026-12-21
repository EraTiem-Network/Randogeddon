defmodule Randogeddon.Gateway.PopTrackerEntry.Endpoint do
  @moduledoc """
  The forwarding entry's plug (`Randogeddon.Gateway.PopTrackerEntry`): a WebSocket request on `/poptracker/<key>`
  becomes a `Randogeddon.Gateway.PopTrackerEntry.Connection`; one whose peer isn't this host is upgraded all the same
  and closed (1008, "Not here"), as Ktor's route did. Anything else is a 404 with nothing in it; a broken upgrade
  request a 400.
  """

  @behaviour Plug

  import Plug.Conn

  alias Randogeddon.Gateway.PopTrackerEntry
  alias Randogeddon.Gateway.PopTrackerEntry.Connection
  alias Randogeddon.Gateway.PopTrackers

  @violated_policy 1008

  @impl Plug
  @spec init([PopTrackerEntry.option()]) :: PopTrackerEntry.options()
  def init(opts), do: PopTrackerEntry.options(opts)

  @impl Plug
  @spec call(Plug.Conn.t(), PopTrackerEntry.options()) :: Plug.Conn.t()
  def call(conn, options) do
    path = PopTrackers.path()

    case conn.path_info do
      [^path, secret] -> if websocket?(conn), do: upgrade(conn, secret, options), else: not_found(conn)
      _other -> not_found(conn)
    end
  end

  defp not_found(conn), do: conn |> send_resp(404, "") |> halt()

  defp websocket?(conn) do
    conn |> get_req_header("upgrade") |> Enum.any?(&(&1 |> String.downcase() |> String.contains?("websocket")))
  end

  defp upgrade(conn, secret, options) do
    peer = conn.remote_ip |> :inet.ntoa() |> to_string()

    state =
      if PopTrackerEntry.loopback?(peer),
        do: {:serve, secret, options},
        else: {:refused, @violated_policy, "Not here"}

    conn |> WebSockAdapter.upgrade(Connection, state, PopTrackerEntry.upgrade_options(options)) |> halt()
  rescue
    WebSockAdapter.UpgradeError -> conn |> send_resp(400, "") |> halt()
  end
end
