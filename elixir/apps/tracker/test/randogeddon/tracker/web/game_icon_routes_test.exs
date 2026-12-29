defmodule Randogeddon.Tracker.Web.GameIconRoutesTest do
  # The games' icons through the real endpoint, against a real PostgreSQL (without TEST_DATABASE_URL left out): the
  # Administrators' upload, replacement and removal, and serving them
  use ExUnit.Case, async: false

  import Plug.Conn, only: [get_resp_header: 2]
  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, request: 2, request: 3, told: 1]

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Models.GameIcon
  alias Randogeddon.Core.TestImages
  alias Randogeddon.Tracker.Test.SessionCast
  alias Randogeddon.Tracker.Test.SessionHarness
  alias Randogeddon.Tracker.Web.GameIconRoutes

  @moduletag :database
  @moduletag :tmp_dir
  @moduletag :capture_log

  @panel "/api/admin/gameicons"
  @no_icon {404, "NO_GAME_ICON"}

  setup_all do: SessionHarness.start_database("tracker_icons")

  setup %{tmp_dir: root} do
    Database.transaction(fn -> Database.rows("DELETE FROM game_icons") end)
    SessionCast.start(root)
  end

  defp upload(s, bytes, options \\ []) do
    json = %{"game" => "Celeste", "base64" => Base.encode64(bytes)}
    request(:post, @panel, [as: s.ada, json: json] ++ options)
  end

  defp refs(s), do: json(request(:get, "/api/gameicons", as: s.piet))
  defp list(s), do: json(request(:get, @panel, as: s.ada))

  test "an Administrator uploads an icon, everyone logged in gets it, with its ETag", s do
    # The games of the sessions without one
    assert list(s) == %{"icons" => [], "missing" => ["Celeste", "Hollow Knight"]}
    assert refs(s) == []
    png = TestImages.png(32, 32)
    uploaded = upload(s, png)
    assert %{"icons" => [%{"game" => "Celeste", "type" => "image/png", "hash" => hash}] = icons} = json(uploaded)
    assert {uploaded.status, Map.has_key?(json(uploaded), "error")} == {200, false}
    assert list(s) == %{"icons" => icons, "missing" => ["Hollow Knight"]}

    assert refs(s) == [%{"game" => "Celeste", "image" => "api/gameicons/#{hash}"}]
    picture = request(:get, "/api/gameicons/#{hash}", as: s.olga)
    assert {picture.status, picture.resp_body} == {200, png}
    assert get_resp_header(picture, "content-type") == ["image/png"]
    assert get_resp_header(picture, "etag") == [~s("#{hash}")]
    assert get_resp_header(picture, "cache-control") == ["private, no-cache"]
    assert get_resp_header(picture, "x-content-type-options") == ["nosniff"]
    again = request(:get, "/api/gameicons/#{hash}", as: s.olga, headers: [{"if-none-match", ~s("#{hash}")}])
    assert {again.status, again.resp_body} == {304, ""}
    # Without a login, nothing
    assert told(request(:get, "/api/gameicons/#{hash}")) == {401, "NOT_LOGGED_IN"}
    assert told(request(:get, "/api/gameicons")) == {401, "NOT_LOGGED_IN"}
  end

  test "a refused upload says why, and changes nothing", s do
    assert json(upload(s, "<svg/>")) == %{"icons" => [], "error" => "It is no PNG, JPEG, GIF or WebP image"}
    # Too large (a body far larger isn't even read, by its length: Randogeddon.Tracker.Web.RequestLimits)
    assert told(upload(s, :binary.copy(<<0>>, GameIcon.max_bytes() + 3))) == {413, "GAME_ICON_TOO_LARGE"}
    assert told(upload(s, "x", headers: [{"content-length", "7000000"}])) == {413, "REQUEST_TOO_LARGE"}
    # A body that is no upload
    assert told(request(:post, @panel, as: s.ada, json: %{"game" => "Celeste"})) == {400, "NOT_POSSIBLE"}
    assert refs(s) == []
  end

  test "a replaced icon isn't served any more, a removed one's game is missing one again", s do
    %{"icons" => [%{"hash" => old}]} = json(upload(s, TestImages.png(32, 32)))
    %{"icons" => [%{"hash" => new}]} = json(upload(s, TestImages.gif(32, 32)))
    assert told(request(:get, "/api/gameicons/#{old}", as: s.piet)) == @no_icon
    assert request(:get, "/api/gameicons/#{new}", as: s.piet).status == 200

    removed = request(:post, "#{@panel}/remove", as: s.ada, json: %{"game" => "Celeste"})
    assert {removed.status, json(removed)} == {200, %{"icons" => []}}
    assert told(request(:get, "/api/gameicons/#{new}", as: s.piet)) == @no_icon
    assert list(s)["missing"] == ["Celeste", "Hollow Knight"]
    assert told(request(:post, "#{@panel}/remove", as: s.ada, json: %{"game" => "Celeste"})) == @no_icon
  end

  test "only Administrators manage icons", s do
    no = List.duplicate({403, "ONLY_ADMINISTRATORS"}, 6) ++ [{401, "NOT_LOGGED_IN"}]
    upload = [json: %{"game" => "Celeste", "base64" => Base.encode64(TestImages.png(32, 32))}]
    assert SessionCast.each(s, :get, @panel) == [{200, nil} | no]
    assert SessionCast.each(s, :post, @panel, upload) == [{200, nil} | no]
    assert SessionCast.each(s, :post, "#{@panel}/remove", json: %{"game" => "Celeste"}) == [{200, nil} | no]
  end

  test "a path that is no hash serves nothing", s do
    for path <- ["..%2Fsecret.txt", "0123456789abcdef.png", "index.json", "0123456789ABCDEF", "0123"] do
      assert told(request(:get, "/api/gameicons/#{path}", as: s.piet)) == @no_icon, path
    end
  end

  test "a failure is a clear refusal, not a bare 500", s do
    Database.transaction(fn -> Database.rows("ALTER TABLE game_icons RENAME TO game_icons_away") end)

    try do
      failed = upload(s, TestImages.png(32, 32))
      assert told(failed) == {500, "GAME_ICONS_FAILED"}
      assert json(failed)["detail"] =~ "game_icons"
    after
      Database.transaction(fn -> Database.rows("ALTER TABLE game_icons_away RENAME TO game_icons") end)
    end
  end

  test "the games without an icon are none of the lock games, Archipelago or a nameless one, sorted by name" do
    games = ["Hollow Knight", "celeste", "", "Archipelago", "Lockageddon", "World Locks", "Celeste 64", "APQuest"]
    hash = "0123456789abcdef"
    icon = %GameIcon{game: "APQuest", file: "x", type: "image/png", width: 16, height: 16, size: 1, hash: hash}
    assert GameIconRoutes.missing(games, [icon]) == ["celeste", "Celeste 64", "Hollow Knight"]
    assert GameIconRoutes.refs([icon]) == [%{"game" => "APQuest", "image" => "api/gameicons/#{hash}"}]
  end
end
