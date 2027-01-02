defmodule Randogeddon.Tracker.SecurityHeadersTest do
  # The headers every answer carries (the request bodies' limits: RequestLimitsTest)
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias Randogeddon.Tracker.SecurityHeaders

  @hash "'sha256-aIvTeQdIJvkhQz8YKrSizr4Jr9rVjpjACSf2kbEYS60='"

  defp answer(path, options \\ []) do
    policy = Keyword.get(options, :policy, fn -> SecurityHeaders.page_policy([]) end)

    conn(:get, path)
    |> SecurityHeaders.put(Keyword.get(options, :secure, true), policy)
    |> send_resp(200, "answer")
  end

  defp header(conn, name) do
    case get_resp_header(conn, name) do
      [value] -> value
      [] -> nil
    end
  end

  test "every answer says what a browser may do with it" do
    page = answer("/")
    assert header(page, "x-content-type-options") == "nosniff"
    assert header(page, "referrer-policy") == "no-referrer"
    assert header(page, "x-frame-options") == "DENY"
    policy = SecurityHeaders.page_policy([])
    assert header(page, "content-security-policy") == policy
    assert policy =~ "frame-ancestors 'none'"
    # Scripts only from the page's own files: nothing inline (without its build's hashes), no eval, no WebAssembly
    assert policy =~ "script-src 'self';"
    refute policy =~ "unsafe-eval" or policy =~ "script-src 'self' 'unsafe"
    # Nothing comes from a data: or blob: URL (the QR code is inline SVG); the service worker is the page's own file
    refute policy =~ "data:" or policy =~ "blob:"
    assert policy =~ "img-src 'self';" and policy =~ "font-src 'self';"
    assert policy =~ "worker-src 'self';" and policy =~ "manifest-src 'self';"
    # Full screen and the clipboard for the page itself, nothing else; a window of its own
    permissions = SecurityHeaders.permissions_policy()
    assert header(page, "permissions-policy") == permissions
    assert permissions =~ "fullscreen=(self)" and permissions =~ "clipboard-write=(self)"
    assert permissions =~ "camera=()" and permissions =~ "microphone=()" and permissions =~ "geolocation=()"
    assert header(page, "cross-origin-opener-policy") == "same-origin"
    assert header(page, "strict-transport-security") == "max-age=31536000; includeSubDomains"
    # The page itself may be kept (it is revalidated); the API's answers not, a refusal of it neither
    assert header(page, "cache-control") == nil
    assert header(answer("/api/me"), "cache-control") == "no-store"
    assert header(answer("/api/nothing-here"), "cache-control") == "no-store"
    assert header(answer("/bridge/info"), "cache-control") == "no-store"
  end

  test "the page's policy without an inline script" do
    assert SecurityHeaders.page_policy([]) ==
             "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-hashes' " <>
               "'sha256-S8qMpvofolR8Mpjy4kQvEm7m1q8clzU4dfDH0AmvZjo='; img-src 'self'; " <>
               "font-src 'self'; connect-src 'self'; worker-src 'self'; manifest-src 'self'; " <>
               "frame-ancestors 'none'; base-uri 'self'; form-action 'self'; object-src 'none'"

    assert SecurityHeaders.page_policy(["'sha256-a'", "'sha256-b'"]) =~ "script-src 'self' 'sha256-a' 'sha256-b';"

    assert SecurityHeaders.permissions_policy() ==
             "fullscreen=(self), clipboard-write=(self), clipboard-read=(), camera=(), microphone=(), " <>
               "geolocation=(), payment=(), usb=(), serial=(), hid=(), midi=(), display-capture=(), " <>
               "accelerometer=(), gyroscope=(), magnetometer=()"
  end

  test "the web app's answers allow its inline start script by hash, the API's none" do
    with_hash = [policy: fn -> SecurityHeaders.page_policy([@hash]) end]
    page = header(answer("/", with_hash), "content-security-policy")
    assert page =~ "script-src 'self' #{@hash};"
    refute page =~ "wasm-unsafe-eval" or page =~ "'unsafe-eval'" or page =~ "script-src 'self' 'unsafe"
    # Everything else as strict as without the hash
    [_before, rest] = String.split(SecurityHeaders.page_policy([]), "script-src 'self'; ")
    assert String.ends_with?(page, rest)
    # Its files carry it too, the service worker among them, and a refusal
    for path <- ["/_app/immutable/start.js", "/sw.js", "/nothing-here"] do
      assert header(answer(path, with_hash), "content-security-policy") == page, path
    end

    # The API's and the bridge's answers are no page: no inline script, and the page isn't looked at for them
    unread = [policy: fn -> flunk("the page's policy was read for the API") end]
    assert header(answer("/api/me", unread), "content-security-policy") == SecurityHeaders.api_policy()
    assert header(answer("/bridge/info", unread), "content-security-policy") == SecurityHeaders.api_policy()
    # The rest of the headers are every answer's
    assert header(answer("/api/me"), "x-frame-options") == "DENY"
  end

  test "the API's paths and no others" do
    assert SecurityHeaders.api?("/api") and SecurityHeaders.api?("/api/me") and SecurityHeaders.api?("/bridge/info")

    for path <- ["/", "/apis", "/bridged", "/downloads/bridge", "/sw.js"] do
      refute SecurityHeaders.api?(path), path
    end
  end

  test "over plain HTTP (a local demo) nothing promises HTTPS" do
    assert header(answer("/", secure: false), "strict-transport-security") == nil
  end

  test "only a tracker pack's map image and a game's icon may be kept by the browser, and asked again each time" do
    assert SecurityHeaders.kept_image?("/api/sessions/brave-otter/player/1/pack/maps/0")
    refute SecurityHeaders.kept_image?("/api/sessions/brave-otter/player/1/pack")
    refute SecurityHeaders.kept_image?("/api/sessions/brave-otter/player/1/pack/maps/0/more")
    refute SecurityHeaders.kept_image?("/api/sessions/brave-otter/connection")
    assert SecurityHeaders.kept_image?("/api/gameicons/0123456789abcdef")
    refute SecurityHeaders.kept_image?("/api/gameicons")
    assert SecurityHeaders.kept_image?("/api/avatars/0123456789abcdef")
    assert SecurityHeaders.kept_image?("/api/watch/token/avatars/0123456789abcdef")
    refute SecurityHeaders.kept_image?("/api/account/avatar")
    refute SecurityHeaders.kept_image?("/api/watch/token/state")
    assert header(answer("/api/gameicons/0123456789abcdef"), "cache-control") == "private, no-cache"
    assert header(answer("/api/sessions/brave-otter/player/1/pack/maps/0"), "cache-control") == "private, no-cache"
  end
end
