defmodule Randogeddon.Tracker.Web.CrossSiteTest do
  # CrossSiteTest.kt: changes from another site's page are refused before their handler runs; the app's own requests,
  # the provider's server, the bridge and the command line pass; the login cookie of before is forgotten
  use ExUnit.Case, async: true

  import Plug.Conn, only: [put_req_header: 3, put_private: 3, get_resp_header: 2]
  import Plug.Test

  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Web.CrossSite
  alias Randogeddon.Tracker.Web.Site

  @public "https://randogeddon.eratiem.net"
  @secure_session "__Host-randogeddon_session"
  @session "randogeddon_session"

  defp site(secure) do
    {:ok, config} = Config.from_env(%{"PUBLIC_URL" => @public, "COOKIE_SECURE" => to_string(secure)})
    me = self()
    %{Site.new(config) | end_login: fn token -> send(me, {:ended, token}) end}
  end

  # The request through the guard, as the endpoint has it (`headers`: name => value)
  defp guarded(method, path, headers, secure \\ true) do
    conn =
      Enum.reduce(headers, conn(method, path), fn {name, value}, conn -> put_req_header(conn, name, value) end)

    conn |> put_private(:tracker_site, site(secure)) |> CrossSite.call([])
  end

  defp refused?(conn), do: conn.halted and conn.status == 403

  @finish "/api/sessions/brave-otter/manage/finish"

  test "a change from another site's page is refused, before its handler runs" do
    origins = ["https://evil.example", "https://room.randogeddon.eratiem.net", "http://randogeddon.eratiem.net", "null"]

    for origin <- origins do
      refused = guarded(:post, @finish, %{"cookie" => "#{@secure_session}=a", "origin" => origin})
      assert refused?(refused), origin
      assert {:ok, %ApiError{code: "OTHER_SITE"}} = ApiError.from_json(refused.resp_body)
    end

    # Without an Origin, by what the browser says of the page
    for site <- ["cross-site", "same-site"] do
      headers = %{"cookie" => "#{@secure_session}=a", "sec-fetch-site" => site}
      assert refused?(guarded(:delete, "/api/sessions/brave-otter/people/x", headers)), site
    end

    # A login slipped in from elsewhere, without a cookie yet
    assert refused?(guarded(:post, "/api/login", %{"origin" => "https://evil.example"}))
  end

  test "the app's own requests pass, and so does whatever isn't a browser's page" do
    # The public address, with or without its default port
    for origin <- [@public, "https://RandoGeddon.eratiem.net:443"] do
      refute guarded(:post, @finish, %{"cookie" => "#{@secure_session}=a", "origin" => origin}).halted, origin
    end

    # The address it was reached at (the local demo's localhost:8000 and tracker:8000): `what counts as another page`
    for site <- ["same-origin", "none"] do
      refute guarded(:post, @finish, %{"cookie" => "#{@secure_session}=a", "sec-fetch-site" => site}).halted, site
    end

    # Neither header: the command line, the demo's admin script, curl
    refute guarded(:post, @finish, %{"cookie" => "#{@secure_session}=a"}).halted
    # The provider's server and the bridge (a bearer key, no cookie) are no page of another site's
    refute guarded(:post, "/api/login/oidc/backchannel", %{"origin" => "https://auth.example"}).halted
    refute guarded(:post, "/bridge/sessions", %{"origin" => "https://evil.example"}).halted
    # Reading isn't changing: a link from elsewhere opens the app
    refute guarded(:get, "/api/me", %{"sec-fetch-site" => "cross-site"}).halted
  end

  test "a login cookie of before (without the prefix) is no login any more, and the browser forgets it" do
    old = guarded(:get, "/api/me", %{"cookie" => "#{@session}=old"})
    assert CrossSite.session_token(old) == nil
    [cleared] = old |> get_resp_header("set-cookie") |> Enum.filter(&String.starts_with?(&1, "#{@session}="))
    assert cleared =~ "Max-Age=0" and cleared =~ "Path=/" and cleared =~ "Secure", cleared
    # Its login is ended on the server, as a logout does: it no longer waits to run out
    assert_received {:ended, "old"}
    now = guarded(:get, "/api/me", %{"cookie" => "#{@secure_session}=new"})
    assert CrossSite.session_token(now) == "new"
    assert get_resp_header(now, "set-cookie") == []
    refute_received {:ended, _token}
  end

  test "over plain HTTP (a local demo) the login cookie keeps its plain name" do
    demo = guarded(:get, "/api/me", %{"cookie" => "#{@session}=demo"}, false)
    assert CrossSite.session_token(demo) == "demo"
    assert get_resp_header(demo, "set-cookie") == []
    # The current login there: nothing ends
    refute_received {:ended, _token}
  end

  test "what counts as another page" do
    other = fn origin, site, host -> CrossSite.from_another_page?(origin, site, @public, host) end
    host = "randogeddon.eratiem.net"
    refute other.(@public, nil, host)
    refute other.("#{@public}/", nil, host)
    assert other.("https://evil.example", nil, host)
    # Another host under the same domain is the same site, but another page
    assert other.("https://room.randogeddon.eratiem.net", nil, host)
    assert other.("null", nil, host)
    assert other.("not a url", nil, host)
    # The host it was reached at; another port is another origin
    refute other.("http://localhost:8000", nil, "localhost:8000")
    refute other.("http://tracker:8000", nil, "tracker:8000")
    assert other.("http://localhost:9000", nil, "localhost:8000")
    refute other.("http://192.168.1.20:8000", nil, "192.168.1.20:8000")
    assert other.("https://evil.example", nil, nil)
    # No Origin: by Sec-Fetch-Site; neither: not a page
    assert other.(nil, "cross-site", host)
    assert other.(nil, "Same-Site", host)
    refute other.(nil, "same-origin", host)
    refute other.(nil, "none", host)
    refute other.(nil, nil, host)
    assert CrossSite.origin_of("https://RANDOGEDDON.eratiem.net:443/x") == "https://randogeddon.eratiem.net"
    assert CrossSite.origin_of("http://localhost:8000") == "http://localhost:8000"
    assert CrossSite.origin_of("null") == nil
  end
end
