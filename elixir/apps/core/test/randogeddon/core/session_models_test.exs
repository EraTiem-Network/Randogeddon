defmodule Randogeddon.Core.SessionModelsTest do
  # The sessions' game servers, their slots' files and a console line as shared's GameServer.kt and Connection.kt write
  # and read them (ApiJson: nulls left out, defaults written)
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.CommandRequest
  alias Randogeddon.Core.Models.SessionServers
  alias Randogeddon.Core.Models.SlotFiles

  @stopped %{status: :stopped, seed: nil, since: nil, last_exit_code: nil, restarts: 0}

  test "a game server's state: nulls left out, the restarts always" do
    assert SessionServers.state_to_json(@stopped) == ~s({"restarts":0,"status":"stopped"})

    running = %{@stopped | status: :running, seed: "AP_1.zip", since: 1_766_000_000_000, last_exit_code: 3, restarts: 2}

    assert JSON.decode!(SessionServers.state_to_json(running)) == %{
             "status" => "running",
             "seed" => "AP_1.zip",
             "since" => 1_766_000_000_000,
             "lastExitCode" => 3,
             "restarts" => 2
           }

    assert JSON.decode!(SessionServers.state_to_json(%{@stopped | status: :no_seed}))["status"] == "no_seed"
  end

  test "the listing: each with its port and room password while started" do
    servers = [
      %{id: "brave-otter", state: @stopped, port: nil, spoiler: nil, logic: nil, room_password: nil},
      %{
        id: "quiet-fox",
        state: %{@stopped | status: :running},
        port: 40_001,
        spoiler: nil,
        logic: nil,
        room_password: "0123abcd"
      }
    ]

    assert JSON.decode!(SessionServers.to_json(servers)) == %{
             "sessions" => [
               %{"id" => "brave-otter", "state" => %{"status" => "stopped", "restarts" => 0}},
               %{
                 "id" => "quiet-fox",
                 "state" => %{"status" => "running", "restarts" => 0},
                 "port" => 40_001,
                 "roomPassword" => "0123abcd"
               }
             ]
           }

    assert SessionServers.to_json([]) == ~s({"sessions":[]})
  end

  test "the slots' files" do
    files = [%{name: "AP_1_P1_Alice.apz", slot: 1, size: 1234}]

    assert JSON.decode!(SlotFiles.to_json(files)) == %{
             "files" => [%{"name" => "AP_1_P1_Alice.apz", "slot" => 1, "size" => 1234}]
           }
  end

  test "a console line" do
    assert CommandRequest.from_json(~s({"line":"/players"})) == {:ok, %CommandRequest{line: "/players"}}
    assert {:error, _why} = CommandRequest.from_json(~s({"line":null}))
    assert {:error, _why} = CommandRequest.from_json("{}")
    assert CommandRequest.to_json(%CommandRequest{line: "/players"}) == ~s({"line":"/players"})
  end
end
