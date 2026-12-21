defmodule Randogeddon.Tracker.Web.RateLimitsTest do
  # Installs.kt's rate limits as Ktor counts them: per name and client address, a fixed count from the first request
  # until its minute is over; the plug's answers (429 with Retry-After, the X-RateLimit headers)
  use ExUnit.Case, async: true

  import Plug.Conn, only: [get_resp_header: 2, put_private: 3, put_req_header: 3]
  import Plug.Test

  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Web.RateLimit
  alias Randogeddon.Tracker.Web.RateLimits
  alias Randogeddon.Tracker.Web.Site

  setup do
    %{limits: start_supervised!({RateLimits, name: nil})}
  end

  test "five logins a minute per address, then until the minute is over", %{limits: limits} do
    for left <- 4..0//-1, do: assert({:ok, 5, ^left, 60_000} = RateLimits.take(limits, :login, "203.0.113.7", 0))
    assert RateLimits.take(limits, :login, "203.0.113.7", 45_000) == {:refused, 15_000}
    # Another address, another limit: their own counts
    assert {:ok, 5, 4, _reset} = RateLimits.take(limits, :login, "198.51.100.1", 45_000)
    assert {:ok, 30, 29, _reset} = RateLimits.take(limits, :sso, "203.0.113.7", 45_000)
    # A new minute starts with the next request after it
    assert RateLimits.take(limits, :login, "203.0.113.7", 60_000) == {:ok, 5, 4, 120_000}
    assert {:ok, 60, 59, _reset} = RateLimits.take(limits, :watch, "203.0.113.7", 0)
  end

  defp limited(limits, address) do
    {:ok, config} = Config.from_env(%{})
    site = %{Site.new(config) | rate_limits: limits}

    :post
    |> conn("/api/login")
    |> put_req_header("x-forwarded-for", address)
    |> put_private(:tracker_site, site)
    |> RateLimit.call(RateLimit.init(:login))
  end

  test "past the limit a request is answered 429 with when to try again", %{limits: limits} do
    for left <- 4..0//-1 do
      conn = limited(limits, "203.0.113.7")
      refute conn.halted
      assert get_resp_header(conn, "x-ratelimit-limit") == ["5"]
      assert get_resp_header(conn, "x-ratelimit-remaining") == [Integer.to_string(left)]
      assert [reset] = get_resp_header(conn, "x-ratelimit-reset")
      assert_in_delta String.to_integer(reset), System.system_time(:second) + 60, 2
    end

    refused = limited(limits, "203.0.113.7")
    assert {refused.status, refused.halted, refused.resp_body} == {429, true, ""}
    assert [wait] = get_resp_header(refused, "retry-after")
    assert String.to_integer(wait) in 58..60
    # Counted by the address behind the proxy (no trusted proxies set: every peer believed); an IPv6 /64 as one
    refute limited(limits, "2001:db8::1").halted
    for n <- 2..5, do: refute(limited(limits, "2001:db8::#{n}").halted)
    assert limited(limits, "2001:db8::ffff").status == 429
  end
end
