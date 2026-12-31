defmodule Randogeddon.Tracker.Web.SpoilerRoutesTest do
  # The spoiler log's routes through the real endpoint, against a real PostgreSQL (without TEST_DATABASE_URL left out)
  # and a fake gateway: who reads it before and after the finish, what each route answers, a question out of range, two
  # searches at once, the gateway away
  use ExUnit.Case, async: false

  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, log_in: 1, request: 3, told: 1]

  alias Randogeddon.Core.Stores.SessionRoles
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Spoiler.Searches
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.StateFixtures
  alias Randogeddon.Tracker.Test.EndpointHarness
  alias Randogeddon.Tracker.Test.FakeGateway
  alias Randogeddon.Tracker.Test.PlayedSession
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database

  @routes ["", "/settings", "/placements", "/paths", "/log", "/search?q=lake"]

  setup_all do: SessionHarness.start_database("tracker_spoiler_routes")

  # Mara manages the session, Stu supports it, Piet plays it, Olga manages another one, Ada is an Administrator
  setup do
    parts = SessionHarness.start_sessions()
    :ok = EndpointHarness.start(parts)
    names = ~w(Ada Mara Stu Piet Olga)
    [ada, mara, stu, piet, olga] = for name <- names, do: SessionHarness.account("#{name}#{parts.n}")
    :ok = Users.set_admin(ada.id, true)
    id = SessionHarness.session(parts, "otter-#{parts.n}", mara, piet)
    _other = SessionHarness.session(parts, "badger-#{parts.n}", olga, olga)
    true = SessionRoles.add(id, stu.id, "support", stu.name, mara.name)
    :ok = LiveSessions.refresh()
    :ok = PlayedSession.play(id)
    :ok = FakeGateway.spoiler(parts.gateway, id, PlayedSession.log())
    logins = for {who, user} <- [ada: ada, mara: mara, stu: stu, piet: piet, olga: olga], do: {who, log_in(user)}
    Map.merge(parts, Map.new([id: id, path: "/api/sessions/#{id}/spoiler", stu_id: stu.id] ++ logins))
  end

  # What each of them is told at `path`: Ada, Mara, Stu, Piet, Olga, nobody
  defp each(s, path), do: for(as <- [s.ada, s.mara, s.stu, s.piet, s.olga, nil], do: told(request(:get, path, as: as)))

  defp get(s, rest, as \\ nil), do: request(:get, s.path <> rest, as: as || s.mara)

  test "before the finish only who runs the session, after it its members", s do
    yes = {200, nil}
    others = [{403, "NOT_PART"}, {401, "NOT_LOGGED_IN"}]

    # A player is refused before the log is looked at, and the refusal says nothing of it
    for rest <- @routes do
      refused = get(s, rest, s.piet)
      assert told(refused) == {403, "SPOILER_LATER"}
      refute refused.resp_body =~ "Lake"
    end

    assert FakeGateway.asked(s.gateway, "GET", "/internal/sessions/#{s.id}/spoiler") == 0

    for rest <- @routes do
      assert each(s, s.path <> rest) == [yes, yes, yes, {403, "SPOILER_LATER"}] ++ others, rest
    end

    # Read once for all of them
    assert FakeGateway.asked(s.gateway, "GET", "/internal/sessions/#{s.id}/spoiler") == 1

    assert request(:post, "/api/sessions/#{s.id}/manage/finish", as: s.mara).status == 204
    for rest <- @routes, do: assert(each(s, s.path <> rest) == [yes, yes, yes, yes] ++ others, rest)
  end

  test "a session without a log, a session that isn't there, a player told the same with and without", s do
    :ok = FakeGateway.spoiler(s.gateway, s.id, 404)
    assert told(get(s, "")) == {404, "NO_SPOILER"}
    assert json(get(s, ""))["args"] == %{"id" => s.id}
    assert told(get(s, "", s.piet)) == {403, "SPOILER_LATER"}
    assert told(request(:get, "/api/sessions/no-such-one/spoiler", as: s.ada)) == {404, "NO_SESSION"}
  end

  test "the playthrough with its checked steps, the settings", s do
    spoiler = json(get(s, ""))
    assert spoiler["seedName"] == "seed-#{s.id}"
    assert Enum.map(spoiler["spheres"], & &1["number"]) == [0, 1, 2]
    # Crossroads is checked, Chest isn't
    assert Enum.map(spoiler["spheres"], & &1["checked"]) == [[false], [true, false], [false]]
    assert spoiler["slots"] == ["Piet-HK", "Couch", "Locks"]
    assert {spoiler["placements"], spoiler["unreduced"]} == {6, false}
    assert spoiler["lines"] == length(String.split(PlayedSession.log(), "\n"))
    assert Enum.at(String.split(PlayedSession.log(), "\n"), spoiler["pathsFrom"]) == "Paths:"

    settings = json(get(s, "/settings"))
    assert %{"name" => "Players", "value" => "3"} in settings["general"]
    assert [%{"number" => 1, "name" => "Piet-HK", "game" => "Hollow Knight"} = piet | _rest] = settings["slots"]
    assert piet["options"] == [%{"name" => "Death Link", "value" => "No"}]
    assert settings["sections"] == []
  end

  test "the placements and paths, filtered and paged", s do
    all = json(get(s, "/placements"))
    assert {all["total"], all["from"], length(all["placements"])} == {6, 0, 6}

    assert hd(all["placements"]) == %{
             "location" => "Crossroads",
             "finder" => "Piet-HK",
             "item" => "Mantis Claw",
             "receiver" => "Piet-HK",
             "checked" => true,
             "opens" => []
           }

    # A World Key says which slot it opens
    assert %{"item" => "World Key 1", "receiver" => "Locks", "opens" => ["Couch"]} = Enum.at(all["placements"], 2)
    assert Enum.map(all["placements"], & &1["checked"]) == [true, false, false, false, false, false]

    page = json(get(s, "/placements?slot=Couch&q=%20STRAW%20&from=1&count=1"))
    assert {page["total"], page["from"]} == {2, 1}
    assert [%{"finder" => "Couch", "checked" => false} = last] = page["placements"]
    assert last["location"] == PlayedSession.hostile()
    # What can't be read as a number is as if it weren't there; never more than a page, never past the end
    assert json(get(s, "/placements?from=x&count=y")) == all
    assert length(json(get(s, "/placements?count=0"))["placements"]) == 1
    assert json(get(s, "/placements?from=99")) == %{"total" => 6, "from" => 6, "placements" => []}

    path = %{"location" => "Summit", "slot" => "Couch", "regions" => ["Menu", "Summit Area"]}
    assert json(get(s, "/paths?slot=Couch&q=area")) == %{"total" => 1, "from" => 0, "paths" => [path]}
    assert json(get(s, "/paths?slot=Piet-HK")) == %{"total" => 0, "from" => 0, "paths" => []}
  end

  test "once it is finished, what is checked is what its archive has items of", s do
    # Crossroads held Piet's own Mantis Claw
    item = %{"item" => 101, "location" => 10, "player" => 1, "flags" => 1}
    packet = StateFixtures.json(JSON.encode!(%{"index" => 0, "items" => [item]}))
    :ok = PlayedSession.change(s.id, &SessionState.on_received_items(&1, 1, packet))
    assert request(:post, "/api/sessions/#{s.id}/manage/finish", as: s.mara).status == 204

    placements = json(get(s, "/placements", s.piet))["placements"]
    assert Enum.map(placements, & &1["checked"]) == [true, false, false, false, false, false]
    assert Enum.at(placements, 2)["opens"] == ["Couch"]
    assert Enum.map(json(get(s, "", s.piet))["spheres"], & &1["checked"]) == [[false], [true, false], [false]]
  end

  test "the log by pages and searched", s do
    lines = String.split(PlayedSession.log(), "\n")
    assert json(get(s, "/log")) == %{"from" => 0, "total" => length(lines), "lines" => lines}
    assert json(get(s, "/log?from=2&count=2"))["lines"] == Enum.slice(lines, 2, 2)

    found = json(get(s, "/search?q=MANTIS"))
    assert found["more"] == false
    assert Enum.map(found["lines"], &(Enum.at(lines, &1) =~ "Mantis Claw")) == [true, true, true, true]

    for q <- ["", "?q=x", "?q=%20x%20", "?q=" <> String.duplicate("x", 101)] do
      refused = get(s, "/search" <> q)
      assert told(refused) == {400, "QUERY_LENGTH"}
      assert json(refused)["args"] == %{"min" => "2", "max" => "100"}
    end
  end

  test "one search of a user at a time; another user's goes on", s do
    me = self()

    searching =
      Task.async(fn ->
        Searches.paced(Searches, s.stu_id, fn ->
          send(me, {:searching, self()})

          receive do
            :go -> :done
          end
        end)
      end)

    assert_receive {:searching, pid}, 5_000
    assert told(get(s, "/search?q=lake", s.stu)) == {429, "TOO_MANY_SEARCHES"}
    assert get(s, "/search?q=lake", s.mara).status == 200
    send(pid, :go)
    assert Task.await(searching) == {:ok, :done}
    assert get(s, "/search?q=lake", s.stu).status == 200
  end

  test "with the gateway away only who runs the session reads what it said", s do
    :ok = FakeGateway.spoiler(s.gateway, s.id, 500)

    for as <- [s.ada, s.mara] do
      away = get(s, "", as)
      assert told(away) == {502, "GATEWAY_UNREACHABLE"}
      assert json(away)["detail"] =~ "500"
    end

    away = get(s, "/log", s.stu)
    assert told(away) == {502, "GATEWAY_UNREACHABLE"}
    refute away.resp_body =~ "500"

    # Nothing is kept of the failure
    :ok = FakeGateway.spoiler(s.gateway, s.id, PlayedSession.log())
    assert get(s, "").status == 200
  end
end
