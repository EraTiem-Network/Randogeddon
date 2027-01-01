defmodule Randogeddon.Tracker.Live.TrackerServiceTest do
  # A session's tracker against a stand-in MultiServer (Bandit on a free port): it connects as the room's first slot
  # with the room's password and asks the room-wide information, connects the other slots, takes their packets into
  # its state, connects again after a connection dropped, notes a refusal and waits while there is no game server.
  # Without the session's events (those are the database's: tracker_events_test.exs). Its waits' second is 20 ms
  use ExUnit.Case, async: true

  import Randogeddon.Tracker.StateFixtures, only: [connected: 3, item: 3]

  alias Randogeddon.Tracker.Live.TrackerService
  alias Randogeddon.Tracker.State.Feed
  alias Randogeddon.Tracker.State.Lines.CheatLine
  alias Randogeddon.Tracker.State.Room
  alias Randogeddon.Tracker.Test.StandInMultiServer

  @room ~s({"seed_name":"1234","slots":[{"slot":1,"name":"Alice","game":"APQuest","type":1},) <>
          ~s({"slot":2,"name":"Bob","game":"APQuest","type":1},{"slot":3,"name":"Link","game":"APQuest","type":2}]})

  # Alice: location 10 checked, 11 to 13 missing; Bob: 20 and 21 missing
  defp connected_frame("Alice"), do: JSON.encode!([connected(1, [10], [11, 12, 13])])
  defp connected_frame("Bob"), do: JSON.encode!([connected(2, [], [20, 21])])

  defp room, do: Room.parse(JSON.decode!(@room))

  defp start(server_opts \\ [], tracker_opts \\ []) do
    server = start_supervised!({StandInMultiServer, [test: self(), connected: &connected_frame/1] ++ server_opts})
    url = TrackerService.server_url("127.0.0.1", StandInMultiServer.port(server))

    opts =
      [session_id: "quiet-lake", room: &room/0, server_url: fn -> url end, room_password: fn -> "harbour" end]
      |> Keyword.merge(second_ms: 20, timeout: 5_000)
      |> Keyword.merge(tracker_opts)

    start_supervised!({TrackerService, opts})
  end

  # The connection of `name` through its handshake: its socket and its Connect
  defp connection_of(name) do
    assert_receive {:multi_server, :connect, socket, %{"name" => ^name} = connect}, 10_000
    {socket, connect}
  end

  defp packet_of(socket, cmd) do
    assert_receive {:multi_server, :packet, ^socket, %{"cmd" => ^cmd} = packet}, 10_000
    packet
  end

  # What `fun` asks of the tracker's state, once it is `expected` (asked again every 10 ms, 2 s at most)
  defp eventually(tracker, fun, expected, tries \\ 200) do
    value = TrackerService.read(tracker, fun)

    cond do
      value == expected ->
        value

      tries == 0 ->
        assert value == expected

      true ->
        Process.sleep(10)
        eventually(tracker, fun, expected, tries - 1)
    end
  end

  defp status_eventually(tracker, expected, tries \\ 200) do
    status = TrackerService.status(tracker)

    cond do
      Map.take(status, Map.keys(expected)) == expected ->
        status

      tries == 0 ->
        assert Map.take(status, Map.keys(expected)) == expected

      true ->
        Process.sleep(10)
        status_eventually(tracker, expected, tries - 1)
    end
  end

  test "connects as the first slot, asks the room-wide information and connects the other slots" do
    tracker = start()

    {alice, connect} = connection_of("Alice")
    assert connect["password"] == "harbour"
    assert connect["game"] == ""
    assert connect["uuid"] == "randogeddon-Alice"
    assert connect["items_handling"] == 7
    assert connect["slot_data"] == false
    assert connect["version"] == %{"major" => 0, "minor" => 6, "build" => 8, "class" => "Version"}
    # Without the session's events it hears the links itself
    assert connect["tags"] == ["Tracker" | Feed.link_tags()]

    assert packet_of(alice, "GetDataPackage")["games"] == ["APQuest", "Archipelago"]
    scouts = packet_of(alice, "LocationScouts")
    assert scouts == %{"cmd" => "LocationScouts", "locations" => [10, 11, 12, 13], "create_as_hint" => 0}
    keys = ["_read_hints_0_2", "_read_hints_0_1", "_read_client_status_0_2", "_read_client_status_0_1"]
    assert packet_of(alice, "SetNotify")["keys"] == keys
    assert packet_of(alice, "Get")["keys"] == keys

    {bob, bob_connect} = connection_of("Bob")
    assert bob_connect["tags"] == ["Tracker", "NoText"]
    assert packet_of(bob, "LocationScouts")["locations"] == [20, 21]
    # Only the primary connection asks the room-wide information
    refute_received {:multi_server, :packet, ^bob, %{"cmd" => "GetDataPackage"}}

    assert TrackerService.read(tracker, & &1.connected)
    assert TrackerService.status(tracker) == %{last_error: nil, last_error_refused: false, connected_once: true}
  end

  test "each connection's packets go to its slot" do
    tracker = start()
    {alice, _connect} = connection_of("Alice")
    {bob, _connect} = connection_of("Bob")

    send(bob, {:push, ~s([{"cmd":"ReceivedItems","index":0,"items":[#{item(100, 10, 1)}]}])})
    send(alice, {:push, ~s([{"cmd":"RoomUpdate","checked_locations":[11]}])})

    assert eventually(tracker, &Enum.map(&1.players[2].items, fn received -> received.item end), [100]) == [100]
    assert eventually(tracker, &Map.has_key?(&1.players[1].checked, 11), true)
    refute TrackerService.read(tracker, &Map.has_key?(&1.players[1].missing, 11))
  end

  test "says at once when the lock slot received something, no other slot" do
    test = self()
    slots = [{1, "Alice", "APQuest"}, {2, "Bob", "Lockageddon"}]

    room = %Room{
      seed_name: "1234",
      slots: for({n, name, game} <- slots, do: %Room.Slot{slot: n, name: name, game: game})
    }

    locks = fn name -> String.replace(connected_frame(name), ~s("name":"Bob","type":1), ~s("name":"Bob","type":1)) end
    _tracker = start([connected: locks], room: fn -> room end, on_key: fn -> send(test, :key) end)
    {alice, _connect} = connection_of("Alice")
    {bob, _connect} = connection_of("Bob")

    send(alice, {:push, ~s([{"cmd":"ReceivedItems","index":0,"items":[#{item(100, 11, 2)}]}])})
    refute_receive :key, 100
    send(bob, {:push, ~s([{"cmd":"ReceivedItems","index":0,"items":[#{item(100, 10, 1)}]}])})
    assert_receive :key, 2_000
  end

  test "connects again after its connection dropped, the other slots' too" do
    tracker = start()
    {alice, _connect} = connection_of("Alice")
    {bob, _connect} = connection_of("Bob")

    send(alice, :drop)
    {again, _connect} = connection_of("Alice")
    assert again != alice
    {bob_again, _connect} = connection_of("Bob")
    assert bob_again != bob
    assert status_eventually(tracker, %{last_error: nil, connected_once: true})
  end

  test "a slot's connection that dropped is connected again while the first one lasts" do
    _tracker = start()
    {alice, _connect} = connection_of("Alice")
    {bob, _connect} = connection_of("Bob")

    send(bob, :drop)
    {bob_again, _connect} = connection_of("Bob")
    assert bob_again != bob
    refute_received {:multi_server, :connect, _socket, %{"name" => "Alice"}}
    assert Process.alive?(alice)
  end

  test "a connection the game server refuses is noted for the dashboard" do
    tracker = start(refuse: true)
    _connection = connection_of("Alice")

    status_eventually(tracker, %{last_error: "InvalidSlot", last_error_refused: true, connected_once: false})
    refute TrackerService.read(tracker, & &1.connected)
  end

  test "waits while the game server isn't running, and while its slots aren't known" do
    tracker = start([], server_url: fn -> nil end)
    status_eventually(tracker, %{last_error: "the game server isn't running", last_error_refused: false})

    opts = [session_id: "empty-lake", room: fn -> nil end, server_url: fn -> "ws://127.0.0.1:1/" end]
    other = start_supervised!({TrackerService, opts}, id: :other)
    status_eventually(other, %{last_error: "no slots known yet (waiting for its room.json)"})
  end

  test "the state is read and changed through it, a function that raises raises in its caller" do
    tracker = start([], server_url: fn -> nil end)

    :ok = TrackerService.update(tracker, &%{&1 | hint_cost: 42})
    assert TrackerService.read(tracker, & &1.hint_cost) == 42
    assert TrackerService.get_and_update(tracker, &{&1.hint_cost, %{&1 | hint_cost: 7}}) == 42
    assert_raise ArgumentError, fn -> TrackerService.read(tracker, fn _s -> raise ArgumentError, "no" end) end
    assert TrackerService.read(tracker, & &1.hint_cost) == 7
  end

  test "without the session's events a cheat and a handout go straight into the state" do
    tracker = start([], server_url: fn -> nil end)
    line = %CheatLine{message: "Ada gave Bob a Sword", action: :item, by: "Ada"}

    :ok = TrackerService.cheat(tracker, line)
    :ok = TrackerService.handed_out(tracker, 77)

    messages = TrackerService.read(tracker, fn s -> Enum.map(s.events, & &1.message) end)
    assert "Ada gave Bob a Sword" in messages
    assert TrackerService.read(tracker, &Map.has_key?(&1.handouts_sent, 77))
  end
end
