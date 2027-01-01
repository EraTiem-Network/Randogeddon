defmodule Randogeddon.Gateway.PopTrackerReportsTest do
  # What the gateway answers for a slot's PopTracker: a session's room.json, its game server running or not (given by
  # the sessions' seam), a made-up pack, and a stand-in PopTracker. The packs are written through the shared folders'
  # helper (Linux, built)
  use ExUnit.Case, async: false

  import Randogeddon.Gateway.PackFiles

  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Core.Models.TrackerPackSetting
  alias Randogeddon.Core.Models.TrackerPackUpload
  alias Randogeddon.Gateway.Config
  alias Randogeddon.Gateway.PackReader
  alias Randogeddon.Gateway.PackRunCopy
  alias Randogeddon.Gateway.PopTrackerReports
  alias Randogeddon.Gateway.PopTrackers
  alias Randogeddon.Gateway.Processes
  alias Randogeddon.Gateway.RoomJson
  alias Randogeddon.Gateway.TrackerPacks

  @moduletag :shared_folder
  @moduletag :linux
  @moduletag :tmp_dir
  @moduletag :capture_log

  @room """
  {"seed_name": "111", "slots": [
    {"slot": 1, "name": "Alice-HK", "game": "Meadow Quest", "type": 1},
    {"slot": 2, "name": "Bob-Yacht", "game": "Lantern Run", "type": 1},
    {"slot": 3, "name": "Everyone", "game": "Meadow Quest", "type": 2}
  ]}
  """

  test "a room's slots are read by their number, a player's only", %{tmp_dir: dir} do
    file = Path.join(dir, "room.json")
    File.write!(file, @room)
    room = RoomJson.new(file)
    assert {%RoomJson.Slot{slot: 1, name: "Alice-HK", game: "Meadow Quest", type: 1}, room} = RoomJson.slot(room, 1)
    assert {%RoomJson.Slot{game: "Lantern Run"}, room} = RoomJson.slot(room, 2)
    # A group, a number it doesn't have
    assert {nil, room} = RoomJson.slot(room, 3)
    assert {nil, _room} = RoomJson.slot(room, 9)
    assert {nil, _none} = dir |> Path.join("none.json") |> RoomJson.new() |> RoomJson.slot(1)
  end

  # `lines`: what the stand-in PopTracker prints, again and again until it is ended; none: it prints nothing. The
  # session brave-otter's game server runs while the fixture's `running` says so
  defp fixture(dir, opts \\ []) do
    lines = Keyword.get(opts, :lines, [])
    {:ok, agent} = Agent.start_link(fn -> %{started: [], running: false} end)
    session_dir = Path.join(dir, "sessions/brave-otter")
    File.mkdir_p!(session_dir)
    File.write!(Path.join(session_dir, "room.json"), @room)
    stand_in = Path.join(dir, "poptracker.sh")
    quoted = Enum.map_join(lines, " ", &("'" <> String.replace(&1, "'", "'\\''") <> "'"))
    File.write!(stand_in, "while true; do printf '%s\\n' #{quoted}; sleep 0.05; done\n")

    start = fn command, _home ->
      Agent.update(agent, &%{&1 | started: &1.started ++ [command]})
      program = if lines == [], do: ["sleep", "30"], else: ["sh", stand_in]
      Processes.start(program, nil, user: nil)
    end

    binary = if Keyword.get(opts, :enabled, true), do: "/opt/poptracker/poptracker", else: ""

    trackers_options = [
      config: %Config.PopTracker{binary: binary},
      homes: Path.join(dir, "poptracker/homes"),
      start: start,
      user: nil,
      sweep_every: nil
    ]

    trackers = start_supervised!({PopTrackers, trackers_options})
    packs = start_supervised!({TrackerPacks, packs_options(dir)})
    upload_meadow(packs)

    session = fn
      "brave-otter" -> %{room: RoomJson.new(Path.join(session_dir, "room.json")), running: running?(agent)}
      _other -> nil
    end

    reports = [session: session, trackers: trackers, packs: packs, copies: Path.join(dir, "poptracker/packs")]
    %{agent: agent, trackers: trackers, reports: reports}
  end

  defp packs_options(dir) do
    [
      dir: Path.join(dir, "trackerpacks"),
      games: fn -> %{release: "0.6.8", games: ["Lantern Run", "Meadow Quest"], problem: nil} end,
      locations: fn _game -> {:ok, %{"Bucket" => 1}} end
    ]
  end

  # Two variants: one that follows Archipelago (in use), one that doesn't
  defp upload_meadow(packs) do
    variants = ~s({"map": {"display_name": "Map", "flags": ["ap"]}, "plain": {"display_name": "Plain"}})

    manifest =
      ~s({"name": "Meadow Map Pack", "game_name": "Meadow Quest", "package_uid": "meadow", "package_version": "1", ) <>
        ~s("variants": #{variants}})

    world =
      ~s([{"name": "Old Well", "sections": [{"name": "Bucket"}], ) <>
        ~s("map_locations": [{"map": "Overworld", "x": 1, "y": 2}]}])

    zip =
      zip([
        {"manifest.json", manifest},
        {"scripts/init.lua", ~s{Tracker:AddMaps("maps.json") Tracker:AddLocations("world.json")}},
        {"maps.json", ~s([{"name": "Overworld", "img": "overworld.png"}])},
        {"world.json", world},
        {"overworld.png", png(8, 8)}
      ])

    upload = %TrackerPackUpload{file_name: "meadow.zip", base64: Base.encode64(zip), replace: false}
    id = TrackerPacks.upload(packs, upload).pack.id
    setting = %TrackerPackSetting{game: "Meadow Quest", variant: "map", in_use: true}
    {:ok, _list} = TrackerPacks.set(packs, id, setting)
  end

  defp running?(agent), do: Agent.get(agent, & &1.running)
  defp set_running(f, running), do: Agent.update(f.agent, &%{&1 | running: running})
  defp started(f), do: Agent.get(f.agent, & &1.started)
  defp report(f, id, slot), do: PopTrackerReports.report(f.reports, id, slot)

  # Its game server sleeps: as the gateway has it, a game server's end (a sleep too) ends its PopTrackers
  defp sleep(f) do
    set_running(f, false)
    :ok = PopTrackers.stop_session(f.trackers, "brave-otter")
  end

  test "only while the game server runs, never waking it, and ended when it sleeps", %{tmp_dir: dir} do
    f = fixture(dir)
    # Asleep: nothing started
    assert %PopTrackerReport{status: :server_not_running, pack: "meadow-1"} = report(f, "brave-otter", 1)
    assert started(f) == []
    # No such session or player's slot; a game without a pack
    assert report(f, "quiet-fox", 1) == nil
    assert report(f, "brave-otter", 3) == nil
    assert report(f, "brave-otter", 2).status == :no_pack
    # It runs: PopTracker starts for the slot, on the pack's copy, as its slot
    set_running(f, true)
    report = report(f, "brave-otter", 1)
    assert report.status == :starting
    assert report.pack == "meadow-1"
    assert [command] = started(f)
    assert Enum.at(command, Enum.find_index(command, &(&1 == "--ap-slot")) + 1) == "Alice-HK"
    copy = List.last(command)
    assert String.ends_with?(copy, "meadow-1~map~r#{PackReader.reader()}~c#{PackRunCopy.revision()}"), copy
    assert File.read!(Path.join(copy, "scripts/rg_pack_init.lua")) =~ "Tracker:AddMaps"
    assert PopTrackers.running(f.trackers) == 1
    # It goes to sleep with PopTracker running, and PopTracker ends with it
    sleep(f)
    assert PopTrackers.running(f.trackers) == 0
    assert report(f, "brave-otter", 1).status == :server_not_running
    assert length(started(f)) == 1
  end

  test "the items' states come with a running PopTracker's report only", %{tmp_dir: dir} do
    lines = [
      ~s(RG-STATE {"@Old Well/Bucket":[6,1,1]}),
      ~s(RG-ITEMS {"lamp":["toggle",1,0,0,"images/lamp.png","","#0f0"],) <>
        ~s("made":["custom",0,0,0,"images/made.png:@disabled","2",""]})
    ]

    f = fixture(dir, lines: lines)
    set_running(f, true)
    # Starting (not connected yet): none, though it printed them
    assert report(f, "brave-otter", 1).status == :starting
    Process.sleep(300)
    starting = report(f, "brave-otter", 1)
    assert starting.items == %{}
    assert starting.items_at == nil
    # Connected and reported since: running, with the items' states and when they came
    [command] = started(f)
    secret = command |> Enum.at(Enum.find_index(command, &(&1 == "--ap-host")) + 1) |> String.split("/") |> List.last()
    assert PopTrackers.enter(f.trackers, secret)
    :ok = PopTrackers.connected(f.trackers, secret)
    running = Enum.find_value(1..100, fn _try -> running_report(f) end)
    assert running

    lamp = PopTrackerReport.item_state(icon: "images/lamp.png", type: "toggle", active: true, badge_color: "#0f0")
    made = PopTrackerReport.item_state(icon: "images/made.png:@disabled", type: "custom", badge: "2")
    assert running.items == %{"lamp" => lamp, "made" => made}

    assert running.items_at
    assert running.sections == %{"@Old Well/Bucket" => %{level: 6, available: 1, visible: true}}
    # Its game server sleeps: PopTracker ends, and nothing of its items is given
    sleep(f)
    asleep = report(f, "brave-otter", 1)
    assert asleep.status == :server_not_running
    assert asleep.items == %{}
    assert asleep.items_at == nil
  end

  defp running_report(f) do
    case report(f, "brave-otter", 1) do
      %PopTrackerReport{status: :running} = report ->
        report

      _other ->
        Process.sleep(50)
        nil
    end
  end

  test "none starts for a variant that doesn't follow Archipelago", %{tmp_dir: dir} do
    f = fixture(dir)
    set_running(f, true)
    setting = %TrackerPackSetting{game: "Meadow Quest", variant: "plain", in_use: true}
    {:ok, _list} = TrackerPacks.set(Keyword.fetch!(f.reports, :packs), "meadow-1", setting)
    assert %PopTrackerReport{status: :no_autotracking, pack: "meadow-1"} = report(f, "brave-otter", 1)
    assert started(f) == []
  end

  test "a gateway without PopTracker says so", %{tmp_dir: dir} do
    f = fixture(dir, enabled: false)
    assert report(f, "brave-otter", 1).status == :no_poptracker
  end
end
