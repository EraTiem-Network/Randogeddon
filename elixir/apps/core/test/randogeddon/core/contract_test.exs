defmodule Randogeddon.Core.ContractTest do
  # The contract with shared's Kotlin models: each file in contract/gateway/ (at the repository's root) is a sample of
  # one model as `ApiJson` encodes it. Here each is read into its model and written back to the same JSON; shared's
  # GatewayContractTest.kt encodes its sample objects and compares them with the same files. A later step adds its
  # models' samples to both
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Core.Models.GenerateRequest
  alias Randogeddon.Core.Models.GenerateResult
  alias Randogeddon.Core.Models.GenerationProgress
  alias Randogeddon.Core.Models.LogLines
  alias Randogeddon.Core.Models.SeedInfo
  alias Randogeddon.Core.Models.SeedInstall
  alias Randogeddon.Core.Models.SeedUpload
  alias Randogeddon.Core.Models.SpoilerProgress
  alias Randogeddon.Core.Models.Versions

  @contract Path.expand("../../../../../../contract/gateway", __DIR__)

  # Each sample's file name, and how it is read into its model and written back
  @round_trips %{
    "api_error.json" => {&ApiError.from_json/1, &ApiError.to_json/1},
    "api_error_full.json" => {&ApiError.from_json/1, &ApiError.to_json/1},
    "versions.json" => {&Versions.from_json/1, &Versions.to_json/1},
    "generate_request.json" => {&GenerateRequest.from_json/1, &GenerateRequest.to_json/1},
    "generate_result.json" => {&GenerateResult.from_json/1, &GenerateResult.to_json/1},
    "generate_result_seed.json" => {&GenerateResult.from_json/1, &GenerateResult.to_json/1},
    "generation_progress.json" => {&GenerationProgress.from_json/1, &GenerationProgress.to_json/1},
    "spoiler_progress.json" => {&SpoilerProgress.from_json/1, &SpoilerProgress.to_json/1},
    "log_lines.json" => {&LogLines.from_json/1, &LogLines.to_json/1},
    "seed_upload.json" => {&SeedUpload.from_json/1, &SeedUpload.to_json/1},
    "seed_install.json" => {&SeedInstall.from_json/1, &SeedInstall.to_json/1},
    "seed_info.json" => {&SeedInfo.from_json/1, &SeedInfo.to_json/1}
  }

  # The APWorld library's, the game icons', the tracker packs', the logic's, PopTracker's, the Minecraft servers' and
  # the sessions' samples have tests of their own below
  @own_tests ~w(apworld archipelago game_icon tracker_pack logic poptracker minecraft session_server slot_files
                command_request)

  test "every sample has its model and every model its sample" do
    files =
      @contract
      |> Path.join("*.json")
      |> Path.wildcard()
      |> Enum.map(&Path.basename/1)
      |> Enum.reject(&String.starts_with?(&1, @own_tests))
      |> MapSet.new()

    assert files == @round_trips |> Map.keys() |> MapSet.new()
  end

  test "a sample reads into its model and writes back the same" do
    for {name, {read, write}} <- @round_trips do
      text = File.read!(Path.join(@contract, name))
      assert {:ok, value} = read.(text), name
      written = write.(value)
      assert JSON.decode!(written) == JSON.decode!(text), name
      # Compact, as kotlinx.serialization writes it
      assert written == JSON.encode!(JSON.decode!(written)), name
    end
  end

  test "the full sample's fields" do
    {:ok, error} = @contract |> Path.join("api_error_full.json") |> File.read!() |> ApiError.from_json()

    assert error == %ApiError{
             message: "No session brave-otter",
             code: "NO_SESSION",
             args: %{"id" => "brave-otter"},
             detail: "MultiServer said: gone"
           }
  end

  test "unknown keys are ignored, a default is written, nil is left out" do
    assert {:ok, error} = ApiError.from_json(~s({"message":"x","later":{"a":1},"code":null}))
    assert error == %ApiError{message: "x"}
    assert JSON.decode!(ApiError.to_json(error)) == %{"message" => "x", "args" => %{}}
  end

  test "types are taken strictly, as Kotlin takes them" do
    assert {:error, "message: not a string"} = ApiError.from_json(~s({"message":1}))
    assert {:error, "message: missing"} = ApiError.from_json("{}")
    assert {:error, "message: missing"} = ApiError.from_json(~s({"message":null}))
    assert {:error, "args: not an object"} = ApiError.from_json(~s({"message":"x","args":null}))
    assert {:error, "args: not an object of strings"} = ApiError.from_json(~s({"message":"x","args":{"a":1}}))
    assert {:error, "Not a JSON object"} = ApiError.from_json("[]")
    assert {:error, "Not JSON"} = ApiError.from_json("{")
    assert {:error, "versions: not a list of strings"} = Versions.from_json(~s("0.6.8"))
    assert {:error, "versions: not a list of strings"} = Versions.from_json(~s(["0.6.8", 1]))
  end

  test "a generation's request: its defaults as shared's, the plando modules there are, each once" do
    assert {:ok, request} = GenerateRequest.from_json(~s({"yamls":[],"apVersion":"0.6.8"}))

    assert request == %GenerateRequest{
             yamls: [],
             ap_version: "0.6.8",
             keys: %{min: 1, max: 1},
             plando: ["bosses", "connections", "texts"]
           }

    assert {:ok, %{keys: %{min: 2, max: 2}, plando: ["items", "bosses"]}} =
             GenerateRequest.from_json(
               ~s({"yamls":[],"apVersion":"0.6.8","keys":{"min":2},"plando":["items","bosses","items"]})
             )

    assert {:error, "plando: not a plando module"} =
             GenerateRequest.from_json(~s({"yamls":[],"apVersion":"0.6.8","plando":["everything"]}))

    assert {:error, "apVersion: missing"} = GenerateRequest.from_json(~s({"yamls":[]}))
    assert {:error, "yamls: missing"} = GenerateRequest.from_json(~s({"apVersion":"0.6.8"}))

    assert {:error, "progressionBalancing: not a number"} =
             GenerateRequest.from_json(~s({"yamls":[],"apVersion":"0.6.8","progressionBalancing":1.0}))
  end

  test "numbers beyond an Int or a Long are refused" do
    assert {:error, "percent: not a number"} = GenerationProgress.from_json(~s({"stage":"DONE","percent":2147483648}))
    assert {:ok, _} = GenerationProgress.from_json(~s({"stage":"DONE","percent":2147483647}))
    assert {:error, "stage: not a stage"} = GenerationProgress.from_json(~s({"stage":"done","percent":1}))
    assert {:ok, %{last: 9_223_372_036_854_775_807}} = LogLines.from_json(~s({"lines":[],"last":9223372036854775807}))
    assert {:error, "last: not a number"} = LogLines.from_json(~s({"lines":[],"last":9223372036854775808}))
  end

  # 0.26.7: the APWorld library's and the game icons' samples (contract/gateway/apworld*, archipelago*, game_icon*),
  # left out of "every sample has its model" above
  alias Randogeddon.Core.Models.ApworldRemoval
  alias Randogeddon.Core.Models.ApworldResults
  alias Randogeddon.Core.Models.ApworldTry
  alias Randogeddon.Core.Models.ApworldUpload
  alias Randogeddon.Core.Models.ArchipelagoInfo
  alias Randogeddon.Core.Models.GameIconIndex
  alias Randogeddon.Core.Models.GameIconRemoval
  alias Randogeddon.Core.Models.GameIconResult
  alias Randogeddon.Core.Models.GameIconUpload

  @apworld_round_trips %{
    "archipelago_info.json" => {&ArchipelagoInfo.from_json/1, &ArchipelagoInfo.to_json/1},
    "apworld_upload.json" => {&ApworldUpload.from_json/1, &ApworldUpload.to_json/1},
    "apworld_results.json" => {&ApworldResults.from_json/1, &ApworldResults.to_json/1},
    "apworld_result.json" => {&ApworldResults.result_from_json/1, &ApworldResults.result_json/1},
    "apworld_removal.json" => {&ApworldRemoval.from_json/1, &ApworldRemoval.to_json/1},
    "apworld_try.json" => {&ApworldTry.from_json/1, &ApworldTry.to_json/1},
    "game_icon_index.json" => {&GameIconIndex.from_json/1, &GameIconIndex.to_json/1},
    "game_icon_upload.json" => {&GameIconUpload.from_json/1, &GameIconUpload.to_json/1},
    "game_icon_removal.json" => {&GameIconRemoval.from_json/1, &GameIconRemoval.to_json/1},
    "game_icon_result.json" => {&GameIconResult.from_json/1, &GameIconResult.to_json/1}
  }

  test "the APWorld library's and the game icons' samples each have their model" do
    files =
      @contract
      |> Path.join("{apworld,archipelago,game_icon}*.json")
      |> Path.wildcard()
      |> Enum.map(&Path.basename/1)
      |> MapSet.new()

    assert files == @apworld_round_trips |> Map.keys() |> MapSet.new()
  end

  test "the APWorld library's and the game icons' samples read into their models and write back the same" do
    for {name, {read, write}} <- @apworld_round_trips do
      text = File.read!(Path.join(@contract, name))
      assert {:ok, value} = read.(text), name
      written = write.(value)
      assert JSON.decode!(written) == JSON.decode!(text), name
      assert written == JSON.encode!(JSON.decode!(written)), name
    end
  end

  test "a release's games and an APWorld's file as the library has them" do
    {:ok, info} = @contract |> Path.join("archipelago_info.json") |> File.read!() |> ArchipelagoInfo.from_json()
    [newest, older] = info.releases
    assert Enum.map(newest.games, & &1.source) == [:uploaded, :bundled, :manual]
    assert %{game: "Hollow Knight", apworld: nil, module: "worlds.hk"} = Enum.at(newest.games, 1)
    assert older.error =~ "Listing the games failed"
    assert [%{from: "0.6.7", minimum_ap: "0.6.7", size: 123_456}, %{source: :manual, from: nil}] = info.apworlds
  end

  test "an APWorld's source and a conflict are read strictly, with Kotlin's defaults" do
    release = ~s({"version":"0.6.8","games":[{"game":"X","source":"BUNDLED"}]})
    assert {:error, "releases: games: source: not a source"} = ArchipelagoInfo.from_json(~s({"releases":[#{release}]}))

    assert {:ok, %ApworldResults{results: [%{conflict: %{same_file: false, game: nil, other_file: nil}}]}} =
             ApworldResults.from_json(~s({"results":[{"file":"a.apworld","conflict":{}}]}))

    assert {:ok, %ApworldUpload{replace: false}} = ApworldUpload.from_json(~s({"release":"0.6.8","files":[]}))

    icon = ~s({"game":"G","file":"f","type":"t","width":1,"height":1,"size":1,"hash":"h","uploadedAt":1.5})
    assert {:error, "icons: uploadedAt: not a number"} = GameIconIndex.from_json(~s({"icons":[#{icon}]}))
  end

  # 0.26.7: the tracker packs' samples (contract/gateway/tracker_pack*), left out of "every sample has its model" above
  alias Randogeddon.Core.Models.PackItems
  alias Randogeddon.Core.Models.PreparedPack
  alias Randogeddon.Core.Models.TrackerPackList
  alias Randogeddon.Core.Models.TrackerPackResult
  alias Randogeddon.Core.Models.TrackerPackSetting
  alias Randogeddon.Core.Models.TrackerPackUpload

  @tracker_pack_round_trips %{
    "tracker_pack_list.json" => {&TrackerPackList.from_json/1, &TrackerPackList.to_json/1},
    "tracker_pack_upload.json" => {&TrackerPackUpload.from_json/1, &TrackerPackUpload.to_json/1},
    "tracker_pack_setting.json" => {&TrackerPackSetting.from_json/1, &TrackerPackSetting.to_json/1},
    "tracker_pack_result.json" => {&TrackerPackResult.from_json/1, &TrackerPackResult.to_json/1},
    "tracker_pack_prepared.json" => {&PreparedPack.from_json/1, &PreparedPack.to_json/1}
  }

  test "the tracker packs' samples each have their model" do
    files = @contract |> Path.join("tracker_pack*.json") |> Path.wildcard() |> Enum.map(&Path.basename/1)
    assert MapSet.new(files) == @tracker_pack_round_trips |> Map.keys() |> MapSet.new()
  end

  test "the tracker packs' samples read into their models and write back the same" do
    for {name, {read, write}} <- @tracker_pack_round_trips do
      text = File.read!(Path.join(@contract, name))
      assert {:ok, value} = read.(text), name
      written = write.(value)
      assert JSON.decode!(written) == JSON.decode!(text), name
      assert written == JSON.encode!(JSON.decode!(written)), name
    end
  end

  test "a prepared pack's maps and item grid as the tracker reads them" do
    {:ok, pack} = @contract |> Path.join("tracker_pack_prepared.json") |> File.read!() |> PreparedPack.from_json()
    [with_image, without] = pack.maps
    assert %{image: "maps/0-0123456789abcdef.png", width: 1024, places: [%{x: 120, checks: [_]}]} = with_image
    assert %{image: nil, type: nil, border: 0, places: []} = without
    assert %PackItems{compact: nil, all: %{kind: :column, title: "Items", children: [grid, item]}} = pack.items
    assert %{kind: :grid, rows: [[0, -1, 1]], margin: [5, 5, 5, 5], title: nil} = grid
    assert %{kind: :item, item: 2, image_h: 1} = item
    assert PackItems.cell_count(pack.items.all) == 3
    assert %{"images/dash.png" => %{full_width: 32, sheet: 0}} = pack.items.sprites
  end

  test "a tracker pack's models take Kotlin's defaults and types" do
    assert {:ok, %TrackerPackSetting{game: nil, variant: nil, in_use: false}} = TrackerPackSetting.from_json("{}")
    assert {:ok, %TrackerPackUpload{replace: false}} = TrackerPackUpload.from_json(~s({"fileName":"a","base64":""}))
    assert {:error, "fileName: missing"} = TrackerPackUpload.from_json(~s({"base64":""}))
    assert {:ok, %PreparedPack{reader: 0, items: nil, variant: ""}} = PreparedPack.from_json(~s({"id":"a","name":"b"}))
    assert {:error, "uploadedAt: not a number"} = PreparedPack.from_json(~s({"id":"a","name":"b","uploadedAt":1.5}))

    assert {:error, "items: all: kind: not a node's kind"} =
             PreparedPack.from_json(~s({"id":"a","name":"b","items":{"all":{"kind":"row"}}}))

    assert {:ok, %PreparedPack{items: %PackItems{disabled: ["grey"], all: %{width: 32, gap_x: 5, image_v: -1}}}} =
             PreparedPack.from_json(~s({"id":"a","name":"b","items":{"all":{"kind":"ITEM","item":0}}}))

    assert {:ok, %PreparedPack{size: 9_223_372_036_854_775_807}} =
             PreparedPack.from_json(~s({"id":"a","name":"b","size":9223372036854775807}))
  end

  # 0.26.8: the logic's samples (contract/gateway/logic_*), left out of "every sample has its model" above
  alias Randogeddon.Core.Models.AvailableAnswer
  alias Randogeddon.Core.Models.AvailableRequest
  alias Randogeddon.Core.Models.BlockedCheck
  alias Randogeddon.Core.Models.BlockedItemFound
  alias Randogeddon.Core.Models.BlockedItemRequest
  alias Randogeddon.Core.Models.BlockedRequest
  alias Randogeddon.Core.Models.LogicProgress

  @logic_round_trips %{
    "logic_progress.json" => {&LogicProgress.from_json/1, &LogicProgress.to_json/1},
    "logic_available_request.json" => {&AvailableRequest.from_json/1, &AvailableRequest.to_json/1},
    "logic_available_answer.json" => {&AvailableAnswer.from_json/1, &AvailableAnswer.to_json/1},
    "logic_blocked_request.json" => {&BlockedRequest.from_json/1, &BlockedRequest.to_json/1},
    "logic_blocked_check.json" => {&BlockedCheck.from_json/1, &BlockedCheck.to_json/1},
    "logic_blocked_item_request.json" => {&BlockedItemRequest.from_json/1, &BlockedItemRequest.to_json/1},
    "logic_blocked_item_found.json" => {&BlockedItemFound.from_json/1, &BlockedItemFound.to_json/1}
  }

  test "the logic's samples each have their model" do
    files = @contract |> Path.join("logic_*.json") |> Path.wildcard() |> Enum.map(&Path.basename/1)
    assert MapSet.new(files) == @logic_round_trips |> Map.keys() |> MapSet.new()
  end

  test "the logic's samples read into their models and write back the same" do
    for {name, {read, write}} <- @logic_round_trips do
      text = File.read!(Path.join(@contract, name))
      assert {:ok, value} = read.(text), name
      written = write.(value)
      assert JSON.decode!(written) == JSON.decode!(text), name
      assert written == JSON.encode!(JSON.decode!(written)), name
    end
  end

  test "the logic's answers by slot, its chain and its defaults as Kotlin's" do
    {:ok, answer} = @contract |> Path.join("logic_available_answer.json") |> File.read!() |> AvailableAnswer.from_json()
    assert answer.available == %{1 => 2, 2 => nil}
    assert %{1 => %{regions: [%{name: "Menu", locations: []} | _], links: [[0, 1], [1, 2]]}} = answer.maps
    assert answer.needs == %{1 => %{2 => [100, 101]}}

    {:ok, check} = @contract |> Path.join("logic_blocked_check.json") |> File.read!() |> BlockedCheck.from_json()
    assert %BlockedCheck{state: "BLOCKED", by: "ANY", ref: 1, needs: [%{copies: 3, at: [_, again, unknown]}]} = check
    assert %BlockedCheck{again: true, ref: 1} = again
    assert %BlockedCheck{state: "UNKNOWN", note: "DEPTH", ref: nil} = unknown

    assert {:ok, %BlockedRequest{locks: nil, depth: 8, most: 6, full: false}} =
             BlockedRequest.from_json(~s({"slots":[],"slot":1,"location":10}))

    assert {:error, _} = BlockedCheck.from_json(~s({"slot":1,"location":10,"state":"LOST"}))
    assert {:ok, %LogicProgress{status: :stopped, since: nil}} = LogicProgress.from_json(~s({"status":"stopped"}))
  end

  # 0.26.9: PopTracker's report of a slot (contract/gateway/poptracker_*), left out of "every sample has its
  # model" above
  alias Randogeddon.Core.Models.PopTrackerReport

  @poptracker_round_trips %{
    "poptracker_report.json" => {&PopTrackerReport.from_json/1, &PopTrackerReport.to_json/1},
    "poptracker_report_busy.json" => {&PopTrackerReport.from_json/1, &PopTrackerReport.to_json/1}
  }

  test "PopTracker's samples each have their model" do
    files = @contract |> Path.join("poptracker_*.json") |> Path.wildcard() |> Enum.map(&Path.basename/1)
    assert MapSet.new(files) == @poptracker_round_trips |> Map.keys() |> MapSet.new()
  end

  test "PopTracker's samples read into their models and write back the same" do
    for {name, {read, write}} <- @poptracker_round_trips do
      text = File.read!(Path.join(@contract, name))
      assert {:ok, value} = read.(text), name
      written = write.(value)
      assert JSON.decode!(written) == JSON.decode!(text), name
      assert written == JSON.encode!(JSON.decode!(written)), name
    end
  end

  test "PopTracker's report, its sections and items with their defaults as Kotlin's" do
    {:ok, report} = @contract |> Path.join("poptracker_report.json") |> File.read!() |> PopTrackerReport.from_json()
    assert %PopTrackerReport{status: :running, pack: "meadow_pack-1.2.0", reported_at: 1_766_217_600_000} = report
    assert report.sections["@Kokiri Forest/Shop/"] == %{level: 5, available: 0, visible: false}
    lamp = PopTrackerReport.item_state(icon: "images/lamp.png", type: "toggle", active: true, badge_color: "#ff0")
    assert report.items["lamp"] == lamp

    assert {:ok, %PopTrackerReport{status: :starting, pack: nil, sections: %{}, tabs: [], items: %{}, items_at: nil}} =
             PopTrackerReport.from_json(~s({"status":"STARTING"}))

    assert {:ok, %PopTrackerReport{sections: %{"@A/B" => %{level: 6, available: 0, visible: true}}}} =
             PopTrackerReport.from_json(~s({"status":"RUNNING","sections":{"@A/B":{"level":6}}}))

    assert {:ok, %PopTrackerReport{items: %{"x" => %{icon: "", active: false, badge_color: ""}}}} =
             PopTrackerReport.from_json(~s({"status":"RUNNING","items":{"x":{}}}))

    assert {:error, _} = PopTrackerReport.from_json(~s({"status":"ASLEEP"}))
    assert {:error, _} = PopTrackerReport.from_json(~s({"status":"RUNNING","sections":{"@A/B":{}}}))

    assert JSON.decode!(PopTrackerReport.to_json(%PopTrackerReport{status: :no_pack})) ==
             %{"status" => "NO_PACK", "sections" => %{}, "tabs" => [], "items" => %{}}
  end

  # 0.26.10: the Minecraft Dig slots' servers and their logs (contract/gateway/minecraft_*), left out of "every
  # sample has its model" above
  alias Randogeddon.Core.Models.MinecraftLogs
  alias Randogeddon.Core.Models.MinecraftServers

  @minecraft_round_trips %{
    "minecraft_servers.json" => {&MinecraftServers.from_json/1, &MinecraftServers.to_json/1},
    "minecraft_logs.json" => {&MinecraftLogs.from_json/1, &MinecraftLogs.to_json/1}
  }

  test "the Minecraft samples each have their model" do
    files = @contract |> Path.join("minecraft_*.json") |> Path.wildcard() |> Enum.map(&Path.basename/1)
    assert MapSet.new(files) == @minecraft_round_trips |> Map.keys() |> MapSet.new()
  end

  test "the Minecraft samples read into their models and write back the same" do
    for {name, {read, write}} <- @minecraft_round_trips do
      text = File.read!(Path.join(@contract, name))
      assert {:ok, value} = read.(text), name
      written = write.(value)
      assert JSON.decode!(written) == JSON.decode!(text), name
      assert written == JSON.encode!(JSON.decode!(written)), name
    end
  end

  test "the Minecraft servers and logs, with their defaults as Kotlin's" do
    {:ok, servers} = @contract |> Path.join("minecraft_servers.json") |> File.read!() |> MinecraftServers.from_json()
    assert %MinecraftServers{hosting: true, servers: [erin, bob]} = servers
    erin_fields = [since: 1_766_217_600_000, players: ["Erin"], direct: true]
    assert erin == MinecraftServers.view("Erin-Dig", :running, erin_fields)
    assert %{slot: "Bob-Dig", status: :asleep, since: nil, direct: false} = bob

    assert {:ok, %MinecraftServers{servers: [], hosting: false}} = MinecraftServers.from_json("{}")
    assert {:error, _} = MinecraftServers.from_json(~s({"servers":[{"slot":"A","status":"stopped"}]}))

    written = MinecraftServers.to_json(%MinecraftServers{servers: [MinecraftServers.view("A", :crashed)]})
    crashed = %{"slot" => "A", "status" => "crashed", "players" => [], "direct" => false}
    assert JSON.decode!(written) == %{"servers" => [crashed], "hosting" => false}

    {:ok, logs} = @contract |> Path.join("minecraft_logs.json") |> File.read!() |> MinecraftLogs.from_json()
    assert logs.logs["Bob-Dig"] == %{lines: [], last: 0}
    assert %{lines: [%{n: 3}], last: 3} = logs.logs["Erin-Dig"]
    assert JSON.decode!(MinecraftLogs.to_json(%MinecraftLogs{})) == %{"logs" => %{}}
  end

  # 0.26.13: the sessions' game servers (GET /internal/sessions, a state alone: its /server), their slots' files (its
  # /files) and a console line (its /server/command): contract/gateway/session_server*, slot_files*, command_request*,
  # left out of "every sample has its model" above. The gateway only writes the game servers and the files (the
  # tracker reads them): their samples are compared with what it writes; the console line it reads and writes back
  alias Randogeddon.Core.Models.CommandRequest
  alias Randogeddon.Core.Models.SessionServers
  alias Randogeddon.Core.Models.SlotFiles

  @session_samples ~w(session_servers.json session_server_state.json slot_files.json command_request.json)

  defp written_as_sample(name, written) do
    text = File.read!(Path.join(@contract, name))
    assert JSON.decode!(written) == JSON.decode!(text), name
    assert written == JSON.encode!(JSON.decode!(written)), name
  end

  test "the sessions' samples each have their model" do
    files =
      @contract
      |> Path.join("{session_server,slot_files,command_request}*.json")
      |> Path.wildcard()
      |> Enum.map(&Path.basename/1)

    assert MapSet.new(files) == MapSet.new(@session_samples)
  end

  test "the game servers' listing and a state alone are written as their samples" do
    running = %{status: :running, seed: "AP_12345.zip", since: 1_766_217_600_000, last_exit_code: 1, restarts: 2}

    servers = [
      %{
        id: "brave-otter",
        state: running,
        port: 40_001,
        spoiler: %SpoilerProgress{level: 2, running: 3, cpu: 98},
        logic: %LogicProgress{status: :running, since: 1_766_217_600_000},
        room_password: "0123456789abcdef"
      },
      %{
        id: "quiet-fox",
        state: %{status: :idle, seed: nil, since: nil, last_exit_code: nil, restarts: 0},
        port: nil,
        spoiler: nil,
        logic: nil,
        room_password: nil
      }
    ]

    written_as_sample("session_servers.json", SessionServers.to_json(servers))

    failed = %{status: :failed, seed: "AP_12345.zip", since: nil, last_exit_code: 3, restarts: 0}
    written_as_sample("session_server_state.json", SessionServers.state_to_json(failed))
  end

  test "the slots' files are written as their sample, a console line read and written back" do
    files = [
      %{name: "AP_12345_P1_Alice.apz", slot: 1, size: 1234},
      %{name: "AP_12345_P2_Bob.aplttp", slot: 2, size: 0}
    ]

    written_as_sample("slot_files.json", SlotFiles.to_json(files))

    text = File.read!(Path.join(@contract, "command_request.json"))
    assert {:ok, %CommandRequest{line: "/players"} = request} = CommandRequest.from_json(text)
    written_as_sample("command_request.json", CommandRequest.to_json(request))
  end

  # 0.26.17: the tracker's client reads them (GameServerClient.kt's `sessions`, `state`, `slotFiles`)
  test "the game servers' listing, a state alone and the slots' files are read back as the tracker reads them" do
    read = fn name -> File.read!(Path.join(@contract, name)) end
    {:ok, [brave, quiet]} = SessionServers.from_json(read.("session_servers.json"))
    assert %{id: "brave-otter", port: 40_001, room_password: "0123456789abcdef"} = brave
    running = %{status: :running, seed: "AP_12345.zip", since: 1_766_217_600_000, last_exit_code: 1, restarts: 2}
    assert brave.state == running
    assert brave.spoiler == %SpoilerProgress{level: 2, running: 3, cpu: 98}
    assert brave.logic == %LogicProgress{status: :running, since: 1_766_217_600_000}
    assert %{id: "quiet-fox", port: nil, spoiler: nil, logic: nil, room_password: nil} = quiet
    assert quiet.state == %{status: :idle, seed: nil, since: nil, last_exit_code: nil, restarts: 0}
    written_as_sample("session_servers.json", SessionServers.to_json([brave, quiet]))

    {:ok, failed} = SessionServers.state_from_json(read.("session_server_state.json"))
    assert failed == %{status: :failed, seed: "AP_12345.zip", since: nil, last_exit_code: 3, restarts: 0}
    assert {:ok, []} = SessionServers.from_json("{}")
    assert {:error, _status} = SessionServers.state_from_json(~s({"status":"sleeping"}))

    {:ok, files} = SlotFiles.from_json(read.("slot_files.json"))

    assert files == [
             %{name: "AP_12345_P1_Alice.apz", slot: 1, size: 1234},
             %{name: "AP_12345_P2_Bob.aplttp", slot: 2, size: 0}
           ]

    assert {:ok, [%{size: 0}]} = SlotFiles.from_json(~s({"files":[{"name":"a","slot":1}]}))
  end
end
