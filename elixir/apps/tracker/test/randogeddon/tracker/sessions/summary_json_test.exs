defmodule Randogeddon.Tracker.Sessions.SummaryJsonTest do
  # What a share link gets of the logic; a slot's details with the last known available checks.
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Sessions.SummaryJson

  test "a share link learns whether the logic runs, not why it failed" do
    logic = %{"status" => "failed", "since" => 5, "problem" => "/srv/worlds: no such file"}
    public = SummaryJson.public(%{"players" => [], "people" => [], "logic" => logic, "error" => "refused"})
    assert public["logic"] == %{"status" => "failed"}
    refute is_map_key(public, "error")
    refute is_map_key(SummaryJson.public(%{"players" => [], "people" => []}), "logic")
  end

  test "a slot's details have the last known available checks until they are counted, those still left" do
    old = %{
      "slot" => 1,
      "available" => 2,
      "availablePack" => true,
      "availableBy" => "PACK",
      "availableLocations" => ["Chest", "Lake"],
      "packAvailableLocations" => ["Lake"],
      "finishable" => true
    }

    kept = %{"summary" => %{}, "details" => [%{"slot" => 2, "available" => 9}, old]}
    detail = %{"slot" => 1, "missing" => ["Chest", "Well"], "availableLocations" => []}

    assert SummaryJson.with_kept_detail(detail, kept) == %{
             "slot" => 1,
             "missing" => ["Chest", "Well"],
             "available" => 2,
             "availablePack" => false,
             "availableBy" => "PACK",
             "availableLocations" => ["Chest"],
             "packAvailableLocations" => [],
             "finishable" => true
           }

    counted = Map.put(detail, "available", 0)
    assert SummaryJson.with_kept_detail(counted, kept) == counted
    assert SummaryJson.with_kept_detail(detail, nil) == detail
    assert SummaryJson.with_kept_detail(%{detail | "slot" => 3}, kept) == %{detail | "slot" => 3}
  end
end
