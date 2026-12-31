defmodule Randogeddon.Tracker.Web.ReplayRoutesTest do
  # A finished session's replay through the real endpoint, against a real PostgreSQL (without TEST_DATABASE_URL left
  # out) and a fake gateway: who may, by the share link too, from when, from its lines or its events alone
  use ExUnit.Case, async: false

  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, request: 2, request: 3]

  alias Randogeddon.Core.Stores.FeedLines
  alias Randogeddon.Core.Stores.SessionEvents
  alias Randogeddon.Tracker.Sessions.Ranges
  alias Randogeddon.Tracker.Test.SessionCast
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database

  setup_all do: SessionHarness.start_database("tracker_replay_routes")

  setup do: SessionCast.start()

  defp line(id, name) do
    fields = %{"sender" => 1, "receiver" => 2, "flags" => 1, "itemName" => name}
    Ranges.line(Map.merge(%{"id" => id, "ts" => id * 1000, "type" => "item"}, fields))
  end

  defp sent(type, flags) do
    item = %{"item" => 5, "location" => 6, "player" => 1, "flags" => flags}
    JSON.encode!(%{"cmd" => "PrintJSON", "type" => type, "receiving" => 2, "item" => item, "data" => []})
  end

  test "its members may, once it is finished; the share link too", s do
    before = SessionCast.each(s, :get, "#{s.path}/replay")
    assert Enum.map(before, &elem(&1, 0)) == [404, 404, 404, 404, 404, 404, 403, 401]
    assert {404, "NOT_FINISHED"} = hd(before)
    watched = SessionCast.share(s)
    assert request(:get, "#{watched}/replay").status == 404

    :ok = SessionCast.finish(s)
    after_it = SessionCast.each(s, :get, "#{s.path}/replay")
    assert Enum.map(after_it, &elem(&1, 0)) == [200, 200, 200, 200, 200, 200, 403, 401]
    assert json(request(:get, "#{watched}/replay")) == json(request(:get, "#{s.path}/replay", as: s.piet))
    assert request(:get, "/api/watch/#{String.duplicate("x", 32)}/replay").status == 404
  end

  test "it is made of the feed's lines, all of them, also those numbered below 1", s do
    :ok = FeedLines.add(s.id, Enum.map(-2100..2100, &line(&1, "Item #{rem(&1, 3)}")))
    :ok = SessionCast.finish(s)
    replay = json(request(:get, "#{s.path}/replay", as: s.wim))
    assert length(replay["at"]) == 4201
    assert {replay["from"], Enum.sum(replay["at"])} == {-2_100_000, 4200}
    assert length(replay["items"]) == 5
  end

  test "a session whose lines weren't kept: of its events, without names", s do
    :ok = SessionEvents.append(s.id, 1000, :start)
    :ok = SessionEvents.append(s.id, 2000, :packet, sent("ItemSend", 1))
    :ok = SessionEvents.append(s.id, 3000, :packet, sent("ItemCheat", 0))
    :ok = SessionEvents.append(s.id, 4000, :packet, ~s({"cmd":"PrintJSON","type":"Chat","slot":1,"message":"hi"}))
    :ok = SessionEvents.append(s.id, 5000, :packet, ~s({"cmd":"PrintJSON","type":"Goal","slot":1,"team":0}))
    :ok = SessionCast.finish(s)
    replay = json(request(:get, "#{s.path}/replay", as: s.piet))
    assert {replay["from"], replay["at"], replay["items"]} == {2000, [0, 1, 2], []}
    assert {replay["kind"], replay["item"]} == {[1, 0, 4], [0, 0, 0]}
    assert Enum.at(replay["by"], 1) == 0
  end
end
