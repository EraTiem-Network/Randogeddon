defmodule Randogeddon.Tracker.Web.GamesRoutesTest do
  # The games' pages through the real endpoint, against a real PostgreSQL (without TEST_DATABASE_URL left out), with a
  # made-up gateway: who reads them, the links an Administrator sets, an APWorld's download
  use ExUnit.Case, async: false

  import Plug.Conn, only: [get_resp_header: 2]
  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, request: 2, request: 3, told: 1]

  alias Randogeddon.Core.Database
  alias Randogeddon.Tracker.Test.FakeGateway
  alias Randogeddon.Tracker.Test.SessionCast
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database
  @moduletag :capture_log

  @contract Path.expand("../../../../../../../contract/gateway", __DIR__)
  @guide "/api/games/guide?game=Meadow%20Quest"
  @apworld "/api/games/apworld?game=Meadow%20Quest"
  @links "/api/admin/games/links"
  @wiki %{"title" => "Wiki", "url" => "https://example.org/wiki"}

  setup_all do: SessionHarness.start_database("tracker_games")

  setup do
    Database.transaction(fn -> Database.rows("DELETE FROM game_links") end)
    s = SessionCast.start()
    FakeGateway.answer_with(s.gateway, "GET", "games", sample("game_index.json"))
    FakeGateway.answer_with(s.gateway, "GET", "games/guide", sample("game_guide.json"))
    FakeGateway.answer_with(s.gateway, "GET", "games/apworld", "apworld bytes")
    s
  end

  defp sample(name), do: File.read!(Path.join(@contract, name))

  defp set(s, links, who \\ :ada),
    do: request(:put, @links, as: s[who], json: %{"game" => "Meadow Quest", "links" => links})

  test "everyone logged in reads the games, nobody else", s do
    assert json(request(:get, "/api/games", as: s.olga)) == JSON.decode!(sample("game_index.json"))
    guide = json(request(:get, @guide, as: s.wim))
    assert guide == Map.put(JSON.decode!(sample("game_guide.json")), "links", [])
    for path <- ["/api/games", @guide, @apworld], do: assert(told(request(:get, path)) == {401, "NOT_LOGGED_IN"})
  end

  test "an unknown game, and a gateway that is away, are said", s do
    FakeGateway.answer_with(s.gateway, "GET", "games/guide", 404)
    assert told(request(:get, @guide, as: s.piet)) == {404, "NO_GAME"}
    assert told(request(:get, "/api/games/guide", as: s.piet)) == {404, "NO_GAME"}
    FakeGateway.away(s.gateway)
    assert {status, "GATEWAY_UNREACHABLE"} = told(request(:get, "/api/games", as: s.piet))
    assert status >= 500
  end

  test "an APWorld is a download under its file's name", s do
    file = request(:get, @apworld, as: s.piet)
    assert {file.status, file.resp_body} == {200, "apworld bytes"}
    assert get_resp_header(file, "content-disposition") == ["attachment; filename=meadow.apworld"]
    assert get_resp_header(file, "content-type") == ["application/octet-stream"]
    assert told(request(:get, "/api/games/apworld?game=Celeste", as: s.piet)) == {404, "NO_GAME_APWORLD"}
  end

  test "an Administrator sets a game's links, in their order", s do
    forum = %{"title" => "Forum", "url" => "http://example.org/forum?a=1"}
    assert set(s, [@wiki, forum]).status == 204
    assert json(request(:get, @guide, as: s.piet))["links"] == [@wiki, forum]
    assert set(s, [forum]).status == 204
    assert json(request(:get, @guide, as: s.piet))["links"] == [forum]
    assert set(s, []).status == 204
    assert json(request(:get, @guide, as: s.piet))["links"] == []
    {status, _code} = told(set(s, [@wiki], :mara))
    assert status == 403
  end

  test "only web addresses with a title, and not too many", s do
    for bad <- [
          %{"title" => " ", "url" => "https://example.org"},
          %{"title" => "Run", "url" => "javascript:alert(1)"},
          %{"title" => "No host", "url" => "https://"},
          %{"title" => "Path", "url" => "/wiki"},
          %{"title" => String.duplicate("x", 81), "url" => "https://example.org"}
        ] do
      assert {bad, told(set(s, [@wiki, bad]))} == {bad, {400, "GAME_LINKS"}}
    end

    assert told(set(s, List.duplicate(@wiki, 13))) == {400, "GAME_LINKS"}
    assert set(s, [%{"title" => "No url"}]).status == 400
    assert json(request(:get, @guide, as: s.piet))["links"] == []
  end
end
