defmodule Randogeddon.Tracker.Web.RangeRoutesTest do
  # The long lists by ranges through the real endpoint, against a real PostgreSQL (without TEST_DATABASE_URL left out)
  # and a fake gateway (over a dashboard kept from before the tracker's start, a live state's and a finished
  # session's): who may, by the share link too, what isn't there
  use ExUnit.Case, async: false

  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, request: 2, request: 3]

  alias Randogeddon.Core.Stores.FeedLines
  alias Randogeddon.Tracker.Sessions.Dashboards
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.Ranges
  alias Randogeddon.Tracker.State.Model.NetworkItem
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.Views.FeedEvent
  alias Randogeddon.Tracker.Test.PlayedSession
  alias Randogeddon.Tracker.Test.SessionCast
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database

  setup_all do: SessionHarness.start_database("tracker_range_routes")

  setup do: SessionCast.start()

  # A dashboard with 450 events and a slot with 120 items, 300 checks left (3 of them available) and 30 items sent
  defp keep_dashboard(s) do
    kept = %{"summary" => %{"events" => Enum.map(1..450, &event/1)}, "details" => [detail()]}
    Dashboards.put(LiveSessions, s.id, kept)
  end

  defp event(id) when rem(id, 10) == 0,
    do: %{"id" => id, "ts" => id, "type" => "chat", "slot" => 2, "flags" => 0, "message" => "line #{id}"}

  defp event(id) do
    flags = if rem(id, 3) == 0, do: 1, else: 0
    %{"id" => id, "ts" => id, "type" => "item", "sender" => 1, "receiver" => 1, "flags" => flags}
  end

  defp detail do
    %{
      "slot" => 1,
      "name" => "Alice",
      "game" => "Meadow Quest",
      "items" => Enum.map(1..120, &item("Item #{&1}", "from", "Spot #{&1}")),
      "missing" => Enum.map(1..300, &"Check #{&1}"),
      "availableLocations" => ["Check 2", "Check 5", "Check 7"],
      "sentItems" => Enum.map(1..30, &item("Gift #{&1}", "to", "Check #{&1}"))
    }
  end

  defp item(name, bob, location), do: %{"item" => name, bob => "Bob", "location" => location, "flags" => 0}

  # A question of Piet's: the answer's status and body
  defp ask(s, rest), do: request(:get, s.path <> rest, as: s.piet)

  defp ids(s, query) do
    range = json(ask(s, "/events?" <> query))
    {range["total"], range["from"], Enum.map(range["events"], & &1["id"])}
  end

  test "the feed is answered newest first, by ranges with the total", s do
    :ok = keep_dashboard(s)
    assert ids(s, "from=0&count=50") == {450, 0, Enum.to_list(450..401//-1)}
    assert ids(s, "from=400&count=100") == {450, 400, Enum.to_list(50..1//-1)}
    # Out of the list: its end; too many asked for: 200
    assert ids(s, "from=9999") == {450, 450, []}
    assert ids(s, "from=-3&count=2") == {450, 0, [450, 449]}
    assert {450, 0, rows} = ids(s, "count=100000")
    assert length(rows) == 200
    # What isn't a number is as if it weren't there
    assert ids(s, "from=first&count=2") == {450, 0, [450, 449]}
  end

  test "the feed's filters", s do
    :ok = keep_dashboard(s)
    assert ids(s, "slots=2&from=40&count=10") == {45, 40, [50, 40, 30, 20, 10]}
    assert {135, 0, _progression} = ids(s, "kind=progression")
    assert {1, 0, [450]} = ids(s, "q=line%20450")
    assert {450, 0, _both} = ids(s, "slots=1,2")
    assert {45, 0, _spaces} = ids(s, "slots=%202%20,x")
    # Slots asked for, none of them a number: nobody's
    assert ids(s, "slots=") == {0, 0, []}
    assert {450, 0, _all} = ids(s, "kind=nonsense")
  end

  test "the feed goes on with the lines in the database, back to the session's start", s do
    :ok = keep_dashboard(s)
    [{key, settings}] = :ets.lookup(LiveSessions, :"$config")
    true = :ets.insert(LiveSessions, {key, %{settings | lines: FeedLines}})
    # None there yet: those in memory
    assert ids(s, "count=2") == {450, 0, [450, 449]}

    # Up to 440, from before the 450 in memory on
    :ok = FeedLines.add(s.id, Enum.map(-599..440, &(&1 |> event() |> Ranges.line())))
    assert ids(s, "count=12") == {1050, 0, Enum.to_list(450..439//-1)}
    assert ids(s, "from=8&count=4") == {1050, 8, [442, 441, 440, 439]}
    assert ids(s, "from=1048") == {1050, 1048, [-598, -599]}
    assert ids(s, "from=9999") == {1050, 1050, []}
    # The filters over both
    assert ids(s, "slots=2&count=3") == {105, 0, [450, 440, 430]}
    assert ids(s, "slots=2&from=104") == {105, 104, [-590]}
    assert ids(s, "q=LINE&count=3") == {105, 0, [450, 440, 430]}
    assert ids(s, "q=LINE%204") == {7, 0, [450, 440, 430, 420, 410, 400, 40]}
    assert ids(s, "kind=other&q=LINE%2044") == {1, 0, [440]}
    assert {315, 0, _rows} = ids(s, "kind=progression")
    assert ids(s, "slots=") == {0, 0, []}
  end

  test "a slot's checks, available or the rest of the remaining ones", s do
    :ok = keep_dashboard(s)
    available = json(ask(s, "/player/1/checks?list=available"))
    assert available == %{"total" => 3, "from" => 0, "checks" => ["Check 2", "Check 5", "Check 7"]}

    missing = json(ask(s, "/player/1/checks?list=missing&from=290&count=50"))
    assert {missing["total"], missing["from"]} == {297, 290}
    assert missing["checks"] == Enum.map(294..300, &"Check #{&1}")
    assert json(ask(s, "/player/1/checks?list=missing&q=check%2029"))["total"] == 11
  end

  test "a slot's items, received newest first and sent", s do
    :ok = keep_dashboard(s)
    received = json(ask(s, "/player/1/items?list=received&count=2"))
    assert received["total"] == 120
    assert Enum.map(received["items"], & &1["item"]) == ["Item 120", "Item 119"]
    sent = json(ask(s, "/player/1/items?list=sent&q=gift%203"))
    assert Enum.map(sent["items"], & &1["item"]) == ["Gift 3", "Gift 30"]
    assert hd(sent["items"]) == %{"item" => "Gift 3", "to" => "Bob", "location" => "Check 3", "flags" => 0}
  end

  test "a list there isn't, a slot that isn't a number, no such slot", s do
    :ok = keep_dashboard(s)

    for rest <- ["1/checks?list=other", "1/checks", "1/items", "1/items?list=missing", "x/checks?list=available"] do
      answer = ask(s, "/player/#{rest}")
      assert {answer.status, answer.resp_body} == {400, ""}, rest
    end

    for rest <- ["9/checks?list=available", "9/items?list=sent"] do
      answer = ask(s, "/player/#{rest}")
      assert {answer.status, answer.resp_body} == {404, ""}, rest
    end
  end

  # Piet-HK checked Crossroads (its Mantis Claw is Piet-HK's own), Couch says hello, a cheat gives Piet-HK Geo
  defp play(s) do
    :ok = PlayedSession.play(s.id)

    :ok =
      PlayedSession.change(s.id, fn state ->
        claw = %NetworkItem{item: 101, location: 10, player: 1, flags: 1}

        events = [
          %FeedEvent{id: 3, ts: 3, type: :cheat, cheat: true, message: "Ada gave Geo to Piet-HK", cheat_by: "Ada"},
          %FeedEvent{id: 2, ts: 2, type: :chat, slot: 2, message: "Hello there"},
          %FeedEvent{id: 1, ts: 1, type: :item, sender: 1, receiver: 1, item: 101, location: 10, flags: 1}
        ]

        %{SessionState.update_player(state, 1, &%{&1 | items: [claw]}) | events: events}
      end)
  end

  @lists [
    "/events",
    "/player/1/checks?list=missing",
    "/player/1/checks?list=available",
    "/player/1/items?list=received",
    "/player/1/items?list=sent"
  ]

  defp bodies(path, as), do: Enum.map(@lists, &json(request(:get, path <> &1, as: as)))

  test "a live session's lists are its tracker's, the same for each of its people and by its share link", s do
    :ok = play(s)
    :ok = PlayedSession.counted_twice(s.id)
    [events, missing, available, received, sent] = bodies(s.path, s.piet)

    assert Enum.map(events["events"], & &1["id"]) == [3, 2, 1]
    assert %{"itemName" => "Mantis Claw", "locationName" => "Crossroads"} = List.last(events["events"])
    assert json(ask(s, "/events?q=mantis"))["total"] == 1
    # The pack counts Lake alone: the rest of the remaining ones is Chest
    assert available == %{"total" => 1, "from" => 0, "checks" => ["Lake"]}
    assert missing["checks"] == ["Chest"]
    claw = %{"item" => "Mantis Claw", "location" => "Crossroads", "flags" => 1}
    assert received["items"] == [Map.put(claw, "from", "Piet-HK")]
    assert sent["items"] == [Map.put(claw, "to", "Piet-HK")]

    for as <- [s.ada, s.mara, s.stu, s.paul, s.wim], do: assert(bodies(s.path, as) == bodies(s.path, s.piet))
    watched = SessionCast.share(s)
    assert bodies(watched, nil) == bodies(s.path, s.piet)

    # Off: nothing is told, as for a link there never was
    assert request(:delete, "#{s.path}/share", as: s.piet).status == 204

    for path <- [watched, "/api/watch/no-such-token"], list <- @lists do
      answer = request(:get, path <> list)
      assert {answer.status, answer.resp_body} == {404, ""}, path <> list
    end
  end

  test "the lists are for the session's people and Administrators", s do
    yes = {200, nil}

    for list <- @lists do
      told = SessionCast.each(s, :get, s.path <> list)
      assert told == [yes, yes, yes, yes, yes, yes, {403, "NOT_PART"}, {401, "NOT_LOGGED_IN"}], list
    end
  end

  test "a finished session's lists are its archive's", s do
    :ok = play(s)
    before = bodies(s.path, s.piet)
    :ok = SessionCast.finish(s)
    assert bodies(s.path, s.piet) == before
    assert bodies(SessionCast.share(s), nil) == before
  end
end
