defmodule Randogeddon.Tracker.State.SessionStateTest do
  # The slots, their counts and the two logics; recorded-shape packets of Archipelago 0.6.8 for two players (Alice, Bob)
  # and an item link group (Randogeddon.Tracker.StateFixtures)
  use ExUnit.Case, async: true

  import Randogeddon.Tracker.StateFixtures

  alias Randogeddon.Core.Models.AvailableAnswer
  alias Randogeddon.Tracker.State.Feed
  alias Randogeddon.Tracker.State.IdSet
  alias Randogeddon.Tracker.State.Kept
  alias Randogeddon.Tracker.State.Lines.CheatLine
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.Names
  alias Randogeddon.Tracker.State.Output
  alias Randogeddon.Tracker.State.Queries
  alias Randogeddon.Tracker.State.Rounds
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.ViewJson
  alias Randogeddon.Tracker.State.Views.AvailableNow
  alias Randogeddon.Tracker.State.Views.MapNeedView
  alias Randogeddon.Tracker.State.Views.MapRegionView
  alias Randogeddon.Tracker.State.Views.MapView
  alias Randogeddon.Tracker.State.Views.SentItemView
  alias Randogeddon.Tracker.State.Views.Totals

  @judged {:live, %{judged: ["Chest B", "Chest C"], reachable: ["Chest C"]}}

  defp pair(card), do: {card.available, card.available_pack}
  defp slots(asked), do: Enum.map(asked, & &1.slot)
  defp detail(s, slot), do: Output.player_detail(s, slot)
  defp asked(s, answer), do: Logic.on_available(s, Logic.available_asks(s), answer)

  defp all_checked(player), do: %{player | checked: Map.merge(player.checked, player.missing), missing: %{}}

  defp cave_map do
    %{regions: [%{name: "Menu", locations: []}, %{name: "Cave", locations: [10, 11]}], links: [[0, 1]]}
  end

  test "the session is done once every slot reached its goal or was released" do
    s = make_state()
    refute Queries.all_done?(SessionState.new())
    refute Queries.all_done?(s)
    s = Feed.on_print_json(s, json(~s({"cmd":"PrintJSON","type":"Goal","slot":1})))
    refute Queries.all_done?(s)
    s = Feed.on_print_json(s, json(~s({"cmd":"PrintJSON","type":"Release","slot":2})))
    assert Queries.all_done?(s)
  end

  test "cheats from the panel are feed lines, and know the slot's items and open locations" do
    s = Feed.on_cheat(make_state(), %CheatLine{message: "Ada gave Sword to Alice"}, 7)
    event = s |> summary() |> Map.fetch!(:events) |> List.last()
    assert event.type == :cheat
    assert event.message == "Ada gave Sword to Alice"
    assert event.cheat
    names = Queries.cheat_names(s, "Alice")
    assert names.items == ["Key", "Sword"]
    assert names.locations == ["Boss", "Chest B", "Chest C"]
    assert Queries.cheat_slots(s) == ["Alice", "Bob"]
    assert Queries.cheat_names(s, "Nobody") == nil
    # A slot with every location checked is no longer offered; with all of them, nothing is left
    s = SessionState.update_player(s, 1, &all_checked/1)
    assert Queries.cheat_slots(s) == ["Bob"]
    refute Queries.every_check_done?(s)
    s = SessionState.update_player(s, 2, &all_checked/1)
    assert Queries.cheat_slots(s) == []
    assert Queries.every_check_done?(s)
  end

  test "players and groups" do
    s = make_state()
    # The group slot is not a player card
    assert s.players |> Map.keys() |> Enum.sort() == [1, 2]
    assert SessionState.player(s, 2).alias == "Bobby"
    assert Names.player_name(s, 3) == "Link"
    summary = summary(s)
    alice = hd(summary.players)
    assert {alice.checked, alice.total, alice.percent} == {1, 4, 20.0}
    assert summary.totals == %Totals{checked: 1, total: 6, percent: 12.5, players: 2, goals: 0, online: 0}
  end

  test "room update and item send update the progress" do
    s = SessionState.on_room_update(make_state(), 1, json(~s({"cmd":"RoomUpdate","checked_locations":[11]})))
    assert IdSet.to_list(SessionState.player(s, 1).checked) == [10, 11]
    # An ItemSend from Bob updates Bob's progress before his RoomUpdate arrives
    send = ~s({"cmd":"PrintJSON","type":"ItemSend","receiving":1,"item":#{item(100, 20, 2, 1)}})
    s = Feed.on_print_json(s, json(send), 50)
    bob = SessionState.player(s, 2)
    assert IdSet.member?(bob.checked, 20) and not IdSet.member?(bob.missing, 20)
    assert bob.last_activity == 50
    event = s |> summary() |> Map.fetch!(:events) |> List.last()
    names = [event.sender_name, event.receiver_name, event.item_name, event.location_name]
    assert names == ["Bobby", "Alice", "Sword", "Pot"]
  end

  test "received items resync and append" do
    s =
      make_state()
      |> SessionState.on_received_items(1, json(~s({"index":0,"items":[#{item(100, 20, 2, 1)}]})))
      |> SessionState.on_received_items(1, json(~s({"index":1,"items":[#{item(101, 11, 1, 0)}]})))

    assert length(SessionState.player(s, 1).items) == 2
    # A reconnect's resync
    s = SessionState.on_received_items(s, 1, json(~s({"index":0,"items":[#{item(100, 20, 2, 1)}]})))
    assert length(SessionState.player(s, 1).items) == 1
    assert hd(summary(s).players).progression_received == 1
  end

  test "a slot's sent items are the items its locations held, to whoever got them, by location" do
    # Bob's Pot held Alice's Sword; Alice's own Chest B held her Key; the server's gift isn't anyone's
    items = "[#{item(100, 20, 2, 1)},#{item(101, 11, 1, 0)},#{item(101, -2, 0, 0)}]"
    s = SessionState.on_received_items(make_state(), 1, json(~s({"index":0,"items":#{items}})))
    assert detail(s, 2).sent_items == [%SentItemView{item: "Sword", to: "Alice", location: "Pot", flags: 1}]
    assert detail(s, 1).sent_items == [%SentItemView{item: "Key", to: "Alice", location: "Chest B", flags: 0}]
  end

  test "a slot's map is asked for once per build, its locations named in its detail" do
    s = make_state()
    assert Logic.maps_wanted(s) == [1, 2]
    s = Logic.on_available(s, [], %AvailableAnswer{maps: %{1 => cave_map()}}, [1, 2])
    # Slot 2 had none: not asked again until the logic is built again
    assert Logic.maps_wanted(s) == []

    regions = [%MapRegionView{name: "Menu"}, %MapRegionView{name: "Cave", locations: ["Chest A", "Chest B"]}]
    assert detail(s, 1).map == %MapView{regions: regions, links: [[0, 1]]}
    assert detail(s, 2).map == nil
    s = Logic.forget_available_asks(s)
    assert Logic.maps_wanted(s) == [2]
  end

  test "a blocked region's needs name the items that open it, and nothing of where they are, hinted or not" do
    # Alice's Key is hinted: in Bob's world, at his Door
    hint =
      ~s([{"receiving_player":1,"finding_player":2,"location":21,"item":101,"found":false,) <>
        ~s("entrance":"","item_flags":1,"status":30,"class":"Hint"}])

    s = SessionState.on_set_reply(make_state(), "_read_hints_0_1", json(hint))
    [row] = Output.render_hints(s)
    assert [row.item_name, row.location_name, row.finder_name] == ["Key", "Door", "Bobby"]
    answer = %AvailableAnswer{maps: %{1 => cave_map()}, regions: %{1 => [0]}, needs: %{1 => %{1 => [101, 100]}}}
    s = Logic.on_available(s, Logic.available_asks(s), answer, [1])
    view = detail(s, 1).map
    assert view.blocked == [1]
    assert view.needs == [%MapNeedView{region: 1, item: "Key"}, %MapNeedView{region: 1, item: "Sword"}]
    # Neither the finder (by name or alias) nor the check
    sent = view |> ViewJson.map_view() |> JSON.encode!()
    refute sent =~ "Bob"
    refute sent =~ "Door"
  end

  test "the logic is asked about the slots whose items or checks changed, without the starting inventory" do
    items = "[#{item(100, 20, 2, 1)},#{item(101, -2, 0, 1)}]"
    s = SessionState.on_received_items(make_state(), 1, json(~s({"index":0,"items":#{items}})))
    asked = Logic.available_asks(s)
    assert slots(asked) == [1, 2]
    alice = Enum.find(asked, &(&1.slot == 1))
    assert alice.items == [100]
    assert alice.checked == [10]
    s = Logic.on_available(s, asked, %AvailableAnswer{available: %{1 => 3, 2 => nil}})
    assert card(s, 1).available == 3
    assert card(s, 2).available == nil
    # Nothing changed: nobody to ask
    assert Logic.available_asks(s) == []
    # A check of slot 2: only it again; its count stays until answered
    s = SessionState.on_room_update(s, 2, json(~s({"checked_locations":[20]})))
    assert slots(Logic.available_asks(s)) == [2]
    assert detail(s, 1).available == 3
    # Built again: everyone anew
    s = Logic.forget_available_asks(s)
    assert slots(Logic.available_asks(s)) == [1, 2]
  end

  test "a location only the logic's rebuild has isn't available" do
    answer = %AvailableAnswer{available: %{1 => 3}, locations: %{1 => [11, 12, 999]}}
    s = asked(make_state(), answer)
    assert {card(s, 1).available, detail(s, 1).available} == {2, 2}
    # Every check of the seed done: none is left, though the logic still names that one
    s = SessionState.on_room_update(s, 1, json(~s({"checked_locations":[11,12,13]})))
    s = asked(s, %{answer | available: %{1 => 1}, locations: %{1 => [999]}})
    assert {card(s, 1).available, detail(s, 1).available} == {0, 0}
  end

  test "whether a slot's goal is in reach comes with its count, and a slot the logic doesn't say it for isn't known" do
    s = asked(make_state(), %AvailableAnswer{available: %{1 => 3, 2 => 1}, finishable: %{1 => true}})
    assert card(s, 1).finishable == true
    assert detail(s, 1).finishable == true
    # Its condition failed, or a logic of before: not known
    assert card(s, 2).finishable == nil
    # Asked again (a check), its goal is out of reach now: so it says, not the last answer
    s = SessionState.on_room_update(s, 1, json(~s({"checked_locations":[10, 11]})))
    s = asked(s, %AvailableAnswer{available: %{1 => 2}, finishable: %{1 => false}})
    assert card(s, 1).finishable == false
    # An answer without it (a gateway of before) forgets it
    s = SessionState.on_room_update(s, 1, json(~s({"checked_locations":[10, 11, 12]})))
    s = asked(s, %AvailableAnswer{available: %{1 => 1}})
    assert detail(s, 1).finishable == nil
  end

  # A slot's count by the pack is its reachable checks, the session logic's where it doesn't judge, live while it
  # reports
  test "a slot's count by the pack is its reachable checks, live while it reports" do
    s = SessionState.set_connected(make_state(), true)
    # The session's logic: Chest B and Boss of Alice's open checks, none of Bob's
    s = asked(s, %AvailableAnswer{available: %{1 => 2, 2 => 0}, locations: %{1 => [11, 13]}})
    open = %{1 => {"APQuest", ["Chest B", "Chest C", "Boss"]}, 2 => {"APQuest", ["Pot", "Door"]}}
    assert Logic.open_checks(s) == open
    # The pack judges Chest B (not reachable) and Chest C (reachable), not Boss: that one is the session logic's
    version = s.version
    s = Logic.on_pack_count(s, 1, @judged)
    assert s.version > version
    assert pair(card(s, 1)) == {2, true}
    alice = detail(s, 1)
    assert alice.available == 2
    assert alice.available_pack == true
    assert alice.pack_available_locations == ["Boss", "Chest C"]
    # Always the session logic's
    assert alice.available_locations == ["Boss", "Chest B"]
    # Bob: the session logic's alone
    assert pair(card(s, 2)) == {0, nil}
    assert detail(s, 2).pack_available_locations == nil
    # The same answer again: nothing new for the dashboard
    version = s.version
    s = Logic.on_pack_count(s, 1, @judged)
    assert s.version == version
    # Chest C checked: only what is still open counts (the session logic's Boss)
    s = SessionState.on_room_update(s, 1, json(~s({"cmd":"RoomUpdate","checked_locations":[12]})))
    assert card(s, 1).available == 1
    assert detail(s, 1).pack_available_locations == ["Boss"]
    # Starting again, the game server not running, no answer: the last count, not live
    s = Logic.on_pack_count(s, 1, :kept)
    assert pair(card(s, 1)) == {1, false}
    assert detail(s, 1).available_pack == false
    # Live again, then the tracker's connection ends: not live
    s = Logic.on_pack_count(s, 1, @judged)
    assert card(s, 1).available_pack == true
    s = SessionState.set_connected(s, false)
    assert card(s, 1).available_pack == false
    s = s |> SessionState.set_connected(true) |> Logic.pack_not_live()
    assert card(s, 1).available_pack == false
    # Dropped (busy, failed, no pack): the session logic's count again
    s = Logic.on_pack_count(s, 1, :dropped)
    assert pair(card(s, 1)) == {2, nil}
    assert detail(s, 1).pack_available_locations == nil
    assert detail(s, 1).available == 2
  end

  # A slot whose count both logics know has a choice, the pack's unless chosen, and the pack's list stays either way
  test "a slot whose count both logics know has a choice, the pack's unless chosen" do
    s = SessionState.set_connected(make_state(), true)
    # The session's logic doesn't know its count yet: nothing to choose, also with the pack's count
    assert {_s, nil} = Logic.choose_available_by(s, 1, :ours)
    s = Logic.on_pack_count(s, 1, @judged)
    assert detail(s, 1).available_by == nil
    assert {_s, nil} = Logic.choose_available_by(s, 1, :ours)
    # Both: the session's logic reaches every open check, the pack Chest C and (not judging it) Boss
    s = asked(s, %AvailableAnswer{available: %{1 => 3, 2 => 0}, locations: %{1 => [11, 12, 13]}})
    alice = detail(s, 1)
    assert alice.available_by == :pack
    assert {alice.available, alice.available_pack} == {2, true}
    assert Rounds.shown_available(alice) == ["Boss", "Chest C"]
    # Per viewer, never in the state's own
    refute alice.available_by_changeable
    assert pair(card(s, 1)) == {2, true}
    # Bob has no pack count, slot 9 isn't there: nothing to choose
    assert detail(s, 2).available_by == nil
    assert {_s, nil} = Logic.choose_available_by(s, 2, :ours)
    assert {_s, nil} = Logic.choose_available_by(s, 9, :ours)
    # Ours: the count and the list are the session's logic's, no pack mark; the pack's list stays (the maps)
    version = s.version
    {s, true} = Logic.choose_available_by(s, 1, :ours)
    assert s.version > version
    assert pair(card(s, 1)) == {3, nil}
    alice = detail(s, 1)
    assert alice.available_by == :ours
    assert {alice.available, alice.available_pack} == {3, nil}
    assert alice.pack_available_locations == ["Boss", "Chest C"]
    assert Rounds.shown_available(alice) == ["Boss", "Chest B", "Chest C"]
    # The range route's lists as well
    assert Rounds.checks_of(alice, :available, "") == ["Boss", "Chest B", "Chest C"]
    assert Rounds.checks_of(alice, :missing, "") == []
    # The same again: nothing new for the dashboard
    version = s.version
    {s, false} = Logic.choose_available_by(s, 1, :ours)
    assert s.version == version
    # Its PopTracker goes on being heard: its count is kept, not shown
    s = Logic.on_pack_count(s, 1, :kept)
    assert pair(card(s, 1)) == {3, nil}
    # Back to the pack's: at once, as its last known count
    {s, true} = Logic.choose_available_by(s, 1, :pack)
    assert pair(card(s, 1)) == {2, false}
    # The pack's count gone: nothing to choose, the choice stays for when it is back
    {s, true} = Logic.choose_available_by(s, 1, :ours)
    s = Logic.on_pack_count(s, 1, :dropped)
    assert detail(s, 1).available_by == nil
    assert pair(card(s, 1)) == {3, nil}
    s = Logic.on_pack_count(s, 1, @judged)
    assert detail(s, 1).available_by == :ours
    assert pair(card(s, 1)) == {3, nil}
  end

  test "the cheats' locations available now are what the slot's count is made of, the pack's or the session logic's" do
    s = SessionState.set_connected(make_state(), true)
    count = fn s, slot -> card(s, slot).available end
    # What the cheats' list shows: the pack's where that is the count, else the session logic's
    listed = fn s, name -> Queries.available_now(s, name).pack || Queries.available_now(s, name).ours end
    # Not asked yet: neither knows
    assert Queries.available_now(s, "Alice") == %AvailableNow{pack: nil, ours: nil, asked: false}
    # The session's logic reaches every open check of Alice's; it has no answer for Bob's game
    s = asked(s, %AvailableAnswer{available: %{1 => 3, 2 => nil}, locations: %{1 => [11, 12, 13]}})
    ours = ["Boss", "Chest B", "Chest C"]
    assert Queries.available_now(s, "Alice") == %AvailableNow{pack: nil, ours: ours, asked: true}
    assert count.(s, 1) == length(listed.(s, "Alice"))
    assert Queries.available_now(s, "Bob") == %AvailableNow{pack: nil, ours: nil, asked: true}
    assert count.(s, 2) == nil
    # The pack judges Chest B (not reachable) and Chest C (reachable), not Boss: its list and its count, by default
    s = Logic.on_pack_count(s, 1, @judged)
    assert Queries.available_now(s, "Alice").pack == ["Boss", "Chest C"]
    assert listed.(s, "Alice") == ["Boss", "Chest C"]
    assert count.(s, 1) == 2
    # The slot's choice is the session's logic: its list and its count
    {s, true} = Logic.choose_available_by(s, 1, :ours)
    assert Queries.available_now(s, "Alice").pack == nil
    assert listed.(s, "Alice") == ["Boss", "Chest B", "Chest C"]
    assert count.(s, 1) == 3
    # A check leaves the list and the count at once; what it opens comes when the logic is asked again
    s = SessionState.on_room_update(s, 1, json(~s({"cmd":"RoomUpdate","checked_locations":[13]})))
    assert listed.(s, "Alice") == ["Chest B", "Chest C"]
    assert count.(s, 1) == 2
    s = asked(s, %AvailableAnswer{available: %{1 => 2}, locations: %{1 => [11, 12]}})
    assert count.(s, 1) == length(listed.(s, "Alice"))
    # Nothing reachable: an empty list
    alice = s |> Logic.logic_slots() |> Enum.filter(&(&1.slot == 1))
    s = Logic.on_available(s, alice, %AvailableAnswer{available: %{1 => 0}, locations: %{1 => []}})
    assert listed.(s, "Alice") == []
    assert count.(s, 1) == 0
    # No such slot
    assert Queries.available_now(s, "Nobody") == nil
  end

  # A slot's choice comes back with the state kept, one made since its start wins, and a state kept before reads as the
  # pack's
  test "a slot's choice comes back with the state kept, one made since its start wins" do
    counted = fn state ->
      state = SessionState.set_connected(state, true)
      answer = %AvailableAnswer{available: %{1 => 3, 2 => 2}, locations: %{1 => [11, 12, 13], 2 => [20, 21]}}

      state
      |> asked(answer)
      |> Logic.on_pack_count(1, {:live, %{judged: ["Chest C"], reachable: []}})
      |> Logic.on_pack_count(2, {:live, %{judged: ["Pot"], reachable: []}})
    end

    s = counted.(make_state())
    {s, true} = Logic.choose_available_by(s, 1, :ours)
    # Bob's chosen as it was: kept all the same
    {s, false} = Logic.choose_available_by(s, 2, :pack)
    kept = Kept.kept_json(s)
    # A history file of before has none
    refute Kept.history_json(s) =~ "OURS"

    {t, true} = Logic.choose_available_by(counted.(make_state()), 2, :ours)
    t = t |> Kept.load_saved(kept) |> Kept.apply_saved()
    assert detail(t, 1).available_by == :ours
    assert card(t, 1).available == 3
    # Bob's was chosen since its start
    assert detail(t, 2).available_by == :ours
    # Kept again as it is now
    u = make_state() |> Kept.load_saved(Kept.kept_json(t)) |> Kept.apply_saved() |> counted.()
    assert Enum.map([1, 2], &detail(u, &1).available_by) == [:ours, :ours]

    # Kept by a tracker of before (no choices in it): the pack's
    older = kept |> JSON.decode!() |> Map.delete("availableBy") |> JSON.encode!()
    v = make_state() |> Kept.load_saved(older) |> Kept.apply_saved() |> counted.()
    assert Enum.map([1, 2], &detail(v, &1).available_by) == [:pack, :pack]
    assert card(v, 1).available == 2
  end

  test "a pack's count whose judged checks are all done, or whose pack went, is the session logic's again" do
    s = SessionState.set_connected(make_state(), true)
    s = asked(s, %AvailableAnswer{available: %{1 => 2, 2 => 1}, locations: %{1 => [11], 2 => [21]}})
    # Chest C judged not reachable, Chest B and Boss the session logic's (only Chest B)
    s = Logic.on_pack_count(s, 1, {:live, %{judged: ["Chest C"], reachable: []}})
    assert pair(card(s, 1)) == {1, true}
    # Chest C checked: the pack judges nothing still open
    s = SessionState.on_room_update(s, 1, json(~s({"cmd":"RoomUpdate","checked_locations":[12]})))
    assert pair(card(s, 1)) == {2, nil}
    # Bob's pack is no longer in use for his game: dropped
    s = Logic.on_pack_count(s, 2, {:live, %{judged: ["Pot", "Door"], reachable: ["Pot", "Door"]}})
    assert pair(card(s, 2)) == {2, true}
    s = Logic.drop_packs_other_than(s, ["Another Game"])
    assert pair(card(s, 2)) == {1, nil}
    # A Kept or Dropped for a slot with nothing kept changes nothing
    version = s.version
    s = s |> Logic.on_pack_count(2, :kept) |> Logic.on_pack_count(2, :dropped) |> Logic.pack_not_live()
    assert s.version == version
  end

  test "a percentage is 100 only when nothing is left" do
    assert Output.percent(4_998, 5_000) == 99.9
    assert Output.percent(19_999, 20_000) == 99.9
    assert Output.percent(5_000, 5_000) == 100.0
    assert Output.percent(1, 6) == 16.7
    assert Output.percent(0, 0) == 0.0
    # Half to even: 6.25 % is 6.2
    assert Output.percent(1, 16) == 6.2
  end

  test "a slot's end is a step of its own: every check without the goal isn't 100" do
    assert Output.progress(4, 4, [:online]) == 80.0
    assert Output.progress(4, 4, [:complete]) == 100.0
    assert Output.progress(2, 4, [:goal]) == 60.0
    assert Output.progress(4, 4, [:released]) == 100.0
    # Two slots, one finished; and one without a check
    assert Output.progress(8, 8, [:complete, :idle]) == 90.0
    assert Output.progress(0, 0, [:online]) == 0.0
    assert Output.progress(0, 0, [:complete]) == 100.0
  end

  test "an archive of before reads playing as online" do
    assert ViewJson.read_player_status("playing") == {:ok, :online}
    assert ViewJson.read_player_status("online") == {:ok, :online}
    assert ViewJson.read_player_status("dancing") == :error
  end

  test "whoever may not read the logic's reason gets the warning without it" do
    s = locked_session()
    s = asked(s, %AvailableAnswer{available: %{1 => 2, 2 => 0, 3 => 1}, mismatches: %{3 => "Chest B: not reachable"}})
    summary = summary(s)
    # An empty reason is a warning without its words; no warning stays none
    blanked = Rounds.without_logic_reasons(summary).players
    mismatch = fn players, slot -> Enum.find(players, &(&1.slot == slot)).logic_mismatch end
    assert {mismatch.(blanked, 3), mismatch.(blanked, 1)} == {"", nil}
    assert Rounds.without_logic_reason(detail(s, 3)).logic_mismatch == ""
    assert Rounds.without_logic_reason(detail(s, 1)).logic_mismatch == nil
    # The summary itself keeps the reason, for those who may read it
    assert mismatch.(summary.players, 3) == "Chest B: not reachable"
  end

  test "a slot whose rebuild doesn't fit its seed keeps its numbers, with the reason" do
    reason = "Chest B: not reachable in sphere 1"
    s = asked(locked_session(), %AvailableAnswer{available: %{1 => 2, 2 => 0, 3 => 1}, mismatches: %{3 => reason}})
    bob = card(s, 3)
    assert {bob.available, bob.logic_mismatch} == {1, reason}
    assert detail(s, 3).logic_mismatch == reason
    assert card(s, 1).logic_mismatch == nil
    # Asked again (a check), it fits now: no warning
    s = SessionState.on_room_update(s, 3, json(~s({"checked_locations":[10]})))
    s = asked(s, %AvailableAnswer{available: %{3 => 1}})
    assert detail(s, 3).logic_mismatch == nil
  end
end
