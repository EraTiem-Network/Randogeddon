defmodule Randogeddon.Tracker.State.LocksTest do
  # SessionStateTest.kt, its last part: locked worlds (World Locks, Lockageddon) and their keys, the key locations
  # handed out, a slot's last items of its pack, the logic's keys, play time and the state kept while running
  use ExUnit.Case, async: true

  import Randogeddon.Tracker.StateFixtures

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.AvailableAnswer
  alias Randogeddon.Core.Models.LocksFound
  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Tracker.State.Feed
  alias Randogeddon.Tracker.State.Kept
  alias Randogeddon.Tracker.State.Lines.CheatLine
  alias Randogeddon.Tracker.State.Lines.SlotHint
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.State.Names
  alias Randogeddon.Tracker.State.Output
  alias Randogeddon.Tracker.State.Queries
  alias Randogeddon.Tracker.State.Room
  alias Randogeddon.Tracker.State.Rounds
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.ViewJson
  alias Randogeddon.Tracker.State.Views.Handout

  @both {:live, %{judged: ["Chest A", "Chest B"], reachable: ["Chest A", "Chest B"]}}
  @open {"APQuest", ["Chest A", "Chest B"]}

  defp print(s, text, at), do: Feed.on_print_json(s, json(text), at)
  defp event(s, id, at, kind, payload), do: SessionState.on_server_event(s, id, at, kind, payload)
  defp player(s, slot), do: SessionState.player(s, slot)
  defp detail(s, slot), do: Output.player_detail(s, slot)
  defp locks(s), do: s |> summary() |> Map.fetch!(:players) |> Map.new(&{&1.name, &1.lock})
  defp lock_of(s, name), do: Map.fetch!(locks(s), name)
  defp due(s), do: Enum.map(Queries.handouts_due(s), & &1.location)
  defp pack_pair(s, slot), do: {card(s, slot).available, card(s, slot).available_pack}

  # Ada's hint where the key to `slot` is: in `finder`'s world
  defp key_hint(slot, finder, hint) do
    %CheatLine{
      message: "Ada hinted where the key to #{slot} is: in #{finder}",
      action: :key_hint,
      by: "Ada",
      role: "administrator",
      slot: slot,
      value: "in #{finder}",
      slot_hint: hint
    }
  end

  defp found_key(s, items) do
    SessionState.on_received_items(s, 4, json(~s({"index":0,"items":[#{Enum.join(items, ",")}]})))
  end

  test "a key hinted by its slot alone is a row and a lock hint without its location, and stays so after a restart" do
    s = locked_session()
    hint = Queries.slot_hint_of(s, "Locks", "Bob", "World Key 1", "Chest B")
    assert hint == %SlotHint{receiver: 4, finder: 3, item: 7_400_000, location: 11}
    assert Feed.chat_line_of(s, hint) == "Hint: the key to Alice-Locked is somewhere in Bob's world."
    assert Queries.keys_to(s, "Alice-Locked") == ["World Key 1"]
    s = Feed.on_cheat(s, key_hint("Alice-Locked", "Bob", hint), 5)
    [row] = Output.render_hints(s)
    assert row.slot_only
    assert [row.location, row.location_name] == [0, ""]
    names = [Names.display_item_name(s, 7_400_000, 4), "Bob", "Alice-Locked"]
    assert [row.item_name, row.finder_name, row.receiver_name] == names
    assert Queries.slot_hinted_locations(s) == %{"Bob" => ["Chest B"]}
    assert Queries.hinted_locations(s) == %{}
    summary = summary(s)
    lock = lock_of(s, "Alice-Locked")
    refute lock.unlocked
    assert [lock.hint_slot, lock.hint_location, lock.hinted_at] == ["Bob", nil, "Bob"]
    assert s |> Queries.locked_slots() |> Enum.map(&elem(&1, 0)) == ["Alice-Locked"]
    # Nothing sent out has its location
    refute sent(summary) =~ "Chest B"

    # After a restart: from the state kept with the live snapshot
    u = restored(locked_session(), Kept.kept_json(s))
    assert Output.render_hints(u) == Output.render_hints(s)
    assert lock_of(u, "Alice-Locked") == lock
  end

  test "a SyncLock's key hinted by its slot alone names both worlds, in one row" do
    s = lockageddon_session([10, 11])
    assert Queries.keys_to(s, "Alice-Locked") == ["Lockageddon Key 1", "Lockageddon Key 2"]
    assert Queries.key_display_name(s, "Lockageddon Key 4", "Lockageddon") == "Key and Boat for Carol and Dave"
    hint = Queries.slot_hint_of(s, "Lockageddon", "Alice-Locked", "Lockageddon Key 4", "Chest A")
    assert Feed.chat_line_of(s, hint) == "Hint: the key to Carol and Dave is somewhere in Alice-Locked's world."

    s =
      s
      |> Feed.on_cheat(key_hint("Carol", "Alice-Locked", hint))
      # The same key's hint again (for Dave) adds no row
      |> Feed.on_cheat(key_hint("Dave", "Alice-Locked", hint))

    [row] = Output.render_hints(s)
    assert [row.receiver_name, row.finder_name, row.location_name] == ["Carol and Dave", "Alice-Locked", ""]
    locks = locks(s)
    assert [locks["Carol"].hint_slot, locks["Dave"].hint_slot] == ["Alice-Locked", "Alice-Locked"]
    assert [locks["Carol"].hint_location, locks["Dave"].hint_location] == [nil, nil]
    assert locks["Alice-Locked"].hint_slot == nil

    # After a restart: the same row and locks
    u = restored(lockageddon_session([10, 11]), Kept.kept_json(s))
    assert Output.render_hints(u) == Output.render_hints(s)
    assert locks(u) == locks
  end

  test "a Lockageddon room names its keys with the games' words and the number, and any one key opens a world" do
    s = lockageddon_session()
    assert Names.lock_slots(s) == [5]
    summary = summary(s)
    # No Lockageddon slot
    assert Enum.map(summary.players, & &1.name) == ["Alice-Locked", "Bob", "Carol", "Dave"]
    assert {summary.totals.lockable, summary.totals.locked} == {4, 4}
    # Several keys: numbered; The Wind Waker's own word; a SyncLock's key names both worlds, with the games' words
    assert Names.display_item_name(s, 7_500_000, 5) == "Key 1 to Alice-Locked"
    assert Names.display_item_name(s, 7_500_001, 5) == "Key 2 to Alice-Locked"
    assert Names.display_item_name(s, 7_501_002, 5) == "Boat to Bob"
    assert Names.display_item_name(s, 7_500_003, 5) == "Key and Boat for Carol and Dave"
    assert Names.display_item_name(s, 100, 1) == "Sword"
    # For the Unlock cheat: the first key of each locked world
    assert Queries.locked_slots(s) == [
             {"Alice-Locked", "Lockageddon Key 1", "Lockageddon"},
             {"Bob", "Boat 3", "Lockageddon"},
             {"Carol", "Lockageddon Key 4", "Lockageddon"},
             {"Dave", "Lockageddon Key 4", "Lockageddon"}
           ]

    # The second of Alice-Locked's keys alone opens it
    s = key_received(s, 7_500_001, 2, 10, 0)
    open = lock_of(s, "Alice-Locked")
    assert open.unlocked
    assert open.key == "Lockageddon Key 2"
    assert s |> Queries.locked_slots() |> Enum.map(&elem(&1, 0)) == ["Bob", "Carol", "Dave"]
    # One key opens two worlds together
    s = key_received(s, 7_500_003, 2, 20, 1)
    after_keys = summary(s)
    assert Enum.map(after_keys.players, & &1.lock.unlocked) == [true, false, true, true]
    assert after_keys.totals.locked == 1
    unlock = List.last(after_keys.events)
    assert unlock.type == :unlock
    assert unlock.player_name == "Carol and Dave"
    assert unlock.item_name == "Key and Boat for Carol and Dave"
    assert unlock.slot == 3
  end

  test "a key found makes its location due once, and not again once sent, checked or after a restart" do
    s = lockageddon_session()
    assert Queries.handouts_due(s) == []
    s = s |> key_received(7_500_001, 2, 10, 0) |> key_received(7_500_003, 2, 11, 1)
    # The locations of the keys found (numbers, in order), for the Lockageddon slot
    assert Queries.handouts_due(s) == [
             %Handout{slot_name: "Lockageddon", location: 7_600_001},
             %Handout{slot_name: "Lockageddon", location: 7_600_003}
           ]

    # Sent: not due, until a restart that kept nothing
    s = Feed.mark_handout_sent(s, 7_600_001)
    assert due(s) == [7_600_003]
    # The room shows it checked (read from the room, not the console): not due either
    s = SessionState.on_room_update(s, 5, json(~s({"cmd":"RoomUpdate","checked_locations":[7600003]})))
    assert due(s) == []

    # A restart: what was kept comes back with the baseline, the keys are received again when it reconnects
    again = lockageddon_session() |> restored(Kept.kept_json(s)) |> key_received(7_500_001, 2, 10, 0)
    assert due(again) == []
    # The event that wrote it down, replayed on a state that has the baseline of before it
    before = key_received(lockageddon_session(), 7_500_001, 2, 10, 0)
    assert length(Queries.handouts_due(before)) == 1
    before = event(before, 5, 20, "handout", ~s({"location":7600001}))
    assert due(before) == []
    assert before.server_cursor == 5
    # The game server started again before the room showed it checked: the command may be lost, due again
    before = event(before, 6, 30, "start", "{}")
    assert due(before) == [7_600_001]
    # Checked by then (the tracker read the room): not again
    before = SessionState.on_room_update(before, 5, json(~s({"cmd":"RoomUpdate","checked_locations":[7600001]})))
    assert due(before) == []
  end

  test "a key that lies at a key's location is a key found, with no handed-out line besides" do
    # Key 2's location holds Lockageddon Key 4 for the lock slot itself
    at_key = item(7_500_003, 7_600_001, 5, 1)

    s =
      lockageddon_session()
      |> SessionState.on_location_info(5, json(~s({"cmd":"LocationInfo","locations":[#{at_key}]})))
      |> key_received(7_500_001, 2, 10, 0)
      |> Feed.on_handout(7_600_001, 20)
      |> print(~s({"type":"ItemSend","receiving":5,"item":#{at_key}}), 21)

    events = summary(s).events
    refute Enum.any?(events, &(&1.type == :handout))
    assert Enum.count(events, &(&1.type == :unlock)) == 2
  end

  test "the commands go out once, again when no game server took them, and not after a restart" do
    # One round: the commands taken by a game server that runs (`running`), the locations taken written down
    round = fn s, running ->
      command = fn line ->
        if running, do: send(self(), {:sent, line})
        running
      end

      :ok = Rounds.hand_out(Queries.handouts_due(s), command, &send(self(), {:taken, &1}))
      taken(s)
    end

    s = key_received(lockageddon_session(), 7_500_001, 2, 10, 0)
    # No game server runs: nothing is taken, nothing is written down
    s = round.(s, false)
    assert sent_lines() == []
    assert length(Queries.handouts_due(s)) == 1
    # It runs: the location's number, the slot's name quoted for the console
    s = s |> round.(true) |> round.(true)
    assert sent_lines() == [~s(/send_location "Lockageddon" "7600001")]
    # A restart: the baseline brings back what was sent
    again = lockageddon_session() |> restored(Kept.kept_json(s)) |> key_received(7_500_001, 2, 10, 0)
    _again = round.(again, true)
    assert sent_lines() == []
  end

  defp taken(s) do
    receive do
      {:taken, location} -> s |> Feed.mark_handout_sent(location) |> taken()
    after
      0 -> s
    end
  end

  defp sent_lines do
    receive do
      {:sent, line} -> [line | sent_lines()]
    after
      0 -> []
    end
  end

  test "a key's handed-out item has one feed line, its own kind, the Lockageddon slot's" do
    # What the scouting said lies at the location of Lockageddon Key 2: a Sword for Alice-Locked (slot 1)
    scouted = json(~s({"cmd":"LocationInfo","locations":[#{item(100, 7_600_001, 1, 1)}]}))

    line_session = fn ->
      lockageddon_session()
      |> SessionState.on_location_info(5, scouted)
      |> key_received(7_500_001, 2, 10, 0)
    end

    packet = ~s({"type":"ItemSend","receiving":1,"item":#{item(100, 7_600_001, 5, 1)}})
    handouts = fn s -> Enum.filter(summary(s).events, &(&1.type == :handout)) end
    # The tracker's own line first (it has the item handed out), the game server's packet after: one line
    first = line_session.() |> Feed.on_handout(7_600_001, 30) |> print(packet, 31)
    [line] = handouts.(first)
    names = [line.item_name, line.receiver_name, line.sender_name, line.player_name]
    assert names == ["Sword", "Alice-Locked", "Lockageddon", "Alice-Locked"]
    assert line.ts == 30
    assert line.slot == 1
    refute Enum.any?(summary(first).events, &(&1.type == :item))
    # The packet first, the tracker's record after: still one
    second = line_session.() |> print(packet, 31) |> Feed.on_handout(7_600_001, 32)
    assert length(handouts.(second)) == 1
    # The packet marks it handed out: not due
    assert Queries.handouts_due(second) == []
    # Nothing scouted for a location and no packet: no line (the packet makes it when it comes), but it is sent
    none = Feed.on_handout(lockageddon_session(), 7_600_002, 40)
    assert handouts.(none) == []
  end

  test "locked worlds open when their key is found" do
    s = locked_session()
    people = [{"Alice", ["Alice-Quest", "Alice-Locked"]}]
    summary = summary(s, people)
    # No Locks slot
    assert Enum.map(summary.players, & &1.name) == ["Alice-Quest", "Alice-Locked", "Bob"]
    assert Enum.at(summary.players, 1).status == :locked
    assert {summary.totals.locked, summary.totals.lockable} == {1, 1}
    assert Enum.map(summary.people, & &1.name) == ["Alice", "Bob"]
    assert hd(summary.people).slots == [1, 2]

    # For the lock cheats: the locked slot, its key, the slot that gets it
    assert Queries.locked_slots(s) == [{"Alice-Locked", "World Key 1", "Locks"}]

    # A hint for the key says where it is
    hint = ~s([{"receiving_player":4,"finding_player":3,"location":11,"item":7400000,"found":false,"item_flags":1}])
    s = SessionState.on_set_reply(s, "_read_hints_0_4", json(hint))
    assert Enum.at(summary(s, people).players, 1).lock.hinted_at == "Chest B (in Bob)"
    assert hd(Output.render_hints(s)).item_name == "Key to Alice-Locked"

    # Bob finds it
    s =
      s
      |> print(~s({"type":"ItemSend","receiving":4,"item":#{item(7_400_000, 11, 3, 1)}}), 70)
      |> found_key([item(7_400_000, 11, 3, 1)])

    summary = summary(s, people)
    lock = Enum.at(summary.players, 1).lock
    assert lock.unlocked
    assert Queries.locked_slots(s) == []
    assert {lock.found_by, lock.found_at} == {"Bob", 70}
    # A player found it: not the server
    assert lock.by_server == false
    # Open now, never connected: not started
    assert Enum.at(summary.players, 1).status == :not_started
    assert summary.totals.locked == 0
    [unlock] = summary.events
    assert unlock.type == :unlock
    names = [unlock.player_name, unlock.sender_name, unlock.item_name]
    assert names == ["Alice-Locked", "Bob", "Key to Alice-Locked"]
    assert unlock.slot == 2
  end

  # A slot still locked isn't asked or counted by its pack, a count kept of it goes, and once its key is found it is
  test "a slot still locked isn't asked or counted by its pack, until its key is found" do
    s = SessionState.set_connected(locked_session(), true)
    # The session's logic: Chest A for the open slots, none for the locked one
    answer = %AvailableAnswer{available: %{1 => 1, 2 => 0, 3 => 1}, locations: %{1 => [10], 3 => [10]}}
    s = Logic.on_available(s, Logic.available_asks(s), answer)
    assert Enum.map([1, 2, 3], &Queries.still_locked?(s, &1)) == [false, true, false]
    # Alice-Locked has a pack in use and open checks, but isn't asked (nor the World Locks slot)
    assert Logic.open_checks(s) == %{1 => @open, 3 => @open}
    asks = Rounds.pack_asks(false, false, true, Logic.open_checks(s), ["APQuest"])
    assert asks |> Map.keys() |> Enum.sort() == [1, 3]
    # A pack count kept of it (as 0.24.9 kept them): never shown, its count is the session logic's
    s = s |> Logic.on_pack_count(1, @both) |> Logic.on_pack_count(2, @both)
    assert pack_pair(s, 2) == {0, nil}
    locked = detail(s, 2)
    assert {locked.available, locked.available_pack, locked.pack_available_locations} == {0, nil, nil}
    # The open slot's stays
    assert pack_pair(s, 1) == {2, true}
    # The next round drops it, not the open slot's
    version = s.version
    s = Logic.drop_packs_other_than(s, ["APQuest"])
    assert s.version > version
    assert pack_pair(s, 1) == {2, true}
    # Bob finds its key: asked and counted like any other slot
    s = found_key(s, [item(7_400_000, 11, 3, 1)])
    refute Queries.still_locked?(s, 2)
    assert Logic.open_checks(s) == %{1 => @open, 2 => @open, 3 => @open}
    s = Logic.on_pack_count(s, 2, @both)
    assert pack_pair(s, 2) == {2, true}
    assert detail(s, 2).pack_available_locations == ["Chest A", "Chest B"]
    s = Logic.drop_packs_other_than(s, ["APQuest"])
    assert pack_pair(s, 2) == {2, true}
  end

  # A slot's last items are a running PopTracker's, never every viewer's, kept while none runs, gone with its pack
  test "a slot's last items are a running PopTracker's, kept while none runs, gone with its pack" do
    s = SessionState.set_connected(make_state(), true)
    version = s.version
    s = Logic.on_pack_items(s, 1, items_report("meadow-1", 1_000, ["lamp", "rope"]))
    assert Logic.last_pack_items(s, 1) == items_report("meadow-1", 1_000, ["lamp", "rope"])
    assert Logic.last_pack_items(s, 2) == nil
    # Nothing for every viewer: no new version, nothing of them in the summary or the details
    assert s.version == version
    refute sent(summary(s)) =~ "lamp.png"
    refute s |> detail(1) |> ViewJson.player_detail() |> ApiJson.encode() =~ "lamp.png"
    # PopTracker not running, running without items yet, no PopTracker at all: the last known stay
    s =
      s
      |> Logic.on_pack_items(1, %PopTrackerReport{status: :server_not_running})
      |> Logic.on_pack_items(1, %PopTrackerReport{status: :running, pack: "meadow-1", reported_at: 3_000})
      |> Logic.on_pack_items(1, %PopTrackerReport{status: :no_poptracker})
      |> Logic.pack_not_live()
      |> Logic.on_pack_count(1, :dropped)
      |> Logic.drop_packs_other_than([])

    assert Logic.last_pack_items(s, 1).items_at == 1_000
    # A newer report: its items
    s = Logic.on_pack_items(s, 1, items_report("meadow-1", 2_000, ["lamp"]))
    newer = Logic.last_pack_items(s, 1)
    assert {Map.keys(newer.items), newer.items_at} == {["lamp"], 2_000}
    # The same pack still in use: they stay; another one in use for the game, or none: they go
    s =
      s
      |> Logic.on_pack_items(2, items_report("meadow-1", 2_000, ["rope"]))
      |> Logic.drop_pack_items_other_than(%{"APQuest" => "meadow-1"})

    assert s |> Logic.last_pack_items() |> Map.keys() |> Enum.sort() == [1, 2]
    s = Logic.drop_pack_items_other_than(s, %{"APQuest" => "meadow-2"})
    assert Logic.last_pack_items(s) == %{}

    s =
      s
      |> Logic.on_pack_items(1, items_report("meadow-2", 4_000, ["lamp"]))
      |> Logic.drop_pack_items_other_than(%{})

    assert Logic.last_pack_items(s, 1) == nil
    assert s.version == version
  end

  test "a slot's last items come back with the state kept, and a report heard since its start wins" do
    s =
      make_state()
      |> Logic.on_pack_items(1, items_report("meadow-1", 1_000, ["lamp"]))
      |> Logic.on_pack_items(2, items_report("meadow-1", 1_500, ["rope"]))

    kept = Kept.kept_json(s)
    # A history file of before has none
    refute Kept.history_json(s) =~ "lamp.png"

    t =
      make_state()
      |> Logic.on_pack_items(2, items_report("meadow-1", 5_000, ["rope", "lamp"]))
      |> restored(kept)

    assert Logic.last_pack_items(t, 1) == items_report("meadow-1", 1_000, ["lamp"])
    assert Logic.last_pack_items(t, 2).items_at == 5_000
    # Kept again as they are now
    u = restored(make_state(), Kept.kept_json(t))
    assert Logic.last_pack_items(u) == Logic.last_pack_items(t)
  end

  test "a slot still locked keeps no last items, one kept of it goes, and once its key is found it does" do
    # Kept while its locks weren't known yet
    connected =
      ~s({"cmd":"Connected","team":0,"slot":2,"players":[],) <>
        ~s("slot_info":{"2":{"name":"Alice-Locked","game":"APQuest","type":1}},) <>
        ~s("checked_locations":[],"missing_locations":[10,11]})

    {before, _new} = SessionState.on_room_info(empty_state(), room_info())

    before =
      before
      |> SessionState.on_connected(2, json(connected))
      |> Logic.on_pack_items(2, items_report("meadow-1", 500, ["rope"]))

    s = restored(locked_session(), Kept.kept_json(before))
    # Never shown, nor kept again; the next round drops it
    assert Logic.last_pack_items(s, 2) == nil
    refute Kept.kept_json(s) =~ "rope.png"
    s = Logic.drop_pack_items_other_than(s, %{"APQuest" => "meadow-1"})
    assert player(s, 2).pack_items == nil
    # Its PopTracker's report (none is asked for it) and the World Locks slot's: not kept; the open slot's is
    s =
      Enum.reduce([1, 2, 4], s, fn slot, s ->
        Logic.on_pack_items(s, slot, items_report("meadow-1", 1_000, ["lamp"]))
      end)

    assert s |> Logic.last_pack_items() |> Map.keys() == [1]
    # Bob finds its key
    s =
      s
      |> found_key([item(7_400_000, 11, 3, 1)])
      |> Logic.on_pack_items(2, items_report("meadow-1", 2_000, ["lamp"]))
      |> Logic.drop_pack_items_other_than(%{"APQuest" => "meadow-1"})

    assert s |> Logic.last_pack_items() |> Map.keys() |> Enum.sort() == [1, 2]
  end

  test "the logic gets the keys found, and every slot is asked again when another one was found" do
    start = item(7_400_000, -2, 0, 1)
    # Its starting inventory isn't sent (the logic has it)
    s = found_key(locked_session(), [start])
    assert Logic.locks_found(s) == %LocksFound{slot: 4, items: []}
    asked = Logic.available_asks(s)
    assert Enum.map(asked, & &1.slot) == [1, 2, 3]
    mismatches = %{3 => "Chest B: not reachable in sphere 1"}
    answer = %AvailableAnswer{available: %{1 => 2, 2 => 0, 3 => 2}, mismatches: mismatches}
    s = Logic.on_available(s, asked, answer, [], Logic.locks_found(s))
    assert Logic.available_asks(s) == []
    # Bob finds Alice-Locked's key: every slot is asked again, with the key
    s = found_key(s, [start, item(7_400_000, 11, 3, 1)])
    locks = Logic.locks_found(s)
    assert locks == %LocksFound{slot: 4, items: [7_400_000]}
    again = Logic.available_asks(s)
    assert Enum.map(again, & &1.slot) == [1, 2, 3]
    s = Logic.on_available(s, again, %AvailableAnswer{available: %{1 => 2, 2 => 2, 3 => 2}}, [], locks)
    assert Logic.available_asks(s) == []
    assert card(s, 2).available == 2
    # A session without locks has none to send
    assert Logic.locks_found(make_state()) == nil
  end

  test "the World Locks slots are known with the slots, and go with a new seed" do
    s = locked_session()
    assert Names.lock_slots(s) == [4]
    {s, true} = SessionState.on_room_info(s, room_info("9999"))
    assert Names.lock_slots(s) == []
    # From room.json, before any connection
    slot = %Room.Slot{slot: 4, name: "Locks", game: Model.world_locks_game(), type: 1}
    room = %Room{seed_name: "1234", slots: [slot]}
    assert empty_state() |> SessionState.prepare(room) |> Names.lock_slots() == [4]
  end

  test "play time and connection log" do
    clock = fn -> Process.get(:clock, 0) end

    s =
      clock
      |> make_state()
      |> print(~s({"type":"Join","team":0,"slot":1,"tags":["AP"]}), 1_000)
      |> print(~s({"type":"Part","team":0,"slot":1}), 61_000)
      # The tracker restarted and missed the next Join, but sees Alice find her own item: implicitly online
      |> print(~s({"type":"ItemSend","receiving":1,"item":#{item(100, 11, 1, 1)}}), 100_000)
      # Collect sends Bob's items on his behalf: not a sign that Bob plays
      |> print(~s({"type":"ItemSend","receiving":1,"item":#{item(101, 20, 2, 1)}}), 100_000)

    Process.put(:clock, 160_000)
    summary = summary(s)
    alice = hd(summary.players)
    assert alice.play_time_ms == 60_000
    assert alice.online_since == 100_000
    assert alice.first_check_at == 100_000
    refute Enum.at(summary.players, 1).online
    assert Enum.map(detail(s, 1).sessions, & &1.implicit) == [false, true]

    # Saved while online: after a restart, the open session ends at the time of the save
    saved = Kept.history_json(s)
    {t, _new} = empty_state() |> Kept.load_saved(saved) |> SessionState.on_room_info(room_info())
    t = t |> SessionState.on_connected(1, connected(1, [10], [11, 12, 13])) |> Kept.apply_saved()
    assert hd(summary(t).players).play_time_ms == 60_000 + 60_000
  end

  test "a state kept while running comes back whole, and only the events after it count" do
    death = ~s({"cmd":"Bounced","tags":["DeathLink"],"data":{"source":"Alice","cause":"fell"}})
    found = ~s({"cmd":"PrintJSON","type":"ItemSend","receiving":2,"item":#{item(100, 11, 1, 1)}})

    s =
      make_state()
      |> event(1, 1_000, "packet", ~s({"cmd":"PrintJSON","type":"Join","team":0,"slot":1,"tags":["AP"]}))
      |> event(2, 2_000, "packet", death)
      |> event(3, 3_000, "packet", found)

    t = restored(make_state(), Kept.kept_json(s))
    # Alice is still connected (no event said she left), her death and check are known
    assert player(t, 1).online == 1
    assert [%{start: 1_000, stop: nil}] = player(t, 1).sessions
    assert player(t, 1).deaths == 1
    assert player(t, 1).last_check_at == 3_000
    assert t.server_cursor == 3
    # The events up to it aren't taken twice; the ones after it are
    t = event(t, 2, 2_000, "packet", death)
    assert player(t, 1).deaths == 1
    t = event(t, 4, 4_000, "packet", ~s({"cmd":"PrintJSON","type":"Part","team":0,"slot":1}))
    assert player(t, 1).online == 0
    assert [%{start: 1_000, stop: 4_000}] = player(t, 1).sessions
    assert types(t) == types(s) ++ [:part]
  end

  test "sessions split by a tracker restart are merged" do
    clock = fn -> Process.get(:clock, 0) end
    s = clock |> make_state() |> print(~s({"type":"Join","team":0,"slot":1,"tags":["AP"]}), 1_000)
    Process.put(:clock, 50_000)
    # The tracker stops here
    saved = Kept.history_json(s)

    Process.put(:clock, 90_000)
    {t, _new} = clock |> SessionState.new() |> Kept.load_saved(saved) |> SessionState.on_room_info(room_info())

    t =
      t
      |> SessionState.on_connected(1, connected(1, [10], [11, 12, 13]))
      |> Kept.apply_saved()
      # 40 s later Alice is seen playing: still the same session
      |> print(~s({"type":"ItemSend","receiving":1,"item":#{item(100, 11, 1, 1)}}), 90_000)

    assert [%{start: 1_000, stop: nil}] = detail(t, 1).sessions

    # The server goes away and Alice rejoins 10 minutes later: a new session
    t =
      t
      |> SessionState.on_connection_lost(100_000)
      |> print(~s({"type":"Join","team":0,"slot":1,"tags":["AP"]}), 700_000)

    assert Enum.map(detail(t, 1).sessions, & &1.start) == [1_000, 700_000]
    # ...and a Join after "seen playing" continues that session instead of starting another
    t =
      t
      |> print(~s({"type":"Part","team":0,"slot":1}), 800_000)
      |> print(~s({"type":"Chat","team":0,"slot":1,"message":"hi"}), 2_000_000)
      |> print(~s({"type":"Join","team":0,"slot":1,"tags":["AP"]}), 2_000_500)

    assert length(detail(t, 1).sessions) == 3
    assert player(t, 1).online == 1
  end
end
