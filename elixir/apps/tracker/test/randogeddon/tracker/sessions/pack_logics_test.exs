defmodule Randogeddon.Tracker.Sessions.PackLogicsTest do
  # The pack's own logic as the web app gets it (PackLogicsTest.kt): made-up packs and made-up reports of the gateway,
  # each answer kept for a second of the test's clock
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Core.Models.PreparedPack
  alias Randogeddon.Tracker.Sessions.PackLogics
  alias Randogeddon.Tracker.Sessions.PackViews
  alias Randogeddon.Tracker.Sessions.SummaryJson
  alias Randogeddon.Tracker.State.PackCount
  alias Randogeddon.Tracker.StateFixtures

  @moduletag :capture_log

  @logics :pack_logics_test
  @clock :pack_logics_test_clock
  @id "brave-otter"
  @pack "meadow_pack-1.2.0"

  @sections %{
    "Bucket" => "@Old Well/Bucket",
    "Chest A" => "@Oak/Chest",
    "Chest B" => "@Oak/Chest",
    "Fish" => "@Cave/Pool",
    "Flour" => "@Mill/Flour",
    "Rope" => "@Attic/Rope",
    "Lamp" => "@Attic/Lamp",
    "Glitch" => "@Cliff/Ledge"
  }

  @tabs [
    %{title: "World", maps: ["Overworld", "Cave"]},
    %{title: "Underground", maps: ["Cave"]},
    %{title: "House", maps: ["Attic"]},
    %{title: "Gone", maps: ["Nowhere"]}
  ]

  @maps ["Overworld", "Cave", "Attic"]

  # Every status but `:running`, as the web app reads it
  @others %{
    starting: "STARTING",
    no_poptracker: "NO_POPTRACKER",
    no_pack: "NO_PACK",
    server_not_running: "SERVER_NOT_RUNNING",
    busy: "BUSY",
    failed: "FAILED",
    gateway_unavailable: "GATEWAY_UNAVAILABLE",
    slot_locked: "SLOT_LOCKED"
  }

  defp pack do
    maps =
      for name <- @maps do
        %{name: name, image: nil, type: nil, hash: nil, width: nil, height: nil, size: 16, border: 0, places: []}
      end

    pack = %PreparedPack{id: @pack, name: "Meadow Map Pack", game: "Meadow Quest", in_use: true}
    %{pack | maps: maps, tabs: @tabs, check_sections: @sections}
  end

  defp section(level, visible \\ true), do: %{level: level, available: 1, visible: visible}

  defp running(sections, tabs \\ []),
    do: %PopTrackerReport{status: :running, pack: @pack, sections: sections, tabs: tabs, reported_at: 1_234}

  defp logic(report, names, items \\ false, last \\ nil),
    do: PackViews.logic(report, pack(), %{names: names, items: items, last: last})

  defp alone(status), do: %{"status" => status, "levels" => %{}, "hidden" => []}

  # The items `codes` as they are answered
  defp items(codes), do: PopTrackerReport.fields(StateFixtures.items_report(@pack, 0, codes))["items"]

  # ------------------------------------------------------------------------------------------------ what is shown

  test "each check gets its section's level, the hidden ones listed, PopTracker's own extras as reachable" do
    report =
      running(%{
        "@Old Well/Bucket" => section(6),
        "@Oak/Chest" => section(3),
        "@Cave/Pool" => section(0, false),
        "@Mill/Flour" => section(7),
        "@Attic/Rope" => section(1),
        "@Cliff/Ledge" => section(5),
        # A level PopTracker doesn't have: none
        "@Attic/Lamp" => section(4)
      })

    # The slot's checks: not Glitch; Elsewhere has no section
    names = ["Bucket", "Chest A", "Chest B", "Fish", "Flour", "Rope", "Lamp", "Elsewhere"]

    assert logic(report, names) == %{
             "status" => "RUNNING",
             "levels" => %{
               "Bucket" => "REACHABLE",
               "Chest A" => "INSPECT",
               "Chest B" => "INSPECT",
               "Fish" => "NOT_REACHABLE",
               "Flour" => "REACHABLE",
               "Rope" => "REACHABLE"
             },
             "hidden" => ["Fish"],
             "reportedAt" => 1_234
           }

    assert logic(report, ["Glitch"])["levels"] == %{"Glitch" => "SEQUENCE_BREAK"}
  end

  test "anything but a running PopTracker of this pack is its status alone" do
    for {status, name} <- @others do
      assert logic(%PopTrackerReport{status: status, pack: @pack}, ["Bucket"]) == alone(name), name
    end

    # Of another preparation (or pack): starting, it is started anew
    other = %{running(%{"@Old Well/Bucket" => section(6)}) | pack: "meadow_pack-1.3.0"}
    assert logic(other, ["Bucket"]) == alone("STARTING")
  end

  test "the map is the last tab of the burst that shows one, else the first of the last that shows several" do
    # Nested: the outer tab with several, the inner with one
    assert PackViews.shown_map(["World", "Underground"], @tabs, @maps) == "Cave"
    assert PackViews.shown_map(["House", "World"], @tabs, @maps) == "Attic"
    # Only one with several: its first
    assert PackViews.shown_map(["World"], @tabs, @maps) == "Overworld"
    # None, or none of this pack (a tab of another, one whose maps the slot's map doesn't have)
    assert PackViews.shown_map([], @tabs, @maps) == nil
    assert PackViews.shown_map(["Settings", "Gone"], @tabs, @maps) == nil
    # A tab of the burst with a map this slot's pack map hasn't: only those it has count
    assert PackViews.shown_map(["World"], @tabs, ["Overworld"]) == "Overworld"
    assert logic(running(%{}, ["Items", "Underground", "Settings"]), [])["map"] == "Cave"
  end

  test "asked for, a running PopTracker's items are now's, with any other status the last known of this pack" do
    report = %{StateFixtures.items_report(@pack, 2_000, ["lamp", "rope"]) | reported_at: 1_234}
    last = StateFixtures.items_report(@pack, 1_000, ["lamp"])
    # Not asked for: none, the answer as before
    refute is_map_key(logic(report, ["Bucket"], false, last), "items")
    now = logic(report, ["Bucket"], true, last)
    assert {now["status"], now["items"], now["itemsAt"]} == {"RUNNING", items(["lamp", "rope"]), 2_000}
    # Asked for while no PopTracker reports: the last known and when they were reported; none known, none
    known = %{"items" => items(["lamp"]), "itemsAt" => 1_000}

    for {status, name} <- Map.delete(@others, :slot_locked) do
      stopped = %PopTrackerReport{status: status, pack: @pack}
      assert logic(stopped, ["Bucket"], true, last) == Map.merge(alone(name), known), name
      assert logic(stopped, ["Bucket"], true) == alone(name), name
    end

    # A slot still locked: none, also none last known
    assert logic(%PopTrackerReport{status: :slot_locked}, ["Bucket"], true, last) == alone("SLOT_LOCKED")
    # Another preparation running: starting, with the last known
    other = %{report | pack: "meadow_pack-1.3.0"}
    assert logic(other, [], true, last) == Map.merge(alone("STARTING"), known)
    # The last known of another pack than the one in use: none
    of_before = %{last | pack: "meadow_pack-1.1.0"}
    assert PackViews.with_last_items(alone("SERVER_NOT_RUNNING"), of_before, pack()) == alone("SERVER_NOT_RUNNING")
  end

  # -------------------------------------------------------------------------------------------- the count and items

  test "the pack judges an open check by a section it shows with a known level, available where it reaches it" do
    report =
      running(%{
        "@Old Well/Bucket" => section(6),
        # Inspect only and a sequence break: judged, not available
        "@Oak/Chest" => section(3),
        "@Cliff/Ledge" => section(5),
        # Hidden: not judged (the session's logic counts it)
        "@Cave/Pool" => section(6, false),
        # Partial and cleared are reachable
        "@Mill/Flour" => section(7),
        "@Attic/Rope" => section(1),
        # A level PopTracker doesn't have: not judged
        "@Attic/Lamp" => section(4)
      })

    # Elsewhere has no section in the pack; Chest B is checked already (not open)
    open = ["Bucket", "Chest A", "Glitch", "Fish", "Flour", "Rope", "Lamp", "Elsewhere"]
    assert {:live, %{judged: judged, reachable: reachable}} = PackCount.of(report, pack(), open)
    assert Enum.sort(judged) == ["Bucket", "Chest A", "Flour", "Glitch", "Rope"]
    assert Enum.sort(reachable) == ["Bucket", "Flour", "Rope"]
    # A section PopTracker didn't report: not judged either
    one = running(%{"@Old Well/Bucket" => section(6)})
    assert PackCount.of(one, pack(), ["Bucket", "Flour"]) == {:live, %{judged: ["Bucket"], reachable: ["Bucket"]}}
    # None of the open checks judged: the count is the session's logic's
    none = running(%{"@Cave/Pool" => section(6, false), "@Attic/Lamp" => section(4)})
    assert PackCount.of(none, pack(), ["Fish", "Lamp", "Elsewhere"]) == :dropped
    assert PackCount.of(one, pack(), []) == :dropped
  end

  test "starting, a game server not running, no answer and another preparation keep the last count, the rest drop it" do
    kept = [:starting, :server_not_running, :gateway_unavailable]

    for {status, name} <- @others do
      told = PackCount.of(%PopTrackerReport{status: status, pack: @pack}, pack(), ["Bucket"])
      assert told == if(status in kept, do: :kept, else: :dropped), name
    end

    # Of another preparation (or pack): it is started anew, the last count stays
    other = %{running(%{"@Old Well/Bucket" => section(6)}) | pack: "meadow_pack-1.3.0"}
    assert PackCount.of(other, pack(), ["Bucket"]) == :kept
  end

  test "the items kept are a running PopTracker's of its pack, at most 4000, their texts cut as the gateway does" do
    lamp = StateFixtures.items_report(@pack, 5_000, ["lamp"])
    # None reported, not running, no pack named: nothing to keep
    assert PackCount.last_items_of(running(%{})) == nil
    assert PackCount.last_items_of(%{lamp | status: :server_not_running}) == nil
    assert PackCount.last_items_of(%{lamp | pack: nil}) == nil
    # Only the pack, the items and when (the report's time where the items have none of their own)
    more = %{running(%{"@Old Well/Bucket" => section(6)}, ["World"]) | items: lamp.items}
    assert PackCount.last_items_of(more) == %{lamp | items_at: 1_234}
    assert PackCount.last_items_of(%{more | items_at: 5_000}) == lamp
    # Nothing to cut: the same
    assert PackCount.cut_items(lamp.items) == lamp.items

    many = Map.new(1..4_100, &{"item#{&1}", PopTrackerReport.item_state(icon: "images/item.png")})
    assert map_size(PackCount.last_items_of(%{more | items: many}).items) == 4_000

    long = [icon: String.duplicate("i", 500), type: String.duplicate("t", 70), badge: String.duplicate("b", 61)]
    long = PopTrackerReport.item_state([badge_color: String.duplicate("c", 61)] ++ long)
    cut = PackCount.cut_items(%{String.duplicate("x", 401) => long, "lamp" => long})
    assert Map.keys(cut) == ["lamp"]
    texts = [cut["lamp"].icon, cut["lamp"].type, cut["lamp"].badge, cut["lamp"].badge_color]
    assert Enum.map(texts, &String.length/1) == [400, 60, 60, 60]
  end

  # ------------------------------------------------------------------------------------------------ the questions

  # The process with the test's clock; `ask` answers it
  defp start(ask, options \\ []) do
    clock = [fn -> 1_766_217_600_000 end, [name: @clock]]
    start_supervised!(%{id: @clock, start: {Agent, :start_link, clock}})
    own = [name: @logics, ask: ask, clock: fn -> Agent.get(@clock, & &1) end]
    start_supervised!({PackLogics, own ++ options})
    :ok
  end

  defp later(ms), do: Agent.update(@clock, &(&1 + ms))

  # A gateway that tells the test of each question, and waits for its word
  defp held do
    test = self()

    fn id, slot, _background ->
      send(test, {:asked, slot, self()})

      receive do
        :go -> running(%{}, ["#{id}/#{slot}"])
      end
    end
  end

  # A gateway that answers at once, telling the test of each question
  defp ready do
    test = self()

    fn _id, slot, background ->
      send(test, {:asked, slot, background})
      running(%{}, [if(background, do: "background", else: "viewer")])
    end
  end

  test "an answer is kept a second, and viewers of one slot cost one call" do
    :ok = start(held())
    # Five at once for one slot, one for another: two calls
    asked = for slot <- [1, 1, 1, 1, 1, 2], do: Task.async(fn -> PackLogics.report(@logics, @id, slot) end)

    for slot <- [1, 2] do
      assert_receive {:asked, ^slot, gateway}, 5_000
      send(gateway, :go)
    end

    answers = Task.await_many(asked)
    assert Enum.map(answers, & &1.tabs) == List.duplicate(["brave-otter/1"], 5) ++ [["brave-otter/2"]]
    refute_received {:asked, _slot, _gateway}
    # Within the second: kept; after it: asked again
    :ok = later(999)
    assert PackLogics.report(@logics, @id, 1) == hd(answers)
    refute_received {:asked, _slot, _gateway}
    :ok = later(1)
    again = Task.async(fn -> PackLogics.report(@logics, @id, 1) end)
    assert_receive {:asked, 1, gateway}, 5_000
    send(gateway, :go)
    assert Task.await(again) == hd(answers)
  end

  test "a gateway that doesn't answer is said so" do
    :ok = start(fn _id, _slot, _background -> raise "The gateway can't be reached" end)
    assert PackLogics.report(@logics, @id, 1) == %PopTrackerReport{status: :gateway_unavailable}
    assert PackLogics.report(@logics, @id, 1, true) == %PopTrackerReport{status: :gateway_unavailable}
  end

  test "someone who goes leaves nobody waiting, nor does a question that ends without an answer" do
    :ok = start(held())
    first = spawn(fn -> PackLogics.report(@logics, @id, 1) end)
    assert_receive {:asked, 1, gateway}, 5_000
    second = Task.async(fn -> PackLogics.report(@logics, @id, 1) end)
    true = Process.exit(first, :kill)
    send(gateway, :go)
    assert Task.await(second).status == :running

    third = Task.async(fn -> PackLogics.report(@logics, @id, 2) end)
    assert_receive {:asked, 2, gateway}, 5_000
    true = Process.exit(gateway, :kill)
    assert Task.await(third).status == :gateway_unavailable
  end

  test "the background's answers and a viewer's are kept apart, so a viewer's question reaches the gateway as one" do
    :ok = start(ready())
    assert PackLogics.report(@logics, @id, 1, true).tabs == ["background"]
    # Within the second: the background's answer isn't the viewer's
    for _twice <- 1..2, do: assert(PackLogics.report(@logics, @id, 1).tabs == ["viewer"])
    assert PackLogics.report(@logics, @id, 1, true).tabs == ["background"]
    assert_received {:asked, 1, true}
    assert_received {:asked, 1, false}
    refute_received {:asked, _slot, _background}
  end

  test "each answer of the gateway, a viewer's or the background's, is heard once, a kept one or none isn't" do
    test = self()
    :ok = start(ready(), on_report: fn id, slot, report -> send(test, {:heard, id, slot, report.tabs}) end)
    for background <- [false, false, true], do: PackLogics.report(@logics, @id, 1, background)
    # Heard by the time it is answered
    assert_received {:heard, @id, 1, ["viewer"]}
    assert_received {:heard, @id, 1, ["background"]}
    refute_received {:heard, _id, _slot, _tabs}
  end

  test "no answer isn't heard" do
    test = self()
    hear = fn _id, _slot, _report -> send(test, :heard) end
    :ok = start(fn _id, _slot, _background -> raise "The gateway can't be reached" end, on_report: hear)
    assert PackLogics.report(@logics, @id, 1).status == :gateway_unavailable
    refute_received :heard
  end

  test "one that fails to hear it still gets its answer" do
    :ok = start(ready(), on_report: fn _id, _slot, _report -> raise "The state is gone" end)
    assert PackLogics.report(@logics, @id, 1).status == :running
  end

  # ----------------------------------------------------------------------------------------- kept and archived ones

  test "a summary or detail kept or archived says its pack counts are the last known" do
    players = [%{"slot" => 1, "availablePack" => true}, %{"slot" => 2, "availablePack" => false}, %{"slot" => 3}]
    kept = SummaryJson.with_pack_not_live(%{"title" => "t", "players" => players})

    assert kept == %{
             "title" => "t",
             "players" => [
               %{"slot" => 1, "availablePack" => false},
               %{"slot" => 2, "availablePack" => false},
               %{"slot" => 3}
             ]
           }

    detail = %{"slot" => 1, "missing" => []}
    assert SummaryJson.with_pack_not_live(Map.put(detail, "availablePack", true))["availablePack"] == false
    assert SummaryJson.with_pack_not_live(detail) == detail
  end

  test "a kept dashboard's pack count of a slot still locked goes, its count is none, the open slots' stay" do
    names = ["Bucket", "Flour"]
    locked = %{"key" => "World Key 1", "unlocked" => false}
    open = %{"key" => "World Key 2", "unlocked" => true}
    card = %{"available" => 2, "availablePack" => false}
    detail = Map.put(card, "packAvailableLocations", names)
    [first, second, third] = for slot <- 1..3, do: %{"slot" => slot}

    kept = %{
      "summary" => %{
        "players" => [
          first |> Map.merge(card) |> Map.put("lock", locked),
          second |> Map.merge(card) |> Map.put("lock", open),
          Map.put(third, "available", 1)
        ]
      },
      "details" => [Map.merge(first, detail), Map.merge(second, detail), Map.put(third, "available", 1)]
    }

    shown = SummaryJson.without_locked_packs(kept)

    assert shown["summary"]["players"] == [
             Map.merge(first, %{"available" => 0, "lock" => locked}),
             second |> Map.merge(card) |> Map.put("lock", open),
             Map.put(third, "available", 1)
           ]

    assert shown["details"] == [
             Map.put(first, "available", 0),
             Map.merge(second, detail),
             Map.put(third, "available", 1)
           ]

    # Nothing of the kind: the same
    assert SummaryJson.without_locked_packs(shown) == shown
  end
end
