defmodule Randogeddon.Tracker.Cheats.CheatingTest do
  # A cheat from its request to its records, with a tracker that knows its slots, a spoiler log and a game server of the
  # test's own, against a real PostgreSQL (without TEST_DATABASE_URL left out): which command goes, what is kept before
  # it and only after it, what a refused one leaves (nothing), what a hint gives away. The processes have the
  # application's names: not async
  use ExUnit.Case, async: false

  alias Plug.Conn
  alias Randogeddon.Core.Stores.CheatLog.CheatEntry
  alias Randogeddon.Tracker.Cheats.Cheating
  alias Randogeddon.Tracker.Cheats.CheatPick
  alias Randogeddon.Tracker.Cheats.CheatRequest
  alias Randogeddon.Tracker.Cheats.Offers
  alias Randogeddon.Tracker.Cheats.Source
  alias Randogeddon.Tracker.Cheats.Support
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Spoiler.Logs
  alias Randogeddon.Tracker.Test.FakeGateway
  alias Randogeddon.Tracker.Test.PlayedSession
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database

  @ada %{name: "Ada", role: "administrator"}

  setup_all do: SessionHarness.start_database("tracker_cheating")

  setup do
    parts = SessionHarness.start_sessions()
    [mara, piet] = for name <- ~w(Mara Piet), do: SessionHarness.account("#{name}#{parts.n}")
    id = SessionHarness.session(parts, "otter-#{parts.n}", mara, piet)
    :ok = PlayedSession.play(id)
    Map.put(parts, :id, id)
  end

  # The cheats with a game server that answers a command as `take` says (the status), each told to the test; `log`: the
  # spoiler log (`nil`: none). The chance is always the first
  defp source(log \\ PlayedSession.log(), take \\ fn _line -> 204 end) do
    me = self()

    plug = fn conn ->
      {:ok, body, conn} = Conn.read_body(conn)

      {status, answer} =
        case {conn.method, conn.request_path |> String.split("/") |> List.last()} do
          {"GET", "spoiler"} -> spoiler(log)
          {"POST", "command"} -> {taken(me, JSON.decode!(body)["line"], take), ""}
          {"GET", "server"} -> {200, ~s({"status":"running","restarts":0})}
        end

      Conn.send_resp(conn, status, answer)
    end

    %Source{client: GameServerClient.new("http://gateway.test", "token", plug: plug), chance: fn _count -> 0 end}
  end

  defp spoiler(nil), do: {404, ""}
  defp spoiler(log), do: {200, log}

  defp taken(test, line, take) do
    send(test, {:command, line})
    take.(line)
  end

  defp request(action, slot, more \\ []), do: struct!(%CheatRequest{action: action, slot: slot}, more)

  # Ada's cheat, with hints allowed
  defp run(source, id, request), do: Cheating.run(source, id, request, @ada, free_hints: true)

  # The commands sent since the last look
  defp commands do
    receive do
      {:command, line} -> [line | commands()]
    after
      0 -> []
    end
  end

  # A refused cheat: its status and problem; nothing of it is sent, logged or shown
  defp refused(source, id, request) do
    before = {length(PlayedSession.feed(id)), length(PlayedSession.logged(id))}
    refused = SessionHarness.refused(fn -> run(source, id, request) end)
    assert {length(PlayedSession.feed(id)), length(PlayedSession.logged(id))} == before
    assert commands() == []
    refused
  end

  test "a location's check is kept before the command goes, its log and feed line come only after it", %{id: id} do
    me = self()

    take = fn _line ->
      due = PlayedSession.state(id, & &1.cheat_sends)
      send(me, {:at_the_command, due, PlayedSession.feed(id), PlayedSession.logged(id)})
      204
    end

    :ok = run(source(nil, take), id, request(:location, "Piet-HK", value: "Lake"))
    assert commands() == [~S(/send_locations "Piet-HK" 11)]
    assert_received {:at_the_command, %{1 => %{11 => true}}, [], []}

    assert [line] = PlayedSession.feed(id)
    assert line.message == "Ada checked Lake in Piet-HK"
    assert {line.cheat_by, line.cheat_role, line.cheat_slot} == {"Ada", "administrator", "Piet-HK"}
    assert [%CheatEntry{action: "LOCATION", slot_name: "Piet-HK", value: "Lake", count: 1}] = PlayedSession.logged(id)
  end

  test "a release's own checks are kept before it goes, a collect's where the spoiler log says them", %{id: id} do
    me = self()

    take = fn _line ->
      send(me, {:due, PlayedSession.state(id, & &1.cheat_sends)})
      204
    end

    # Summit and Town hold nothing for Couch itself: only its own Strawberry; without a log nothing is known
    :ok = run(source(nil, take), id, request(:collect, "Couch"))
    assert_received {:due, due} when due == %{}
    :ok = run(source(PlayedSession.log(), take), id, request(:collect, "Couch"))
    assert_received {:due, %{2 => own}}
    assert Map.keys(own) == [22]

    :ok = run(source(nil, take), id, request(:release, "Piet-HK"))
    assert_received {:due, %{1 => left}}
    assert Map.keys(left) == [11, 12]
    assert commands() == ["/collect Couch", "/collect Couch", "/release Piet-HK"]
  end

  test "with the game server stopped nothing is recorded", %{id: id} do
    stopped = source(nil, fn _line -> 409 end)
    picks = [%CheatPick{value: "Geo", count: 2}, %CheatPick{value: "Mantis Claw"}]

    for request <- [
          request(:item, "Piet-HK", value: "Geo"),
          request(:location, "Piet-HK", value: "Lake"),
          request(:release, "Couch"),
          request(:item, "Piet-HK", picks: picks)
        ] do
      assert SessionHarness.refused(fn -> run(stopped, id, request) end) == {409, :server_not_running}
    end

    # Each stopped at its first command
    assert length(commands()) == 4
    assert PlayedSession.feed(id) == []
    assert PlayedSession.logged(id) == []
  end

  test "names that would end their word stay one word of the console", %{id: id} do
    hostile = PlayedSession.hostile()
    source = source(nil)
    # The value as someone types it: without the space at its end
    :ok = run(source, id, request(:hint_location, "Couch", value: String.trim(hostile)))
    :ok = run(source, id, request(:location, "Couch", value: hostile))
    assert commands() == [~S(/hint_location "Couch" "The \"End\"\\ "), ~S(/send_locations "Couch" 22)]

    # What isn't one of the list's never gets there
    for value <- ["Lake\"\n/exit", "/exit", "", nil], action <- [:item, :location, :hint, :hint_location] do
      assert {400, problem} = refused(source, id, request(action, "Piet-HK", value: value))
      assert problem in [:not_an_item, :not_a_location]
    end

    for slot <- ["Piet-HK\n/exit", "", "Locks"] do
      assert refused(source, id, request(:release, slot)) == {400, :no_slot}
    end
  end

  test "a slot named by its number, a location checked to the slot", %{id: id} do
    source = source()
    :ok = run(source, id, request(:item, "an alias", value: "Geo", number: 1))
    # Lake holds a Strawberry for Couch: checked in Piet-HK's world and logged there
    :ok = run(source, id, request(:location, "Couch", value: "Lake", from: "Piet-HK"))
    assert commands() == [~S(/send "Piet-HK" "Geo"), ~S(/send_locations "Piet-HK" 11)]
    assert Enum.map(PlayedSession.logged(id), & &1.slot_name) == ["Piet-HK", "Piet-HK"]

    # Not one that holds nothing for it, not its number as a name
    not_there = request(:location, "Couch", value: "Chest", from: "Piet-HK")
    assert refused(source, id, not_there) == {400, :not_a_location}
    assert refused(source, id, request(:item, "Piet-HK", value: "Geo", number: 9)) == {400, :no_slot}
  end

  test "a hint of only the slot never says where, and names each copy once", %{id: id} do
    source = source()
    hint = request(:hint, "Piet-HK", value: "Mantis Claw")
    :ok = run(source, id, hint)
    # The one copy that isn't checked: Couch's Summit
    assert commands() == ["Hint: Piet-HK's Mantis Claw is somewhere in Couch's world."]
    assert [%{message: "Ada hinted Mantis Claw for Piet-HK"} = line] = PlayedSession.feed(id)
    refute inspect(line) =~ "Summit"
    refute inspect(PlayedSession.logged(id)) =~ "Summit"

    refused = refusal(fn -> run(source, id, hint) end)
    assert refused.problem == :no_unhinted_copy
    refute inspect(refused) =~ "Summit"
    assert commands() == []

    # With its location: Archipelago's hint of that location
    :ok = run(source, id, %{hint | detail: :location})
    assert commands() == [~S(/hint_location "Couch" "Summit")]
  end

  defp refusal(step), do: assert_raise(SessionProblemError, step).refusal

  test "the next copy in the playthrough waits until the spoiler log has it", s do
    next = request(:hint, "Piet-HK", value: "Mantis Claw", pick: :next, detail: :location)
    :ok = FakeGateway.completing(s.gateway, s.id, 1)
    :ok = LiveSessions.refresh()
    assert refused(source(), s.id, next) == {409, :playthrough_not_yet}

    :ok = FakeGateway.completing(s.gateway, s.id, nil)
    :ok = LiveSessions.refresh()
    :ok = run(source(), s.id, next)
    assert commands() == [~S(/hint_location "Couch" "Summit")]
  end

  test "without the placements a hint is Archipelago's own", %{id: id} do
    :ok = run(source(nil), id, request(:hint, "Piet-HK", value: "Mantis Claw"))
    assert commands() == [~S(/hint "Piet-HK" "Mantis Claw")]
  end

  test "a session without the cheats' hints refuses them, but not support", %{id: id} do
    hint = request(:hint, "Piet-HK", value: "Geo")
    source = source()
    refute Offers.view(source, id).cheat_hints
    assert SessionHarness.refused(fn -> Cheating.run(source, id, hint, @ada) end) == {403, :no_cheat_hints}
    assert commands() == []

    assert Support.view(source, id).cheat_hints
    :ok = Support.run(source, id, hint, "Stu")
    assert ["Hint: " <> _line] = commands()
    assert [%{message: "Stu (support) hinted Geo for Piet-HK"}] = PlayedSession.feed(id)

    for action <- [:release, :collect] do
      release = request(action, "Piet-HK")
      assert SessionHarness.refused(fn -> Support.run(source, id, release, "Stu") end) == {403, :support_cant}
    end

    assert commands() == []
  end

  test "a locked slot's key: hinted by its world alone or with its location, checked, given", %{id: id} do
    source = source()

    assert Offers.view(source, id).locked == [
             %{slot: "Couch", key: "World Key 1", key_location: "Chest", key_world: "Piet-HK"}
           ]

    :ok = run(source, id, request(:key_hint, "Couch"))
    assert commands() == ["Hint: the key to Couch is somewhere in Piet-HK's world."]
    refute inspect(PlayedSession.feed(id)) =~ "Chest"
    refute inspect(PlayedSession.logged(id)) =~ "Chest"
    assert refused(source, id, request(:key_hint, "Couch")) == {409, :no_unhinted_copy}

    :ok = run(source, id, request(:key_hint, "Couch", detail: :location))
    :ok = run(source, id, request(:key_location, "Couch"))
    :ok = run(source, id, request(:unlock, "Couch"))
    check = ~S(/send_location "Piet-HK" "Chest")
    assert commands() == [~S(/hint_location "Piet-HK" "Chest"), check, check]
    assert List.last(PlayedSession.feed(id)).message == "Ada unlocked Couch (its key at Chest (in Piet-HK))"

    # One that isn't locked
    assert refused(source, id, request(:unlock, "Piet-HK")) == {409, :no_slot}
  end

  test "without the placements a key is given, but its place is never said", %{id: id} do
    source = source(nil)

    for detail <- [:slot, :location] do
      assert refused(source, id, request(:key_hint, "Couch", detail: detail)) == {409, :not_a_location}
    end

    assert refused(source, id, request(:key_location, "Couch")) == {409, :not_a_location}
    :ok = run(source, id, request(:unlock, "Couch"))
    assert commands() == [~S(/send "Locks" "World Key 1")]
  end

  test "several at once are logged once, and what went before the game server stopped is kept", %{id: id} do
    places = [%CheatPick{value: "Lake"}, %CheatPick{value: "Summit", slot: "Couch"}]
    :ok = run(source(), id, request(:location, "Piet-HK", picks: places))
    assert commands() == [~S(/send_locations "Piet-HK" 11), ~S(/send_locations "Couch" 20)]
    assert PlayedSession.state(id, & &1.cheat_sends) == %{1 => %{11 => true}, 2 => %{20 => true}}
    assert [%{message: "Ada checked Piet-HK · Lake, Couch · Summit in Piet-HK, Couch"}] = PlayedSession.feed(id)
    assert [%CheatEntry{count: 2, values: ["Piet-HK · Lake", "Couch · Summit"]}] = PlayedSession.logged(id)

    # The second command isn't taken any more
    sent = :counters.new(1, [])

    take = fn _line ->
      :ok = :counters.add(sent, 1, 1)
      if :counters.get(sent, 1) == 1, do: 204, else: 409
    end

    items = [%CheatPick{value: "Geo", count: 3}]
    stopped = fn -> run(source(nil, take), id, request(:item, "Piet-HK", picks: items)) end
    assert SessionHarness.refused(stopped) == {409, :server_not_running}
    assert length(commands()) == 2
    assert List.last(PlayedSession.feed(id)).message == "Ada gave Geo to Piet-HK"
    assert [%CheatEntry{action: "ITEM", value: "Geo", count: 1, values: []}, _places] = PlayedSession.logged(id)
  end

  test "a cheat for several that has one wrong sends nothing", %{id: id} do
    source = source()
    geo = %CheatPick{value: "Geo"}

    for {action, pick, problem} <- [
          {:item, %CheatPick{value: "Nothing"}, {400, :not_an_item}},
          {:item, %CheatPick{value: "Geo", count: 100}, {400, :cheat_copies}},
          {:item, %CheatPick{value: "Geo", number: 9}, {400, :no_slot}},
          {:release, geo, {400, :cheat_picks_action}}
        ] do
      assert refused(source, id, request(action, "Piet-HK", picks: [geo, pick])) == problem
    end

    # One of one copy goes as the single cheat
    :ok = run(source, id, request(:item, "Piet-HK", picks: [geo]))
    assert [%CheatEntry{count: 1, values: []}] = PlayedSession.logged(id)
  end

  test "what a slot can be given, with and without the placements", %{id: id} do
    names = Offers.names(source(), id, "Piet-HK")
    assert names.items == ["Geo", "Mantis Claw"]
    assert names.locations == ["Chest", "Lake"]
    assert names.placements_known

    assert names.incoming == [
             %{location: "Town", world: "Couch", item: "Geo"},
             %{location: "Summit", world: "Couch", item: "Mantis Claw"}
           ]

    assert names.hint_items == ["Geo", "Mantis Claw"]
    assert names.item_copies == %{"Geo" => 1, "Mantis Claw" => 2}
    assert names.hint_locations == ["Chest", "Lake"]
    # The tracker isn't connected to a game server
    assert {names.available_locations, names.available_unknown} == {nil, :not_running}

    # Hinted by its slot alone: still to be hinted with its location
    :ok = run(source(), id, request(:hint, "Piet-HK", value: "Mantis Claw"))
    names = Offers.names(source(), id, "Piet-HK")
    assert {names.hint_items, names.slot_hint_items} == {["Geo", "Mantis Claw"], ["Geo"]}

    # Without the placements only what the tracker knows
    :ok = Logs.forget(id)
    names = Offers.names(source(nil), id, "Piet-HK")
    assert {names.placements_known, names.incoming, names.hint_items} == {false, [], ["Geo", "Mantis Claw"]}
    assert SessionHarness.refused(fn -> Offers.names(source(nil), id, "Locks") end) == {404, :no_slot}
  end
end
