defmodule Randogeddon.Gateway.LauncherTest do
  # A session's game server's start (Archipelago.kt's Launcher): its release and its options, from what the session
  # was made with (a stand-in for the database), else the newest release and SessionOptions' defaults
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.Launcher

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    for release <- ["0.6.2", "0.6.8"] do
      File.mkdir_p!(Path.join([dir, "ap", release]))
      File.write!(Path.join([dir, "ap", release, "MultiServer.py"]), "")
    end

    room = Path.join(dir, "room.json")
    File.write!(room, ~s({"seed_name": "111", "slots": []}))
    %{ap: Path.join(dir, "ap"), room: room}
  end

  test "the session's release and options", %{ap: ap, room: room} do
    launch_of = fn "111" -> {"0.6.2", ~s({"hintCost":5,"releaseMode":"goal","pointHints":false,"openSlots":2})} end
    {:ok, launch} = Launcher.launch("/x/AP_111.zip", room, 40_001, ap_root: ap, launch_of: launch_of)
    assert {launch.release, launch.cwd} == {"0.6.2", Path.join(ap, "0.6.2")}
    assert Enum.drop_while(launch.argv, &(&1 != "--hint_cost")) |> Enum.take(2) == ["--hint_cost", "5"]
    assert Enum.drop_while(launch.argv, &(&1 != "--release_mode")) |> Enum.take(2) == ["--release_mode", "goal"]
    assert launch.env["AP_POINT_HINTS"] == "false"
    assert launch.first_lines == [launch.room_password]
  end

  test "the newest release without one, the defaults without options", %{ap: ap, room: room} do
    {:ok, launch} = Launcher.launch("/x/AP_111.zip", room, 40_001, ap_root: ap, launch_of: fn _seed -> nil end)
    assert launch.release == "0.6.8"
  end

  test "a release the gateway doesn't have is why it can't start", %{ap: ap, room: room} do
    launch_of = fn _seed -> {"0.5.0", nil} end
    assert {:error, _why} = Launcher.launch("/x/AP_111.zip", room, 40_001, ap_root: ap, launch_of: launch_of)
  end

  test "the options as serve.py takes them" do
    assert Launcher.options(nil) == {:ok, %{}}

    assert Launcher.options(~s({"hintCost":5,"releaseMode":"goal","pointHints":false,"earlyKeys":true})) ==
             {:ok, %{hint_cost: 5, release_mode: "goal", point_hints: false}}

    assert {:error, _why} = Launcher.options(~s({"hintCost":"five"}))
    assert {:error, _why} = Launcher.options("not JSON")
  end
end
