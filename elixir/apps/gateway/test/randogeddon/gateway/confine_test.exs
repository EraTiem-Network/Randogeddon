defmodule Randogeddon.Gateway.ConfineTest do
  # What each of Archipelago's processes is told to keep to; that it holds is archipelago/tests/test_confine.py's
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.Confine
  alias Randogeddon.Gateway.GameServer.Launch
  alias Randogeddon.Gateway.Processes
  alias Randogeddon.Gateway.ProcessUser

  @moduletag :tmp_dir

  test "a game server keeps to its session's folder and its port" do
    launch = Launch.serve("/data/sessions/brave-otter/AP_1.zip", 38_282, "/opt/archipelago/0.6.8")

    assert Confine.spec(launch.confine) == %{
             "network" => "serve:38282",
             "write" => [Path.expand("/data/sessions/brave-otter")],
             "read" => [],
             "logs" => [Path.expand("/opt/archipelago/0.6.8/logs")]
           }
  end

  test "the command becomes the process's, with its temporary files in its own folder" do
    confine = Confine.script("/tmp/own", ["/data/seed.zip"])
    assert ["python", "-I", "-m", "confine", spec, "python", "x.py"] = Confine.command(confine, ["python", "x.py"])
    assert JSON.decode!(spec) == Confine.spec(confine)
    assert Confine.command(nil, ["x"]) == ["x"]

    env = Map.new(Processes.environment(%{}, user: ProcessUser.new("archipelago"), confine: confine))
    assert env[~c"TMPDIR"] == String.to_charlist(Path.expand("/tmp/own"))
    # Without a user of its own it runs as it is
    refute Map.has_key?(Map.new(Processes.environment(%{}, user: nil, confine: confine)), ~c"TMPDIR")
  end

  test "only a game that asks the web while it generates gets there", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "000-a.yaml"), "name: A\ngame: Celeste 64")
    assert Confine.network_of(dir) == :none
    File.write!(Path.join(dir, "001-b.yaml"), "name: B\ngame: Final Fantasy Mystic Quest")
    assert Confine.network_of(dir) == :web
  end
end
