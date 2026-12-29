defmodule Randogeddon.Tracker.Web.ConnectionRoutesTest do
  # The connection with the slots' passwords and the slots' files through the real endpoint, against a real PostgreSQL
  # (without TEST_DATABASE_URL left out) and a fake gateway: each person gets their own slots' and nobody else's, a
  # locked slot's nobody, the bridge's key as its user (never as an Administrator), a file only from the list
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog, only: [capture_log: 1]
  import Plug.Conn, only: [get_resp_header: 2]
  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, request: 3, told: 1]

  alias Randogeddon.Core.Stores.SessionFiles
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.SlotPasswords
  alias Randogeddon.Core.TestDatabase
  alias Randogeddon.Core.TunnelKeys
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.State.Model.NetworkItem
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.Test.FakeGateway
  alias Randogeddon.Tracker.Test.PlayedSession
  alias Randogeddon.Tracker.Test.SessionCast
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database
  @moduletag :tmp_dir

  @out {401, "NOT_LOGGED_IN"}
  @not_part {403, "NOT_PART"}

  @files [
    {"AP_1_P1_Piet-HK.apmod", 1, "piet's mod"},
    {"AP_1_P1_Piet-HK (2).zip", 1, "piet's zip"},
    {"AP_1_P2_Couch.apbp", 2, "the couch's patch"},
    {"AP_1_P9_Ghost.apbp", 9, "nobody's patch"}
  ]

  setup_all do: SessionHarness.start_database("tracker_connection_routes")

  # Couch waits for its key; Dig is hosted, its Minecraft server run here, for Piet
  setup %{tmp_dir: root} do
    s = SessionCast.start(root)
    :ok = seeded(s)
    true = SessionSetup.set_hosted(s.seed, "Dig", true)
    true = SessionSetup.set_direct(s.seed, "Dig", true)
    true = SessionSetup.set_slot_players(s.seed, "Dig", [s.users.piet.id], false)
    _made = SlotPasswords.ensure(s.seed, ["Dig"], fn -> "Dig-password" end)
    _made = SlotPasswords.ensure(s.seed, ["Locks"], fn -> "Locks-password" end)
    :ok = LiveSessions.refresh()
    :ok = PlayedSession.play(s.id)
    :ok = FakeGateway.files(s.gateway, s.id, @files)
    s
  end

  # Its room.json with the seed the database knows, its lock slot and its hosted one
  defp seeded(s) do
    slots = [{1, "Piet-HK", "Hollow Knight"}, {2, "Couch", "Celeste"}, {3, "Locks", "World Locks"}]
    slots = slots ++ [{4, "Dig", "Minecraft Dig"}]
    listed = for {slot, name, game} <- slots, do: %{"slot" => slot, "name" => name, "game" => game, "type" => 1}
    TestDatabase.keep_room(s.id, JSON.encode!(%{"seed_name" => s.seed, "slots" => listed}))
  end

  # The key to Couch is found
  defp unlock(s) do
    key = %NetworkItem{item: 7_400_000, location: 12, player: 1, flags: 1}

    PlayedSession.change(s.id, fn state ->
      state |> SessionState.update_player(3, &%{&1 | items: [key]}) |> SessionState.touch()
    end)
  end

  # What someone is told of the slots: name, password, whether it is hosted, locked, has a tunnel
  defp slots(answer) do
    for slot <- json(answer)["slots"] do
      {slot["name"], slot["password"], slot["hosted"], slot["locked"], slot["tunnel"]}
    end
  end

  defp connection(s, who), do: request(:get, "#{s.path}/connection", as: Map.fetch!(s, who))

  defp bridge_key(s, who), do: json(request(:post, "/api/account/bridge-keys", as: Map.fetch!(s, who)))["key"]

  @couch_locked {"Couch", "", false, true, ""}
  @piet_hk {"Piet-HK", "Piet-HK-password", false, false, ""}

  test "each person gets the slots they play, who runs the session the hosted ones' passwords too", s do
    tunnel = TunnelKeys.minecraft_tunnel_key("Dig-password", "Dig")
    managed = {"Dig", "Dig-password", true, false, tunnel}

    answer = connection(s, :piet)
    assert json(answer)["server"] == "ws://localhost:38281/#{s.id}"
    # Its player gets the way to the Minecraft server, not the slot's password
    assert slots(answer) == [@couch_locked, @piet_hk, {"Dig", "", true, false, tunnel}]
    assert Enum.map(json(answer)["slots"], & &1["game"]) == ["Celeste", "Hollow Knight", "Minecraft Dig"]
    assert get_resp_header(answer, "cache-control") == ["no-store"]

    assert slots(connection(s, :mara)) == [@couch_locked, managed]
    assert slots(connection(s, :ada)) == [managed]
    assert slots(connection(s, :paul)) == [@couch_locked]
    for who <- [:stu, :wim], do: assert(slots(connection(s, who)) == [], "#{who}")
  end

  test "a slot's password is given once its key is found", s do
    :ok = unlock(s)
    couch = {"Couch", "Couch-password", false, false, ""}
    assert slots(connection(s, :paul)) == [couch]
    assert [^couch, @piet_hk, _dig] = slots(connection(s, :piet))
  end

  test "the connection is for the session's people and Administrators, never by the share link", s do
    yes = {200, nil}

    for path <- ["#{s.path}/connection", "#{s.path}/files"] do
      assert SessionCast.each(s, :get, path) == [yes, yes, yes, yes, yes, yes, @not_part, @out]
    end

    watched = SessionCast.share(s)

    for rest <- ["/connection", "/files", "/files/AP_1_P1_Piet-HK.apmod"] do
      answer = request(:get, watched <> rest, [])
      assert answer.status == 404
      refute answer.resp_body =~ "piet's"
    end
  end

  test "no other answer has a password, and none is logged", s do
    :ok = unlock(s)
    level = Logger.level()
    on_exit(fn -> Logger.configure(level: level) end)
    Logger.configure(level: :debug)

    log =
      capture_log(fn ->
        for who <- [:ada, :mara, :piet], do: assert(connection(s, who).resp_body =~ "-password")
      end)

    Logger.configure(level: level)
    refute log =~ "-password"
    refute log =~ TunnelKeys.minecraft_tunnel_key("Dig-password", "Dig")

    for path <- ["/state", "/player/1", "/player/2", "/events", "/files"], who <- [:ada, :mara, :piet, :wim] do
      refute request(:get, s.path <> path, as: Map.fetch!(s, who)).resp_body =~ "-password", "#{path} #{who}"
    end
  end

  test "no slots until the tracker knows the seed", s do
    assert SessionFiles.delete(s.id)
    assert json(connection(s, :piet)) == %{"server" => "ws://localhost:38281/#{s.id}", "slots" => []}
  end

  test "the bridge's key gets its user's connection, never an Administrator's", s do
    path = "/bridge/sessions/#{s.id}/connection"
    key = bridge_key(s, :piet)
    answer = request(:get, path, key: key)
    assert json(answer) == json(connection(s, :piet))
    assert get_resp_header(answer, "cache-control") == ["no-store"]
    listed = json(request(:get, "/bridge/sessions", key: key))
    assert Enum.map(listed, & &1["id"]) == [s.id]

    assert told(request(:get, path, key: bridge_key(s, :olga))) == @not_part
    assert told(request(:get, path, key: bridge_key(s, :ada))) == @not_part
    # A login is no key, a wrong key none
    assert told(request(:get, path, as: s.piet)) == {401, "BRIDGE_KEY_GONE"}
    assert told(request(:get, path, key: "rgb_nobodys")) == {401, "BRIDGE_KEY_GONE"}
  end

  defp names(s, who) do
    Enum.map(json(request(:get, "#{s.path}/files", as: Map.fetch!(s, who)))["files"], & &1["name"])
  end

  test "players get the files of their slots, who runs the session all, the others none", s do
    [mod, zip, couch, _ghost] = all = Enum.map(@files, fn {name, _slot, _bytes} -> name end)
    assert names(s, :ada) == all
    assert names(s, :mara) == all
    # Couch is still locked
    assert names(s, :piet) == [mod, zip]
    for who <- [:paul, :stu, :wim], do: assert(names(s, who) == [], "#{who}")

    :ok = unlock(s)
    assert names(s, :piet) == [mod, zip, couch]
    assert names(s, :paul) == [couch]

    [first | _others] = json(request(:get, "#{s.path}/files", as: s.ada))["files"]
    named = %{"slotName" => "Piet-HK", "game" => "Hollow Knight"}
    assert first == Map.merge(%{"name" => mod, "slot" => 1, "size" => 10}, named)
    ghost = List.last(json(request(:get, "#{s.path}/files", as: s.ada))["files"])
    assert ghost == %{"name" => "AP_1_P9_Ghost.apbp", "slot" => 9, "size" => 14}
  end

  test "a file is downloaded under its name", s do
    answer = request(:get, "#{s.path}/files/AP_1_P1_Piet-HK.apmod", as: s.piet)
    assert {answer.status, answer.resp_body} == {200, "piet's mod"}
    assert get_resp_header(answer, "content-type") == ["application/octet-stream"]
    assert get_resp_header(answer, "content-disposition") == ["attachment; filename=AP_1_P1_Piet-HK.apmod"]
    assert get_resp_header(answer, "cache-control") == ["no-store"]

    # In quotes where a character would end it
    answer = request(:get, "#{s.path}/files/AP_1_P1_Piet-HK%20%282%29.zip", as: s.piet)
    assert {answer.status, answer.resp_body} == {200, "piet's zip"}
    assert get_resp_header(answer, "content-disposition") == [~s|attachment; filename="AP_1_P1_Piet-HK (2).zip"|]
  end

  test "a file that isn't one of theirs is as none, a name is no path", s do
    none = {404, "NO_FILE"}

    for name <- ["AP_1_P2_Couch.apbp", "AP_1_P9_Ghost.apbp", "nothing.zip", "..%2Froom.json", "%2Fetc%2Fpasswd"] do
      assert told(request(:get, "#{s.path}/files/#{name}", as: s.piet)) == none, name
    end

    for who <- [:stu, :wim, :paul] do
      assert told(request(:get, "#{s.path}/files/AP_1_P1_Piet-HK.apmod", as: Map.fetch!(s, who))) == none, "#{who}"
    end

    assert told(request(:get, "#{s.path}/files/..%2Froom.json", as: s.ada)) == none
    assert told(request(:get, "#{s.path}/files/AP_1_P1_Piet-HK.apmod", as: s.olga)) == @not_part
    # The gateway is asked for a file of the list alone
    asked = for {"GET", path, _body} <- FakeGateway.calls(s.gateway), path =~ "/files/", do: path
    assert asked == []
  end

  test "without the gateway they are refused, its address told only to who runs the session", s do
    :ok = FakeGateway.files(s.gateway, s.id, 500)

    for path <- ["/files", "/files/AP_1_P1_Piet-HK.apmod"] do
      refused = request(:get, s.path <> path, as: s.piet)
      assert told(refused) == {502, "GATEWAY_UNREACHABLE"}
      refute refused.resp_body =~ "gateway-"
    end

    # The connection doesn't need it
    assert connection(s, :piet).status == 200
  end

  test "the files' slots are named by the spoiler log, and stay for a finished session", s do
    :ok = FakeGateway.spoiler(s.gateway, s.id, PlayedSession.log())
    :ok = SessionCast.finish(s)
    assert names(s, :piet) == ["AP_1_P1_Piet-HK.apmod", "AP_1_P1_Piet-HK (2).zip"]
    assert request(:get, "#{s.path}/files/AP_1_P1_Piet-HK.apmod", as: s.piet).resp_body == "piet's mod"
    [first | _others] = json(request(:get, "#{s.path}/files", as: s.mara))["files"]
    assert {first["slotName"], first["game"]} == {"Piet-HK", "Hollow Knight"}
    assert FakeGateway.asked(s.gateway, "GET", "/internal/sessions/#{s.id}/spoiler") > 0
  end
end
