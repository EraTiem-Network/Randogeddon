defmodule Randogeddon.Tracker.SecurityHeaders do
  @moduledoc """
  The headers every answer carries: the web app's content policy (`page_policy/1`, with the inline scripts of its
  index.html allowed by hash: `Randogeddon.Tracker.InlineScripts`; the API's and the bridge's answers `api_policy/0`)
  and `permissions_policy/0`, a window of its own (no page that opens it, or that it opens, can reach it), HTTPS only
  for a year (when the login cookie is secure), and for the API's and the bridge's answers (the connection with its
  passwords among them) no storing. A tracker pack's map image, a game's icon and an avatar are the API answers a
  browser keeps, for itself only and asking each time whether it changed.

  As a plug of the endpoint (before its router) it takes the web app's folder and the cookie's setting from the
  endpoint's configuration (`:web_dir`, `:cookie_secure`: `Randogeddon.Tracker.Running.endpoint_options/1`).
  """

  @behaviour Plug

  import Plug.Conn

  alias Randogeddon.Tracker.InlineScripts

  # Everything of the page's policy after its scripts
  # The hash: the one inline style there is, of SvelteKit's line for screen readers (its root.svelte)
  @page_styles "style-src 'self' 'unsafe-hashes' 'sha256-S8qMpvofolR8Mpjy4kQvEm7m1q8clzU4dfDH0AmvZjo='; "
  @page_files "img-src 'self'; font-src 'self'; connect-src 'self'; "
  @page_workers "worker-src 'self'; manifest-src 'self'; frame-ancestors 'none'; base-uri 'self'; "
  @page_forms "form-action 'self'; object-src 'none'"
  @page_policy_rest @page_styles <> @page_files <> @page_workers <> @page_forms

  @permissions_own "fullscreen=(self), clipboard-write=(self), clipboard-read=(), camera=(), microphone=(), "
  @permissions_none "geolocation=(), payment=(), usb=(), serial=(), hid=(), midi=(), display-capture=(), "
  @permissions_sensors "accelerometer=(), gyroscope=(), magnetometer=()"
  @permissions_policy @permissions_own <> @permissions_none <> @permissions_sensors

  # A tracker pack's map image of a slot (…/player/{slot}/pack/maps/{n}), a game's icon
  # (/api/gameicons/{hash}) and an avatar (/api/avatars/{hash}, /api/watch/{token}/avatars/{hash}): kept by the
  # browser, revalidated
  @pack_image ~r{^/api/(sessions|watch)/[^/]+/player/[^/]+/pack/maps/[^/]+$}
  @game_icon_image ~r{^/api/gameicons/[^/]+$}
  @avatar_image ~r{^/api/(watch/[^/]+/)?avatars/[^/]+$}

  @doc """
  What a browser may do with the web app's page. Everything comes from the page's own address: scripts only as its
  files (its service worker, `/sw.js`, too) and the inline ones `hashes` name (`'sha256-…'`), no `eval`, no
  WebAssembly; requests only to it, fonts and images only as its files, no `data:` or `blob:` sources. Styles are
  its files' too, inline only the one named (Svelte sets an element's through its `style` object, which needs no
  leave). Nothing frames it, nothing is posted elsewhere, no plugins and no `<base>`.
  """
  @spec page_policy([String.t()]) :: String.t()
  def page_policy(hashes) do
    "default-src 'self'; script-src 'self'#{Enum.map_join(hashes, &" #{&1}")}; " <> @page_policy_rest
  end

  @doc "The API's and the bridge's answers: no page, so no inline script either."
  @spec api_policy() :: String.t()
  def api_policy, do: page_policy([])

  @doc """
  What the page may use of the browser: full screen (the dashboard's) and writing to the clipboard (the copy buttons),
  for itself only; nothing else it doesn't use (camera, microphone, location, payments, devices, sensors).
  """
  @spec permissions_policy() :: String.t()
  def permissions_policy, do: @permissions_policy

  @doc "Whether `path` is the API's or the bridge's (`/api/…`, `/bridge/…`), not the web app's."
  @spec api?(String.t()) :: boolean()
  def api?(path) do
    path in ["/api", "/bridge"] or String.starts_with?(path, ["/api/", "/bridge/"])
  end

  @doc "Whether `path` is an API answer the browser may keep (and revalidate): a pack's map image, an icon, an avatar."
  @spec kept_image?(String.t()) :: boolean()
  def kept_image?(path), do: Enum.any?([@pack_image, @game_icon_image, @avatar_image], &Regex.match?(&1, path))

  @impl Plug
  @spec init(term()) :: term()
  def init(options), do: options

  @impl Plug
  @spec call(Plug.Conn.t(), term()) :: Plug.Conn.t()
  def call(conn, _options) do
    endpoint = conn.private[:phoenix_endpoint] || Randogeddon.Tracker.Endpoint
    index = Path.join(endpoint.config(:web_dir, ""), "index.html")
    put(conn, endpoint.config(:cookie_secure, true), fn -> InlineScripts.policy(index) end)
  end

  @doc """
  The headers on `conn`'s answer: `secure` (served over HTTPS: browsers are told to keep to it), `policy` the web app's
  policy as it is now (asked only for the web app's answers).
  """
  @spec put(Plug.Conn.t(), boolean(), (-> String.t())) :: Plug.Conn.t()
  def put(conn, secure, policy) do
    path = conn.request_path

    conn
    |> put_resp_header("x-content-type-options", "nosniff")
    |> put_resp_header("referrer-policy", "no-referrer")
    |> put_resp_header("x-frame-options", "DENY")
    |> put_resp_header("content-security-policy", if(api?(path), do: api_policy(), else: policy.()))
    |> put_resp_header("permissions-policy", @permissions_policy)
    |> put_resp_header("cross-origin-opener-policy", "same-origin")
    |> put_https_only(secure)
    |> put_cache_control(path)
  end

  defp put_https_only(conn, true),
    do: put_resp_header(conn, "strict-transport-security", "max-age=31536000; includeSubDomains")

  defp put_https_only(conn, false), do: conn

  defp put_cache_control(conn, path) do
    cond do
      kept_image?(path) -> put_resp_header(conn, "cache-control", "private, no-cache")
      String.starts_with?(path, ["/api/", "/bridge/"]) -> put_resp_header(conn, "cache-control", "no-store")
      # Without Plug's default (`max-age=0, private, must-revalidate`): the web app's files set theirs
      true -> delete_resp_header(conn, "cache-control")
    end
  end
end
