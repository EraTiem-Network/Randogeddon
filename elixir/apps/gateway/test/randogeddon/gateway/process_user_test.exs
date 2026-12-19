defmodule Randogeddon.Gateway.ProcessUserTest do
  # Archipelago's processes as a user of their own: the command they start with, and what the gateway gives that user
  # of the data directory (here the test's own group stands for theirs: the switch itself needs the image)
  # (ProcessUserTest.kt)
  use ExUnit.Case, async: true

  import Bitwise

  alias Randogeddon.Gateway.ProcessUser

  defp mode(path), do: ProcessUser.mode_of(path)

  test "as its own user a process starts through setpriv with nothing left, bounded, its out-of-memory score raised" do
    user = ProcessUser.new("archipelago")

    assert ProcessUser.command(user, ["python", "serve.py", "--port", "38282"], ProcessUser.oom_game_server()) ==
             ["setpriv", "--reuid=archipelago", "--regid=archipelago", "--clear-groups", "--inh-caps=-all"] ++
               ["--ambient-caps=-all", "--no-new-privs", "--", "prlimit", "--nproc=3072", "--fsize=4294967296"] ++
               ["--", "choom", "-n", "800", "--", "python", "serve.py", "--port", "38282"]

    # seed_info.py: its address space bounded too
    assert user |> ProcessUser.command(["python"], ProcessUser.oom_first(), 1024) |> Enum.drop(8) |> Enum.take(6) ==
             ["prlimit", "--nproc=3072", "--fsize=4294967296", "--as=1024", "--", "choom"]

    assert ProcessUser.home(user) == "/home/archipelago"
    # The image's start names it; without (the tests, a gateway started by hand) the processes run as the gateway
    assert ProcessUser.from(" archipelago ") == user
    assert ProcessUser.from("") == nil
    # A group by its number
    assert ProcessUser.command(ProcessUser.new("archipelago", 1000), ["x"], 0) |> Enum.at(2) == "--regid=1000"
  end

  describe "the data directory" do
    @describetag :tmp_dir
    @describetag :linux
    @describetag :shared_folder

    test "the processes reach their sessions and the uploaded seeds, nothing else", %{tmp_dir: data} do
      session = Path.join(data, "sessions/brave-otter")
      players = Path.join(session, "generation/players")
      File.mkdir_p!(players)
      File.write!(Path.join(session, "AP_1.zip"), "seed")
      File.write!(Path.join(session, "AP_1.apsave"), "save")
      File.write!(Path.join(players, "000-alice.yaml"), "name: Alice")
      File.mkdir_p!(Path.join(data, "seed-uploads"))
      File.write!(Path.join(data, "seed-uploads/0f.zip"), "upload")
      library = Path.join(data, "apworlds/0.6.8")
      File.mkdir_p!(library)
      File.write!(Path.join(library, "hk.apworld"), "world")
      minecraft = Path.join(data, "minecraft")
      File.mkdir_p!(minecraft)
      # The test's own group stands for theirs
      group = File.stat!(data).gid
      user = ProcessUser.new("archipelago", group)

      assert ProcessUser.prepare(user, data) == :ok
      # Only passed through, to sessions/
      assert mode(data) == 0o710
      assert mode(Path.join(data, "sessions")) == 0o2710
      # A session's directories: read and written, what is made in them theirs too (setgid); its files read and written
      for dir <- [session, Path.join(session, "generation"), players], do: assert(mode(dir) == 0o2770, dir)

      files = [Path.join(session, "AP_1.zip"), Path.join(session, "AP_1.apsave"), Path.join(players, "000-alice.yaml")]
      for file <- files, do: assert(mode(file) == 0o660, file)

      # The uploaded seeds: only read
      assert mode(Path.join(data, "seed-uploads")) == 0o2750
      assert mode(Path.join(data, "seed-uploads/0f.zip")) == 0o640
      # The APWorld library and the Minecraft servers' folder: the gateway's alone (their group is the processes' here)
      for closed <- [Path.join(data, "apworlds"), minecraft], do: assert((mode(closed) &&& 0o077) == 0, closed)
      assert File.stat!(session).gid == group

      # Again (each start): nothing to change, nothing refused
      assert ProcessUser.prepare(user, data) == :ok
      assert mode(session) == 0o2770
      # Made in a session's directory after: the processes' group, by the setgid bit
      kept = Path.join(session, "kept")
      File.mkdir_p!(kept)
      assert File.stat!(kept).gid == group
    end

    test "a file the processes only read stays so", %{tmp_dir: dir} do
      world = Path.join(dir, "hk.apworld")
      File.write!(world, "world")
      user = ProcessUser.new("archipelago", File.stat!(dir).gid)
      assert ProcessUser.readable(user, world)
      assert mode(world) == 0o640
      assert ProcessUser.readable(user, dir)
      assert mode(dir) == 0o2750
    end

    test "a link is left as it is, its target too", %{tmp_dir: dir} do
      target = Path.join(dir, "environ")
      File.write!(target, "x")
      File.chmod!(target, 0o600)
      File.ln_s!(target, Path.join(dir, "link"))
      user = ProcessUser.new("archipelago", File.stat!(dir).gid)
      assert ProcessUser.share(user, Path.join(dir, "link"))
      assert mode(target) == 0o600
      # A group nobody has
      refute ProcessUser.give(ProcessUser.new("archipelago", "no-such-group-here"), target, 0o640)
    end
  end
end
