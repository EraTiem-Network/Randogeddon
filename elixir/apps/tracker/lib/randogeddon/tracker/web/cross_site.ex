defmodule Randogeddon.Tracker.Web.CrossSite do
  @moduledoc """
  No request that changes something comes from another site's page (CrossSite.kt's `CrossSiteGuard`): one with the
  login cookie (anywhere), or to the API (but the provider's own calls, `/api/login/oidc/…`), is refused (403,
  `OTHER_SITE`) when the browser says it comes from another page (`from_another_page?/4`). SameSite=Strict keeps the
  cookie from other sites, not from the other hosts under the same domain; this does. The command line, the bridge,
  the provider and curl send neither header and pass.

  And the login cookie's name (`Randogeddon.Tracker.Web.Cookies.session_name/1`, for `session_token/1`): where it is
  Secure, the one of before (without the `__Host-` prefix) is no login any more: its login is ended on the server
  (the site's `end_login`, it would otherwise stay valid until it runs out), and a browser that still sends it is told
  to forget it. A plug of the endpoint, after the request limits.
  """

  @behaviour Plug

  import Plug.Conn

  alias Randogeddon.Tracker.Web.Cookies
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site

  @safe_methods ["GET", "HEAD", "OPTIONS"]

  # The provider's own calls (its back-channel logout, its webhooks): server to server, each with a token of its own
  @provider_calls "/api/login/oidc/"

  @doc """
  The login cookie's token the request carries: by the name this plug gave it (`__Host-randogeddon_session` where it
  is Secure); without this plug (a test), by `randogeddon_session`.
  """
  @spec session_token(Plug.Conn.t()) :: String.t() | nil
  def session_token(conn), do: Cookies.get(conn, conn.private[:session_cookie] || Cookies.session())

  @impl Plug
  @spec init(term()) :: term()
  def init(options), do: options

  @impl Plug
  @spec call(Plug.Conn.t(), term()) :: Plug.Conn.t()
  def call(%Plug.Conn{halted: true} = conn, _options), do: conn

  def call(conn, _options) do
    config = Site.of(conn).config
    secure = config.cookie_secure
    cookies = Cookies.all(conn)

    conn
    |> put_private(:session_cookie, Cookies.session_name(secure))
    |> forget_old(Map.get(cookies, Cookies.session()), secure, Site.of(conn).end_login)
    |> guard(cookies, config.public_url)
  end

  # Forgotten by the browser whether the database could be told or not (its login runs out then)
  defp forget_old(conn, old, true, end_login) when is_binary(old) do
    _ = end_quietly(end_login, old)
    Cookies.put(conn, Cookies.old_session_cleared())
  end

  defp forget_old(conn, _old, _secure, _end_login), do: conn

  defp end_quietly(_end_login, ""), do: :ok

  defp end_quietly(end_login, token) do
    end_login.(token)
  rescue
    _error -> :ok
  catch
    :exit, _reason -> :ok
  end

  defp guard(%Plug.Conn{method: method} = conn, _cookies, _public_url) when method in @safe_methods, do: conn

  defp guard(conn, cookies, public_url) do
    if guarded?(conn.request_path, cookies) and from_page?(conn, public_url),
      do: Refusals.refuse(conn, 403, :other_site, []),
      else: conn
  end

  defp guarded?(path, cookies) do
    Map.has_key?(cookies, Cookies.session()) or Map.has_key?(cookies, Cookies.secure_session()) or
      (String.starts_with?(path, "/api/") and not String.starts_with?(path, @provider_calls))
  end

  defp from_page?(conn, public_url) do
    from_another_page?(header(conn, "origin"), header(conn, "sec-fetch-site"), public_url, header(conn, "host"))
  end

  defp header(conn, name) do
    case get_req_header(conn, name) do
      [value | _rest] -> value
      [] -> nil
    end
  end

  @doc """
  Whether a browser says a request comes from another page than the tracker's own. Its `origin` names another origin
  than `public_url`'s and than the `host` it was sent to (the address it was reached at: `localhost:8000`, the compose
  network's `tracker:8000`, a LAN address), or is `null` (a sandboxed or privacy-redirected page). Without an `Origin`,
  `fetch_site` (`Sec-Fetch-Site`) says `cross-site` or `same-site` (another host under the same domain). Neither
  header: not a page in a browser (the command line, the bridge, the provider's server, curl).
  """
  @spec from_another_page?(String.t() | nil, String.t() | nil, String.t(), String.t() | nil) :: boolean()
  def from_another_page?(nil, fetch_site, _public_url, _host) do
    fetch_site != nil and (fetch_site |> String.trim() |> String.downcase()) in ["cross-site", "same-site"]
  end

  def from_another_page?(origin, _fetch_site, public_url, host) do
    case origin_of(origin) do
      nil -> true
      seen -> seen != origin_of(public_url) and not reached?(seen, host)
    end
  end

  # The origin is the address the request was sent to (`Host`), with or without the scheme's default port
  defp reached?(seen, host) do
    authority = seen |> String.split("://", parts: 2) |> List.last()
    reached = host && host |> String.trim() |> String.downcase()

    reached not in [nil, ""] and
      (authority == reached or
         authority == reached |> String.replace_suffix(":443", "") |> String.replace_suffix(":80", ""))
  end

  @doc """
  `scheme://host[:port]` of `url`, in small letters and without the scheme's default port; `nil` if it names no host
  (`null`, not a URL).
  """
  @spec origin_of(String.t()) :: String.t() | nil
  def origin_of(url) do
    case URI.new(String.trim(url)) do
      {:ok, %URI{scheme: scheme, host: host, port: port}} when is_binary(scheme) and is_binary(host) and host != "" ->
        scheme = String.downcase(scheme)
        "#{scheme}://#{host_part(String.downcase(host))}#{port_part(scheme, port, url)}"

      _no_host ->
        nil
    end
  end

  # An IPv6 address in brackets, as Java's URI gives the host
  defp host_part(host), do: if(String.contains?(host, ":"), do: "[#{host}]", else: host)

  # URI fills in a known scheme's default port: only a port the URL names, and not its scheme's default
  defp port_part(scheme, port, url) do
    named = Regex.match?(~r{^\s*[A-Za-z][A-Za-z0-9+.-]*://[^/?#]*:\d+(?:[/?#]|\s*$)}, url)

    cond do
      not named or port == nil -> ""
      scheme == "https" and port == 443 -> ""
      scheme == "http" and port == 80 -> ""
      true -> ":#{port}"
    end
  end
end
