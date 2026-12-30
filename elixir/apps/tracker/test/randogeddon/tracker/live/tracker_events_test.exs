defmodule Randogeddon.Tracker.Live.TrackerEventsTest do
  # A session's tracker with its events and its baseline in a real PostgreSQL (without TEST_DATABASE_URL left out):
  # a cheat and a handout are written among the session's events and taken back from there, the gateway's events are
  # followed as they come, everything is replayed when the tracker starts again, the
  # feed's lines are kept. No game server runs: the connection is another test's (tracker_service_test.exs)
  use ExUnit.Case, async: false

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.Stores.FeedLines
  alias Randogeddon.Core.Stores.SessionEvents
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.SessionSnapshots
  alias Randogeddon.Core.TestDatabase
  alias Randogeddon.Tracker.Live.TrackerService
  alias Randogeddon.Tracker.State.Lines.CheatLine
  alias Randogeddon.Tracker.State.Room
  alias Randogeddon.Tracker.State.SessionState

  @moduletag :database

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

  # A session of its own for each test
  defp session(id) do
    assert SessionSetup.create(id, "seed-#{id}", "0.6.8", "{}", %{})
    id
  end

  # Its history brought back before this returns (a call waits for it)
  defp start(id, opts \\ []) do
    {child, opts} = Keyword.pop(opts, :child, :tracker)

    base = [
      session_id: id,
      room: fn -> Room.parse(JSON.decode!(@room)) end,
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

  test "a cheat is written among the session's events and taken back from there" do
    id = session("cheating-crane")
    tracker = start(id)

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

  test "a handout is kept and marked at once" do
    id = session("handing-heron")
    tracker = start(id)

    :ok = TrackerService.handed_out(tracker, 77)
    assert TrackerService.read(tracker, &Map.has_key?(&1.handouts_sent, 77))
    assert [%{kind: "handout", packet: ~s({"location":77})}] = SessionEvents.read_after("handing-heron", 0)
  end

  test "the gateway's events are followed as they come and replayed when the tracker starts again" do
    id = session("replayed-raven")
    tracker = start(id)

    :ok = SessionEvents.append("replayed-raven", 1_000, :start)
    chat = ~s({"cmd":"PrintJSON","type":"Chat","team":0,"slot":1,"message":"hello","data":[{"text":"Alice: hello"}]})
    :ok = SessionEvents.append("replayed-raven", 2_000, :packet, chat)
    :ok = TrackerService.cheat(tracker, %CheatLine{message: "Ada gave Bob a Sword", action: :item, by: "Ada"})

    seen = eventually(tracker, &messages/1, &("Ada gave Bob a Sword" in &1 and "hello" in &1))
    cursor = TrackerService.read(tracker, & &1.server_cursor)
    :ok = stop_supervised(:tracker)

    # Nothing kept but the events: the same feed again, from the room's slots and the events
    again = start(id, child: :again)
    assert eventually(again, &messages/1, &(length(&1) == length(seen))) == seen
    assert TrackerService.read(again, & &1.server_cursor) == cursor
  end

  @names %{
    "data" => %{"games" => %{"APQuest" => %{"item_name_to_id" => %{"Sword" => 5}, "location_name_to_id" => %{}}}}
  }
  @any %{slots: nil, types: nil, progression: false, query: ""}

  defp say(id, numbers) do
    for n <- numbers do
      chat = %{cmd: "PrintJSON", type: "Chat", team: 0, slot: rem(n, 2) + 1, message: "Line #{n}"}
      # One with a clock that was wrong
      :ok = SessionEvents.append(id, if(n == 650, do: 5, else: n), :packet, JSON.encode!(chat))
    end
  end

  defp kept(id), do: id |> FeedLines.page(1_000_000, @any, 0, 2_000) |> Enum.map(&JSON.decode!/1)
  defp name(tracker), do: TrackerService.update(tracker, &SessionState.on_data_package(&1, @names))

  test "the feed's lines are written once their names are known, those of before filled in, none twice" do
    id = session("written-wren")
    say(id, 1..700)
    tracker = start(id, lines: FeedLines)
    eventually(tracker, fn tracker -> TrackerService.read(tracker, & &1.event_seq) end, &(&1 == 700))
    # No names yet: nothing is written
    Process.sleep(60)
    assert FeedLines.last(id) == nil

    :ok = name(tracker)
    eventually(tracker, fn _tracker -> FeedLines.last(id) end, &(&1 == 700))
    lines = kept(id)
    assert Enum.map(lines, & &1["message"]) == Enum.map(700..1//-1, &"Line #{&1}")
    assert Enum.map(lines, & &1["id"]) == Enum.to_list(700..1//-1)
    assert %{"playerName" => "Bob", "slot" => 2} = hd(tl(lines))

    say(id, 701..702)
    eventually(tracker, fn _tracker -> FeedLines.last(id) end, &(&1 == 702))
    :ok = stop_supervised(:tracker)

    # Started again (everything replayed, no baseline kept): only the new ones come to them
    say(id, 703..703)
    again = start(id, child: :again, lines: FeedLines)
    :ok = name(again)
    eventually(again, fn _tracker -> FeedLines.last(id) end, &(&1 == 703))
    assert length(kept(id)) == 703
  end

  test "the lines are found by slot, kind and text, any case" do
    id = session("filtered-finch")
    line = %{id: 1, type: "chat", progression: false, slots: [2], texts: ["Grüße, 100%"], json: "a"}
    item = %{id: -4, type: "item", progression: true, slots: [1, 3], texts: ["Sword", "Bob"], json: "b"}
    :ok = FeedLines.add(id, [line, item])
    :ok = FeedLines.add(id, [%{line | json: "again"}])
    found = fn filter -> FeedLines.page(id, 1, Map.merge(@any, filter), 0, 10) end

    assert found.(%{}) == ["a", "b"]
    assert found.(%{slots: [3, 9]}) == ["b"]
    assert found.(%{slots: []}) == []
    assert found.(%{types: ["chat"]}) == ["a"]
    assert found.(%{progression: true}) == ["b"]
    assert found.(%{query: "GRÜSSE"}) == []
    assert found.(%{query: "GRÜßE, 100%"}) == ["a"]
    assert found.(%{query: "sword"}) == ["b"]
    assert FeedLines.count(id, 0, @any) == 1
    assert FeedLines.last("no-such") == nil
    _deleted = SessionSetup.delete("seed-#{id}")
    assert FeedLines.last(id) == nil
  end
end
