defmodule Randogeddon.Tracker.Accounts.TimeForTest do
  # TimeForTest.kt. The zones come from a folder of TZif files (the application setting `:tracker, :zoneinfo`): here
  # one made by the test, so it doesn't depend on the image having tzdata
  use ExUnit.Case, async: false

  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.TimeZones

  @moduletag :tmp_dir

  @at ~U[2026-11-25 14:00:00Z]

  # A TZif file of version 2 without transitions: one type (CET, +1) and the footer's rule for the years to come
  defp tzif(rule) do
    counts = <<0::32, 0::32, 0::32, 0::32, 1::32, 4::32>>
    header = "TZif" <> "2" <> <<0::120>> <> counts
    data = <<3600::signed-32, 0, 0>> <> "CET\0"
    header <> data <> header <> data <> "\n" <> rule <> "\n"
  end

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "Europe"))
    File.write!(Path.join([dir, "Europe", "Berlin"]), tzif("CET-1CEST,M3.5.0,M10.5.0/3"))
    before = Application.get_env(:tracker, :zoneinfo)
    Application.put_env(:tracker, :zoneinfo, dir)

    on_exit(fn ->
      if before, do: Application.put_env(:tracker, :zoneinfo, before), else: Application.delete_env(:tracker, :zoneinfo)
    end)
  end

  test "a time is given in the account's time zone, by its name" do
    assert LoginService.time_for(@at, "Europe/Berlin") == "2026-11-25 15:00 Europe/Berlin"
    # Summer time where it is summer
    assert LoginService.time_for(~U[2026-07-01 14:00:00Z], "Europe/Berlin") == "2026-07-01 16:00 Europe/Berlin"
  end

  test "without a time zone, or with one that is none, in UTC, said so" do
    assert LoginService.time_for(@at, nil) == "2026-11-25 14:00 UTC"
    assert LoginService.time_for(@at, "Mars/Olympus_Mons") == "2026-11-25 14:00 UTC"
    assert LoginService.zone_of(nil) == nil
  end

  test "summer time starts and ends as the rule says, and fixed offsets are known" do
    # 2026: the last Sunday of March 01:00 UTC, of October 01:00 UTC
    assert TimeZones.offset("Europe/Berlin", ~U[2026-03-29 00:59:59Z]) == 3600
    assert TimeZones.offset("Europe/Berlin", ~U[2026-03-29 01:00:00Z]) == 7200
    assert TimeZones.offset("Europe/Berlin", ~U[2026-10-25 00:59:59Z]) == 7200
    assert TimeZones.offset("Europe/Berlin", ~U[2026-10-25 01:00:00Z]) == 3600
    assert TimeZones.offset("+05:30", @at) == 19_800
    assert TimeZones.offset("-03", @at) == -10_800
    assert TimeZones.offset("Z", @at) == 0
    refute TimeZones.known?("../etc/passwd")
    assert TimeZones.posix_rule("<+03>-3") == %{std: 10_800, dst: nil}
  end
end
