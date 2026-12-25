defmodule Randogeddon.Tracker.Sessions.RangesTest do
  # The long lists by ranges (shared's RangesTest.kt, and AvailablePackTest.kt's lists): a page kept within its list,
  # the feed's filters, a slot's checks by the logic that counts them, its items
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Sessions.Ranges

  test "a range is kept within the list, 1 to 200 rows" do
    all = Enum.to_list(0..499)
    assert Ranges.range(all, nil, nil) == {0, Enum.to_list(0..199)}
    assert Ranges.range(all, 490, 50) == {490, Enum.to_list(490..499)}
    assert Ranges.range(all, 9999, 10) == {500, []}
    assert Ranges.range(all, -5, 0) == {0, [0]}
    assert Ranges.range(all, 0, 100_000) == {0, Enum.to_list(0..199)}
    assert Ranges.range([], 3, 5) == {0, []}
    assert Ranges.most() == 200
  end

  test "the feed is filtered by slots, kind and search, newest first" do
    events = [
      %{"id" => 1, "type" => "item", "sender" => 1, "receiver" => 1, "flags" => 1, "itemName" => "Geo"},
      %{"id" => 2, "type" => "chat", "slot" => 2, "flags" => 0, "message" => "Hello there"},
      %{"id" => 3, "type" => "item", "sender" => 2, "receiver" => 1, "flags" => 0, "itemName" => "Star (1)"},
      %{"id" => 4, "type" => "hint", "finder" => 3, "receiver" => 1, "flags" => 1, "locationName" => "Lake"},
      %{"id" => 5, "type" => "handout", "sender" => 3, "receiver" => 3, "flags" => 1},
      %{"id" => 6, "type" => "goal", "slot" => 3, "flags" => 0, "playerName" => "Bob"},
      %{"id" => 7, "type" => "link", "flags" => 0, "link" => "DeathLink", "linkSource" => "Ada"}
    ]

    ids = fn slots, kind, query -> events |> Ranges.feed(slots, kind, query) |> Enum.map(& &1["id"]) end

    assert ids.(nil, "all", "") == [7, 6, 5, 4, 3, 2, 1]
    assert ids.([2], "all", "") == [3, 2]
    assert ids.([3], "all", "") == [6, 5, 4]
    # A filter of no slot at all matches nothing
    assert ids.([], "all", "") == []
    assert ids.(nil, "progression", "") == [5, 1]
    assert ids.(nil, "items", "") == [5, 3, 1]
    assert ids.(nil, "keys", "") == [6]
    assert ids.(nil, "hints", "") == [4]
    assert ids.(nil, "links", "") == [7]
    assert ids.(nil, "other", "") == [2]
    # A kind there isn't is every one
    assert ids.(nil, "nonsense", "") == ids.(nil, "all", "")
    assert ids.(nil, "all", "hello") == [2]
    # What is searched for is taken as it is, no pattern
    assert ids.(nil, "all", "star (") == [3]
    assert ids.(nil, "all", ".*") == []
    assert ids.([1], "items", "star") == [3]
  end

  test "a slot's checks are listed by the logic that counts them" do
    ours = %{"missing" => ["A", "B", "C"], "availableLocations" => ["B"]}
    pack = Map.put(ours, "packAvailableLocations", ["A", "C"])

    # No choice (only the pack counts it) or the pack's: its list; also when it reaches nothing
    assert Ranges.shown_available(pack) == ["A", "C"]
    assert Ranges.shown_available(ours) == ["B"]
    assert Ranges.shown_available(Map.put(ours, "packAvailableLocations", [])) == []
    assert Ranges.shown_available(Map.put(pack, "availableBy", "OURS")) == ["B"]
    assert Ranges.shown_available(Map.put(pack, "availableBy", "PACK")) == ["A", "C"]

    assert Ranges.checks(pack, :available, "") == ["A", "C"]
    assert Ranges.checks(pack, :missing, "") == ["B"]
    by_ours = Map.put(pack, "availableBy", "OURS")
    assert Ranges.checks(by_ours, :available, "") == ["B"]
    assert Ranges.checks(by_ours, :missing, "") == ["A", "C"]
    assert Ranges.checks(by_ours, :missing, "c") == ["C"]
    assert Ranges.checks(%{}, :missing, "") == []
  end

  test "a slot's items are searched by what they are, whose and where" do
    detail = %{
      "items" => [
        %{"item" => "Cloak", "from" => "Bob", "location" => "Star 1", "flags" => 1},
        %{"item" => "Geo", "from" => "Server", "location" => "", "flags" => 0}
      ],
      "sentItems" => [
        %{"item" => "Star", "to" => "Bob", "location" => "King's Pass", "flags" => 1},
        %{"item" => "Geo", "to" => "Ada", "location" => "Lake", "flags" => 0}
      ]
    }

    # Received: newest first
    assert detail |> Ranges.received_items("") |> Enum.map(& &1["item"]) == ["Geo", "Cloak"]
    assert detail |> Ranges.received_items("bob star") |> Enum.map(& &1["item"]) == ["Cloak"]
    assert detail |> Ranges.sent_items("") |> Enum.map(& &1["item"]) == ["Star", "Geo"]
    assert detail |> Ranges.sent_items("LAKE") |> Enum.map(& &1["item"]) == ["Geo"]
    assert Ranges.sent_items(%{}, "") == []
  end
end
