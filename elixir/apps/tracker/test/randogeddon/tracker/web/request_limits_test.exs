defmodule Randogeddon.Tracker.Web.RequestLimitsTest do
  # The request limits (the security headers: SecurityHeadersTest): a request larger than its path may
  # be is refused before it is read, a body without a length doesn't get around it, the paths' limits
  use ExUnit.Case, async: true

  import Plug.Conn, only: [put_req_header: 3]
  import Plug.Test

  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Tracker.Web.RequestLimits

  # As a client sends it: with its length
  defp post(path, size) do
    :post
    |> conn(path, String.duplicate("x", size))
    |> put_req_header("content-length", Integer.to_string(size))
    |> RequestLimits.call([])
  end

  test "a request larger than its path may be is refused before it is read" do
    refute post("/api/login", 1000).halted
    large = post("/api/login", 300 * 1024)
    assert {large.status, large.halted} == {413, true}
    assert {:ok, %ApiError{code: "REQUEST_TOO_LARGE", message: message}} = ApiError.from_json(large.resp_body)
    assert message =~ "256 KB"
    # The YAMLs of a new session may be larger, up to their own limit
    refute post("/api/sessions", 300 * 1024).halted
    assert post("/api/sessions", 9 * 1024 * 1024).status == 413
  end

  test "a body without a length doesn't get around the limit" do
    limit = 1000
    refute RequestLimits.too_large?("POST", limit, "1000", nil)
    assert RequestLimits.too_large?("POST", limit, "1001", nil)
    # Sent in chunks, or with a length that isn't one
    assert RequestLimits.too_large?("POST", limit, nil, "chunked")
    assert RequestLimits.too_large?("PUT", limit, "lots", nil)
    # No body at all (a plain POST), and requests that bring none
    refute RequestLimits.too_large?("POST", limit, nil, nil)
    refute RequestLimits.too_large?("GET", limit, "5000", nil)
  end

  test "paths have their limits" do
    assert RequestLimits.body_limit("/api/login") == 256 * 1024
    assert RequestLimits.body_limit("/api/account/avatar") == 3 * 1024 * 1024
    assert RequestLimits.body_limit("/api/admin/gameicons") == 6 * 1024 * 1024
    assert RequestLimits.body_limit("/api/admin/gameicons/remove") == 256 * 1024
    assert RequestLimits.body_limit("/api/sessions/brave-otter/manage/command") == 256 * 1024
    assert RequestLimits.body_limit("/api/sessions") == 8 * 1024 * 1024
    assert RequestLimits.body_limit("/api/sessions/") == 8 * 1024 * 1024
    assert RequestLimits.body_limit("/api/sessions/new/inspect") == 8 * 1024 * 1024
    assert RequestLimits.body_limit("/api/admin/apworlds") == 96 * 1024 * 1024
    assert RequestLimits.body_limit("/api/admin/trackerpacks") == 136 * 1024 * 1024
    # Not its siblings
    assert RequestLimits.body_limit("/api/admin/apworlds/remove") == 256 * 1024
    assert RequestLimits.body_limit("/api/admin/trackerpacks/meadow_pack-1.2.0") == 256 * 1024
    assert RequestLimits.size(256 * 1024) == "256 KB"
    assert RequestLimits.size(8 * 1024 * 1024) == "8 MB"
  end
end
