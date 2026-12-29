defmodule Randogeddon.Gateway.LaunchTest do
  # One start of serve.py: its arguments, its environment, its first lines
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.GameServer.Launch

  test "serve.py on a seed and a port, with the session's options and a room password of its own" do
    launch = Launch.serve("/data/sessions/brave-otter/AP_1.zip", 38_282, "/opt/archipelago/0.6.8", %{hint_cost: 5})

    assert launch.argv == [
             Path.expand("/data/sessions/brave-otter/AP_1.zip"),
             "--host",
             "0.0.0.0",
             "--port",
             "38282",
             "--hint_cost",
             "5",
             "--location_check_points",
             "1",
             "--release_mode",
             "auto",
             "--collect_mode",
             "auto",
             "--remaining_mode",
             "goal",
             "--countdown_mode",
             "auto",
             "--auto_shutdown",
             "0",
             "--logtime",
             "--disable_item_cheat"
           ]

    assert launch.env == %{"AP_POINT_HINTS" => "true", "AP_AUTO_HINTS" => "true"}
    assert launch.cwd == "/opt/archipelago/0.6.8"
    # Never on the command line: the first console line alone
    assert [password] = launch.first_lines
    assert launch.room_password == password
    assert password =~ ~r/\A[0-9a-f]{32}\z/
    refute Enum.any?(launch.argv, &(&1 == password))

    off = Launch.serve("AP_1.zip", 38_283, "/opt/archipelago/0.6.8", %{point_hints: false, auto_hints: false})
    assert off.env == %{"AP_POINT_HINTS" => "false", "AP_AUTO_HINTS" => "false"}
    assert hd(off.argv) == Path.expand("AP_1.zip")
    assert off.room_password != password
  end
end
