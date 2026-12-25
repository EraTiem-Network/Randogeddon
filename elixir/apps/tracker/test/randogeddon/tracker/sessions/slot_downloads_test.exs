defmodule Randogeddon.Tracker.Sessions.SlotDownloadsTest do
  # Who may download a slot's files (SlotDownloadsTest.kt); the routes' part is in ConnectionRoutesTest
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Sessions.SlotDownloads

  # The slots of the seed's files; the last one's name nobody knows
  @slots ["Alice-SM", "Team-LttP", "Bob-Factorio", nil]

  defp downloads(manages, mine), do: Enum.filter(@slots, &SlotDownloads.may_download?(manages, mine, &1))

  test "players get their own slots' files, a shared slot each of its players" do
    assert downloads(false, ["Alice-SM", "Team-LttP"]) == ["Alice-SM", "Team-LttP"]
    assert downloads(false, ["Bob-Factorio", "Team-LttP"]) == ["Team-LttP", "Bob-Factorio"]
  end

  test "who runs the session gets every slot's, support and watchers none" do
    assert downloads(true, []) == @slots
    assert downloads(false, []) == []
  end
end
