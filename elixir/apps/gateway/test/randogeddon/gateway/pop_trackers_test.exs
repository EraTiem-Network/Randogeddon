defmodule Randogeddon.Gateway.PopTrackersTest do
  # The PopTrackers of the slots (PopTrackersTest.kt): their lines read, the pack's run copy, and runs of stand-in
  # PopTrackers (shell scripts printing what PopTracker would, again and again, until they are ended), on a clock of
  # the test's
  use ExUnit.Case, async: true

  import Randogeddon.Gateway.PackFiles

  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Gateway.Config
  alias Randogeddon.Gateway.PackRunCopy
  alias Randogeddon.Gateway.PopTrackers
  alias Randogeddon.Gateway.PopTrackers.Output
  alias Randogeddon.Gateway.PopTrackers.State
  alias Randogeddon.Gateway.Processes

  @moduletag :tmp_dir
  @moduletag :capture_log

  # The Kotlin gateway's Lua file, where the repository is at hand (not in the image's test stage)
  @kotlin_lua Path.expand("../../../../../../gateway/src/main/resources/poptracker/randogeddon.lua", __DIR__)

  defp section(level, available, visible), do: %{level: level, available: available, visible: visible}
  defp item(fields), do: PopTrackerReport.item_state(fields)

  defp read(line, state, now), do: State.read_line(line, state, now)

  test "PopTracker's lines give the sections' states and the files it loaded" do
    state = read(~s(Loading locations from "locations/Kokiri Forest.json"...), %State{}, 1)
    assert read(~s(Loading locations from "locations/Kokiri Forest.json"...), state, 2) == nil
    assert read(~s(update state of 83: "Crateria"), state, 2) == nil
    assert read("RG-STATE {not json", state, 2) == nil

    state =
      read(
        ~s(RG-STATE {"@Deku Tree/Boss Room/Queen Gohma":[6,1,1],"@Kokiri Forest/Shop/":[5,0,0],"@Bad/":[1]}),
        state,
        3
      )

    assert state.files == ["locations:locations/Kokiri Forest.json"]
    assert state.updated == 3

    assert state.sections == %{
             "@Deku Tree/Boss Room/Queen Gohma" => section(6, 1, true),
             "@Kokiri Forest/Shop/" => section(5, 0, false)
           }
  end

  test "the items' line gives each item's state by its code, an entry not as our Lua writes it left out" do
    assert read("RG-ITEMS {not json", %State{}, 2) == nil
    assert read("RG-ITEMS [1]", %State{}, 2) == nil

    line =
      "RG-ITEMS {" <>
        ~s("lamp":["toggle",1,0,0,"images/lamp.png","","#ff0"],) <>
        ~s("sword":["progressive",0,2,0,"images/sword2.png:@disabled,grey","",""],) <>
        ~s("key \\"small\\"":["consumable",1,0,3,"images/key.png","3",""],) <>
        ~s("made":["custom",0,0,0,"images/made.png:overlay|images/x.png","Lv 2",""],) <>
        ~s("short":["toggle",1,0,0,"a.png",""],) <>
        ~s("text":["toggle","1",0,0,"a.png","",""],) <>
        ~s("half":["toggle",1,1.5,0,"a.png","",""],) <>
        ~s("bare":[toggle,1,0,0,"a.png","",""],) <>
        ~s("flag":["toggle",true,0,0,"a.png","",""],) <>
        ~s("none":null,"obj":{"a":1}})

    state = read(line, %State{}, 5)
    assert state.items_at == 5

    assert state.items == %{
             "lamp" => item(icon: "images/lamp.png", type: "toggle", active: true, badge_color: "#ff0"),
             "sword" => item(icon: "images/sword2.png:@disabled,grey", type: "progressive", stage: 2),
             "key \"small\"" => item(icon: "images/key.png", type: "consumable", active: true, count: 3, badge: "3"),
             "made" => item(icon: "images/made.png:overlay|images/x.png", type: "custom", badge: "Lv 2")
           }

    # None found: an empty report, still one
    none = read("RG-ITEMS {}", state, 9)
    assert none.items == %{}
    assert none.items_at == 9
  end

  test "the items' line cuts long texts and takes four thousand items at most" do
    long = String.duplicate("x", 1_000)
    one = read(~s(RG-ITEMS {"a":["#{long}",1,0,0,"#{long}","#{long}","#{long}"]}), %State{}, 1).items["a"]
    sixty = String.duplicate("x", 60)

    assert one ==
             item(icon: String.duplicate("x", 400), type: sixty, active: true, badge: sixty, badge_color: sixty)

    many = "{" <> Enum.map_join(1..4_500, ",", &~s("c#{&1}":["toggle",0,0,0,"i.png","",""])) <> "}"
    items = read("RG-ITEMS #{many}", %State{}, 1).items
    assert map_size(items) == 4_000
    # The first ones, in the line's order
    assert Map.has_key?(items, "c1") and Map.has_key?(items, "c4000") and not Map.has_key?(items, "c4001")
  end

  test "the items' states stay through later state and tab lines, and the sections through an items' line" do
    state = read(~s(RG-STATE {"@A/B":[6,1,1]}), %State{}, 1)
    state = read(~s(RG-ITEMS {"lamp":["toggle",1,0,0,"lamp.png","",""]}), state, 2)
    state = read(~s(RG-STATE {"@A/B":[7,0,1]}), state, 3)
    state = read(~s(RG-TAB "Cave"), state, 4)
    state = read(~s(Loading items from "items/items.json"...), state, 5)
    assert read(~s(Did not find object for code "lamp2".), state, 6) == nil
    assert state.items == %{"lamp" => item(icon: "lamp.png", type: "toggle", active: true)}
    assert state.items_at == 2
    assert state.sections == %{"@A/B" => section(7, 0, true)}
    assert state.updated == 3
    # A later items' line puts its states in place of the last ones; the sections stay
    state = read(~s(RG-ITEMS {"lamp":["toggle",0,0,0,"lamp.png:@disabled","",""]}), state, 7)
    assert state.items == %{"lamp" => item(icon: "lamp.png:@disabled", type: "toggle")}
    assert state.items_at == 7
    assert state.sections == %{"@A/B" => section(7, 0, true)}
    assert state.tabs == ["Cave"]
  end

  test "the items' Lua names each code once, its strings escaped, empty ones left out" do
    lua = PackRunCopy.items_lua(["lamp", "", "key \"small\"", "back\\slash", "tab\there", "lamp", "Schlüssel"])

    assert lua =~
             ~s(RG_ITEMS = {\n  "lamp",\n  "key \\"small\\"",\n  "back\\\\slash",\n  "tab\\009here",\n) <>
               ~s(  "Schlüssel",\n}\n)

    lines = 1..5_000 |> Enum.map(&"c#{&1}") |> PackRunCopy.items_lua() |> String.split("\n")
    assert Enum.count(lines, &String.starts_with?(&1, "  \"c")) == PackRunCopy.max_item_codes()
  end

  test "the sections' Lua names each section with its visibility rule sets, its strings escaped" do
    lua =
      PackRunCopy.sections_lua([
        %{code: "@Well/Bucket", visibility: []},
        %{code: "@Shop \"Big\"/", visibility: [[["bomb", "$has|a\\b"]], [["x"], ["y:2"]]]}
      ])

    assert lua =~ ~s({"@Well/Bucket", {}},)
    assert lua =~ ~S({"@Shop \"Big\"/", {{{"bomb", "$has|a\\b"}}, {{"x"}, {"y:2"}}}},)
  end

  test "the run copy puts our init before the pack's own and drops the update check", %{tmp_dir: dir} do
    bytes =
      zip([
        {"Meadow/manifest.json",
         ~s({"name": "Meadow", "versions_url": "https://example.invalid/v.json", "variants": {"v": {}}})},
        {"Meadow/scripts/init.lua", "-- the pack's"},
        {"Meadow/v/scripts/init.lua", "-- the variant's"},
        {"Meadow/maps/a.png", "png"},
        {"Other/outside.txt", "no"}
      ])

    dest = Path.join(dir, "run")
    sections = [%{code: "@A/B", visibility: []}]
    :ok = PackRunCopy.write(bytes, "Meadow/", "v", sections, dest, ["lamp", "", "key \"small\""])
    file = fn path -> File.read!(Path.join(dest, path)) end
    assert file.("scripts/rg_pack_init.lua") == "-- the pack's"
    assert file.("v/scripts/rg_pack_init.lua") == "-- the variant's"
    assert file.("scripts/init.lua") =~ "rg_pack_init.lua"
    assert file.("scripts/init.lua") =~ "rg_items.lua"
    assert file.("v/scripts/rg_sections.lua") =~ "@A/B"
    # The items' codes beside the sections, in each folder with ours
    for folder <- ["scripts", "v/scripts"] do
      assert file.("#{folder}/rg_items.lua") =~ ~s(RG_ITEMS = {\n  "lamp",\n  "key \\"small\\"",\n}\n)
    end

    assert File.exists?(Path.join(dest, "maps/a.png"))
    refute File.exists?(Path.join(dest, "outside.txt"))
    refute file.("manifest.json") =~ "versions_url"
    # Made anew: what an earlier copy had is gone
    File.write!(Path.join(dest, "stale.txt"), "old")
    :ok = PackRunCopy.write(bytes, "Meadow", "", [], dest, [])
    refute File.exists?(Path.join(dest, "stale.txt"))
    assert file.("v/scripts/init.lua") == "-- the variant's"
    # No items asked for: an empty list
    assert file.("scripts/rg_items.lua") =~ "RG_ITEMS = {\n}\n"
  end

  # As three of ten packs on the running server: their manifests kept their update check through the copy
  test "the run copy drops the update check also from a manifest with a byte order mark", %{tmp_dir: dir} do
    manifest =
      "\uFEFF" <>
        ~s({"name": "Meadow", "package_uid": "meadow", "versions_url": "https://example.invalid/v.json", /* a note */})

    bytes = zip([{"Meadow/manifest.json", manifest}, {"Meadow/scripts/init.lua", "-- the pack's"}])
    dest = Path.join(dir, "bom")
    :ok = PackRunCopy.write(bytes, "Meadow/", "", [], dest, [])
    written = File.read!(Path.join(dest, "manifest.json"))
    refute written =~ "versions_url"
    assert written == ~s({"name":"Meadow","package_uid":"meadow"})
    assert File.read!(Path.join(dest, "scripts/rg_pack_init.lua")) == "-- the pack's"
  end

  @tag :linux
  test "PopTracker is started without certificates, and they reach its process", %{tmp_dir: dir} do
    home = Path.join(dir, "home")
    environment = PopTrackers.environment(home)
    assert environment["SSL_CERT_FILE"] == PopTrackers.no_certificates()
    assert environment["SSL_CERT_DIR"] == PopTrackers.no_certificates()
    refute File.exists?(PopTrackers.no_certificates())
    assert environment["HOME"] == home
    assert environment["SDL_VIDEODRIVER"] == "dummy"
    assert environment["SDL_AUDIODRIVER"] == "dummy"
    # Past Processes.start's filter of the gateway's environment, as PopTracker is started (as the gateway's user)
    script = ~s(printf '%s|%s|%s\\n' "$SSL_CERT_FILE" "$SSL_CERT_DIR" "$SDL_VIDEODRIVER")
    {:ok, process} = Processes.start(["sh", "-c", script], nil, extra: environment, user: nil)
    test = self()
    0 = Processes.each_line(process, &send(test, {:line, &1}))
    nothing = PopTrackers.no_certificates()
    assert_received {:line, line}
    assert line == "#{nothing}|#{nothing}|dummy"
  end

  # Our Lua file, without its comments
  defp lua_code do
    PackRunCopy.our_lua() |> String.split("\n") |> Enum.map(&(&1 |> String.split("--", parts: 2) |> hd()))
  end

  # Our Lua file leaves the global `Tracker` PopTracker's own object: with a table in its place PopTracker 0.36.0
  # read every section as not reachable. The tests run stand-ins, so only the file itself can be checked
  test "our Lua file never puts anything in place of PopTracker's Tracker, and still notes the tabs" do
    code = lua_code()

    assigned =
      ~r/(?<![\w.:])Tracker\s*=(?!=)|_G\s*(\.\s*Tracker|\[\s*["']Tracker["']\s*])\s*=(?!=)|rawset\s*\(\s*_G/

    found = for {line, at} <- Enum.with_index(code, 1), Regex.match?(assigned, line), do: at
    assert found == [], "Tracker assigned at line(s) #{inspect(found)}"
    assert Enum.any?(code, &String.contains?(&1, ~s{print("RG-TAB "})), "no RG-TAB line"
    assert Enum.any?(code, &String.contains?(&1, "UiHint")), "UiHint isn't wrapped"
  end

  # Reading a property a PopTracker 0.36.0 item doesn't have prints the item's name on PopTracker's output
  test "our Lua file reads only the items' properties PopTracker has, and prints the items' line" do
    code = Enum.join(lua_code(), "\n")
    read = ~r/read\(item, "(\w+)"\)/ |> Regex.scan(code, capture: :all_but_first) |> List.flatten() |> MapSet.new()

    assert read ==
             MapSet.new(~w(Type Active CurrentStage AcquiredCount Icon IconMods BadgeText BadgeTextColor))

    refute Regex.match?(~r/\bitem\s*\.\s*\w|\bitem\s*\[/, code), "an item's property read past read()"
    assert code =~ ~s{print("RG-ITEMS "}, "no RG-ITEMS line"
    assert code =~ ~s{LoadScript("scripts/rg_items.lua")}, "rg_items.lua isn't loaded"
  end

  @tag skip: if(File.regular?(@kotlin_lua), do: false, else: "the Kotlin gateway's randogeddon.lua isn't at hand")
  test "our Lua file is the Kotlin gateway's" do
    kotlin = @kotlin_lua |> File.read!() |> String.replace("\r\n", "\n")
    assert File.read!(PackRunCopy.our_lua_path()) == kotlin
  end

  test "the tabs a pack switches to come in bursts, the last one kept in its order" do
    state = read(~s(RG-TAB "Upstairs"), %State{}, 1_000)
    # Nested tabs one after another: one burst
    state = read(~s(RG-TAB "Attic"), state, 1_100)
    state = read(~s(RG-TAB "Attic \\"East\\""), state, 1_900)
    assert state.tabs == ["Upstairs", "Attic", "Attic \"East\""]
    # Later on: a burst of its own
    state = read(~s(RG-TAB "Cellar"), state, 3_500)
    assert state.tabs == ["Cellar"]
    assert state.tab_at == 3_500
    # Not a string: nothing
    assert read("RG-TAB 7", state, 3_600) == nil
    assert read("RG-TAB {", state, 3_600) == nil
    # A state line keeps the tabs
    assert read(~s(RG-STATE {"@A/B":[6,1,1]}), state, 4_000).tabs == ["Cellar"]
  end

  test "the wait after failures in a row doubles from a minute up to half an hour" do
    waits = [60_000, 120_000, 240_000, 480_000, 960_000, 1_800_000, 1_800_000]
    assert Enum.map(1..7, &PopTrackers.retry_wait/1) == waits
    assert PopTrackers.retry_wait(1_000) == PopTrackers.retry_cap_millis()
  end

  test "a run's output keeps its last forty other lines, cut and without its key, and counts ours" do
    secret = String.duplicate("Zq3-x_9", 6) <> "A"

    written =
      [~s(RG-STATE {"@A/B":[6,1,1]}), "RG-ITEMS {}", "RG-ITEMS {}", ~s(RG-TAB "Cave")] ++
        [~s(Loading locations from "locations/cave.json"...)] ++
        Enum.map(1..50, &"line #{&1}") ++
        [
          "--ap-host ws://127.0.0.1:40999/poptracker/#{secret} --ap-slot Link",
          String.duplicate("x", 1_000),
          "bell\a and escape\e[31m red"
        ]

    report = written |> Enum.reduce(Output.new(secret), &Output.add(&2, &1)) |> Output.report("s/1")
    characters = written |> Enum.map(&(String.length(&1) + 1)) |> Enum.sum()

    assert hd(report) ==
             "PopTracker for s/1 wrote #{length(written)} lines (#{characters} characters): 1 RG-STATE, " <>
               "2 RG-ITEMS, 1 RG-TAB, #{length(written) - 4} others; the last 40 of those others:"

    kept =
      Enum.map(14..50, &"line #{&1}") ++
        [
          "--ap-host ws://127.0.0.1:40999/poptracker/*** --ap-slot Link",
          String.duplicate("x", 300) <> "…",
          "bell? and escape?[31m red"
        ]

    assert Enum.map(tl(report), &String.replace_prefix(&1, "PopTracker for s/1 wrote: ", "")) == kept
    assert Enum.all?(tl(report), &String.starts_with?(&1, "PopTracker for s/1 wrote: "))
    refute Enum.any?(report, &String.contains?(&1, secret))
    # The key wherever it starts within the kept part, also across the cut; one starting past the cut isn't kept
    p = &String.duplicate("p", &1)
    tail = String.duplicate("tail", 50)
    assert Output.kept_line(p.(290) <> secret <> tail, secret) == p.(290) <> "***…"
    assert Output.kept_line(p.(299) <> secret <> "t", secret) == p.(299) <> "***…"
    assert Output.kept_line(p.(300) <> secret, secret) == p.(300) <> "…"
    assert Output.kept_line("a #{secret} b #{secret}", secret) == "a *** b ***"
    assert Output.kept_line("short", secret) == "short"
    # Nothing written: the counts alone
    assert Output.report(Output.new(secret), "s/2") == [
             "PopTracker for s/2 wrote 0 lines (0 characters): 0 RG-STATE, 0 RG-ITEMS, 0 RG-TAB, 0 others"
           ]
  end

  test "a line that holds a console question among other text is none" do
    for line <- ["y/n: ", "y/n:", "  [O]kay/[C]ancel: ", "[Y]es/[N]o/[C]ancel: "] do
      assert PopTrackers.asks_on_console?(line), line
    end

    for line <- ["Overwrite the save? y/n: ", "y/n", "y/n: yes", "Y/N:", "", String.duplicate(" ", 60) <> "y/n: "] do
      refute PopTrackers.asks_on_console?(line), line
    end
  end

  test "without a program nothing is started", %{tmp_dir: dir} do
    trackers =
      start_supervised!(
        {PopTrackers,
         config: %Config.PopTracker{binary: ""},
         homes: dir,
         start: fn _command, _home -> raise "not to be started" end,
         user: nil,
         sweep_every: nil}
      )

    refute PopTrackers.enabled?(trackers)
    assert %{status: :no_poptracker} = PopTrackers.view(trackers, "s/1", launch(dir))
  end

  # ------------------------------------------------------------------------------------------- stand-in runs

  defp launch(dir, changes \\ []) do
    Map.merge(
      %{session: "s", slot: "Link", pack: "meadow-1", copy: Path.join(dir, "pack"), variant: "v", stamp: "1"},
      Map.new(changes)
    )
  end

  defp script(dir, text) do
    path = Path.join(dir, "pt-#{System.unique_integer([:positive])}.sh")
    File.write!(path, text)
    path
  end

  defp quoted(line), do: "'" <> String.replace(line, "'", "'\\''") <> "'"

  # A stand-in PopTracker: a shell script printing `lines` again and again, until it is ended
  defp stand_in(dir, lines) do
    fn _command, _home ->
      text = "while true; do printf '%s\\n' " <> Enum.map_join(lines, " ", &quoted/1) <> "; sleep 0.05; done\n"
      Processes.start(["sh", script(dir, text)], nil, user: nil)
    end
  end

  # Stand-in PopTrackers on the test's clock (from 1 000): their commands, their warnings
  defp fixture(dir, opts \\ []) do
    {:ok, agent} = Agent.start_link(fn -> %{now: 1_000, started: [], warnings: []} end)
    lines = Keyword.get(opts, :start) || stand_in(dir, [~s(RG-STATE {"@A/B":[6,1,1]}), ~s(RG-TAB "Cave")])

    start = fn command, home ->
      Agent.update(agent, &%{&1 | started: &1.started ++ [command]})
      settings = File.read!(Path.join(home, ".config/PopTracker/PopTracker.json"))
      true = String.contains?(settings, ~s("check_for_updates": false))
      lines.(command, home)
    end

    config = %Config.PopTracker{
      binary: "/opt/poptracker/poptracker",
      at_once: Keyword.get(opts, :at_once, 2),
      idle_millis: 600_000
    }

    options = [
      config: config,
      homes: Path.join(dir, "homes"),
      clock: fn -> Agent.get(agent, & &1.now) end,
      entry_url: &"ws://127.0.0.1:40999/poptracker/#{&1}",
      warn: fn line -> Agent.update(agent, &%{&1 | warnings: &1.warnings ++ [line]}) end,
      start: start,
      user: nil,
      sweep_every: nil
    ]

    trackers = start_supervised!(Supervisor.child_spec({PopTrackers, options}, id: make_ref()))
    %{trackers: trackers, agent: agent}
  end

  defp started(f), do: Agent.get(f.agent, & &1.started)
  defp warnings(f), do: Agent.get(f.agent, & &1.warnings)
  defp now(f), do: Agent.get(f.agent, & &1.now)
  defp advance(f, millis), do: Agent.update(f.agent, &%{&1 | now: &1.now + millis})

  defp last_failure(f), do: f |> warnings() |> Enum.filter(&String.contains?(&1, " failed (failure ")) |> List.last()

  # The run's key in a command: the last part of its entry's address
  defp secret_of(command) do
    command |> Enum.at(Enum.find_index(command, &(&1 == "--ap-host")) + 1) |> String.split("/") |> List.last()
  end

  defp last_secret(f), do: f |> started() |> List.last() |> secret_of()

  defp wait_for(what, tries \\ 100) do
    cond do
      what.() -> :ok
      tries == 0 -> :timeout
      true -> wait_again(what, tries)
    end
  end

  defp wait_again(what, tries) do
    Process.sleep(50)
    wait_for(what, tries - 1)
  end

  defp status(f, key, launch, background \\ false), do: PopTrackers.view(f.trackers, key, launch, background).status

  # `f`'s last run let in, connected, and reporting (its stand-in's state lines read since); its key
  defp connect(f, dir, key \\ "s/1", changes \\ []) do
    secret = last_secret(f)
    assert PopTrackers.enter(f.trackers, secret)
    :ok = PopTrackers.connected(f.trackers, secret)
    _ = wait_for(fn -> status(f, key, launch(dir, changes)) == :running end)
    assert status(f, key, launch(dir, changes)) == :running
    secret
  end

  defp updated_of(%State{updated: updated}), do: updated
  defp updated_of(nil), do: nil

  # The clock moved on by `millis`, a minute at a time, with the running stand-in's state lines read at each step
  # (asked for by a viewer, or by the background): it keeps reporting through
  defp pass(f, dir, millis, background \\ false) do
    if millis > 0 do
      step = min(millis, 60_000)
      advance(f, step)
      updated = fn -> updated_of(PopTrackers.view(f.trackers, "s/1", launch(dir), background).state) end
      _ = wait_for(fn -> updated.() == now(f) end)
      assert updated.() == now(f)
      pass(f, dir, millis - step, background)
    end
  end

  # A stand-in that reports until `quiet` exists, then writes one line more and nothing after, running on
  defp hanging(dir, quiet) do
    fn _command, _home ->
      text =
        "while [ ! -e '#{quiet}' ]; do printf '%s\\n' 'RG-STATE {\"@A/B\":[6,1,1]}'; sleep 0.05; done\n" <>
          "echo 'Lua: still busy'\nexec sleep 60\n"

      Processes.start(["sh", script(dir, text)], nil, user: nil)
    end
  end

  describe "runs" do
    @describetag :linux

    test "a slot's PopTracker starts once, runs once it connected and reported, and its key lets in one connection",
         %{tmp_dir: dir} do
      f = fixture(dir)
      assert status(f, "s/1", launch(dir)) == :starting
      assert [command] = started(f)
      secret = secret_of(command)

      assert command == [
               "/opt/poptracker/poptracker",
               "--pack-variant",
               "v",
               "--ap-host",
               "ws://127.0.0.1:40999/poptracker/#{secret}",
               "--ap-slot",
               "Link",
               Path.join(dir, "pack")
             ]

      # No password on its command line, a key of its own
      refute Enum.any?(command, &String.contains?(&1, "password"))
      assert String.length(secret) >= 40
      # Reported, but not connected yet: starting
      Process.sleep(200)
      assert status(f, "s/1", launch(dir)) == :starting
      # A wrong key gets no slot; its own once, not twice
      assert PopTrackers.enter(f.trackers, "not-a-key") == nil
      assert PopTrackers.enter(f.trackers, secret) == %{key: "s/1", session: "s", slot: "Link"}
      assert PopTrackers.enter(f.trackers, secret) == nil
      advance(f, 10)
      :ok = PopTrackers.connected(f.trackers, secret)
      advance(f, 10)
      _ = wait_for(fn -> status(f, "s/1", launch(dir)) == :running end)
      view = PopTrackers.view(f.trackers, "s/1", launch(dir))
      assert view.status == :running
      assert view.state.sections == %{"@A/B" => section(6, 1, true)}
      assert List.last(view.state.tabs) == "Cave"
      assert view.pack == "meadow-1"
      assert length(started(f)) == 1
      # Its connection ends with its game server gone (not its failure): so does the run, and its key with it; the
      # next look starts it anew, with another key
      :ok = PopTrackers.left(f.trackers, secret, nil)
      assert PopTrackers.running(f.trackers) == 0
      assert PopTrackers.enter(f.trackers, secret) == nil
      assert status(f, "s/1", launch(dir)) == :starting
      assert length(started(f)) == 2
      assert last_secret(f) != secret
      :ok = PopTrackers.stop_all(f.trackers)
    end

    test "another preparation of the pack starts it anew, and a session's end ends its PopTrackers", %{tmp_dir: dir} do
      f = fixture(dir, at_once: 4)
      _ = status(f, "s/1", launch(dir))
      _ = status(f, "s/2", launch(dir, slot: "Zelda"))
      _ = status(f, "t/1", launch(dir, session: "t"))
      assert length(started(f)) == 3
      _ = status(f, "s/1", launch(dir, stamp: "2"))
      assert length(started(f)) == 4
      assert PopTrackers.running(f.trackers) == 3
      # The game server of s sleeps: its two end, t's runs on; their keys are gone
      :ok = PopTrackers.stop_session(f.trackers, "s")
      assert PopTrackers.running(f.trackers) == 1
      assert PopTrackers.enter(f.trackers, secret_of(Enum.at(started(f), 3))) == nil
      assert PopTrackers.enter(f.trackers, secret_of(Enum.at(started(f), 2)))
      :ok = PopTrackers.stop_all(f.trackers)
    end

    test "at the cap the one looked at least recently stops, but not one looked at lately", %{tmp_dir: dir} do
      f = fixture(dir, at_once: 2)
      _ = status(f, "s/1", launch(dir))
      advance(f, 10)
      _ = status(f, "s/2", launch(dir, slot: "Zelda"))
      advance(f, 10)
      # Both looked at within the last half minute: no room
      assert status(f, "s/3", launch(dir, slot: "Impa")) == :busy
      assert length(started(f)) == 2
      advance(f, PopTrackers.busy_millis())
      _ = status(f, "s/2", launch(dir, slot: "Zelda"))
      # s/1 wasn't looked at since: it makes room
      assert status(f, "s/3", launch(dir, slot: "Impa")) == :starting
      assert length(started(f)) == 3
      assert PopTrackers.running(f.trackers) == 2
      # Not looked at for the idle time: ended
      advance(f, 600_001)
      :ok = PopTrackers.stop_idle(f.trackers)
      assert PopTrackers.running(f.trackers) == 0
    end

    test "a background question never stops another run, at the cap it is busy and starts nothing", %{tmp_dir: dir} do
      f = fixture(dir, at_once: 2)
      _ = status(f, "s/1", launch(dir))
      _ = status(f, "s/2", launch(dir, slot: "Zelda"))
      # Long after any viewer: still nothing stopped for the background
      advance(f, PopTrackers.busy_millis() * 10)
      assert status(f, "s/3", launch(dir, slot: "Impa"), true) == :busy
      assert length(started(f)) == 2
      assert PopTrackers.enter(f.trackers, secret_of(Enum.at(started(f), 0)))
      assert PopTrackers.enter(f.trackers, secret_of(Enum.at(started(f), 1)))
      :ok = PopTrackers.stop_all(f.trackers)
    end

    test "a viewer at the cap stops one only the background asked for, then the one viewed longest ago",
         %{tmp_dir: dir} do
      f = fixture(dir, at_once: 3)
      _ = status(f, "s/1", launch(dir), true)
      advance(f, 10)
      _ = status(f, "s/2", launch(dir, slot: "Zelda"))
      advance(f, 10)
      _ = status(f, "s/3", launch(dir, slot: "Impa"))
      advance(f, 10)
      assert length(started(f)) == 3
      # s/1 was asked for by the background just now, but no viewer ever asked for it: it makes room
      assert status(f, "s/4", launch(dir, slot: "Saria")) == :starting
      assert length(started(f)) == 4
      assert PopTrackers.enter(f.trackers, secret_of(Enum.at(started(f), 0))) == nil
      # Each of the three viewed within the last half minute: no room
      advance(f, 10)
      assert status(f, "s/5", launch(dir, slot: "Ruto")) == :busy
      assert length(started(f)) == 4
      # Later: s/3 and s/4 viewed again, s/2 only asked for by the background (that doesn't keep it)
      advance(f, PopTrackers.busy_millis())
      _ = status(f, "s/3", launch(dir, slot: "Impa"))
      _ = status(f, "s/4", launch(dir, slot: "Saria"))
      _ = status(f, "s/2", launch(dir, slot: "Zelda"), true)
      assert status(f, "s/5", launch(dir, slot: "Ruto")) == :starting
      assert length(started(f)) == 5
      assert PopTrackers.enter(f.trackers, secret_of(Enum.at(started(f), 1))) == nil
      assert PopTrackers.enter(f.trackers, secret_of(Enum.at(started(f), 2)))
      assert PopTrackers.running(f.trackers) == 3
      :ok = PopTrackers.stop_all(f.trackers)
    end

    test "the background starts none while two are still starting, a viewer's question starts at once",
         %{tmp_dir: dir} do
      f = fixture(dir, at_once: 8)
      assert status(f, "s/1", launch(dir), true) == :starting
      assert status(f, "s/2", launch(dir, slot: "Zelda"), true) == :starting
      assert length(started(f)) == 2
      # Two starting: the third waits (starting, but nothing started)
      assert status(f, "s/3", launch(dir, slot: "Impa"), true) == :starting
      assert length(started(f)) == 2
      # A viewer's starts at once
      assert status(f, "s/3", launch(dir, slot: "Impa")) == :starting
      assert length(started(f)) == 3
      # s/1 connects and reports: two still starting (s/2, s/3), the background's s/4 still waits
      first = secret_of(Enum.at(started(f), 0))
      _ = PopTrackers.enter(f.trackers, first)
      advance(f, 10)
      :ok = PopTrackers.connected(f.trackers, first)
      _ = wait_for(fn -> status(f, "s/1", launch(dir), true) == :running end)
      assert status(f, "s/1", launch(dir), true) == :running
      assert status(f, "s/4", launch(dir, slot: "Saria"), true) == :starting
      assert length(started(f)) == 3
      # s/2 too: one starting, s/4 starts
      second = secret_of(Enum.at(started(f), 1))
      _ = PopTrackers.enter(f.trackers, second)
      advance(f, 10)
      :ok = PopTrackers.connected(f.trackers, second)
      _ = wait_for(fn -> status(f, "s/2", launch(dir, slot: "Zelda"), true) == :running end)
      assert status(f, "s/4", launch(dir, slot: "Saria"), true) == :starting
      assert length(started(f)) == 4
      :ok = PopTrackers.stop_all(f.trackers)
    end

    test "the idle time counts from the later of a viewer's and the background's question", %{tmp_dir: dir} do
      f = fixture(dir, at_once: 2)
      _ = status(f, "s/1", launch(dir))
      _ = status(f, "s/2", launch(dir, slot: "Zelda"), true)
      # s/1 runs (a run still starting after a minute would fail instead)
      secret = secret_of(Enum.at(started(f), 0))
      _ = PopTrackers.enter(f.trackers, secret)
      advance(f, 10)
      :ok = PopTrackers.connected(f.trackers, secret)
      _ = wait_for(fn -> status(f, "s/1", launch(dir), true) == :running end)
      # The background goes on asking for s/1 (and it goes on reporting): it stays past its viewer's idle time
      pass(f, dir, 500_000, true)
      assert status(f, "s/1", launch(dir), true) == :running
      advance(f, 100_001)
      :ok = PopTrackers.stop_idle(f.trackers)
      assert PopTrackers.running(f.trackers) == 1
      assert PopTrackers.enter(f.trackers, secret_of(Enum.at(started(f), 1))) == nil
      # Nobody asks any more: it ends too, as idle, not as failed
      advance(f, 500_000)
      :ok = PopTrackers.stop_idle(f.trackers)
      assert PopTrackers.running(f.trackers) == 0
      assert warnings(f) == []
    end

    test "one that ends by itself or doesn't connect in time failed, and is tried again a minute later",
         %{tmp_dir: dir} do
      # Ends at once
      quitting = fixture(dir, start: fn _command, _home -> Processes.start(["sh", "-c", "exit 3"], nil, user: nil) end)
      _ = status(quitting, "s/1", launch(dir))
      Process.sleep(300)
      assert status(quitting, "s/1", launch(dir)) == :failed
      assert last_failure(quitting) =~ "it ended by itself (exit code 3)"
      assert status(quitting, "s/1", launch(dir)) == :failed
      assert length(started(quitting)) == 1
      advance(quitting, PopTrackers.retry_millis())
      assert status(quitting, "s/1", launch(dir)) == :starting
      assert length(started(quitting)) == 2

      # Doesn't connect
      silent = fixture(dir)
      _ = status(silent, "s/1", launch(dir))
      advance(silent, PopTrackers.start_millis() + 1)
      assert status(silent, "s/1", launch(dir)) == :failed
      assert PopTrackers.running(silent.trackers) == 0

      # Refused by the game server
      refused = fixture(dir)
      _ = status(refused, "s/1", launch(dir))
      secret = last_secret(refused)
      _ = PopTrackers.enter(refused.trackers, secret)
      :ok = PopTrackers.refused(refused.trackers, secret, "InvalidSlot")
      assert status(refused, "s/1", launch(dir)) == :failed

      # One that can't be started at all
      broken = fixture(dir, start: fn _command, _home -> raise "no such program" end)
      assert status(broken, "s/1", launch(dir)) == :failed
      assert last_failure(broken) =~ "it didn't start: no such program"
    end

    # The loop seen on the running server: started, connected, its connection ended 44 s later, again and again
    test "a connection that ends by itself again and again waits longer each time, for a viewer too",
         %{tmp_dir: dir} do
      f = fixture(dir)
      waits = [60_000, 120_000, 240_000, 480_000, 960_000, 1_800_000, 1_800_000]

      for {wait, n} <- Enum.with_index(waits) do
        assert status(f, "s/1", launch(dir)) == :starting
        assert length(started(f)) == n + 1
        secret = last_secret(f)
        assert PopTrackers.enter(f.trackers, secret)
        advance(f, 2_000)
        :ok = PopTrackers.connected(f.trackers, secret)
        advance(f, 44_000)
        :ok = PopTrackers.left(f.trackers, secret, "its connection ended (Ping timeout)")
        assert PopTrackers.running(f.trackers) == 0

        assert last_failure(f) ==
                 "PopTracker for s/1 failed (failure #{n + 1} in a row): its connection ended (Ping timeout); " <>
                   "tried again in #{div(wait, 1000)} s at the earliest"

        # Nothing starts while it waits: not for a viewer, not for the background, nor at the idle sweep
        advance(f, wait - 1)
        :ok = PopTrackers.stop_idle(f.trackers)
        assert status(f, "s/1", launch(dir)) == :failed
        assert status(f, "s/1", launch(dir), true) == :failed
        assert length(started(f)) == n + 1
        advance(f, 1)
      end

      assert Enum.count(warnings(f), &String.contains?(&1, " failed (failure ")) == 7
      :ok = PopTrackers.stop_all(f.trackers)
    end

    test "a run that reported for ten minutes ends its slot's failures in a row, a shorter one doesn't",
         %{tmp_dir: dir} do
      f = fixture(dir)
      worked = PopTrackers.worked_millis()
      # Two failures in a row
      for n <- 1..2 do
        _ = status(f, "s/1", launch(dir))
        :ok = PopTrackers.left(f.trackers, last_secret(f), "it closed its connection")
        advance(f, PopTrackers.retry_wait(n))
      end

      # Nine minutes of reports, then its connection ends: the third in a row
      _ = status(f, "s/1", launch(dir))
      secret = connect(f, dir)
      pass(f, dir, worked - 60_000)
      :ok = PopTrackers.left(f.trackers, secret, "its connection ended (Ping timeout)")
      assert last_failure(f) =~ "failure 3 in a row" and last_failure(f) =~ "tried again in 240 s"
      # Ten minutes of reports: its failure is the first in a row
      advance(f, PopTrackers.retry_wait(3))
      _ = status(f, "s/1", launch(dir))
      secret = connect(f, dir)
      pass(f, dir, worked)
      :ok = PopTrackers.left(f.trackers, secret, "its connection ended (Ping timeout)")
      assert last_failure(f) =~ "failure 1 in a row" and last_failure(f) =~ "tried again in 60 s"
      # One more, then one that worked and was stopped on purpose: the next failure is the first in a row again
      advance(f, PopTrackers.retry_wait(1))
      _ = status(f, "s/1", launch(dir))
      :ok = PopTrackers.left(f.trackers, last_secret(f), "it closed its connection")
      assert last_failure(f) =~ "failure 2 in a row"
      advance(f, PopTrackers.retry_wait(2))
      _ = status(f, "s/1", launch(dir))
      _ = connect(f, dir)
      pass(f, dir, worked)
      :ok = PopTrackers.stop(f.trackers, "s/1")
      assert status(f, "s/1", launch(dir)) == :starting
      :ok = PopTrackers.left(f.trackers, last_secret(f), "it closed its connection")
      assert last_failure(f) =~ "failure 1 in a row"
      :ok = PopTrackers.stop_all(f.trackers)
    end

    test "a run the gateway ends itself, or whose game server went away, didn't fail", %{tmp_dir: dir} do
      f = fixture(dir, at_once: 1)
      # Stopped, its connection's end coming after
      _ = status(f, "s/1", launch(dir))
      secret = last_secret(f)
      :ok = PopTrackers.stop(f.trackers, "s/1")
      :ok = PopTrackers.left(f.trackers, secret, "its connection ended (EOF)")
      # Its game server went away, as the entry found
      assert status(f, "s/1", launch(dir)) == :starting
      :ok = PopTrackers.left(f.trackers, last_secret(f), nil)
      # Its session's runs ended (the game server ended or sleeps), the connection's end from the game server after
      assert status(f, "s/1", launch(dir)) == :starting
      secret = last_secret(f)
      :ok = PopTrackers.stop_session(f.trackers, "s")
      :ok = PopTrackers.left(f.trackers, secret, "the game server closed the connection")
      # Another launch for the slot
      assert status(f, "s/1", launch(dir)) == :starting
      secret = last_secret(f)
      assert status(f, "s/1", launch(dir, variant: "w")) == :starting
      :ok = PopTrackers.left(f.trackers, secret, "it closed its connection")
      # Room made at the cap for another slot
      secret = last_secret(f)
      advance(f, PopTrackers.busy_millis())
      assert status(f, "s/2", launch(dir, slot: "Zelda")) == :starting
      :ok = PopTrackers.left(f.trackers, secret, "it closed its connection")
      # Not asked for any more
      secret = last_secret(f)
      advance(f, 600_001)
      :ok = PopTrackers.stop_idle(f.trackers)
      :ok = PopTrackers.left(f.trackers, secret, "it closed its connection")
      assert PopTrackers.running(f.trackers) == 0
      # The gateway's stop
      assert status(f, "s/1", launch(dir)) == :starting
      secret = last_secret(f)
      :ok = PopTrackers.stop_all(f.trackers)
      :ok = PopTrackers.left(f.trackers, secret, "it closed its connection")
      assert warnings(f) == []
      assert length(started(f)) == 7
      # Nothing waits
      assert status(f, "s/1", launch(dir)) == :starting
      assert length(started(f)) == 8
      :ok = PopTrackers.stop_all(f.trackers)
    end

    test "another pack, variant or preparation for the slot starts at once, the failures before not counted",
         %{tmp_dir: dir} do
      f = fixture(dir)

      for n <- 0..1 do
        _ = status(f, "s/1", launch(dir))
        :ok = PopTrackers.left(f.trackers, last_secret(f), "it closed its connection")
        _ = if n == 0, do: advance(f, PopTrackers.retry_wait(1))
      end

      assert status(f, "s/1", launch(dir)) == :failed
      # Another variant while it waits: started at once, and its own failure is its first
      assert status(f, "s/1", launch(dir, variant: "w")) == :starting
      assert length(started(f)) == 3
      :ok = PopTrackers.left(f.trackers, last_secret(f), "it closed its connection")
      assert last_failure(f) =~ "failure 1 in a row"
      # The variant before again, while the other one waits: at once, its failures before forgotten
      assert status(f, "s/1", launch(dir)) == :starting
      :ok = PopTrackers.left(f.trackers, last_secret(f), "it closed its connection")
      assert last_failure(f) =~ "failure 1 in a row"
      # Another preparation of the pack
      assert status(f, "s/1", launch(dir, stamp: "2")) == :starting
      assert length(started(f)) == 5
      :ok = PopTrackers.stop_all(f.trackers)
    end

    test "a slot's failures in a row are forgotten an hour after the last one, not before", %{tmp_dir: dir} do
      f = fixture(dir)
      _ = status(f, "s/1", launch(dir))
      :ok = PopTrackers.left(f.trackers, last_secret(f), "it closed its connection")
      advance(f, PopTrackers.failures_kept_millis())
      :ok = PopTrackers.stop_idle(f.trackers)
      _ = status(f, "s/1", launch(dir))
      :ok = PopTrackers.left(f.trackers, last_secret(f), "it closed its connection")
      assert last_failure(f) =~ "failure 2 in a row"
      advance(f, PopTrackers.failures_kept_millis() + 1)
      :ok = PopTrackers.stop_idle(f.trackers)
      _ = status(f, "s/1", launch(dir))
      :ok = PopTrackers.left(f.trackers, last_secret(f), "it closed its connection")
      assert last_failure(f) =~ "failure 1 in a row"
      :ok = PopTrackers.stop_all(f.trackers)
    end

    test "a run that reported and then fell silent for two minutes failed, at the next look or the idle sweep",
         %{tmp_dir: dir} do
      quiet = Path.join(dir, "quiet")
      f = fixture(dir, start: hanging(dir, quiet))
      _ = status(f, "s/1", launch(dir))
      _ = connect(f, dir)
      File.write!(quiet, "")
      Process.sleep(300)
      # Two minutes after its last report: still running, with that report
      advance(f, PopTrackers.stale_millis())
      assert status(f, "s/1", launch(dir)) == :running
      advance(f, 1)
      assert status(f, "s/1", launch(dir)) == :failed
      assert PopTrackers.running(f.trackers) == 0
      assert hd(warnings(f)) =~ "failed (failure 1 in a row): no report for 120 s;"
      assert "PopTracker for s/1 wrote: Lua: still busy" in warnings(f)

      quieter = Path.join(dir, "quieter")
      g = fixture(dir, start: hanging(dir, quieter))
      _ = status(g, "s/1", launch(dir))
      _ = connect(g, dir)
      File.write!(quieter, "")
      Process.sleep(300)
      advance(g, PopTrackers.stale_millis() + 1)
      :ok = PopTrackers.stop_idle(g.trackers)
      assert PopTrackers.running(g.trackers) == 0
      assert hd(warnings(g)) =~ "no report for 120 s"
      assert status(g, "s/1", launch(dir)) == :failed
    end

    test "a failed run's last lines go to the log without its key, a run ended on purpose logs nothing",
         %{tmp_dir: dir} do
      # PopTracker printing the address it connects to, with the run's key in it
      start = fn command, _home ->
        text =
          "echo \"Connecting to $1\"\n" <>
            "while true; do printf '%s\\n' 'RG-STATE {}' " <>
            "'Error in scripts/logic.lua:12: attempt to index a nil value'; sleep 0.05; done\n"

        host = Enum.at(command, Enum.find_index(command, &(&1 == "--ap-host")) + 1)
        Processes.start(["sh", script(dir, text), host], nil, user: nil)
      end

      f = fixture(dir, start: start)
      _ = status(f, "s/1", launch(dir))
      Process.sleep(300)
      :ok = PopTrackers.stop(f.trackers, "s/1")
      assert warnings(f) == []
      _ = status(f, "s/1", launch(dir))
      secret = last_secret(f)
      Process.sleep(300)
      :ok = PopTrackers.left(f.trackers, secret, "it closed its connection (#{secret})")
      [first, head, connecting | rest] = warnings(f)

      assert first ==
               "PopTracker for s/1 failed (failure 1 in a row): it closed its connection (***); " <>
                 "tried again in 60 s at the earliest"

      counts = ~r/\APopTracker for s\/1 wrote \d+ lines \(\d+ characters\): /
      assert head =~ counts
      assert head =~ ~r/: [1-9]\d* RG-STATE, 0 RG-ITEMS, 0 RG-TAB, [1-9]\d* others; /

      assert connecting == "PopTracker for s/1 wrote: Connecting to ws://127.0.0.1:40999/poptracker/***"
      error = "PopTracker for s/1 wrote: Error in scripts/logic.lua:12: attempt to index a nil value"
      assert Enum.all?(rest, &(&1 == error)), inspect(rest)
      refute Enum.any?(warnings(f), &String.contains?(&1, secret))
    end

    # As PopTracker 0.36.0 asked on the running server about a pack's update, with its input closed: the question again
    # and again, at once (80 million lines in two minutes there)
    test "a run that asks a question on its console is ended at once and counted with its last lines",
         %{tmp_dir: dir} do
      test = self()

      start = fn _command, _home ->
        text =
          "printf '%s\\n' 'RG-STATE {\"@A/B\":[6,1,1]}' 'A pack update to version 2.0.0 is available.' " <>
            "'Download from https://example.invalid/meadow.zip ?'\n" <>
            "while true; do printf 'y/n: \\n\\n'; done\n"

        {:ok, process} = Processes.start(["sh", script(dir, text)], nil, user: nil)
        send(test, {:os_pid, process.os_pid})
        {:ok, process}
      end

      f = fixture(dir, start: start)
      assert status(f, "s/1", launch(dir)) == :starting
      assert_receive {:os_pid, os_pid}
      # Counted as its line is read, without a look
      _ = wait_for(fn -> Enum.any?(warnings(f), &String.contains?(&1, " failed (failure ")) end)

      assert last_failure(f) ==
               "PopTracker for s/1 failed (failure 1 in a row): it asked a question on its console " <>
                 "(nobody answers there); tried again in 60 s at the earliest"

      _ = wait_for(fn -> not File.exists?("/proc/#{os_pid}") end)
      refute File.exists?("/proc/#{os_pid}")
      assert PopTrackers.running(f.trackers) == 0
      # Read up to its question and no further; its last lines hold the question's text
      [_failure, head | kept] = warnings(f)
      assert String.starts_with?(head, "PopTracker for s/1 wrote 4 lines (")
      assert head =~ ": 1 RG-STATE, 0 RG-ITEMS, 0 RG-TAB, 3 others; "

      assert kept ==
               Enum.map(
                 [
                   "A pack update to version 2.0.0 is available.",
                   "Download from https://example.invalid/meadow.zip ?",
                   "y/n: "
                 ],
                 &"PopTracker for s/1 wrote: #{&1}"
               )

      # It waits as any other failure does
      assert status(f, "s/1", launch(dir)) == :failed
      assert length(started(f)) == 1
    end

    test "a run whose lines hold a console question among other text runs on", %{tmp_dir: dir} do
      lines = [~s(RG-STATE {"@A/B":[6,1,1]}), "Lua: answer y/n: in the pack's settings", "y/n", "Choose (y/n:)"]
      f = fixture(dir, start: stand_in(dir, lines))
      _ = status(f, "s/1", launch(dir))
      _ = connect(f, dir)
      pass(f, dir, 60_000)
      assert status(f, "s/1", launch(dir)) == :running
      assert warnings(f) == []
      :ok = PopTrackers.stop_all(f.trackers)
    end
  end
end
