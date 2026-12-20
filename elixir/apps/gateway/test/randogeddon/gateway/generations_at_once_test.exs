defmodule Randogeddon.Gateway.GenerationsAtOnceTest do
  # Several Generate.py at once, with a shell script in its place (GenerationsAtOnceTest.kt)
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.GenerateRequest
  alias Randogeddon.Gateway.Config
  alias Randogeddon.Gateway.Generator
  alias Randogeddon.Gateway.SessionDirs

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :shared_folder

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "archipelago")
    home = Path.join(root, "0.6.8")
    File.mkdir_p!(home)
    File.write!(Path.join(home, "MultiServer.py"), "")
    %{root: root, home: home, data: Path.join(tmp, "data"), temp: Path.join(tmp, "temp")}
  end

  @request %GenerateRequest{yamls: [%{file_name: "a.yaml", content: "name: A"}], ap_version: "0.6.8"}

  defp generator(ctx, at_once, look_every \\ 60_000) do
    start_supervised!(
      {Generator,
       ap_root: ctx.root,
       data_dir: ctx.data,
       python: "sh",
       user: nil,
       temp_parent: ctx.temp,
       at_once: at_once,
       look_every: look_every}
    )
  end

  defp generate(generator, id), do: Task.async(fn -> Generator.generate(generator, id, @request) end)

  # Waits until `what` holds (at most 20 s)
  defp await(what, tries \\ 400) do
    cond do
      what.() -> :ok
      tries == 0 -> flunk("waited in vain")
      true -> wait_more(what, tries)
    end
  end

  defp wait_more(what, tries) do
    Process.sleep(50)
    await(what, tries - 1)
  end

  defp started?(generator, id) do
    case Generator.log(generator, id, 0, 100) do
      nil -> false
      %{lines: lines} -> Enum.any?(lines, &String.starts_with?(&1.text, "$ cd "))
    end
  end

  test "as many generate at once as there are places, the others wait", ctx do
    # Each run counts the runs going while it does
    File.write!(Path.join(ctx.home, "Generate.py"), """
    out="$4"
    mkdir "#{ctx.root}/run-$$"
    ls -d "#{ctx.root}"/run-* | wc -l >> "#{ctx.root}/most.txt"
    sleep 1
    rmdir "#{ctx.root}/run-$$"
    touch "$out/AP_$$.zip"
    """)

    generator = generator(ctx, 2)
    results = ["brave-otter", "quiet-fox", "sunny-owl"] |> Enum.map(&generate(generator, &1)) |> Task.await_many(30_000)
    assert Enum.all?(results, &match?({:ok, %{seed_name: name}} when is_binary(name), &1)), inspect(results)

    counted =
      ctx.root
      |> Path.join("most.txt")
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.map(&String.to_integer(String.trim(&1)))

    assert length(counted) == 3
    assert Enum.max(counted) == 2, "at once: #{inspect(counted)}"
  end

  test "one waiting for its place ends at once when cancelled, and a session generates once at a time", ctx do
    File.write!(Path.join(ctx.home, "Generate.py"), "out=\"$4\"\nsleep 3\ntouch \"$out/AP_$$.zip\"\n")
    generator = generator(ctx, 1)
    first = generate(generator, "brave-otter")
    await(fn -> started?(generator, "brave-otter") end)
    # A doubled request: refused while the first runs
    assert {:error, {:conflict, "Session brave-otter is generating already"}} =
             Generator.generate(generator, "brave-otter", @request)

    second = generate(generator, "quiet-fox")
    await(fn -> match?(%{stage: "WAITING"}, Generator.progress(generator, "quiet-fox")) end)
    assert Generator.cancel(generator, "quiet-fox")
    assert {:ok, %{cancelled: true}} = Task.await(second, 1_000)
    assert Generator.progress(generator, "quiet-fox") == nil
    assert {:ok, %{seed_name: name}} = Task.await(first, 20_000)
    assert name != nil
    refute Generator.cancel(generator, "quiet-fox")
  end

  test "a session deleted while it is generated ends its generation and leaves no log to a new one of its ID", ctx do
    File.write!(Path.join(ctx.home, "Generate.py"), "out=\"$4\"\nsleep 30\ntouch \"$out/AP_$$.zip\"\n")
    generator = generator(ctx, 1)
    run = generate(generator, "brave-otter")
    await(fn -> started?(generator, "brave-otter") end)
    assert Generator.drop_spoiler(generator, "brave-otter") == :ok
    assert {:ok, %{cancelled: true}} = Task.await(run, 5_000)
    assert Generator.log(generator, "brave-otter", 0, 100) == nil
    assert SessionDirs.seed(SessionDirs.new(ctx.data), "brave-otter") == nil
  end

  test "the machine's cores less one generate at once, or as many as set" do
    assert Config.generations_at_once(0, 4) == 3
    assert Config.generations_at_once(0, 1) == 1
    assert Config.generations_at_once(0, 2) == 1
    assert Config.generations_at_once(2, 8) == 2
    assert Config.generations_at_once(500, 8) == 32
  end

  test "a spoiler's level-3 run is paused for a new session and goes on after, where it was", ctx do
    spoiler = "Archipelago Version 0.6.8  -  Seed: 1\n\nLocations:\n\nLake (A): Claw (A)\n\n"
    seed_zip = Path.join(ctx.root, "seed.zip")
    {:ok, _} = :zip.create(String.to_charlist(seed_zip), [{~c"AP_1_Spoiler.txt", spoiler}])
    File.write!(Path.join(ctx.root, "spoiler-2.txt"), spoiler <> "Playthrough:\n\n0: {\n}\n")
    File.write!(Path.join(ctx.root, "spoiler-3.txt"), spoiler <> "Playthrough:\n\n0: {\n}\n\nPaths:\n\n")
    # The seed at once (a second after `slow` is there); level 2 at once; level 3 ticks for two seconds
    File.write!(Path.join(ctx.home, "Generate.py"), """
    out="$4"; level="$8"
    if [ "$9" = "--spoiler_only" ]; then
      if [ "$level" = "3" ]; then
        i=0; while [ $i -lt 20 ]; do echo "tick $i"; sleep 0.1; i=$((i+1)); done
      fi
      cp "#{ctx.root}/spoiler-$level.txt" "$out/AP_1_Spoiler.txt"
    else
      [ -f "#{ctx.root}/slow" ] && sleep 1
      cp "#{ctx.root}/seed.zip" "$out/AP_$6.zip"
    fi
    """)

    # One place: a new session can only have the level-3 run's
    generator = generator(ctx, 1, 100)

    ticks = fn ->
      case Generator.spoiler_log(generator, "brave-otter", 0, 1000) do
        nil -> 0
        %{lines: lines} -> Enum.count(lines, &String.starts_with?(&1.text, "tick"))
      end
    end

    texts = fn ->
      %{lines: lines} = Generator.spoiler_log(generator, "brave-otter", 0, 1000)
      Enum.map(lines, & &1.text)
    end

    assert {:ok, %{seed_name: name}} = Generator.generate(generator, "brave-otter", @request)
    assert name != nil
    assert %{level: level} = Generator.spoiler(generator, "brave-otter")
    assert level in [1, 2]
    await(fn -> match?(%{running: 3}, Generator.spoiler(generator, "brave-otter")) and ticks.() >= 2 end)

    File.write!(Path.join(ctx.root, "slow"), "")
    before = ticks.()
    assert {:ok, %{seed_name: other}} = Generator.generate(generator, "quiet-fox", @request)
    assert other != nil
    # It stood still meanwhile (a second: ten ticks if it hadn't)
    during = ticks.() - before
    assert during <= 3, "ticks while paused: #{during}"
    assert Enum.any?(texts.(), &(&1 =~ "Paused")), inspect(texts.())

    # It goes on where it was, and ends: complete (no progress to tell any more)
    await(fn -> Generator.spoiler(generator, "brave-otter") == nil end)
    whole = texts.()
    assert Enum.any?(whole, &(&1 =~ "Goes on")), inspect(whole)
    assert Enum.filter(whole, &String.starts_with?(&1, "tick")) == Enum.map(0..19, &"tick #{&1}")
    assert {:ok, text} = SessionDirs.spoiler(SessionDirs.new(ctx.data), "brave-otter")
    assert text =~ "Paths:"
    # The new session's spoiler log follows
    await(fn -> Generator.spoiler(generator, "quiet-fox") == nil end)
  end
end
