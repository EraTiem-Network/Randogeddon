defmodule Randogeddon.Tracker.State.FeedTest do
  # What the feed hears (the game server's messages, its events as the gateway keeps them, the links between games, the
  # hints and the cheats) and the history kept over a restart
  use ExUnit.Case, async: true

  import Randogeddon.Tracker.StateFixtures

  alias Randogeddon.Tracker.State.Feed
  alias Randogeddon.Tracker.State.IdSet
  alias Randogeddon.Tracker.State.Kept
  alias Randogeddon.Tracker.State.Lines
  alias Randogeddon.Tracker.State.Lines.CheatLine
  alias Randogeddon.Tracker.State.Lines.CheckedLocation
  alias Randogeddon.Tracker.State.Lines.SlotHint
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.State.Output
  alias Randogeddon.Tracker.State.Player
  alias Randogeddon.Tracker.State.Queries
  alias Randogeddon.Tracker.State.Room
  alias Randogeddon.Tracker.State.Room.Slot
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.ViewJson

  @join ~s({"cmd":"PrintJSON","type":"Join","team":0,"slot":1,"tags":["AP"]})
  @pop_tracker_tags "['PopTracker', 'Tracker', 'NoText']"

  defp print(s, text, at \\ nil), do: Feed.on_print_json(s, json(text), at)
  defp event(s, id, at, kind, payload), do: SessionState.on_server_event(s, id, at, kind, payload)
  defp player(s, slot), do: SessionState.player(s, slot)
  defp detail(s, slot), do: Output.player_detail(s, slot)
  defp status(s, slot), do: card(s, slot).status
  defp connections(s), do: card(s, 1).connections
  defp part(text), do: ~s({"type":"Part","team":0,"slot":1,"data":[{"text":"#{text}"}]})

  defp hint_line(%CheatLine{} = line),
    do: %CheatLine{line | action: :hint, by: "Ada", role: "administrator", slot: "Alice"}

  defp archipelago_hint(found) do
    ~s([{"receiving_player":1,"finding_player":2,"location":21,"item":101,"found":#{found},) <>
      ~s("entrance":"","item_flags":1,"status":30,"class":"Hint"}])
  end

  test "a slot counts its game clients, and a tracker or text client leaving isn't one of them" do
    s =
      make_state()
      |> print(~s({"type":"Join","team":0,"slot":1,"tags":["AP"]}))
      |> print(~s({"type":"Join","team":0,"slot":1,"tags":["AP","DeathLink"]}))
      |> print(~s({"type":"Join","team":0,"slot":1,"tags":["TextOnly"]}))

    assert connections(s) == 2
    # MultiServer's text for a client that doesn't play ends with its tags: not a game leaving
    s =
      s
      |> print(part("Alice (Team #1) has stopped viewing the game. Client(0.6.8), ['TextOnly']."))
      |> print(part("Alice (Team #1) has stopped tracking the game. Client(0.6.8), ['Tracker']."))

    assert connections(s) == 2
    s = print(s, part("Alice (Team #1) has left the game. Client(0.6.8), ['AP', 'DeathLink']."))
    assert connections(s) == 1
    assert card(s, 1).online
    s = print(s, part("Alice (Team #1) has left the game. Client(0.6.8), ['AP']."))
    assert connections(s) == 0
  end

  test "a death or trap link becomes a feed event, with its slot if the source is one" do
    s = make_state()
    name = player(s, 1).name

    death = %{"time" => 1.5, "source" => name, "cause" => "#{name} fell\a into lava"}

    s =
      [
        %{"tags" => ["DeathLink"], "data" => death},
        %{"tags" => ["TrapLink"], "data" => %{"time" => 2, "source" => "Somebody else", "trap_name" => "Ice Trap"}},
        # Not a link the feed shows, and one without its data
        %{"tags" => ["RingLink"], "data" => %{"time" => 3, "source" => 7, "amount" => 1}},
        %{"tags" => ["DeathLink"]},
        %{"games" => ["Hollow Knight"], "data" => %{"source" => "x"}}
      ]
      |> Enum.reduce(s, &Feed.on_bounced(&2, Map.put(&1, "cmd", "Bounced")))

    links = s |> SessionState.events() |> Enum.filter(&(&1.type == :link))
    assert Enum.map(links, & &1.link) == ["DeathLink", "TrapLink"]
    assert Enum.map(links, & &1.slot) == [1, nil]
    assert Enum.map(links, & &1.link_source) == [name, "Somebody else"]
    assert Enum.map(links, & &1.message) == ["#{name} fell into lava", "Ice Trap"]
    assert Output.render(s, hd(links)).player_name == name
    # Counted for the slot that sent it, and for the session (also one from outside its slots)
    bee = %{"cmd" => "Bounced", "tags" => ["TrapLink"], "data" => %{"source" => name, "trap_name" => "Bee Trap"}}
    s = Feed.on_bounced(s, bee)
    summary = summary(s)
    alice = Enum.find(summary.players, &(&1.slot == 1))
    bob = Enum.find(summary.players, &(&1.slot == 2))
    assert {alice.deaths, alice.trap_links} == {1, 1}
    assert {bob.deaths, bob.trap_links} == {0, 0}
    assert {summary.totals.deaths, summary.totals.trap_links} == {1, 2}
    assert {detail(s, 1).deaths, detail(s, 1).trap_links} == {1, 1}
  end

  test "a chat line is one line without direction controls, and cut" do
    # A line break that would draw a line of its own, a right-to-left override, an isolate, and very long
    long = String.duplicate("x", 2_000)
    message = "gg\n\nServer: restart\u202E now\u2066!\u2069 #{long}"
    s = Feed.on_print_json(make_state(), %{"type" => "Chat", "team" => 0, "slot" => 1, "message" => message})
    chat = s |> summary() |> Map.fetch!(:events) |> List.last()
    assert chat.type == :chat
    assert String.starts_with?(chat.message, "gg Server: restart now! xxx")
    assert String.length(chat.message) == SessionState.max_chat()
    refute chat.message |> String.to_charlist() |> Enum.any?(&(&1 in [0x202E, 0x2066] or &1 < 32 or &1 in 127..159))
    # The server's own lines too
    s = Feed.on_print_json(s, %{"type" => "ServerChat", "message" => "a\r\nb"})
    assert List.last(SessionState.events(s)).message == "a b"
  end

  test "an alias is one short line without direction controls, else the slot's name" do
    players = [
      %{"team" => 0, "slot" => 1, "alias" => "Ser\nver\u202E#{String.duplicate("y", 100)}", "name" => "Alice"},
      %{"team" => 0, "slot" => 2, "alias" => "\u200F\n", "name" => "Bob"}
    ]

    s = SessionState.on_room_update(make_state(), 1, %{"cmd" => "RoomUpdate", "players" => players})
    alice = player(s, 1).alias
    assert String.starts_with?(alice, "Ser veryyy")
    assert String.length(alice) == 32
    # Nothing left: its name
    assert player(s, 2).alias == "Bob"
    assert card(s, 1).name == alice
  end

  test "the gateway's events are taken in their order, each once, with their own times" do
    s =
      make_state()
      |> event(5, 1_000, "start", "")
      |> event(6, 2_000, "packet", @join)
      |> event(7, 3_000, "packet", ~s({"cmd":"PrintJSON","type":"Release","team":0,"slot":2}))
      |> event(8, 4_000, "packet", ~s({"cmd":"Bounced","tags":["DeathLink"],"data":{"source":"x","cause":"fell"}}))
      # Heard again (the same ID, or an older one): not taken twice
      |> event(6, 9_000, "packet", @join)

    assert s.server_cursor == 8
    assert s |> SessionState.events() |> Enum.map(&{&1.type, &1.ts}) == [join: 2_000, release: 3_000, link: 4_000]
    assert player(s, 1).online == 1
    assert [%{start: 2_000}] = detail(s, 1).sessions
    # The game server ends: nobody is connected, the session ended then; its next start changes nothing more
    s = event(s, 9, 60_000, "stop", "")
    assert player(s, 1).online == 0
    assert [%{stop: 60_000}] = detail(s, 1).sessions
    s = event(s, 10, 70_000, "start", "")
    assert [%{stop: 60_000}] = detail(s, 1).sessions
    # The tracker's own connection going away doesn't say who plays
    s = s |> event(11, 80_000, "packet", @join) |> SessionState.on_tracker_disconnected()
    assert player(s, 1).online == 1
  end

  test "an event that can't be taken is passed over, and the ones after it are taken" do
    # An ItemSend without its receiver (a buggy apworld's), and a Goal without its slot
    s =
      make_state()
      |> event(1, 1_000, "packet", ~s({"cmd":"PrintJSON","type":"ItemSend","item":#{item(100, 20, 2, 1)}}))
      |> event(2, 2_000, "packet", ~s({"cmd":"PrintJSON","type":"Goal","team":0}))

    assert s.server_cursor == 2
    s = event(s, 3, 3_000, "packet", @join)
    assert s.server_cursor == 3
    assert s |> SessionState.events() |> Enum.map(&{&1.type, &1.ts}) == [join: 3_000]
    assert player(s, 1).online == 1
    refute IdSet.member?(player(s, 2).checked, 20)
  end

  test "a session comes back from room json and its events alone, before any connection, the same as heard live" do
    join = fn slot -> ~s({"cmd":"PrintJSON","type":"Join","team":0,"slot":#{slot},"tags":["AP"]}) end

    left = fn slot ->
      ~s({"cmd":"PrintJSON","type":"Part","team":0,"slot":#{slot},) <>
        ~s|"data":[{"text":"X (Team #1) has left the game. Client(0.6.8), ['AP']."}]}|
    end

    cheat =
      ~s({"message":"Alice gave Sword to Bob","action":"item","by":"Alice","role":"administrator",) <>
        ~s("slot":"Bob","value":"Sword"})

    events = [
      {"start", ""},
      {"packet", join.(1)},
      {"packet", join.(1)},
      {"packet", join.(2)},
      {"packet", ~s({"cmd":"PrintJSON","type":"ItemSend","receiving":2,"item":#{item(100, 11, 1, 1)}})},
      {"packet", ~s({"cmd":"PrintJSON","type":"Goal","team":0,"slot":2})},
      {"packet", left.(2)},
      {"packet", left.(1)},
      {"cheat", cheat}
    ]

    room = %Room{
      seed_name: "1234",
      slots: [
        %Slot{slot: 1, name: "Alice", game: "APQuest", type: 1},
        %Slot{slot: 2, name: "Bob", game: "APQuest", type: 1},
        %Slot{slot: 3, name: "Link", game: "APQuest", type: 2}
      ]
    }

    s =
      events
      |> Enum.with_index(1)
      |> Enum.reduce(SessionState.prepare(empty_state(), room), fn {{kind, payload}, i}, s ->
        event(s, i, i * 1_000, kind, payload)
      end)

    assert [player(s, 1).online, player(s, 2).online] == [1, 0]
    assert [%{start: 4_000}] = detail(s, 2).sessions
    assert player(s, 2).goal_at == 6_000
    assert player(s, 1).first_check_at == 5_000
    assert types(s) == [:join, :join, :join, :item, :goal, :part, :part, :cheat]
    last = List.last(SessionState.events(s))
    assert {last.message, last.ts} == {"Alice gave Sword to Bob", 9_000}
    # The first connection finds the same seed: nothing it brought back is lost, and its own data is added
    {s, false} = SessionState.on_room_info(s, room_info())
    s = SessionState.on_connected(s, 1, connected(1, [10], [11, 12, 13]))
    assert player(s, 1).online == 1
    assert length(SessionState.events(s)) == 8
    assert hd(summary(s).players).total == 4
    # A slot not in room.json, or room.json of another seed: nothing
    other = %Room{seed_name: "other", slots: [%Slot{slot: 9, name: "X", game: "APQuest", type: 1}]}
    assert player(SessionState.prepare(s, other), 9) == nil
  end

  test "join and part ignore trackers" do
    s =
      make_state()
      |> print(~s({"type":"Join","team":0,"slot":1,"tags":["Tracker"]}))
      # The gateway's PopTracker of a slot, as the gateway lets it connect: neither online nor a line in the feed
      |> print(~s({"type":"Join","team":0,"slot":1,"tags":["PopTracker","Tracker","NoText"]}))
      |> print(part("Alice (Team #1) has stopped tracking the game. Client(0.6.8), #{@pop_tracker_tags}."))

    assert player(s, 1).online == 0
    assert SessionState.events(s) == []
    s = print(s, ~s({"type":"Join","team":0,"slot":1,"tags":["AP"]}))
    assert player(s, 1).online == 1

    s =
      s
      |> print(~s({"type":"Part","team":0,"slot":1}))
      # A tracker leaving: no underflow
      |> print(~s({"type":"Part","team":0,"slot":1}))

    assert player(s, 1).online == 0
    assert types(s) == [:join, :part]
  end

  test "a slot's state is the first that applies, in their order" do
    s = make_state()
    # Never connected, no check: not started; a check alone doesn't make it started either
    assert status(s, 2) == :not_started
    # Connected: online; gone again with a check: idle; gone without one: not started
    s = print(s, ~s({"type":"Join","team":0,"slot":2,"tags":["AP"]}), 1_000)
    assert status(s, 2) == :online
    s = print(s, ~s({"type":"Part","team":0,"slot":2}), 2_000)
    assert status(s, 2) == :not_started
    # Checked 1 location, but never connected
    assert status(s, 1) == :not_started

    s =
      s
      |> print(~s({"type":"Join","team":0,"slot":1,"tags":["AP"]}), 3_000)
      |> print(~s({"type":"ItemSend","receiving":1,"item":#{item(100, 11, 1, 1)}}), 4_000)
      |> print(~s({"type":"Part","team":0,"slot":1}), 5_000)

    assert status(s, 1) == :idle
    assert hd(summary(s).players).last_check_at == 4_000
    # The client's status doesn't make it online any more
    s = SessionState.on_set_reply(s, "_read_client_status_0_1", Model.ready_status() + 10)
    assert status(s, 1) == :idle
    # Its goal, locations left: goal
    s = print(s, ~s({"type":"Goal","team":0,"slot":1}), 10_000)
    assert status(s, 1) == :goal
    # Released right at its goal (release mode auto) and so complete: complete, since then
    s = print(s, ~s({"type":"Release","team":0,"slot":1}), 10_000)
    # The release's checks arrive after it
    assert status(s, 1) == :goal

    s =
      Enum.reduce([12, 13], s, fn location, s ->
        print(s, ~s({"type":"ItemSend","receiving":2,"item":#{item(100, location, 1, 0)}}), 10_100)
      end)

    assert status(s, 1) == :complete
    assert hd(summary(s).players).completed_at == 10_100
    # Released before its goal: released, and that wins over complete
    s =
      s
      |> print(~s({"type":"Release","team":0,"slot":2}), 20_000)
      |> SessionState.on_room_update(2, json(~s({"cmd":"RoomUpdate","checked_locations":[20,21]})))

    assert status(s, 2) == :released
    assert Enum.at(summary(s).players, 1).released_at == 20_000
    assert summary(s).totals.goals == 2
  end

  test "every check without the goal is neither complete nor done; when the last client left is known" do
    s =
      make_state()
      |> print(~s({"type":"Join","team":0,"slot":1,"tags":["AP"]}), 1_000)
      |> SessionState.on_room_update(1, json(~s({"cmd":"RoomUpdate","checked_locations":[11,12,13]})))

    assert status(s, 1) == :online
    assert card(s, 1).last_online_at == nil
    assert summary(s).totals.goals == 0
    s = print(s, ~s({"type":"Part","team":0,"slot":1}), 2_000)
    assert status(s, 1) == :idle
    assert card(s, 1).last_online_at == 2_000
    assert card(s, 2).last_online_at == nil
    # Its goal then makes it complete
    assert card(s, 1).completed_at == nil
    s = print(s, ~s({"type":"Goal","team":0,"slot":1}), 3_000)
    assert status(s, 1) == :complete
    assert card(s, 1).completed_at == 3_000
  end

  test "a release right after the goal names it, one before it or much later doesn't" do
    s =
      make_state()
      |> print(~s({"type":"Release","team":0,"slot":2}), 500)
      |> print(~s({"type":"Goal","team":0,"slot":1}), 1_000)
      |> print(~s({"type":"Release","team":0,"slot":1}), 7_300)
      |> print(~s({"type":"Release","team":0,"slot":1}), 1_000 + 60_001)

    assert [late, automatic, before] = Enum.filter(s.events, &(&1.type == :release))
    assert {late.after_goal, automatic.after_goal, before.after_goal} == {nil, true, nil}
    # Kept and read again
    json = ViewJson.feed_event(automatic)
    assert json["afterGoal"]
    assert {:ok, %{after_goal: true}} = ViewJson.read_feed_event(json)
    refute Map.has_key?(ViewJson.feed_event(late), "afterGoal")
  end

  test "a release by hand after the goal is released, the automatic one at it complete" do
    s =
      make_state()
      |> print(~s({"type":"Goal","team":0,"slot":1}), 1_000)
      |> print(~s({"type":"Release","team":0,"slot":1}), 1_000 + 60_000)
      |> SessionState.on_room_update(1, json(~s({"cmd":"RoomUpdate","checked_locations":[11,12,13]})))

    assert status(s, 1) == :released
    # With release mode auto it is the automatic one: a large world's items take their time
    assert hd(Output.summary(s, title: "t", release_mode: "auto").players).status == :complete
    assert hd(Output.summary(s, title: "t", release_mode: "goal").players).status == :released
    # A slot whose goal came from its status only (data storage, before the Goal message was heard)
    s = SessionState.on_set_reply(s, "_read_client_status_0_2", Model.goal_status())
    assert status(s, 2) == :goal
    assert Queries.all_done?(s)
  end

  test "items sent and links are counted for the tiles, the starting inventory isn't" do
    items = "[#{item(100, 20, 2, 1)},#{item(101, 21, 2, 4)},#{item(101, -2, 0, 1)}]"

    trap = ~s({"cmd":"Bounced","tags":["TrapLink"],"data":{"source":"Bob","trap_name":"Ice Trap"}})

    s =
      make_state()
      |> SessionState.on_received_items(1, json(~s({"index":0,"items":#{items}})))
      |> Feed.on_bounced(json(~s({"cmd":"Bounced","tags":["DeathLink"],"data":{"source":"Alice"}})))
      |> Feed.on_bounced(json(~s({"cmd":"Bounced","tags":["DeathLink"],"data":{"source":"Bob"}})))
      |> Feed.on_bounced(json(trap))

    totals = summary(s).totals
    assert [totals.items_sent, totals.progression_sent, totals.traps_sent] == [2, 1, 1]
    assert {totals.deaths, totals.trap_links} == {2, 1}
  end

  test "a slot's progression checks and what it sent come from scouting its own locations" do
    # Alice's world: two progression items for Bob, one for herself, a filler; Bob's: one progression item for Alice
    alice_world = Enum.join([item(100, 10, 2, 1), item(101, 11, 2, 1), item(100, 12, 1, 1), item(102, 13, 1, 0)], ",")
    s = SessionState.on_location_info(make_state(), 1, json(~s({"cmd":"LocationInfo","locations":[#{alice_world}]})))
    # Alice's own world: three progression locations (she checked one, which was for Bob: sent)
    own = fn s, slot ->
      card = card(s, slot)
      [card.progression_checks, card.progression_checked, card.sent]
    end

    assert own.(s, 1) == [3, 1, 1]
    # Bob's world isn't scouted yet
    assert own.(s, 2) == [nil, 0, nil]
    bob_world = "#{item(100, 20, 1, 1)},#{item(103, 21, 2, 4)}"
    s = SessionState.on_location_info(s, 2, json(~s({"cmd":"LocationInfo","locations":[#{bob_world}]})))
    assert own.(s, 2) == [1, 0, 0]
    alice = detail(s, 1)
    assert [alice.progression_checks, alice.progression_checked, alice.sent] == [3, 1, 1]
    # Received from a location counts, the starting inventory doesn't
    received = "[#{item(100, 12, 1, 1)},#{item(100, -2, 0, 1)}]"
    s = SessionState.on_received_items(s, 1, json(~s({"index":0,"items":#{received}})))
    assert hd(summary(s).players).progression_received == 1
    assert detail(s, 1).progression_received == 1
    # The pills count every item, as the panel lists them: received (the starting inventory too), and what its own
    # locations held
    first = hd(summary(s).players)
    assert [first.items_received, first.items_sent, first.progression_sent] == [2, 1, 1]
    assert [length(detail(s, 1).items), length(detail(s, 1).sent_items)] == [2, 1]
    # A slot without locations is scouted at once
    t = SessionState.on_nothing_to_scout(make_state(), 2)
    assert Enum.at(summary(t).players, 1).progression_checks == 0
  end

  test "hints are deduplicated across slots" do
    s =
      make_state()
      |> SessionState.on_set_reply("_read_hints_0_1", json(archipelago_hint(false)))
      |> SessionState.on_set_reply("_read_hints_0_2", json(archipelago_hint(false)))

    assert length(Output.render_hints(s)) == 1
    s = SessionState.on_set_reply(s, "_read_hints_0_2", json(archipelago_hint(true)))
    [h] = Output.render_hints(s)
    assert h.found
    assert [h.item_name, h.location_name, h.finder_name] == ["Key", "Door", "Bobby"]
  end

  test "a hint of only the slot is a row without its location, found when checked, until Archipelago's names it" do
    s = make_state()
    slot_hint = Queries.slot_hint_of(s, "Alice", "Bob", "Key", "Door")
    assert slot_hint == %SlotHint{receiver: 1, finder: 2, item: 101, location: 21}
    assert Queries.slot_hint_of(s, "Alice", "Bob", "Key", "Nowhere") == nil
    line = hint_line(%CheatLine{message: "Ada hinted Key for Alice", value: "Key", slot_hint: slot_hint})
    s = Feed.on_cheat(s, line, 5)
    # Its event read back changes nothing
    s = Feed.on_slot_hint(s, slot_hint)
    [row] = Output.render_hints(s)
    assert row.slot_only
    assert [row.location, row.location_name, row.entrance] == [0, "", ""]
    assert [row.item_name, row.finder_name, row.receiver_name] == ["Key", "Bobby", "Alice"]
    refute row.found
    # Hinted by its slot alone: for the next hint of only the slot, not for one with its location
    assert Queries.slot_hinted_locations(s) == %{"Bob" => ["Door"]}
    assert Queries.hinted_locations(s) == %{}

    # Nothing sent out has its location: the hints, the feed's hint line (the cheat line names the item), the archive
    summary = summary(s)
    [hint] = Enum.filter(summary.events, &(&1.type == :hint))
    assert [hint.receiver_name, hint.item_name, hint.finder_name] == ["Alice", "Key", "Bobby"]
    assert hint.location == nil
    assert hint.location_name == nil
    assert Enum.find(summary.events, &(&1.type == :cheat)).cheat_value == "Key"
    refute sent(summary) =~ "Door"
    refute summary.hints |> Enum.map(&ViewJson.hint_view/1) |> JSON.encode!() =~ "21"

    # Found once its location is checked
    s = SessionState.on_room_update(s, 2, json(~s({"cmd":"RoomUpdate","checked_locations":[21]})))
    assert hd(Output.render_hints(s)).found

    # A hint of Archipelago's for it (a full hint, a player's, a game's): the same row, with its location
    full =
      ~s([{"receiving_player":1,"finding_player":2,"location":21,"item":101,"found":true,) <>
        ~s("entrance":"","item_flags":1,"status":40,"class":"Hint"}])

    s = SessionState.on_set_reply(s, "_read_hints_0_1", json(full))
    [upgraded] = Output.render_hints(s)
    refute upgraded.slot_only
    assert [upgraded.location, upgraded.location_name, upgraded.found] == [21, "Door", true]
  end

  test "a hint of only the slot comes back after a restart, from its event and from the state kept" do
    slot_hint = %SlotHint{receiver: 1, finder: 2, item: 101, location: 21}
    line = hint_line(%CheatLine{message: "Ada hinted Key for Alice", value: "Key", slot_hint: slot_hint})
    payload = Lines.cheat_json(line)
    s = event(make_state(), 1, 1_000, "cheat", payload)
    rows = Output.render_hints(s)
    assert [%{slot_only: true}] = rows
    assert types(s) == [:cheat, :hint]

    # Its event replayed
    t = event(make_state(), 1, 1_000, "cheat", payload)
    assert Output.render_hints(t) == rows

    # The state kept with the live snapshot, its event not taken twice
    u = make_state() |> restored(Kept.kept_json(s)) |> event(1, 1_000, "cheat", payload)
    assert Output.render_hints(u) == rows
    assert Queries.slot_hinted_locations(u) == %{"Bob" => ["Door"]}
    assert types(u) == [:cheat, :hint]
  end

  test "a cheat for several is one feed line with its count, from its event and straight, one of before without" do
    several = %CheatLine{
      message: "Ada checked 12 locations in Alice: Grass 1, Grass 2, Grass 3, …",
      action: :location,
      by: "Ada",
      role: "administrator",
      slot: "Alice",
      value: "Grass 1, Grass 2, Grass 3",
      count: 12
    }

    before =
      ~s({"message":"Ada gave Key to Alice","action":"item","by":"Ada","role":"administrator","slot":"Alice",) <>
        ~s("value":"Key"})

    straight = %CheatLine{
      message: "Ada gave 5 × Key, Sword to Alice",
      action: :item,
      by: "Ada",
      role: "administrator",
      slot: "Alice",
      value: "5 × Key, Sword",
      count: 6
    }

    s =
      make_state()
      |> event(1, 1_000, "cheat", Lines.cheat_json(several))
      |> event(2, 2_000, "cheat", before)
      |> Feed.on_cheat(straight, 3_000)

    cheats = s |> summary() |> Map.fetch!(:events) |> Enum.filter(&(&1.type == :cheat)) |> Enum.sort_by(& &1.ts)
    assert Enum.map(cheats, & &1.cheat_count) == [12, nil, 6]
    assert Enum.map(cheats, & &1.cheat_value) == ["Grass 1, Grass 2, Grass 3", "Key", "5 × Key, Sword"]
  end

  test "a location cheat's sends of the slot's own items leave it offline, from its events and straight" do
    line = %CheatLine{
      message: "Ada checked Chest B, Chest C in Alice",
      action: :location,
      by: "Ada",
      role: "administrator",
      slot: "Alice",
      value: "Chest B, Chest C",
      count: 2
    }

    s =
      make_state()
      |> event(1, 1_000, "cheat", due_line([{1, 11}, {1, 12}]))
      |> event(2, 2_000, "packet", item_send(11))
      |> event(3, 2_000, "packet", item_send(12))
      |> event(4, 3_000, "cheat", Lines.cheat_json(line))

    alice = player(s, 1)
    assert alice.online == 0
    assert alice.sessions == []
    # Checked as ever, but no activity of the player's
    assert IdSet.member?(alice.checked, 11) and IdSet.member?(alice.checked, 12)
    assert alice.last_check_at == 2_000
    assert alice.last_activity == nil
    # The line kept before the commands is no feed line
    assert types(s) == [:item, :item, :cheat]
    assert summary(s).totals.online == 0

    # Straight into the state (without the events), a location checked to the slot from another world too
    checks = [%CheckedLocation{slot: 1, location: 13}, %CheckedLocation{slot: 2, location: 20}]

    t =
      make_state()
      |> Feed.on_cheat(%CheatLine{message: "", action: :location, checks: checks}, 1_000)
      |> print(item_send(13), 2_000)
      |> print(item_send(20, 2, 1), 2_000)

    assert [player(t, 1).online, player(t, 2).online] == [0, 0]
    refute :cheat in types(t)
  end

  test "a real join still makes the slot online while a location cheat's sends are due" do
    s =
      make_state()
      |> event(1, 1_000, "cheat", due_line([{1, 11}]))
      |> event(2, 2_000, "packet", @join)
      |> event(3, 3_000, "packet", item_send(11))

    alice = player(s, 1)
    assert alice.online == 1
    assert Player.open_session(alice).implicit == false
    assert alice.last_activity == 2_000
  end

  test "an own item sent from a location the cheat didn't check still makes the slot online" do
    s =
      make_state()
      |> event(1, 1_000, "cheat", due_line([{1, 11}]))
      |> event(2, 2_000, "packet", item_send(12))

    alice = player(s, 1)
    assert alice.online == 1
    assert Player.open_session(alice).implicit == true
    assert alice.last_activity == 2_000

    # A cheat's send counts once: the same location sent again is the player's
    t =
      make_state()
      |> event(1, 1_000, "cheat", due_line([{1, 11}]))
      |> event(2, 2_000, "packet", item_send(11))

    assert player(t, 1).online == 0
    t = event(t, 3, 3_000, "packet", item_send(11))
    assert player(t, 1).online == 1

    # The game server's start: a cheat's sends not come by then never come
    u =
      make_state()
      |> event(1, 1_000, "cheat", due_line([{1, 11}]))
      |> event(2, 2_000, "start", "")
      |> event(3, 3_000, "packet", item_send(11))

    assert player(u, 1).online == 1
  end

  test "a location cheat's due sends are kept with the live snapshot" do
    s = event(make_state(), 1, 1_000, "cheat", due_line([{1, 11}]))
    u = make_state() |> restored(Kept.kept_json(s)) |> event(2, 2_000, "packet", item_send(11))
    assert player(u, 1).online == 0
    assert IdSet.member?(player(u, 1).checked, 11)
  end

  test "a cheat line of before reads without its checks, one with them survives encoding" do
    before =
      ~s({"message":"Ada checked Chest B in Alice","action":"location","by":"Ada","role":"administrator",\n) <>
        ~s(  "slot":"Alice","value":"Chest B"})

    assert {:ok, %CheatLine{checks: nil}} = Lines.read_cheat(before)
    checks = [%CheckedLocation{slot: 1, location: 11}, %CheckedLocation{slot: 2, location: 20}]
    line = %CheatLine{message: "", action: :location, checks: checks}
    assert Lines.read_cheat(Lines.cheat_json(line)) == {:ok, line}
    # Read back as an event, the line of before is a feed line as ever and leaves nothing due
    s =
      make_state()
      |> event(1, 1_000, "cheat", before)
      |> event(2, 2_000, "packet", item_send(11))

    assert player(s, 1).online == 1
    assert types(s) == [:cheat, :item]
  end

  test "the server's chat line of a hint of only the slot isn't shown, whichever event came first" do
    slot_hint = %SlotHint{receiver: 1, finder: 2, item: 101, location: 21}
    line = hint_line(%CheatLine{message: "Ada hinted Key for Alice", value: "Key", slot_hint: slot_hint})
    cheat = Lines.cheat_json(line)
    # What MultiServer says to everyone, as the gateway keeps it
    server_chat = fn message ->
      ~s({"cmd":"PrintJSON","type":"ServerChat","data":[{"text":"[Server]: #{message}"}],"message":"#{message}"})
    end

    said = "Hint: Alice's Key is somewhere in Bobby's world."
    shown = fn s -> s |> summary() |> Map.fetch!(:events) |> Enum.map(&{&1.type, &1.message}) end

    chat_first =
      make_state()
      |> event(1, 1_000, "packet", server_chat.(said))
      |> event(2, 2_000, "cheat", cheat)
      |> event(3, 3_000, "packet", server_chat.("Restart in 5 minutes"))

    cheat_first =
      make_state()
      |> event(1, 1_000, "cheat", cheat)
      |> event(2, 2_000, "packet", server_chat.(said))
      |> event(3, 3_000, "packet", server_chat.("Restart in 5 minutes"))

    assert Feed.chat_line_of(chat_first, slot_hint) == said

    for s <- [chat_first, cheat_first] do
      assert shown.(s) == [cheat: "Ada hinted Key for Alice", hint: nil, chat: "Restart in 5 minutes"]
      # Kept, only not shown
      assert length(SessionState.events(s)) == 4
    end

    # A player's chat line of the same text stays
    cheat_first = print(cheat_first, ~s({"type":"Chat","team":0,"slot":1,"message":"#{said}"}))
    assert List.last(shown.(cheat_first)) == {:chat, said}
  end

  test "a new seed resets the state" do
    s = print(make_state(), ~s({"type":"Goal","team":0,"slot":1}))
    {s, false} = SessionState.on_room_info(s, room_info())
    refute SessionState.events(s) == []
    {s, true} = SessionState.on_room_info(s, room_info("9999"))
    assert SessionState.events(s) == [] and s.players == %{}
  end

  test "history survives a restart for the same seed only" do
    saved = make_state() |> print(~s({"type":"Goal","team":0,"slot":1}), 100) |> Kept.history_json()

    {t, _new} = empty_state() |> Kept.load_saved(saved) |> SessionState.on_room_info(room_info())

    t =
      t
      |> SessionState.on_connected(1, connected(1, [10], [11, 12, 13]))
      |> print(~s({"type":"Chat","team":0,"slot":1,"message":"hi"}), 200)
      |> Kept.apply_saved()

    assert types(t) == [:goal, :chat]
    assert t |> SessionState.events() |> Enum.map(& &1.id) == [1, 2]
    # Restored; chat is not "activity"
    assert player(t, 1).last_activity == 100

    {u, _new} = empty_state() |> Kept.load_saved(saved) |> SessionState.on_room_info(room_info("other"))
    # History of another seed is ignored
    assert u |> Kept.apply_saved() |> SessionState.events() == []
  end
end
