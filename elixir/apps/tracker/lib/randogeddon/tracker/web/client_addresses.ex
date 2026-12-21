defmodule Randogeddon.Tracker.Web.ClientAddresses do
  @moduledoc """
  The address a request came from (Proxies.kt's `clientAddress` and `clientKey`, Installs.kt's `ClientAddresses`):
  the one the last proxy saw (the last of `X-Forwarded-For`) when the peer that connected is one of the trusted
  proxies (`TRUSTED_PROXIES`; none set: every peer is believed), else the peer itself
  (`Randogeddon.Core.AddressRange.client_address/3`). What the rate limits, the login attempts and the password resets'
  mails count by is its key (`key/1`: an IPv6 address's /64).

  As a plug of the endpoint it puts the address into the request (`conn.private[:client_address]`) once; `address/1`
  works out the same without it (a test).
  """

  @behaviour Plug

  alias Randogeddon.Core.AddressRange
  alias Randogeddon.Tracker.Web.Site

  @doc "The address the request came from."
  @spec address(Plug.Conn.t()) :: String.t()
  def address(%Plug.Conn{private: %{client_address: address}}), do: address

  def address(conn) do
    peer = conn.remote_ip |> :inet.ntoa() |> to_string()
    AddressRange.client_address(peer, Plug.Conn.get_req_header(conn, "x-forwarded-for"), trusted(conn))
  end

  defp trusted(%Plug.Conn{private: %{tracker_site: %Site{config: config}}}), do: config.trusted_proxies
  defp trusted(_conn), do: []

  @doc "What the request counts as for a limit: its address's key (an IPv6 address's /64)."
  @spec key(Plug.Conn.t()) :: String.t()
  def key(conn), do: AddressRange.address_key(address(conn))

  @impl Plug
  @spec init(term()) :: term()
  def init(options), do: options

  @impl Plug
  @spec call(Plug.Conn.t(), term()) :: Plug.Conn.t()
  def call(conn, _options), do: Plug.Conn.put_private(conn, :client_address, address(conn))
end
