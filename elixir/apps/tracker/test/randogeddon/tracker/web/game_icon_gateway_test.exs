defmodule Randogeddon.Tracker.Web.GameIconGatewayTest do
  # The admin panel's game icons with the real client to a fake gateway, against a real PostgreSQL (without
  # TEST_DATABASE_URL left out; GameIconGatewayTest.kt): one without the routes (older than the tracker), one that
  # can't be reached, one whose icons fail. Each is a clear answer the panel shows, never a bare 500
  use ExUnit.Case, async: false

  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, request: 3, told: 1]

  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Test.FakeGateway
  alias Randogeddon.Tracker.Test.SessionCast
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database
  @moduletag :tmp_dir
  @moduletag :capture_log

  @panel "/api/admin/gameicons"

  setup_all do: SessionHarness.start_database("tracker_icon_gateway")
  setup %{tmp_dir: root}, do: SessionCast.start(root)

  defp list(s) do
    answer = request(:get, @panel, as: s.ada)
    assert answer.status == 200
    json(answer)
  end

  defp upload(s), do: request(:post, @panel, as: s.ada, json: %{"game" => "Celeste", "base64" => "AAAA"})
  defp remove(s), do: request(:post, "#{@panel}/remove", as: s.ada, json: %{"game" => "Celeste"})

  test "a gateway without the game icons' routes is named older than the tracker, with both versions", s do
    list = list(s)
    assert {list["icons"], list["missing"]} == {[], ["Celeste", "Hollow Knight"]}
    assert list["problem"] =~ "0.26.20"
    assert list["problem"] =~ Randogeddon.Tracker.version()
    assert list["problem"] =~ "older than the tracker"

    for refused <- [upload(s), remove(s)] do
      assert told(refused) == {502, "GATEWAY_TOO_OLD"}
      assert json(refused)["args"] == %{"gateway" => "0.26.20", "tracker" => Randogeddon.Tracker.version()}
    end
  end

  test "a gateway that can't be reached says so", s do
    :ok = FakeGateway.away(s.gateway)
    list = list(s)
    assert list["icons"] == []
    assert list["problem"] =~ "The gateway can't be reached"
    for refused <- [upload(s), remove(s)], do: assert(told(refused) == {502, "GATEWAY_UNREACHABLE"})
  end

  test "a gateway whose icons fail passes its reason on", s do
    why = "The gateway's game icons failed: java.nio.file.AccessDeniedException: /data/gameicons"
    failed = {500, ApiError.to_json(%ApiError{message: why})}
    :ok = FakeGateway.answer_with(s.gateway, "GET", "gameicons", failed)
    :ok = FakeGateway.answer_with(s.gateway, "POST", "gameicons", failed)
    assert list(s)["problem"] =~ "AccessDeniedException"
    refused = upload(s)
    assert told(refused) == {502, "GATEWAY_ANSWERED"}
    assert json(refused)["detail"] =~ "AccessDeniedException"
  end

  test "the version the gateway reports is read by the client", s do
    assert GameServerClient.gateway_version(s.client) == "0.26.20"
  end
end
