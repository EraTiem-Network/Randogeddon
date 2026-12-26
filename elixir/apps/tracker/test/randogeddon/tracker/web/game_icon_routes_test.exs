defmodule Randogeddon.Tracker.Web.GameIconRoutesTest do
  # The games' icons through the real endpoint, against a real PostgreSQL (without TEST_DATABASE_URL left out): the
  # Administrators' upload, replacement and removal (to a fake gateway, whose files are written here as it keeps them),
  # and serving them (GameIconRoutesTest.kt). A gateway without the routes, or one that fails:
  # Randogeddon.Tracker.Web.GameIconGatewayTest
  use ExUnit.Case, async: false

  import Plug.Conn, only: [get_resp_header: 2]
  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, request: 2, request: 3, told: 1]

  alias Randogeddon.Core.Models.GameIcon
  alias Randogeddon.Core.Models.GameIconIndex
  alias Randogeddon.Core.Models.GameIconRemoval
  alias Randogeddon.Core.Models.GameIconResult
  alias Randogeddon.Core.Models.GameIconUpload
  alias Randogeddon.Tracker.Test.FakeGateway
  alias Randogeddon.Tracker.Test.SessionCast
  alias Randogeddon.Tracker.Test.SessionHarness
  alias Randogeddon.Tracker.Web.GameIconRoutes

  @moduletag :database
  @moduletag :tmp_dir
  @moduletag :capture_log

  @panel "/api/admin/gameicons"
  @png <<0x89, 0x50, 0x4E, 0x47, 1, 2, 3>>
  @no_icon {404, "NO_GAME_ICON"}

  setup_all do: SessionHarness.start_database("tracker_icons")

  # The gateway answers, with no icon yet; there is no gameicons folder
  setup %{tmp_dir: root} do
    s = SessionCast.start(root)
    s = Map.put(s, :icons, Path.join(s.config.data_dir, "gameicons"))
    :ok = FakeGateway.answer_with(s.gateway, "GET", "gameicons", GameIconIndex.to_json(%GameIconIndex{}))
    s
  end

  # The gateway keeps `pictures` (by game) from now on: each by its hash, the index naming them, written as the `n`th
  # version of it (its time differs)
  defp keeps(s, pictures, n) do
    icons = for {game, bytes} <- pictures, do: icon(game, bytes)
    File.mkdir_p!(s.icons)
    for {_game, bytes} = kept <- pictures, do: File.write!(Path.join(s.icons, file(kept)), bytes)
    :ok = index(s, icons, n)
    :ok = FakeGateway.answer_with(s.gateway, "GET", "gameicons", GameIconIndex.to_json(%GameIconIndex{icons: icons}))
    icons
  end

  defp index(s, icons, n) do
    path = Path.join(s.icons, "index.json")
    File.write!(path, GameIconIndex.to_json(%GameIconIndex{icons: icons}))
    File.touch!(path, 1_766_217_600 + n)
  end

  defp icon(game, bytes) do
    file = file({game, bytes})
    hash = Path.rootname(file)
    %GameIcon{game: game, file: file, type: "image/png", width: 16, height: 16, size: byte_size(bytes), hash: hash}
  end

  defp file({_game, bytes}),
    do: (:sha256 |> :crypto.hash(bytes) |> Base.encode16(case: :lower) |> String.slice(0, 32)) <> ".png"

  defp upload(s, bytes) do
    request(:post, @panel, as: s.ada, json: %{"game" => "Celeste", "base64" => Base.encode64(bytes)})
  end

  # What the gateway answers an upload or a removal with
  defp answers(s, path, answer), do: FakeGateway.answer_with(s.gateway, "POST", path, answer)

  defp refs(s), do: json(request(:get, "/api/gameicons", as: s.piet))
  defp list(s), do: json(request(:get, @panel, as: s.ada))

  test "an Administrator uploads an icon, everyone logged in gets it, with its ETag", s do
    # The games of the sessions without one
    assert list(s) == %{"icons" => [], "missing" => ["Celeste", "Hollow Knight"]}
    assert refs(s) == []
    icons = keeps(s, [{"Celeste", @png}], 1)
    :ok = answers(s, "gameicons", GameIconResult.to_json(%GameIconResult{icons: icons}))
    uploaded = upload(s, @png)
    assert {uploaded.status, json(uploaded)} == {200, %{"icons" => Enum.map(icons, &GameIcon.to_map/1)}}
    # The gateway got it as it was sent
    sent = %GameIconUpload{game: "Celeste", base64: Base.encode64(@png)}
    assert [body] = for({"POST", "/internal/gameicons", body} <- FakeGateway.calls(s.gateway), do: body)
    assert GameIconUpload.from_json(body) == {:ok, sent}
    assert list(s)["missing"] == ["Hollow Knight"]

    [%{hash: hash}] = icons
    assert refs(s) == [%{"game" => "Celeste", "image" => "api/gameicons/#{hash}"}]
    picture = request(:get, "/api/gameicons/#{hash}", as: s.olga)
    assert {picture.status, picture.resp_body} == {200, @png}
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
    why = "It is no PNG, JPEG, GIF or WebP image"
    :ok = answers(s, "gameicons", GameIconResult.to_json(%GameIconResult{error: why}))
    assert json(upload(s, "<svg/>")) == %{"icons" => [], "error" => why}
    assert refs(s) == []
    # The gateway refuses it outright: passed on with its words
    :ok = answers(s, "gameicons", {400, ~s|{"message":"No game named"}|})
    refused = upload(s, @png)
    assert {told(refused), json(refused)["detail"]} == {{400, "GATEWAY_REFUSED"}, "No game named"}
    before = FakeGateway.asked(s.gateway, "POST", "/internal/gameicons")
    # Too large for the tracker already: the gateway isn't asked (a body far larger isn't even read, by its length:
    # Randogeddon.Tracker.Web.RequestLimits)
    assert told(upload(s, :binary.copy(<<0>>, GameIcon.max_bytes() + 3))) == {413, "GAME_ICON_TOO_LARGE"}
    json = %{"game" => "Celeste", "base64" => "AAAA"}
    named = request(:post, @panel, as: s.ada, json: json, headers: [{"content-length", "7000000"}])
    assert told(named) == {413, "REQUEST_TOO_LARGE"}
    # A body that is no upload
    assert told(request(:post, @panel, as: s.ada, json: %{"game" => "Celeste"})) == {400, "NOT_POSSIBLE"}
    assert FakeGateway.asked(s.gateway, "POST", "/internal/gameicons") == before
  end

  test "a new icon replaces the old one, which isn't served any more", s do
    [%{hash: old}] = keeps(s, [{"Celeste", @png}], 1)
    assert request(:get, "/api/gameicons/#{old}", as: s.piet).status == 200
    [%{hash: new}] = keeps(s, [{"Celeste", @png <> <<9, 9>>}], 2)
    assert refs(s) == [%{"game" => "Celeste", "image" => "api/gameicons/#{new}"}]
    assert told(request(:get, "/api/gameicons/#{old}", as: s.piet)) == @no_icon
    assert request(:get, "/api/gameicons/#{new}", as: s.piet).resp_body == @png <> <<9, 9>>
  end

  test "a removed icon is gone, and its game is missing one again", s do
    [%{hash: hash}] = keeps(s, [{"Celeste", @png}], 1)
    assert list(s)["missing"] == ["Hollow Knight"]
    assert request(:get, "/api/gameicons/#{hash}", as: s.piet).status == 200
    [] = keeps(s, [], 2)
    :ok = answers(s, "gameicons/remove", GameIconIndex.to_json(%GameIconIndex{}))
    removed = request(:post, "#{@panel}/remove", as: s.ada, json: %{"game" => "Celeste"})
    assert {removed.status, json(removed)} == {200, %{"icons" => []}}
    assert [body] = for({"POST", "/internal/gameicons/remove", body} <- FakeGateway.calls(s.gateway), do: body)
    assert GameIconRemoval.from_json(body) == {:ok, %GameIconRemoval{game: "Celeste"}}
    assert refs(s) == []
    # Its picture is still in the folder, but no icon's any more
    assert told(request(:get, "/api/gameicons/#{hash}", as: s.piet)) == @no_icon
    assert list(s)["missing"] == ["Celeste", "Hollow Knight"]
  end

  test "only Administrators manage icons", s do
    no = List.duplicate({403, "ONLY_ADMINISTRATORS"}, 6) ++ [{401, "NOT_LOGGED_IN"}]
    :ok = answers(s, "gameicons", GameIconResult.to_json(%GameIconResult{}))
    :ok = answers(s, "gameicons/remove", GameIconIndex.to_json(%GameIconIndex{}))
    upload = [json: %{"game" => "Celeste", "base64" => Base.encode64(@png)}]
    assert SessionCast.each(s, :get, @panel) == [{200, nil} | no]
    assert SessionCast.each(s, :post, @panel, upload) == [{200, nil} | no]
    assert SessionCast.each(s, :post, "#{@panel}/remove", json: %{"game" => "Celeste"}) == [{200, nil} | no]
    # Only Ada's reached the gateway
    changes = for {"POST", "/internal/gameicons" <> path, _body} <- FakeGateway.calls(s.gateway), do: path
    assert changes == ["", "/remove"]
  end

  test "a path that is no hash, or an index naming a file elsewhere, serves nothing", s do
    File.mkdir_p!(s.icons)
    File.write!(Path.join(s.config.data_dir, "secret.txt"), "not for the web")
    File.write!(Path.join(s.icons, "0123456789abcdef.png"), @png)
    files = ["../secret.txt", "0123456789abcdef.txt", "0123456789abcdef.png/../../secret.txt"]
    evil = for {file, n} <- Enum.with_index(files), do: kept("Evil #{n}", file, "image/png", "0123456789abcde#{n}")
    # A file that isn't there, and one that would be served as a page
    gone = kept("Gone", "00112233445566778899aabbccddeeff.png", "image/png", "00112233445566778899aabbccddeeff")
    html = kept("Html", "0123456789abcdef.png", "text/html", "fedcba9876543210")
    good = kept("Good", "0123456789abcdef.png", "image/png", "0123456789abcdef")
    :ok = index(s, [good, gone, html | evil], 1)
    assert request(:get, "/api/gameicons/0123456789abcdef", as: s.piet).resp_body == @png

    for icon <- [gone, html | evil] do
      assert told(request(:get, "/api/gameicons/#{icon.hash}", as: s.piet)) == @no_icon, icon.game
    end

    for path <- ["..%2Fsecret.txt", "0123456789abcdef.png", "index.json", "0123456789ABCDEF", "0123"] do
      assert told(request(:get, "/api/gameicons/#{path}", as: s.piet)) == @no_icon, path
    end
  end

  defp kept(game, file, type, hash),
    do: %GameIcon{game: game, file: file, type: type, width: 16, height: 16, size: 1, hash: hash}

  test "without the gateway, the list is the tracker's own read of the files, with the problem", s do
    [icon] = keeps(s, [{"Celeste", @png}], 1)
    :ok = FakeGateway.away(s.gateway)
    list = list(s)
    assert list["icons"] == [GameIcon.to_map(icon)]
    assert list["missing"] == ["Hollow Knight"]
    assert list["problem"] =~ "The gateway can't be reached"
  end

  test "an index that doesn't read is no icons, not a failure", s do
    File.mkdir_p!(s.icons)
    File.write!(Path.join(s.icons, "index.json"), "{ not json")
    File.write!(Path.join(s.icons, "stray.txt"), "left here")
    assert refs(s) == []
    assert told(request(:get, "/api/gameicons/0123456789abcdef", as: s.piet)) == @no_icon
  end

  test "a failure past the gateway is a clear refusal, not a bare 500", s do
    # An answer that can't be written fails in the tracker's own question, as a bug of its client would
    unwritable = %{"icons" => self()}
    :ok = FakeGateway.answer_with(s.gateway, "GET", "gameicons", unwritable)
    :ok = answers(s, "gameicons", unwritable)
    problem = list(s)["problem"]
    assert problem =~ "The game icons failed"
    assert problem =~ "Protocol.UndefinedError"
    failed = upload(s, @png)
    assert told(failed) == {500, "GAME_ICONS_FAILED"}
    assert json(failed)["detail"] =~ "Protocol.UndefinedError"
  end

  test "the games without an icon are none of the lock games, Archipelago or a nameless one, sorted by name" do
    games = ["Hollow Knight", "celeste", "", "Archipelago", "Lockageddon", "World Locks", "Celeste 64", "APQuest"]
    icons = [kept("APQuest", "0123456789abcdef.png", "image/png", "0123456789abcdef")]
    assert GameIconRoutes.missing(games, icons) == ["celeste", "Celeste 64", "Hollow Knight"]
    assert GameIconRoutes.refs(icons) == [%{"game" => "APQuest", "image" => "api/gameicons/0123456789abcdef"}]
  end
end
