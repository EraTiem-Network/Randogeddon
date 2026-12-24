defmodule Randogeddon.Tracker.Sessions.SlotRenewalsTest do
  # Which slots get new passwords when someone loses a slot or their account, as SessionAdminTest.kt has it.

  use ExUnit.Case, async: true

  alias Randogeddon.Core.Stores.SessionSetup.Setup
  alias Randogeddon.Tracker.Sessions.SlotChanges
  alias Randogeddon.Tracker.Sessions.SlotRenewals

  @ann "00000000-0000-4000-8000-000000000001"
  @ben "00000000-0000-4000-8000-000000000002"
  @other "00000000-0000-4000-8000-000000000003"

  # Ann and Ben play together, Ben alone; Team is open to all, Hollow hosted elsewhere, Dig hosted here
  defp setup_of(deleted \\ []) do
    %Setup{
      seed_name: "seed",
      ap_version: "0.6.8",
      options: "{}",
      created_at: ~N[1970-01-01 00:00:00],
      worlds: %{"Pair" => ["Ann", "Ben"], "Ben-HK" => ["Ben"], "Hollow" => ["Ben"], "Dig" => ["Ben"]},
      members: %{@ann => "Ann", @ben => "Ben"},
      hosted: MapSet.new(["Hollow", "Dig", "Open-Hollow"]),
      direct: MapSet.new(["Dig"]),
      open: MapSet.new(["Team", "Open-Hollow"]),
      deleted: MapSet.new(deleted)
    }
  end

  defp played(names, changes \\ []),
    do: Map.merge(%{names: names, open: false, hosted: false, direct: false}, Map.new(changes))

  test "whoever is left without a slot loses the open slots' passwords too" do
    setup = setup_of()
    # Ann loses her last slot: Team gets a new password, the hosted open slot whose server runs elsewhere has none
    assert SlotRenewals.open_slots_to_renew(setup, "Pair", played(["Ben"])) == ["Team"]
    # Ben still plays others; nobody loses anything when a slot gets more players
    assert SlotRenewals.open_slots_to_renew(setup, "Ben-HK", played([])) == []
    assert SlotRenewals.open_slots_to_renew(setup, "Ben-HK", played(["Ben", "Ann"])) == []
    # The slot becomes open to all, and Ann has no other one: it is among the open ones renewed
    assert SlotRenewals.open_slots_to_renew(setup, "Pair", played([], open: true)) == ["Pair", "Team"]
  end

  test "an account kept out or deleted renews only the slots nobody else plays" do
    # Ben's own (Dig's server runs here, its tunnel comes from the password); Pair is Ann's too, Hollow's server is
    # elsewhere
    assert SlotRenewals.slots_only_of(setup_of(), @ben) == ["Ben-HK", "Dig"]
    assert SlotRenewals.slots_only_of(setup_of(), @ann) == []
    assert SlotRenewals.slots_only_of(setup_of(), @other) == []
    assert SlotRenewals.slots_only_of(nil, @ben) == []
    # With Ann's account gone, the open slot is Ben's alone
    assert SlotRenewals.slots_only_of(setup_of([@ann]), @ben) == ["Ben-HK", "Dig", "Team"]
  end

  test "a slot gets a new password when someone who holds it doesn't any more" do
    assert SlotChanges.lost?(played(["Ann", "Ben"]), played(["Ben"]))
    refute SlotChanges.lost?(played(["Ann"]), played(["Ann", "Ben"]))
    # Opened to all nobody loses it, closed again whoever isn't named does
    refute SlotChanges.lost?(played(["Ann"]), played([], open: true))
    assert SlotChanges.lost?(played([], open: true), played(["Ann"]))
    # A hosted slot whose server runs elsewhere: its players hold no password
    refute SlotChanges.lost?(played(["Ann"], hosted: true), played(["Ben"], hosted: true))
    assert SlotChanges.lost?(played(["Ann"]), played(["Ann"], hosted: true))
    assert SlotChanges.lost?(played(["Ann"], hosted: true, direct: true), played(["Ben"], hosted: true, direct: true))
  end
end
