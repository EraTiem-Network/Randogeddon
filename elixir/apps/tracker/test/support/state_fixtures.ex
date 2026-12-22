defmodule Randogeddon.Tracker.StateFixtures do
  @moduledoc """
  The session state's tests' packets and sessions (SessionStateTest.kt's fixtures): recorded-shape packets of
  Archipelago 0.6.8 for two players (Alice, Bob) and an item link group, a session with a World Locks slot, one with a
  Lockageddon slot.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.BlockedCheck
  alias Randogeddon.Core.Models.BlockedItem
  alias Randogeddon.Core.Models.BlockedItemFound
  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Tracker.State.Feed
  alias Randogeddon.Tracker.State.Kept
  alias Randogeddon.Tracker.State.Lines
  alias Randogeddon.Tracker.State.Lines.CheatLine
  alias Randogeddon.Tracker.State.Lines.CheckedLocation
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.State.Output
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.ViewJson
  alias Randogeddon.Tracker.State.Views.PlayerSummary
  alias Randogeddon.Tracker.State.Views.Summary

  @doc "A packet (or any value) from its JSON text, as the tracker decodes them."
  @spec json(String.t()) :: term()
  def json(text) do
    {:ok, value} = Model.decode(text)
    value
  end

  @doc "The `RoomInfo` of seed 1234."
  @spec room_info_text() :: String.t()
  def room_info_text do
    ~s({"cmd":"RoomInfo","seed_name":"1234","games":["APQuest","Archipelago"],) <>
      ~s("version":{"major":0,"minor":6,"build":8,"class":"Version"},) <>
      ~s("generator_version":{"major":0,"minor":6,"build":8,"class":"Version"},"hint_cost":10,"permissions":{}})
  end

  @doc "The `RoomInfo` of seed 1234, decoded."
  @spec room_info() :: map()
  def room_info, do: json(room_info_text())

  @doc "The `RoomInfo` of another seed."
  @spec room_info(String.t()) :: map()
  def room_info(seed), do: %{room_info() | "seed_name" => seed}

  @doc "`Connected` to `slot` with its checked and missing locations."
  @spec connected(integer(), [integer()], [integer()]) :: map()
  def connected(slot, checked, missing) do
    json(
      ~s({"cmd":"Connected","team":0,"slot":#{slot},) <>
        ~s("players":[{"team":0,"slot":1,"alias":"Alice","name":"Alice","class":"NetworkPlayer"},) <>
        ~s({"team":0,"slot":2,"alias":"Bobby","name":"Bob","class":"NetworkPlayer"}],) <>
        ~s("slot_info":{"1":{"name":"Alice","game":"APQuest","type":1,"group_members":[],"class":"NetworkSlot"},) <>
        ~s("2":{"name":"Bob","game":"APQuest","type":1,"group_members":[],"class":"NetworkSlot"},) <>
        ~s("3":{"name":"Link","game":"APQuest","type":2,"group_members":[1,2],"class":"NetworkSlot"}},) <>
        ~s("checked_locations":#{JSON.encode!(checked)},"missing_locations":#{JSON.encode!(missing)},"hint_points":0})
    )
  end

  @doc "A `NetworkItem` as JSON text."
  @spec item(integer(), integer(), integer(), integer()) :: String.t()
  def item(item, location, player, flags \\ 0) do
    ~s({"item":#{item},"location":#{location},"player":#{player},"flags":#{flags},"class":"NetworkItem"})
  end

  @doc "The two players' session, its data package known; the clock `clock` (0 by default)."
  @spec make_state((-> integer())) :: SessionState.t()
  def make_state(clock \\ fn -> 0 end) do
    {s, true} = clock |> SessionState.new() |> SessionState.on_room_info(room_info())

    s
    |> SessionState.on_connected(1, connected(1, [10], [11, 12, 13]))
    |> SessionState.on_connected(2, connected(2, [], [20, 21]))
    |> SessionState.on_data_package(
      json(
        ~s({"data":{"games":{"APQuest":{"item_name_to_id":{"Sword":100,"Key":101},) <>
          ~s("location_name_to_id":{"Chest A":10,"Chest B":11,"Chest C":12,"Boss":13,"Pot":20,"Door":21}}}}})
      )
    )
  end

  @doc "A state at 0 o'clock that knows nothing yet."
  @spec empty_state() :: SessionState.t()
  def empty_state, do: SessionState.new(fn -> 0 end)

  @doc "Alice plays two worlds, one of them locked; slot 4 is the World Locks slot holding its key."
  @spec locked_session() :: SessionState.t()
  def locked_session do
    slot_info =
      ~s({"1":{"name":"Alice-Quest","game":"APQuest","type":1},) <>
        ~s("2":{"name":"Alice-Locked","game":"APQuest","type":1},) <>
        ~s("3":{"name":"Bob","game":"APQuest","type":1},) <>
        ~s("4":{"name":"Locks","game":"World Locks","type":1}})

    connected = fn slot, missing ->
      json(
        ~s({"cmd":"Connected","team":0,"slot":#{slot},"players":[],"slot_info":#{slot_info},) <>
          ~s("checked_locations":[],"missing_locations":#{JSON.encode!(missing)}})
      )
    end

    {s, _new} = SessionState.on_room_info(empty_state(), room_info())

    s
    |> SessionState.on_connected(1, connected.(1, [10, 11]))
    |> SessionState.on_connected(2, connected.(2, [10, 11]))
    |> SessionState.on_connected(3, connected.(3, [10, 11]))
    |> SessionState.on_connected(4, connected.(4, []))
    |> SessionState.on_data_package(
      json(
        ~s({"data":{"games":{"APQuest":{"item_name_to_id":{"Sword":100},) <>
          ~s("location_name_to_id":{"Chest A":10,"Chest B":11}},) <>
          ~s("World Locks":{"item_name_to_id":{"World Key 1":7400000},"location_name_to_id":{}}}}})
      )
    )
    |> SessionState.on_set_reply("_read_slot_data_4", json(~s({"locks":{"World Key 1":"Alice-Locked"}})))
  end

  # The Lockageddon room's keys: the worlds each opens, the key location it hands out
  @lockageddon_keys [
    {"Lockageddon Key 1", ["Alice-Locked"], 1},
    {"Lockageddon Key 2", ["Alice-Locked"], 2},
    {"Boat 3", ["Bob"], 3},
    {"Lockageddon Key 4", ["Carol", "Dave"], 4}
  ]

  @doc """
  A Lockageddon room: slot 5 is the Lockageddon slot. Alice-Locked has two keys (any one opens it), Bob (The Wind
  Waker) one, and one key opens Carol (APQuest) and Dave (The Wind Waker) together.
  """
  @spec lockageddon_session([integer()]) :: SessionState.t()
  def lockageddon_session(alice_missing \\ []) do
    slot_info =
      ~s({"1":{"name":"Alice-Locked","game":"APQuest","type":1},) <>
        ~s("2":{"name":"Bob","game":"The Wind Waker","type":1},) <>
        ~s("3":{"name":"Carol","game":"APQuest","type":1},) <>
        ~s("4":{"name":"Dave","game":"The Wind Waker","type":1},) <>
        ~s("5":{"name":"Lockageddon","game":"Lockageddon","type":1}})

    connected = fn slot ->
      missing = if slot == 1, do: alice_missing, else: []

      json(
        ~s({"cmd":"Connected","team":0,"slot":#{slot},"players":[],"slot_info":#{slot_info},) <>
          ~s("checked_locations":[],"missing_locations":#{JSON.encode!(missing)}})
      )
    end

    {s, _new} = SessionState.on_room_info(empty_state(), room_info())

    1..5
    |> Enum.reduce(s, &SessionState.on_connected(&2, &1, connected.(&1)))
    |> SessionState.on_data_package(
      json(
        ~s({"data":{"games":{"APQuest":{"item_name_to_id":{"Sword":100},) <>
          ~s("location_name_to_id":{"Chest A":10,"Chest B":11}},) <>
          ~s("The Wind Waker":{"item_name_to_id":{},"location_name_to_id":{}},) <>
          ~s("Lockageddon":{"item_name_to_id":{"Lockageddon Key 1":7500000,) <>
          ~s("Lockageddon Key 2":7500001,"Boat 3":7501002,"Lockageddon Key 4":7500003},) <>
          ~s("location_name_to_id":{}}}}})
      )
    )
    |> SessionState.on_set_reply(
      "_read_slot_data_5",
      json(~s({"locks":{#{Enum.map_join(@lockageddon_keys, ",", &lock_entry/1)}}}))
    )
  end

  @doc """
  A session for what blocks a check (BlockedStepTest.kt's): Alice-HK (slot 1) and Bob-Lantern (2) play, Carol (3) is
  locked, Locks (4) is the World Locks slot holding Carol's key. Alice checked Chest A and received a Sword (useful,
  flags 2) from Bob's Chest A besides her starting Lamp; Carol's Chest A holds Alice's Rope (a progression item, from
  scouting it). The game's items have an arrow too, named in small letters.
  """
  @spec blocked_session() :: SessionState.t()
  def blocked_session do
    slot_info =
      ~s({"1":{"name":"Alice-HK","game":"APQuest","type":1},) <>
        ~s("2":{"name":"Bob-Lantern","game":"APQuest","type":1},) <>
        ~s("3":{"name":"Carol","game":"APQuest","type":1},) <>
        ~s("4":{"name":"Locks","game":"World Locks","type":1}})

    connected = fn slot, checked, missing ->
      json(
        ~s({"cmd":"Connected","team":0,"slot":#{slot},"players":[],"slot_info":#{slot_info},) <>
          ~s("checked_locations":#{JSON.encode!(checked)},"missing_locations":#{JSON.encode!(missing)}})
      )
    end

    room_info = %{room_info() | "games" => ["APQuest", "World Locks"]}
    {s, _new} = SessionState.on_room_info(empty_state(), room_info)
    received = "[#{item(101, -2, 0)},#{item(100, 10, 2, 2)}]"

    s
    |> SessionState.on_connected(1, connected.(1, [10], [11, 12]))
    |> SessionState.on_connected(2, connected.(2, [], [10, 11, 12]))
    |> SessionState.on_connected(3, connected.(3, [], [10, 11, 12]))
    |> SessionState.on_connected(4, connected.(4, [], []))
    |> SessionState.on_data_package(
      json(
        ~s({"data":{"games":{"APQuest":{"item_name_to_id":{"Sword":100,"Lamp":101,"Rope":102,"arrow":103},) <>
          ~s("location_name_to_id":{"Chest A":10,"Chest B":11,"Boss":12}},) <>
          ~s("World Locks":{"item_name_to_id":{"World Key 1":7400000},"location_name_to_id":{}}}}})
      )
    )
    |> SessionState.on_set_reply("_read_slot_data_4", json(~s({"locks":{"World Key 1":"Carol"}})))
    |> SessionState.on_received_items(1, json(~s({"index":0,"items":#{received}})))
    |> SessionState.on_location_info(3, json(~s({"cmd":"LocationInfo","locations":[#{item(102, 10, 1, 1)}]})))
  end

  @doc """
  The logic's answer about Alice-HK's Boss: it needs her Rope, which lies in Carol's Chest A; that check needs the key
  to Carol (the Locks slot's), which lies in Alice-HK's Chest B, reachable now.
  """
  @spec blocked_answer() :: BlockedCheck.t()
  def blocked_answer do
    chest_b = %BlockedCheck{slot: 1, location: 11, state: "REACHABLE"}
    key = %BlockedItem{item: 7_400_000, player: 4, at: [chest_b], copies: 1}
    carol = %BlockedCheck{slot: 3, location: 10, state: "BLOCKED", by: "ANY", needs: [key]}
    %BlockedCheck{slot: 1, location: 12, state: "BLOCKED", by: "ANY", needs: [rope(carol)]}
  end

  defp rope(carol), do: %BlockedItem{item: 102, player: 1, at: [carol], copies: 1}

  @doc """
  The logic's answer about where Alice-HK's Rope lies: the seed has two copies for her, one still to come, in Carol's
  Chest A, which needs the key to Carol, in Alice-HK's Chest B (reachable now).
  """
  @spec blocked_item_found() :: BlockedItemFound.t()
  def blocked_item_found do
    [rope] = blocked_answer().needs
    %BlockedItemFound{item: rope, placed: 2}
  end

  # A Lockageddon key's entry of its slot data: the worlds it opens, the `n`th key location it hands out
  defp lock_entry({key, slots, n}) do
    ~s("#{key}":{"slots":#{JSON.encode!(slots)},"location":"Key Location #{n}","location_id":#{7_599_999 + n}})
  end

  @doc "`finder` finds the key `item` (the `index`th the Lockageddon slot receives) at `ts`."
  @spec key_received(SessionState.t(), integer(), integer(), integer(), integer()) :: SessionState.t()
  def key_received(s, key, finder, ts, index) do
    found = item(key, 11, finder, 1)

    s
    |> Feed.on_print_json(json(~s({"type":"ItemSend","receiving":5,"item":#{found}})), ts)
    |> SessionState.on_received_items(5, json(~s({"index":#{index},"items":[#{found}]})))
  end

  @doc "A running PopTracker's report of `pack` with its items (`codes`, each with an image of its own) as of `at`."
  @spec items_report(String.t(), integer(), [String.t()]) :: PopTrackerReport.t()
  def items_report(pack, at, codes) do
    items = Map.new(codes, &{&1, PopTrackerReport.item_state(icon: "images/#{&1}.png", type: "toggle", active: true)})
    %PopTrackerReport{status: :running, pack: pack, items: items, items_at: at}
  end

  @doc "The summary as the tests take it (title `t`, no error), with `people`."
  @spec summary(SessionState.t(), [{String.t(), [String.t()]}]) :: Summary.t()
  def summary(s, people \\ []), do: Output.summary(s, title: "t", people: people)

  @doc "The summary's card of `slot`."
  @spec card(SessionState.t(), integer()) :: PlayerSummary.t()
  def card(s, slot), do: s |> summary() |> Map.fetch!(:players) |> Enum.find(&(&1.slot == slot))

  @doc "The feed's types, oldest first."
  @spec types(SessionState.t()) :: [atom()]
  def types(s), do: s |> SessionState.events() |> Enum.map(& &1.type)

  @doc "The summary as it is sent out (to the web app, into an archive)."
  @spec sent(Summary.t()) :: String.t()
  def sent(summary), do: summary |> ViewJson.summary() |> ApiJson.encode()

  @doc "An `ItemSend` of `location` of `sender`'s world, holding an item for `receiver`, as the gateway keeps it."
  @spec item_send(integer(), integer(), integer() | nil) :: String.t()
  def item_send(location, sender \\ 1, receiver \\ nil) do
    sent = item(100, location, sender, 1)
    ~s({"cmd":"PrintJSON","type":"ItemSend","receiving":#{receiver || sender},"item":#{sent}})
  end

  @doc "The line a location cheat keeps before its commands: its checks (slot and location), no feed line."
  @spec due_line([{integer(), integer()}]) :: String.t()
  def due_line(checks) do
    due = Enum.map(checks, fn {slot, location} -> %CheckedLocation{slot: slot, location: location} end)
    Lines.cheat_json(%CheatLine{message: "", action: :location, checks: due})
  end

  @doc "A state kept (`kept_json/1`) read back onto `s`."
  @spec restored(SessionState.t(), String.t()) :: SessionState.t()
  def restored(s, kept), do: s |> Kept.load_saved(kept) |> Kept.apply_saved()
end
