defmodule Randogeddon.Tracker.Web.CheatRoutesTest do
  # The cheats' and the support's routes through the real endpoint, against a real PostgreSQL (without
  # TEST_DATABASE_URL left out) and a fake gateway: who may, a cheat that reaches the console, the log and the feed,
  # what support may not, a cheat while the game server is stopped (nothing is recorded), a body that isn't one
  use ExUnit.Case, async: false

  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, log_in: 1, request: 3, told: 1]

  alias Randogeddon.Core.Stores.CheatLog.CheatEntry
  alias Randogeddon.Core.Stores.SessionRoles
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Test.EndpointHarness
  alias Randogeddon.Tracker.Test.FakeGateway
  alias Randogeddon.Tracker.Test.PlayedSession
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database
  @moduletag :tmp_dir

  @geo %{"action" => "item", "slot" => "Piet-HK", "value" => "Geo"}

  setup_all do: SessionHarness.start_database("tracker_cheat_routes")

  # Mara manages the session, Stu supports it, Piet plays it, Olga manages another one, Ada is an Administrator
  setup %{tmp_dir: root} do
    parts = SessionHarness.start_sessions(root)
    :ok = EndpointHarness.start(parts)
    names = ~w(Ada Mara Stu Piet Olga)
    [ada, mara, stu, piet, olga] = for name <- names, do: SessionHarness.account("#{name}#{parts.n}")
    :ok = Users.set_admin(ada.id, true)
    id = SessionHarness.session(parts, "otter-#{parts.n}", mara, piet)
    _other = SessionHarness.session(parts, "badger-#{parts.n}", olga, olga)
    true = SessionRoles.add(id, stu.id, "support", stu.name, mara.name)
    :ok = FakeGateway.add(parts.gateway, id, "running")
    :ok = LiveSessions.refresh()
    :ok = PlayedSession.play(id)
    logins = for {who, user} <- [ada: ada, mara: mara, stu: stu, piet: piet, olga: olga], do: {who, log_in(user)}
    paths = [cheat: "/api/sessions/#{id}/manage/cheat", support: "/api/sessions/#{id}/support"]
    Map.merge(parts, Map.new([id: id] ++ paths ++ logins))
  end

  # What each of them is told: Ada, Mara, Stu, Piet, Olga, nobody
  defp each(s, method, path, options \\ []) do
    for as <- [s.ada, s.mara, s.stu, s.piet, s.olga, nil], do: told(request(method, path, [as: as] ++ options))
  end

  # The lines the game server's console got
  defp console(s) do
    path = "/internal/sessions/#{s.id}/server/command"
    for {"POST", ^path, body} <- FakeGateway.calls(s.gateway), do: JSON.decode!(body)["line"]
  end

  test "the cheats are for the session's Session-Managers and Administrators, the help for its support", s do
    no = {403, "ONLY_ROLES"}
    # Olga has no part in the session
    none = {403, "NOT_PART"}
    out = {401, "NOT_LOGGED_IN"}

    for rest <- ["", "/names?slot=Couch"] do
      yes = {200, nil}
      assert each(s, :get, s.cheat <> rest) == [yes, yes, no, no, none, out]
      assert each(s, :get, s.support <> rest) == [yes, no, yes, no, none, out]
    end

    for rest <- ["/spoiler-run", "/spoiler-run/log"] do
      assert each(s, :get, s.support <> rest) == [{200, nil}, no, {200, nil}, no, none, out]
    end

    done = {204, nil}
    assert each(s, :post, s.cheat, json: @geo) == [done, done, no, no, none, out]
    assert each(s, :post, s.support, json: @geo) == [done, no, done, no, none, out]
    assert console(s) == List.duplicate(~S(/send "Piet-HK" "Geo"), 4)
    # Its spoiler log isn't started again by support
    assert request(:post, "#{s.support}/spoiler-run/retry", as: s.stu).status in [404, 405]
  end

  test "a cheat reaches the console, the log and the live feed, with its part", s do
    many = %{"action" => "location", "slot" => "Piet-HK", "picks" => [%{"value" => "Lake"}, %{"value" => "Chest"}]}
    assert request(:post, s.cheat, as: s.ada, json: @geo).status == 204
    assert request(:post, s.cheat, as: s.mara, json: many).status == 204
    assert request(:post, s.support, as: s.stu, json: %{@geo | "value" => "Mantis Claw"}).status == 204

    assert console(s) == [
             ~S(/send "Piet-HK" "Geo"),
             ~S(/send_locations "Piet-HK" 11 12),
             ~S(/send "Piet-HK" "Mantis Claw")
           ]

    assert Enum.map(PlayedSession.feed(s.id), & &1.message) == [
             "Ada#{s.n} gave Geo to Piet-HK",
             "Mara#{s.n} (Session-Manager) checked Lake, Chest in Piet-HK",
             "Stu#{s.n} (support) gave Mantis Claw to Piet-HK"
           ]

    assert Enum.map(PlayedSession.logged(s.id), & &1.by_role) == ["support", "manager", "administrator"]

    view = json(request(:get, s.cheat, as: s.mara))
    assert view["slots"] == ["Piet-HK", "Couch"]
    assert {view["done"], view["cheatHints"], view["available"]} == {false, false, true}
    [help, locations, geo] = view["log"]
    assert {help["admin"], help["action"], help["value"]} == {"Stu#{s.n} (support)", "item", "Mantis Claw"}
    assert {locations["value"], locations["count"], locations["values"]} == {"Lake, Chest", 2, ["Lake", "Chest"]}
    assert {geo["admin"], geo["count"], geo["values"]} == {"Ada#{s.n}", 1, []}
    # Without a spoiler log nobody knows where the key lies
    assert view["locked"] == [%{"slot" => "Couch", "key" => "World Key 1"}]
    # Support always may hint
    assert json(request(:get, s.support, as: s.stu))["cheatHints"]
  end

  test "support releases nobody, a session without cheat hints refuses them", s do
    for action <- ["release", "collect"] do
      refused = request(:post, s.support, as: s.stu, json: %{"action" => action, "slot" => "Couch"})
      assert told(refused) == {403, "SUPPORT_CANT"}
      assert json(refused)["args"] == %{"action" => String.upcase(action)}
    end

    hint = %{"action" => "hint_location", "slot" => "Couch", "value" => "Summit"}
    assert told(request(:post, s.cheat, as: s.mara, json: hint)) == {403, "NO_CHEAT_HINTS"}
    assert console(s) == []
    assert PlayedSession.logged(s.id) == []

    assert request(:post, s.support, as: s.stu, json: hint).status == 204
    assert request(:post, s.cheat, as: s.mara, json: %{"action" => "release", "slot" => "Couch"}).status == 204
    assert console(s) == [~S(/hint_location "Couch" "Summit"), "/release Couch"]
  end

  test "with the game server stopped a cheat is refused and nothing is recorded", s do
    :ok = FakeGateway.add(s.gateway, s.id, "stopped")
    location = %{"action" => "location", "slot" => "Piet-HK", "value" => "Lake"}
    several = %{"action" => "item", "slot" => "Piet-HK", "picks" => [%{"value" => "Geo", "count" => 5}]}

    for {path, as} <- [{s.cheat, s.mara}, {s.support, s.stu}], cheat <- [@geo, location, several] do
      assert told(request(:post, path, as: as, json: cheat)) == {409, "SERVER_NOT_RUNNING"}
    end

    assert PlayedSession.feed(s.id) == []
    assert PlayedSession.logged(s.id) == []
    refute json(request(:get, s.cheat, as: s.mara))["available"]
  end

  test "a finished session takes no cheat", s do
    assert request(:post, "/api/sessions/#{s.id}/manage/finish", as: s.mara).status == 204
    assert told(request(:post, s.cheat, as: s.mara, json: @geo)) == {409, "SESSION_FINISHED"}
    assert told(request(:post, s.support, as: s.stu, json: @geo)) == {409, "SESSION_FINISHED"}
    assert console(s) == []
  end

  test "what a slot can be given, a slot that isn't there, no slot at all", s do
    :ok = FakeGateway.spoiler(s.gateway, s.id, PlayedSession.log())
    names = json(request(:get, "#{s.cheat}/names?slot=Piet-HK", as: s.mara))
    assert {names["items"], names["locations"]} == {["Geo", "Mantis Claw"], ["Chest", "Lake"]}
    assert names["placementsKnown"]
    assert %{"location" => "Town", "world" => "Couch", "item" => "Geo"} in names["incoming"]
    assert names["itemCopies"] == %{"Geo" => 1, "Mantis Claw" => 2}
    assert names["availableUnknown"] == "not_running"
    refute Map.has_key?(names, "availableLocations")

    assert told(request(:get, "#{s.cheat}/names?slot=Nobody", as: s.mara)) == {404, "NO_SLOT"}
    assert request(:get, "#{s.support}/names", as: s.stu).status == 400
    assert [%{"keyLocation" => "Chest", "keyWorld" => "Piet-HK"}] = json(request(:get, s.support, as: s.stu))["locked"]
  end

  test "a body that isn't a cheat is refused, a name that would leave its word stays in it", s do
    for body <- [%{}, %{"action" => "item"}, %{"action" => "exit", "slot" => "Couch"}, %{@geo | "value" => 5}, []] do
      assert request(:post, s.cheat, as: s.mara, json: body).status == 400
    end

    for value <- ["Geo\"\n/exit", "Geo\\", "\"Geo\""] do
      assert told(request(:post, s.cheat, as: s.mara, json: %{@geo | "value" => value})) == {400, "NOT_AN_ITEM"}
    end

    assert console(s) == []
    assert told(request(:post, "/api/sessions/no-such-one/manage/cheat", as: s.ada, json: @geo)) == {404, "NO_SESSION"}

    hostile = %{"action" => "location", "slot" => "Couch", "value" => PlayedSession.hostile()}
    assert request(:post, s.cheat, as: s.mara, json: hostile).status == 204
    assert console(s) == [~S(/send_locations "Couch" 22)]
    assert [%CheatEntry{value: value}] = PlayedSession.logged(s.id)
    assert value == PlayedSession.hostile()
  end
end
