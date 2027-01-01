defmodule Randogeddon.Tracker.Web.PackRoutesTest do
  # A slot's map from its game's tracker pack and the pack's own logic, through the real endpoint, against a real
  # PostgreSQL (without TEST_DATABASE_URL left out) and a fake gateway: made-up packs written as the gateway writes
  # them. How long an answer of the gateway is kept is Randogeddon.Tracker.Sessions.PackLogicsTest's (its clock)
  use ExUnit.Case, async: false

  import Plug.Conn, only: [get_resp_header: 2]
  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, request: 2, request: 3, told: 1]

  alias Randogeddon.Core.Models.PackItems
  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Core.Models.PreparedPack
  alias Randogeddon.Core.Stores.PreparedPacks
  alias Randogeddon.Tracker.Sessions.LiveRounds
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.PackLogics
  alias Randogeddon.Tracker.Sessions.PackViews
  alias Randogeddon.Tracker.Sessions.SharedFiles
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.StateFixtures
  alias Randogeddon.Tracker.Test.FakeGateway
  alias Randogeddon.Tracker.Test.PlayedSession
  alias Randogeddon.Tracker.Test.SessionCast
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database

  @meadow "meadow_pack-1.2.0"
  @image <<0x89, 0x50, 0x4E, 0x47, 1, 2, 3>>
  @sheet <<0x89, 0x50, 0x4E, 0x47, 9, 8, 7>>
  @no_pack {404, "NO_TRACKER_PACK"}
  @no_slot {404, nil}
  @no_number {400, nil}

  setup_all do: SessionHarness.start_database("tracker_packs")

  # Piet-HK's game (slot 1) has a pack in use, Couch's (2, still locked) one that isn't
  setup do
    s = SessionCast.start()
    :ok = PlayedSession.play(s.id)
    for {id, _hash} <- PreparedPacks.heads(), do: :ok = PreparedPacks.delete(id)
    :ok = write(meadow())
    :ok = write(%{meadow() | id: "lantern-1", game: "Celeste", in_use: false})
    s
  end

  @images %{"maps/0-0123456789abcdef.png" => @image, "items/0-fedcba9876543210.png" => @sheet}

  # As the gateway gives it to the tracker
  defp write(pack, images \\ @images) do
    images = Map.new(images, fn {name, bytes} -> {name, fn acc, fun -> {:ok, fun.(bytes, acc)} end} end)
    PreparedPacks.put(pack.id, PreparedPack.to_json(pack), images)
  end

  defp meadow do
    overworld = %{map("Overworld", 20) | border: 2, image: "maps/0-0123456789abcdef.png", type: "image/png"}
    well = place("Old Well", "Overworld", {10, 20, 20}, ["Crossroads"])
    oak = place("Oak", "Overworld", {30, 40, 12}, ["Lake", "Fish"])
    mill = place("Mill", "Overworld", {50, 60, 20}, ["Flour"])
    overworld = %{overworld | hash: "0123456789abcdef", width: 64, height: 48, places: [well, oak, mill]}
    cave = %{map("Cave", 16) | places: [place("Pool", "Cave", {1, 2, 16}, ["Fish"])]}

    %PreparedPack{
      id: @meadow,
      name: "Meadow Map Pack",
      game_name: "Meadow Quest",
      uid: "meadow_pack",
      version: "1.2.0",
      game: "Hollow Knight",
      in_use: true,
      maps: [overworld, cave],
      tabs: [%{title: "Below", maps: ["Cave"]}],
      check_sections: %{"Crossroads" => "@Old Well/Bucket", "Lake" => "@Oak/Chest"},
      items: layouts()
    }
  end

  defp map(name, size),
    do: %{name: name, image: nil, type: nil, hash: nil, width: nil, height: nil, size: size, border: 0, places: []}

  defp place(name, area, {x, y, size}, checks),
    do: %{name: name, area: area, x: x, y: y, size: size, checks: checks}

  # One grid of two items, their images on one sheet; then names that lead elsewhere (none the gateway writes), and one
  # whose file isn't there
  defp layouts do
    lamp = %{sheet: 0, x: 0, y: 0, width: 32, height: 32, full_width: 32, full_height: 32}

    %PackItems{
      compact: PackItems.new_node(:grid, rows: [[0, -1, 1]]),
      items: [
        PackItems.new_item("lamp", name: "Lamp", type: "toggle"),
        PackItems.new_item("rope", name: "Rope", type: "consumable", max: 3)
      ],
      sheets: [
        sheet("items/0-fedcba9876543210.png", "image/png", "fedcba9876543210"),
        sheet("items/../pack.json", "application/json", "x"),
        sheet("../../secret.txt", "text/plain", "y"),
        sheet("items/0-0000000000000000.png", "image/png", "z")
      ],
      sprites: %{"images/lamp.png" => lamp, "images/rope.png" => %{lamp | x: 32, full_width: 64, full_height: 64}}
    }
  end

  defp sheet(file, type, hash), do: %{file: file, type: type, hash: hash, width: 64, height: 32}

  # What PopTracker reports now
  defp running do
    sections = %{
      "@Old Well/Bucket" => %{level: 6, available: 1, visible: true},
      "@Oak/Chest" => %{level: 5, available: 1, visible: false}
    }

    now = StateFixtures.items_report(@meadow, 76, ["lamp", "rope"])
    %{now | sections: sections, tabs: ["Below"], reported_at: 77}
  end

  defp pop_tracker(s), do: "sessions/#{s.id}/poptracker/1"

  defp reports(s, report),
    do: FakeGateway.answer_with(s.gateway, "GET", pop_tracker(s), PopTrackerReport.to_json(report))

  # How often the gateway was asked for Piet-HK's PopTracker, and for any
  defp asked(s, query \\ ""), do: FakeGateway.asked(s.gateway, "GET", "/internal/#{pop_tracker(s)}#{query}")
  defp asked_any(s), do: Enum.count(FakeGateway.calls(s.gateway), fn {_method, path, _body} -> path =~ "poptracker" end)

  # Piet's request for something of a slot
  defp get(s, rest, headers \\ []), do: request(:get, "#{s.path}/player/#{rest}", as: s.piet, headers: headers)

  defp items(codes), do: PopTrackerReport.fields(StateFixtures.items_report(@meadow, 0, codes))["items"]
  defp alone(status), do: %{"status" => status, "levels" => %{}, "hidden" => []}

  # ----------------------------------------------------------------------------------------------------- the map

  test "a slot's map has only its own checks, and the rest of them as not on it" do
    names = ["Lake", "Gone", "Crossroads", "Attic"]
    map = PackViews.slot_pack_map(meadow(), names, &"sheet/#{&1}", &"image/#{&1}")
    assert {map["pack"], map["version"], map["unplaced"]} == {"Meadow Map Pack", "1.2.0", ["Attic", "Gone"]}
    well = %{"name" => "Old Well", "area" => "Overworld", "x" => 10, "y" => 20, "size" => 20}
    oak = %{"name" => "Oak", "area" => "Overworld", "x" => 30, "y" => 40, "size" => 12}

    assert map["maps"] == [
             %{
               "name" => "Overworld",
               "image" => "image/0",
               "width" => 64,
               "height" => 48,
               "size" => 20,
               "border" => 2,
               "places" => [Map.put(well, "checks", ["Crossroads"]), Map.put(oak, "checks", ["Lake"])]
             },
             # No image: no size either; its only place has no check of the slot's
             %{"name" => "Cave", "size" => 16, "border" => 0, "places" => []}
           ]

    # The item layouts as the pack's file has them, each sheet where it is
    assert map["items"] == PackItems.to_map(with_sheets("sheet"))
    # A pack without item layouts: none
    refute is_map_key(PackViews.slot_pack_map(%{meadow() | items: nil}, names, &"s/#{&1}", &"i/#{&1}"), "items")
  end

  defp with_sheets(folder) do
    items = layouts()
    sheets = for {sheet, index} <- Enum.with_index(items.sheets), do: %{sheet | file: "#{folder}/#{index}"}
    %{items | sheets: sheets}
  end

  test "a finished slot's locations are the ones left and the ones whose items went out" do
    sent = for name <- ["Bucket", "Attic"], do: %{"item" => "Lamp", "to" => "Couch", "location" => name, "flags" => 0}
    detail = %{"slot" => 1, "game" => "Meadow Quest", "missing" => ["Chest"], "sentItems" => sent}
    assert PackViews.locations_of_detail(detail) == %{game: "Meadow Quest", names: ["Chest", "Bucket", "Attic"]}
  end

  test "a member gets the slot's map with the item layouts, and 404 where its game has no pack in use", s do
    answer = get(s, "1/pack")
    assert {answer.status, get_resp_header(answer, "cache-control")} == {200, ["no-store"]}
    map = json(answer)
    own = String.trim_leading("#{s.path}/player/1/pack", "/")
    [overworld, _cave] = map["maps"]
    assert overworld["image"] == "#{own}/maps/0"
    assert Enum.map(overworld["places"], & &1["name"]) == ["Old Well", "Oak"]
    assert map["unplaced"] == ["Chest"]
    # Each image sheet by where it is, everything else as the pack's file has it
    assert map["items"] == PackItems.to_map(with_sheets("#{own}/items"))

    assert told(get(s, "2/pack")) == @no_pack
    assert told(get(s, "9/pack")) == @no_slot
    assert told(get(s, "x/pack")) == @no_number
  end

  test "a pack is read again once the gateway prepared it anew", s do
    assert get(s, "1/pack").status == 200
    :ok = write(%{meadow() | version: "1.2.1"})
    assert json(get(s, "1/pack"))["version"] == "1.2.1"
    :ok = write(%{meadow() | in_use: false})
    assert told(get(s, "1/pack")) == @no_pack
  end

  # -------------------------------------------------------------------------------------------------- the images

  test "a map's image comes with its ETag, and a second ask for the same is 304", s do
    answer = get(s, "1/pack/maps/0")
    assert {answer.status, answer.resp_body} == {200, @image}
    assert get_resp_header(answer, "content-type") == ["image/png"]
    assert get_resp_header(answer, "etag") == [~s("0123456789abcdef")]
    assert get_resp_header(answer, "cache-control") == ["private, no-cache"]
    again = get(s, "1/pack/maps/0", [{"if-none-match", ~s("0123456789abcdef")}])
    assert {again.status, again.resp_body} == {304, ""}
    older = get(s, "1/pack/maps/0", [{"if-none-match", ~s("0000000000000000")}])
    assert {older.status, older.resp_body} == {200, @image}
    # A map without an image, one that isn't there, a slot without a pack, no number
    for path <- ["1/pack/maps/1", "1/pack/maps/2", "1/pack/maps/-1", "2/pack/maps/0"] do
      assert told(get(s, path)) == @no_pack, path
    end

    assert told(get(s, "9/pack/maps/0")) == @no_slot
    assert told(get(s, "1/pack/maps/x")) == @no_number
  end

  test "an item image sheet comes with its ETag, none is read from outside its pack's items", s do
    answer = get(s, "1/pack/items/0")
    assert {answer.status, answer.resp_body} == {200, @sheet}
    assert get_resp_header(answer, "content-type") == ["image/png"]
    assert get_resp_header(answer, "etag") == [~s("fedcba9876543210")]
    again = get(s, "1/pack/items/0", [{"if-none-match", ~s(W/"fedcba9876543210")}])
    assert {again.status, again.resp_body} == {304, ""}
    # Names that lead elsewhere, a file that isn't there, a sheet that isn't, a slot without a pack
    others = for index <- [1, 2, 3, 4, -1], do: "1/pack/items/#{index}"

    for path <- ["2/pack/items/0" | others] do
      failed = get(s, path)
      assert told(failed) == @no_pack, path
      refute failed.resp_body =~ "not for the web", path
      refute failed.resp_body =~ "Meadow", path
    end

    assert told(get(s, "1/pack/items/x")) == @no_number
  end

  test "an image is never read from outside its pack's maps", s do
    names = ["../../secret.txt", "maps/../../../secret.txt", "items/other.png", "/etc/passwd"]
    maps = for name <- names, do: %{map("Map", 16) | image: name, type: "text/plain", hash: "x", width: 1, height: 1}
    :ok = write(%{meadow() | id: "evil-1", game: "Celeste", maps: maps}, Map.new(names, &{&1, "not for the web"}))
    # In use: its map is there
    assert length(json(get(s, "2/pack"))["maps"]) == 4

    for index <- 0..3 do
      failed = get(s, "2/pack/maps/#{index}")
      assert told(failed) == @no_pack, "#{index}"
      refute failed.resp_body =~ "not for the web"
      refute failed.resp_body =~ "Meadow"
    end
  end

  # --------------------------------------------------------------------------------------------------- who may

  test "only the session's people and Administrators see a slot's map, its images and its logic", s do
    :ok = reports(s, running())
    yes = {200, nil}
    no = [{403, "NOT_PART"}, {401, "NOT_LOGGED_IN"}]
    paths = for rest <- ["", "/maps/0", "/items/0", "/logic"], do: "#{s.path}/player/1/pack#{rest}"

    for path <- paths do
      failed = request(:get, path, as: s.olga)
      assert failed.status == 403, path
      refute failed.resp_body =~ "Meadow", path
      assert request(:get, path).status == 401, path
    end

    # Nobody who may not see it got the gateway asked
    assert asked(s) == 0
    for path <- paths, do: assert(SessionCast.each(s, :get, path) == List.duplicate(yes, 6) ++ no, path)
  end

  test "the share link has the same under its own path, its logic asked as the background's", s do
    :ok = reports(s, running())
    watched = SessionCast.share(s) <> "/player"
    own = String.trim_leading(watched, "/") <> "/1/pack"
    map = json(request(:get, "#{watched}/1/pack"))
    assert hd(map["maps"])["image"] == "#{own}/maps/0"
    assert map["items"] == PackItems.to_map(with_sheets("#{own}/items"))
    image = request(:get, "#{watched}/1/pack/maps/0")
    assert {image.resp_body, get_resp_header(image, "cache-control")} == {@image, ["private, no-cache"]}
    assert request(:get, "#{watched}/1/pack/items/0").resp_body == @sheet
    assert json(request(:get, "#{watched}/1/pack/logic"))["status"] == "RUNNING"
    assert {asked(s), asked(s, "?background=true")} == {0, 1}
    assert told(request(:get, "#{watched}/2/pack")) == @no_pack

    for rest <- ["", "/maps/0", "/items/0", "/logic"],
        do: assert(request(:get, "/api/watch/made-up/player/1/pack#{rest}").status == 404, rest)
  end

  # -------------------------------------------------------------------------------------------- the pack's logic

  test "a member gets the pack's own logic of a slot, by its checks, with the map it shows", s do
    :ok = reports(s, running())
    answer = get(s, "1/pack/logic")
    assert {answer.status, get_resp_header(answer, "cache-control")} == {200, ["no-store"]}

    # The items' states come only when asked for
    assert json(answer) == %{
             "status" => "RUNNING",
             "levels" => %{"Crossroads" => "REACHABLE", "Lake" => "SEQUENCE_BREAK"},
             "hidden" => ["Lake"],
             "map" => "Cave",
             "reportedAt" => 77
           }

    assert asked(s) == 1
    # No pack, no slot, no number: the gateway isn't asked
    assert told(get(s, "2/pack/logic")) == @no_pack
    assert told(get(s, "9/pack/logic")) == @no_slot
    assert told(get(s, "x/pack/logic")) == @no_number
    assert asked_any(s) == 1
  end

  test "a running PopTracker's items are its states now, and the slot's last known ones from then on", s do
    :ok = reports(s, running())
    logic = json(get(s, "1/pack/logic?items=true"))
    assert {logic["status"], logic["items"], logic["itemsAt"]} == {"RUNNING", items(["lamp", "rope"]), 76}
    # Heard by the time it is answered
    last = PlayedSession.state(s.id, &Logic.last_pack_items(&1, 1))
    assert last == StateFixtures.items_report(@meadow, 76, ["lamp", "rope"])

    # The session finished: its archive's final ones, nothing asked any more
    :ok = SessionCast.finish(s)
    stopped = Map.merge(alone("SERVER_NOT_RUNNING"), %{"items" => items(["lamp", "rope"]), "itemsAt" => 76})
    assert json(get(s, "1/pack/logic?items=true")) == stopped
    assert json(get(s, "1/pack/logic")) == alone("SERVER_NOT_RUNNING")
    assert asked(s) == 1
    # Its map and images as before
    assert json(get(s, "1/pack"))["unplaced"] == ["Chest"]
    assert get(s, "1/pack/maps/0").resp_body == @image
  end

  test "while no PopTracker runs the last known items are given where they are asked for, of this pack only", s do
    :ok = reports(s, %PopTrackerReport{status: :server_not_running})
    last = StateFixtures.items_report(@meadow, 50, ["lamp"])
    # None known yet
    assert json(get(s, "1/pack/logic?items=true")) == alone("SERVER_NOT_RUNNING")
    :ok = PlayedSession.change(s.id, &Logic.on_pack_items(&1, 1, last))
    known = Map.merge(alone("SERVER_NOT_RUNNING"), %{"items" => items(["lamp"]), "itemsAt" => 50})
    assert json(get(s, "1/pack/logic?items=true")) == known
    assert json(get(s, "1/pack/logic")) == alone("SERVER_NOT_RUNNING")
    :ok = PlayedSession.change(s.id, &Logic.on_pack_items(&1, 1, %{last | pack: "meadow_pack-1.1.0"}))
    assert json(get(s, "1/pack/logic?items=true")) == alone("SERVER_NOT_RUNNING")
  end

  test "a slot still locked has its map but not the pack's logic, and no PopTracker is asked for it", s do
    :ok = write(%{meadow() | id: "summit-1", game: "Celeste"})
    assert get(s, "2/pack").status == 200
    assert json(get(s, "2/pack/logic?items=true")) == alone("SLOT_LOCKED")
    assert asked_any(s) == 0
  end

  test "a gateway that can't be reached is said so, as is one without the route", s do
    :ok = FakeGateway.away(s.gateway)
    assert json(get(s, "1/pack/logic")) == alone("GATEWAY_UNAVAILABLE")
    :ok = FakeGateway.away(s.gateway, false)
    # The background's question is one of its own: not the answer kept for the viewers
    assert PackLogics.report(PackLogics, s.id, 1, true).status == :gateway_unavailable
    assert asked(s, "?background=true") == 1
  end

  test "many viewers at once cost the gateway one question", s do
    :ok = reports(s, running())
    :ok = FakeGateway.hold_answer(s.gateway, "GET", pop_tracker(s))
    who = [s.ada, s.mara, s.stu, s.piet, s.paul, s.wim]
    path = "#{s.path}/player/1/pack/logic"
    asking = for as <- who, do: Task.async(fn -> request(:get, path, as: as).resp_body end)
    held = pop_tracker(s)
    assert_receive {:asked, ^held}, 5_000
    :ok = all_wait(s.id, length(who))
    :ok = FakeGateway.release_answer(s.gateway, "GET", held)
    assert [answer] = asking |> Task.await_many() |> Enum.uniq()
    assert JSON.decode!(answer)["status"] == "RUNNING"
    assert asked(s) == 1
  end

  # Until `count` of them wait for the one answer (what the process knows of them)
  defp all_wait(id, count, tries \\ 1_000) do
    waiting = :sys.get_state(PackLogics).asked[{id, 1, :viewer}].waiting

    cond do
      length(waiting) == count ->
        :ok

      tries == 0 ->
        flunk("only #{length(waiting)} of #{count} wait")

      true ->
        Process.sleep(5)
        all_wait(id, count, tries - 1)
    end
  end

  test "the background asks through the same keeper, as itself, and keeps the last known items", s do
    :ok = reports(s, running())
    :ok = FakeGateway.add(s.gateway, s.id, "running")
    :ok = PlayedSession.change(s.id, &SessionState.set_connected(&1, true))
    :ok = LiveSessions.refresh()
    refute LiveRounds.pack_round(LiveSessions, LiveSessions.all(), PackLogics, SharedFiles)
    # Only of the slot whose game has a pack in use, in the session that is played
    assert {asked(s, "?background=true"), asked(s)} == {1, 0}
    last = PlayedSession.state(s.id, &Logic.last_pack_items(&1, 1))
    assert last == StateFixtures.items_report(@meadow, 76, ["lamp", "rope"])
    # A viewer's question still reaches the gateway as one
    assert json(get(s, "1/pack/logic"))["status"] == "RUNNING"
    assert {asked(s, "?background=true"), asked(s)} == {1, 1}
  end
end
