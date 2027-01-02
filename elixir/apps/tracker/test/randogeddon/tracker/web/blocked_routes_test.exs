defmodule Randogeddon.Tracker.Web.BlockedRoutesTest do
  # What blocks a check and where an item lies, through the real endpoint, against a real PostgreSQL (without
  # TEST_DATABASE_URL left out) and a fake gateway: who may look it up, the chain by names, when the session's logic
  # can't say, the full lookups. How long an answer is kept is Randogeddon.Tracker.Sessions.FullBlockedTest's (its
  # clock)
  use ExUnit.Case, async: false

  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, request: 2, request: 3, told: 1]

  alias Randogeddon.Core.Models.BlockedCheck
  alias Randogeddon.Core.Models.BlockedItem
  alias Randogeddon.Core.Models.BlockedItemFound
  alias Randogeddon.Core.Models.BlockedItemRequest
  alias Randogeddon.Core.Models.BlockedRequest
  alias Randogeddon.Tracker.Sessions.FullBlocked
  alias Randogeddon.Tracker.Sessions.LiveRounds
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.StateFixtures
  alias Randogeddon.Tracker.Test.FakeGateway
  alias Randogeddon.Tracker.Test.PlayedSession
  alias Randogeddon.Tracker.Test.SessionCast
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database

  @only_roles {403, "ONLY_ROLES"}
  @not_part {403, "NOT_PART"}
  @not_logged_in {401, "NOT_LOGGED_IN"}

  # Ada, Mara and Stu; Piet, Paul, Wim and Olga not; nobody
  @roles [{200, nil}, {200, nil}, {200, nil}, @only_roles, @only_roles, @only_roles, @not_part, @not_logged_in]

  setup_all do: SessionHarness.start_database("tracker_blocked")

  # The session as Randogeddon.Tracker.StateFixtures' blocked one, connected, its logic running with its answers
  setup do
    s = SessionCast.start()
    :ok = logic(s, "running")
    :ok = answer(s, BlockedCheck.to_json(StateFixtures.blocked_answer()))
    :ok = answer_item(s, BlockedItemFound.to_json(StateFixtures.blocked_item_found()))
    :ok = FakeGateway.answer_with(s.gateway, "POST", logic_path(s, "available"), 204)
    :ok = PlayedSession.change(s.id, fn _s -> SessionState.set_connected(StateFixtures.blocked_session(), true) end)
    s
  end

  defp logic(s, status) do
    :ok = FakeGateway.logic(s.gateway, s.id, %{"status" => status, "since" => 1})
    LiveSessions.refresh()
  end

  defp logic_path(s, question), do: "sessions/#{s.id}/logic/#{question}"
  defp answer(s, given), do: FakeGateway.answer_with(s.gateway, "POST", logic_path(s, "blocked"), given)
  defp answer_item(s, given), do: FakeGateway.answer_with(s.gateway, "POST", logic_path(s, "blocked-item"), given)

  defp url(path, query), do: "#{path}?#{URI.encode_query(query, :rfc3986)}"

  # A name with a space encoded as the web app sends it
  defp blocked(s, who, query \\ []) do
    query = Keyword.merge([slot: 1, location: "Boss"], query)
    request(:get, url("#{s.path}/manage/blocked", query), as: Map.fetch!(s, who))
  end

  defp item(s, who, query \\ []) do
    query = Keyword.merge([slot: 1, item: "Rope"], query)
    request(:get, url("#{s.path}/manage/blocked/item", query), as: Map.fetch!(s, who))
  end

  defp items(s, who, slot \\ 1),
    do: request(:get, url("#{s.path}/manage/blocked/items", slot: slot), as: Map.fetch!(s, who))

  # What the logic was asked, about checks and about items, in its order
  defp asked(s), do: questions(s, "blocked", &BlockedRequest.from_json/1)
  defp asked_items(s), do: questions(s, "blocked-item", &BlockedItemRequest.from_json/1)

  defp questions(s, question, read) do
    path = "/internal/" <> logic_path(s, question)

    for {"POST", ^path, body} <- FakeGateway.calls(s.gateway) do
      {:ok, request} = read.(body)
      request
    end
  end

  defp held_back(s), do: FakeGateway.asked(s.gateway, "POST", "/internal/" <> logic_path(s, "available"))

  # A full lookup of Boss that waits at the logic
  defp held(s) do
    path = logic_path(s, "blocked")
    :ok = FakeGateway.hold_answer(s.gateway, "POST", path)
    assert blocked(s, :mara, full: true).status == 202
    assert_receive {:asked, ^path}, 5_000
    :ok
  end

  defp release(s) do
    :ok = FakeGateway.release_answer(s.gateway, "POST", logic_path(s, "blocked"))
    FullBlocked.settled(s.id)
  end

  # The one check a step's one need lies at
  defp at(%{"needs" => [need]}), do: at(need)
  defp at(%{"at" => [step]}), do: step

  # Bob-Lantern checks a location (as a release does)
  defp checks(s, location) do
    packet = %{"cmd" => "RoomUpdate", "checked_locations" => [location]}
    PlayedSession.change(s.id, &SessionState.on_room_update(&1, 2, packet))
  end

  test "a Session-Manager, support and an Administrator may look it up, a player and a watcher not", s do
    assert SessionCast.each(s, :get, url("#{s.path}/manage/blocked", slot: 1, location: "Boss")) == @roles
    # Only the three lookups that passed asked the logic, each about every slot and the keys found
    [first | others] = asked(s)
    assert length(others) == 2
    assert Enum.map(first.slots, & &1.slot) == [1, 2, 3]
    assert {first.location, first.slot, first.locks.slot} == {12, 1, 4}
    # The guard of the managers' routes beside it stays theirs
    assert told(request(:get, "#{s.path}/manage", as: s.stu)) == @only_roles
    assert request(:get, "#{s.path}/manage", as: s.mara).status == 200
    # The share link has none of it
    assert request(:get, "#{SessionCast.share(s)}/manage/blocked?slot=1&location=Boss").status == 404
  end

  test "the chain names the slots and items, the checks only with the tick, a key by the world it opens", s do
    plain = json(blocked(s, :stu))
    assert {plain["slotName"], plain["location"]} == {"Alice-HK", "Boss"}
    [rope] = plain["needs"]
    assert {rope["item"], rope["playerName"]} == {"Rope", "Alice-HK"}
    carol = at(rope)
    assert {carol["slotName"], carol["location"]} == {"Carol", nil}
    # The lock slot's key, named by the world it opens; the lock slot as the dashboard names it
    [key] = carol["needs"]
    assert {key["item"], key["playerName"]} == {"Key to Carol", "Locks"}
    assert {at(key)["slotName"], at(key)["location"]} == {"Alice-HK", nil}
    assert json(blocked(s, :stu, checks: false)) == plain

    named = json(blocked(s, :mara, checks: true))
    assert at(named)["location"] == "Chest A"
    assert named |> at() |> at() |> Map.fetch!("location") == "Chest B"
  end

  test "no logic is a 409, as is no answer and a finished session", s do
    :ok = logic(s, "stopped")
    assert told(blocked(s, :mara)) == {409, "LOGIC_NOT_RUNNING"}
    assert asked(s) == []
    :ok = logic(s, "running")
    # Its logic runs, but the tracker isn't connected: it doesn't know what they have
    :ok = PlayedSession.change(s.id, &SessionState.set_connected(&1, false))
    assert told(blocked(s, :mara)) == {409, "LOGIC_NOT_RUNNING"}
    :ok = PlayedSession.change(s.id, &SessionState.set_connected(&1, true))
    # No answer for the slot, and a gateway that can't be reached
    :ok = answer(s, 404)
    assert told(blocked(s, :stu)) == {409, "LOGIC_NO_ANSWER"}
    :ok = FakeGateway.away(s.gateway)
    assert told(blocked(s, :stu)) == {409, "LOGIC_NO_ANSWER"}
    :ok = FakeGateway.away(s.gateway, false)
    :ok = SessionCast.finish(s)
    assert told(blocked(s, :ada)) == {409, "SESSION_FINISHED"}
  end

  test "an unknown session, slot or check is a 404", s do
    lost = "/api/sessions/lost-lantern/manage/blocked?slot=1&location=Boss"
    assert told(request(:get, lost, as: s.ada)) == {404, "NO_SESSION"}
    for slot <- [9, 4, "x"], do: assert(told(blocked(s, :mara, slot: slot)) == {404, "NO_SLOT"}, "#{slot}")
    assert told(blocked(s, :mara, location: "Attic")) == {404, "NOT_A_LOCATION"}
    assert blocked(s, :mara, location: "Chest B").status == 200
    assert [%BlockedRequest{location: 11}] = asked(s)
  end

  test "the same may look up where an item lies, and the items' names", s do
    assert SessionCast.each(s, :get, url("#{s.path}/manage/blocked/item", slot: 1, item: "Rope")) == @roles
    assert SessionCast.each(s, :get, url("#{s.path}/manage/blocked/items", slot: 1)) == @roles
    assert json(items(s, :stu)) == %{"items" => ["arrow", "Lamp", "Rope", "Sword"]}
    # Only the three lookups of an item asked the logic; the names didn't
    [first | others] = asked_items(s)
    assert length(others) == 2
    assert asked(s) == []
    assert Enum.map(first.slots, & &1.slot) == [1, 2, 3]
    assert {first.item, first.slot, first.locks.slot} == {102, 1, 4}
  end

  test "where an item lies names its slot and the checks only with the tick, with how many copies the seed has", s do
    plain = json(item(s, :stu))
    assert {plain["slot"], plain["slotName"], plain["game"], plain["placed"]} == {1, "Alice-HK", "APQuest", 2}
    need = plain["need"]
    assert {need["item"], need["playerName"], need["copies"]} == {"Rope", "Alice-HK", 1}
    # No check is the one asked about: none is named without the tick
    carol = at(need)
    assert {carol["slotName"], carol["location"]} == {"Carol", nil}
    [key] = carol["needs"]
    assert {key["item"], key["playerName"]} == {"Key to Carol", "Locks"}
    assert {at(key)["slotName"], at(key)["location"]} == {"Alice-HK", nil}
    assert json(item(s, :stu, checks: false)) == plain

    named = json(item(s, :mara, checks: true))
    assert at(named["need"])["location"] == "Chest A"
    assert named["need"] |> at() |> at() |> Map.fetch!("location") == "Chest B"

    # An item the seed hasn't for the slot: nothing to follow, passed on as the logic says
    :ok = answer_item(s, BlockedItemFound.to_json(%BlockedItemFound{item: %BlockedItem{item: 103, player: 1}}))
    none = json(item(s, :ada, item: "arrow"))
    assert {none["placed"], none["need"]["item"], none["need"]["at"]} == {0, "arrow", []}
  end

  test "no logic is a 409 for an item, as is no answer and a finished session, the names need no logic", s do
    :ok = logic(s, "stopped")
    assert told(item(s, :mara)) == {409, "LOGIC_NOT_RUNNING"}
    assert asked_items(s) == []
    assert items(s, :mara).status == 200
    :ok = logic(s, "running")
    :ok = answer_item(s, 404)
    assert told(item(s, :stu)) == {409, "LOGIC_NO_ANSWER"}
    :ok = SessionCast.finish(s)
    assert told(item(s, :ada)) == {409, "SESSION_FINISHED"}
    assert told(items(s, :ada)) == {409, "SESSION_FINISHED"}
  end

  test "an unknown session, slot or item is a 404 for an item and the names, a lock slot too", s do
    for rest <- ["/item?slot=1&item=Rope", "/items?slot=1"] do
      lost = request(:get, "/api/sessions/lost-lantern/manage/blocked#{rest}", as: s.ada)
      assert told(lost) == {404, "NO_SESSION"}, rest
    end

    for slot <- [9, 4, "x"] do
      assert told(item(s, :mara, slot: slot)) == {404, "NO_SLOT"}, "#{slot}"
      assert told(items(s, :mara, slot)) == {404, "NO_SLOT"}, "#{slot}"
    end

    for name <- ["Kite", "rope", ""], do: assert(told(item(s, :mara, item: name)) == {404, "NOT_AN_ITEM"}, name)
    assert asked_items(s) == []
    # An item of the slot's game: the logic is asked about its ID
    :ok = answer_item(s, BlockedItemFound.to_json(%BlockedItemFound{item: %BlockedItem{item: 101, player: 1}}))
    assert item(s, :mara, item: "Lamp").status == 200
    assert [%BlockedItemRequest{item: 101}] = asked_items(s)
  end

  test "only the nearest way is asked for where it says so, not with a full lookup", s do
    assert blocked(s, :stu, nearest: true).status == 200
    assert item(s, :stu, nearest: true).status == 200
    assert blocked(s, :stu, nearest: true, full: true).status == 202
    :ok = FullBlocked.settled(s.id)
    assert Enum.map(asked(s), &{&1.full, &1.nearest}) == [{false, true}, {true, false}]
    assert Enum.map(asked_items(s), & &1.nearest) == [true]
  end

  test "a full lookup is 202 with how long it has run while it is worked out, then the chain by names", s do
    plain = json(blocked(s, :mara))
    :ok = held(s)
    assert FullBlocked.running?(s.id)
    later = blocked(s, :mara, full: true)
    assert {later.status, json(later)["most"]} == {202, 300}
    assert json(later)["seconds"] in 0..60
    # The session's logic isn't asked about the available checks meanwhile: it would only wait
    _since = LiveRounds.logic_round(LiveSessions, LiveSessions.all(), s.client, %{})
    assert held_back(s) == 0

    :ok = release(s)
    refute FullBlocked.running?(s.id)
    done = blocked(s, :mara, full: true)
    assert {done.status, json(done)} == {200, plain}
    # Asked once, fully; what waited for it was asked once, after it was done
    assert Enum.map(asked(s), & &1.full) == [false, true]
    assert held_back(s) == 1
  end

  test "a second person joins the lookup, and the kept answer is named as the tick asks now", s do
    :ok = held(s)
    assert blocked(s, :stu, full: true, checks: true).status == 202
    :ok = release(s)
    named = blocked(s, :stu, full: true, checks: true)
    assert {named.status, at(json(named))["location"]} == {200, "Chest A"}
    plain = blocked(s, :ada, full: true, checks: false)
    assert {plain.status, at(json(plain))["location"]} == {200, nil}
    assert length(asked(s)) == 1
  end

  test "another question while a full lookup runs is 409 BLOCKED_FULL_BUSY, a done one is replaced at once", s do
    :ok = held(s)
    busy = {409, "BLOCKED_FULL_BUSY"}
    # Another full question, and a normal lookup of a check or an item: refused at once, the logic isn't asked
    assert told(blocked(s, :stu, location: "Chest B", full: true)) == busy
    assert told(item(s, :stu, full: true)) == busy
    assert told(blocked(s, :stu, location: "Chest B")) == busy
    assert told(item(s, :ada)) == busy
    assert {length(asked(s)), asked_items(s)} == {1, []}
    # The checks before it come first all the same
    assert told(blocked(s, :stu, location: "Attic")) == {404, "NOT_A_LOCATION"}
    :ok = release(s)
    # Done: a normal lookup asks the logic again, another full question starts its own at once
    assert blocked(s, :stu, location: "Chest B").status == 200
    assert blocked(s, :stu, location: "Chest B", full: true).status == 202
    :ok = FullBlocked.settled(s.id)
    assert Enum.map(asked(s), &{&1.location, &1.full}) == [{12, true}, {11, false}, {11, true}]
  end

  test "a full lookup without an answer is 409 once and goes, as does one whose logic stopped", s do
    :ok = answer(s, 404)
    assert blocked(s, :mara, full: true).status == 202
    :ok = FullBlocked.settled(s.id)
    assert told(blocked(s, :mara, full: true)) == {409, "LOGIC_NO_ANSWER"}
    # Gone: the same question asked again starts anew
    :ok = answer(s, BlockedCheck.to_json(StateFixtures.blocked_answer()))
    :ok = held(s)
    assert length(asked(s)) == 2
    # The logic stops while it is worked out: it ends without an answer, the logic isn't waited for
    :ok = logic(s, "stopped")
    :ok = FullBlocked.settled(s.id)
    refute FullBlocked.running?(s.id)
    :ok = logic(s, "running")
    assert told(blocked(s, :mara, full: true)) == {409, "LOGIC_NO_ANSWER"}
  end

  test "a full lookup goes on while the tracker isn't connected to the game server", s do
    connected = fn on -> PlayedSession.change(s.id, &SessionState.set_connected(&1, on)) end
    # None asked yet: it needs what every slot has now
    :ok = connected.(false)
    assert told(blocked(s, :mara, full: true)) == {409, "LOGIC_NOT_RUNNING"}
    :ok = connected.(true)
    :ok = held(s)
    :ok = connected.(false)
    assert blocked(s, :mara, full: true).status == 202
    # Longer than it looks whether the logic is still there
    Process.sleep(2_500)
    assert FullBlocked.running?(s.id)
    # Another question isn't asked without a connection
    assert told(blocked(s, :mara, full: true, location: "Chest B")) == {409, "LOGIC_NOT_RUNNING"}
    :ok = release(s)
    done = blocked(s, :mara, full: true)
    assert {done.status, json(done)["location"]} == {200, "Boss"}
    assert length(asked(s)) == 1
  end

  test "a full lookup is stopped by those who may ask, and the gateway is told", s do
    path = "#{s.path}/manage/blocked"
    :ok = FakeGateway.answer_with(s.gateway, "POST", logic_path(s, "stop-full"), 204)
    :ok = held(s)
    assert blocked(s, :stu, full: true).status == 202
    assert request(:delete, path, as: s.mara).status == 204
    refute FullBlocked.running?(s.id)
    assert FakeGateway.asked(s.gateway, "POST", "/internal/" <> logic_path(s, "stop-full")) == 1
    assert told(blocked(s, :stu, full: true)) == {409, "BLOCKED_FULL_STOPPED"}
    # None runs: nothing to stop, the gateway isn't told
    assert Enum.map(SessionCast.each(s, :delete, path), &elem(&1, 0)) == Enum.map(@roles, &no_content/1)
    assert FakeGateway.asked(s.gateway, "POST", "/internal/" <> logic_path(s, "stop-full")) == 1
    :ok = FakeGateway.release_answer(s.gateway, "POST", logic_path(s, "blocked"))
  end

  defp no_content({200, _code}), do: 204
  defp no_content({status, _code}), do: status

  test "a full lookup ends with its session", s do
    :ok = held(s)
    :ok = SessionCast.finish(s)
    :ok = FullBlocked.settled(s.id)
    refute FullBlocked.running?(s.id)
    assert told(blocked(s, :ada, full: true)) == {409, "SESSION_FINISHED"}
  end

  test "a kept answer is given while the state is the same, after a check the same question starts anew", s do
    assert blocked(s, :mara, full: true).status == 202
    :ok = FullBlocked.settled(s.id)
    assert blocked(s, :stu, full: true).status == 200
    assert length(asked(s)) == 1
    # The kept answer may be out of date
    :ok = checks(s, 11)
    assert blocked(s, :mara, full: true).status == 202
    :ok = FullBlocked.settled(s.id)
    assert [_first, again] = asked(s)
    assert Enum.find(again.slots, &(&1.slot == 2)).checked == [11]
    assert blocked(s, :mara, full: true).status == 200
    assert length(asked(s)) == 2
  end

  test "a check while the lookup is worked out doesn't cost its answer, kept for the state it was given for", s do
    :ok = held(s)
    :ok = checks(s, 11)
    assert blocked(s, :mara, full: true).status == 202
    :ok = release(s)
    # The first to ask after it is done gets the chain, and so does the next in the same state
    first = blocked(s, :mara, full: true)
    assert {first.status, json(first)["location"]} == {200, "Boss"}
    assert blocked(s, :stu, full: true, checks: true).status == 200
    assert [only] = asked(s)
    assert Enum.find(only.slots, &(&1.slot == 2)).checked == []
    # Something checked after it was given: asked anew
    :ok = checks(s, 12)
    assert blocked(s, :mara, full: true).status == 202
    :ok = FullBlocked.settled(s.id)
    assert length(asked(s)) == 2
  end

  test "the checks before a full lookup count each time, and where an item lies can be looked up fully", s do
    :ok = logic(s, "stopped")
    assert told(blocked(s, :mara, full: true)) == {409, "LOGIC_NOT_RUNNING"}
    assert told(blocked(s, :mara, location: "Attic", full: true)) == {404, "NOT_A_LOCATION"}
    assert told(blocked(s, :piet, full: true)) == @only_roles
    assert asked(s) == []
    refute FullBlocked.running?(s.id)
    :ok = logic(s, "running")
    assert item(s, :stu, full: true).status == 202
    :ok = FullBlocked.settled(s.id)
    found = item(s, :stu, full: true, checks: true)
    assert {found.status, at(json(found)["need"])["location"]} == {200, "Chest A"}
    assert [%BlockedItemRequest{full: true}] = asked_items(s)
  end
end
