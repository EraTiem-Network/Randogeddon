defmodule Randogeddon.Tracker.Live.TrackerEventsTest do
  # A session's tracker with its events and its baseline in a real PostgreSQL (without TEST_DATABASE_URL left out):
  # a cheat and a handout are written among the session's events and taken back from there, the gateway's events are
  # followed as they come, everything is replayed when the tracker starts again, and the history file of before is
  # imported once as the baseline. No game server runs: the connection is another test's (tracker_service_test.exs)
  use ExUnit.Case, async: false

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.Stores.SessionEvents
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.SessionSnapshots
  alias Randogeddon.Core.TestDatabase
  alias Randogeddon.Tracker.Live.TrackerService
  alias Randogeddon.Tracker.State.Lines.CheatLine

  @moduletag :database
  @moduletag :tmp_dir

  @room ~s({"seed_name":"1234","slots":[{"slot":1,"name":"Alice","game":"APQuest","type":1},) <>
          ~s({"slot":2,"name":"Bob","game":"APQuest","type":1}]})

  setup_all do
    if TestDatabase.url() == "" do
      :ok
    else
      name = TestDatabase.create_empty("tracker_events")
      on_exit(fn -> TestDatabase.drop_database(name) end)
      :ok = TestDatabase.apply_migrations(name)
      {:ok, connect} = DatabaseConfig.connect(TestDatabase.owner_config(name))
      Repo.put_connect_options(Database.repo_options(connect, 4))
      start_supervised!(Repo)
      :ok
    end
  end

  # A session of its own for each test, its room.json in the test's folder
  defp session(context, id) do
    assert SessionSetup.create(id, "seed-#{id}", "0.6.8", "{}", %{})
    room_json = Path.join(context.tmp_dir, "room.json")
    :ok = File.write(room_json, @room)
    room_json
  end

  # Its history brought back before this returns (a call waits for it)
  defp start(id, room_json, opts \\ []) do
    {child, opts} = Keyword.pop(opts, :child, :tracker)

    base = [
      session_id: id,
      room_json: room_json,
      events: SessionEvents,
      snapshots: SessionSnapshots,
      server_url: fn -> nil end,
      second_ms: 20
    ]

    tracker = start_supervised!({TrackerService, Keyword.merge(base, opts)}, id: child)
    _status = TrackerService.status(tracker)
    tracker
  end

  defp messages(tracker), do: TrackerService.read(tracker, fn s -> Enum.map(s.events, & &1.message) end)

  # What `fun` asks of the tracker, once `check` holds for it (asked again every 10 ms, 2 s at most)
  defp eventually(tracker, fun, check, tries \\ 200) do
    value = fun.(tracker)

    cond do
      check.(value) ->
        value

      tries == 0 ->
        flunk("not reached: #{inspect(value)}")

      true ->
        Process.sleep(10)
        eventually(tracker, fun, check, tries - 1)
    end
  end

  test "a cheat is written among the session's events and taken back from there", context do
    room_json = session(context, "cheating-crane")
    tracker = start("cheating-crane", room_json)

    :ok = TrackerService.cheat(tracker, %CheatLine{message: "Ada gave Bob a Sword", action: :item, by: "Ada"})
    [event] = SessionEvents.read_after("cheating-crane", 0)
    assert event.kind == "cheat"
    assert JSON.decode!(event.packet)["message"] == "Ada gave Bob a Sword"

    # Read back once a second (here 20 ms), once
    eventually(tracker, &messages/1, &("Ada gave Bob a Sword" in &1))
    assert TrackerService.read(tracker, & &1.server_cursor) == event.id
    Process.sleep(100)
    assert Enum.count(messages(tracker), &(&1 == "Ada gave Bob a Sword")) == 1
  end

  test "a handout is kept and marked at once", context do
    room_json = session(context, "handing-heron")
    tracker = start("handing-heron", room_json)

    :ok = TrackerService.handed_out(tracker, 77)
    assert TrackerService.read(tracker, &Map.has_key?(&1.handouts_sent, 77))
    assert [%{kind: "handout", packet: ~s({"location":77})}] = SessionEvents.read_after("handing-heron", 0)
  end

  test "the gateway's events are followed as they come and replayed when the tracker starts again", context do
    room_json = session(context, "replayed-raven")
    tracker = start("replayed-raven", room_json)

    :ok = SessionEvents.append("replayed-raven", 1_000, :start)
    chat = ~s({"cmd":"PrintJSON","type":"Chat","team":0,"slot":1,"message":"hello","data":[{"text":"Alice: hello"}]})
    :ok = SessionEvents.append("replayed-raven", 2_000, :packet, chat)
    :ok = TrackerService.cheat(tracker, %CheatLine{message: "Ada gave Bob a Sword", action: :item, by: "Ada"})

    seen = eventually(tracker, &messages/1, &("Ada gave Bob a Sword" in &1 and "hello" in &1))
    cursor = TrackerService.read(tracker, & &1.server_cursor)
    :ok = stop_supervised(:tracker)

    # Nothing kept but the events: the same feed again, from the room's slots and the events
    again = start("replayed-raven", room_json, child: :again)
    assert eventually(again, &messages/1, &(length(&1) == length(seen))) == seen
    assert TrackerService.read(again, & &1.server_cursor) == cursor
  end

  test "the history file of before is imported once as the baseline", context do
    room_json = session(context, "historic-hare")
    history = Path.join(context.tmp_dir, "history.json")
    :ok = File.write(history, ~s({"seed_name":"1234"}))

    _tracker = start("historic-hare", room_json, history: history)
    assert SessionSnapshots.baseline("historic-hare") == ~s({"seed_name":"1234"})

    # Read from the database from now on, not from the file
    :ok = File.write(history, ~s({"seed_name":"5678"}))
    :ok = stop_supervised(:tracker)
    _again = start("historic-hare", room_json, history: history, child: :again)
    assert SessionSnapshots.baseline("historic-hare") == ~s({"seed_name":"1234"})
  end
end
