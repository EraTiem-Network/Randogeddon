defmodule Randogeddon.Gateway.KeptRoomTest do
  # A sleeping game server's room, kept by the gateway: asked of MultiServer while it runs, answered from while it
  # sleeps, so only a Connect with a slot's password wakes it. Over real sockets, with a stand-in MultiServer
  # (KeptRoomTest.kt); the kept files through the shared folders' helper
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.ConnectCheck
  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.KeptRoom
  alias Randogeddon.Gateway.ProtocolJson
  alias Randogeddon.Gateway.Relay
  alias Randogeddon.Gateway.Relay.Session
  alias Randogeddon.Gateway.Test.Client
  alias Randogeddon.Gateway.Test.StandInMultiServer

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :shared_folder
  @moduletag :capture_log

  @passwords %{"Alice-HK" => "s3cr3t!"}
  @seed "AP_4711.zip"

  @room_info ~s({"cmd":"RoomInfo","password":false,"games":["Archipelago","Hollow Knight"],"tags":["AP"],) <>
               ~s("version":{"major":0,"minor":6,"build":8,"class":"Version"},) <>
               ~s("generator_version":{"major":0,"minor":6,"build":8,"class":"Version"},) <>
               ~s("permissions":{"release":2,"remaining":2,"collect":2},"hint_cost":10,"location_check_points":1,) <>
               ~s("datapackage_checksums":{"Archipelago":"a1","Hollow Knight":"h1"},"seed_name":"4711",) <>
               ~s("time":1763577600.5})

  @packages %{
    "Archipelago" => ~s({"item_name_to_id":{"Nothing":-1},"location_name_to_id":{"Cheat Console":-1},"checksum":"a1"}),
    "Hollow Knight" => ~s({"item_name_to_id":{"Grub":17},"location_name_to_id":{"Grub-Crossroads":42},"checksum":"h1"})
  }

  @connected ~s([{"cmd":"Connected","team":0,"slot":1}])

  defp connect(password) do
    ~s([{"cmd":"Connect","name":"Alice-HK","password":"#{password}","game":"Hollow Knight","tags":["AP"],) <>
      ~s("items_handling":7,"version":{"major":0,"minor":6,"build":8,"class":"Version"},"uuid":"6c1f"}])
  end

  # MultiServer's answer to a GetDataPackage for `games`, as maps (the comparisons don't mind the order)
  defp data_package(games), do: JSON.decode!(StandInMultiServer.data_package(games, @packages))

  defp object(text) do
    {:ok, value} = ProtocolJson.decode(text)
    value
  end

  defp packages(packages), do: {:object, Enum.map(packages, fn {game, text} -> {game, object(text)} end)}

  # The stand-in MultiServer, its RoomInfo `room_info` (its options may differ from the kept one's)
  defp multi_server(room_info \\ @room_info) do
    options = [test: self(), room_info: "[#{room_info}]", answers: :packets, packages: @packages]
    "ws://127.0.0.1:#{StandInMultiServer.port(start_supervised!(StandInMultiServer.child_spec(options)))}"
  end

  # The relay in front of `upstream`; `kept` is what it kept of the session's game server (nil: nothing), read for
  # the seed as long as the server sleeps. Each wake is told to the test
  defp gateway(kept, upstream) do
    test = self()
    connections = start_supervised!(ConnectionLimits)

    session = %Session{
      upstream: fn ->
        send(test, :woke)
        {:ok, upstream}
      end,
      passwords: fn -> @passwords end,
      kept: fn -> kept && KeptRoom.read(kept, @seed) end
    }

    bandit = Relay.bandit_options(0, [route: fn _ -> {:ok, session} end, connections: connections], ip: {127, 0, 0, 1})
    "ws://127.0.0.1:#{StandInMultiServer.port(start_supervised!(Supervisor.child_spec({Bandit, bandit}, id: :relay)))}/"
  end

  # A session's kept room, as the gateway keeps it while its game server runs
  defp kept_room(dir) do
    room = KeptRoom.of(dir)
    :ok = KeptRoom.keep(room, @seed, object(@room_info), packages(@packages))
    room
  end

  defp without_time(info), do: Map.delete(info, "time")

  test "a running game server is asked for its room without a Connect, and it is kept", %{tmp_dir: dir} do
    url = multi_server()
    room = KeptRoom.of(dir)
    :ok = KeptRoom.capture(room, url, @seed)
    # One GetDataPackage for every game of the room, nothing else
    assert_receive {:multi_server, :seen, asked}
    assert JSON.decode!(asked) == [%{"cmd" => "GetDataPackage", "games" => ["Archipelago", "Hollow Knight"]}]
    refute_receive {:multi_server, :seen, _}, 100
    kept = KeptRoom.read(room, @seed)
    assert ProtocolJson.encode(kept.room_info) == @room_info

    assert JSON.decode!(KeptRoom.data_package(kept, ["Hollow Knight", "Super Metroid"])) ==
             data_package(["Hollow Knight"])

    assert JSON.decode!(KeptRoom.data_package(kept, ["Hollow Knight", "Archipelago"])) ==
             data_package(["Archipelago", "Hollow Knight"])
  end

  test "a sleeping game server's client gets its RoomInfo and data package without waking it", %{tmp_dir: dir} do
    url = gateway(kept_room(dir), multi_server())
    client = Client.open(url)
    # As MultiServer sent it, but asking for the slot's password, at the time now
    [info] = JSON.decode!(Client.next(client))
    assert without_time(info) == @room_info |> JSON.decode!() |> Map.put("password", true) |> without_time()
    assert info["time"] != 1_763_577_600.5
    # Only the games of the room that were asked for, as MultiServer answers
    :ok = Client.send_text(client, ~s([{"cmd":"GetDataPackage","games":["Hollow Knight","Super Metroid"]}]))
    assert JSON.decode!(Client.next(client)) == data_package(["Hollow Knight"])
    # What MultiServer ignores outside a slot is ignored
    :ok = Client.send_text(client, ~s([{"cmd":"Say","text":"hello"},{"cmd":"GetDataPackage"}]))
    assert JSON.decode!(Client.next(client)) == data_package([])
    # A wrong password or slot wakes nothing
    :ok = Client.send_text(client, connect("typo"))
    assert Client.next(client) == ConnectCheck.refusal()
    :ok = Client.send_text(client, String.replace(connect("s3cr3t!"), "Alice-HK", "Nobody"))
    assert Client.next(client) == ConnectCheck.refusal_unknown()
    Client.close(client)
    refute_receive :woke, 200
    refute_received {:multi_server, :opened}
  end

  test "a slot's password wakes it, and the client sees one RoomInfo", %{tmp_dir: dir} do
    url = gateway(kept_room(dir), multi_server())
    client = Client.open(url)
    assert [%{"cmd" => "RoomInfo"}] = JSON.decode!(Client.next(client))
    refute_received :woke
    :ok = Client.send_text(client, connect("s3cr3t!"))
    # MultiServer's own RoomInfo isn't passed on: the client has one
    assert Client.next(client) == @connected
    assert Client.next(client, 500) == :timeout
    # In its slot, everything goes through
    :ok = Client.send_text(client, ~s([{"cmd":"Sync"}]))
    assert_receive {:multi_server, :seen, first}, 5_000
    assert_receive {:multi_server, :seen, second}, 5_000
    assert [first, second] == [connect("s3cr3t!"), ~s([{"cmd":"Sync"}])]
    assert_received :woke
    refute_received :woke
    assert_received {:multi_server, :opened}
    refute_received {:multi_server, :opened}
  end

  test "options changed since the room was kept come as a RoomUpdate", %{tmp_dir: dir} do
    changed =
      @room_info
      |> String.replace(~s("hint_cost":10), ~s("hint_cost":25))
      |> String.replace(~s("time":1763577600.5), ~s("time":1763580000.0))

    url = gateway(kept_room(dir), multi_server(changed))
    client = Client.open(url)
    Client.next(client)
    :ok = Client.send_text(client, connect("s3cr3t!"))
    assert JSON.decode!(Client.next(client)) == [%{"cmd" => "RoomUpdate", "hint_cost" => 25}]
    assert Client.next(client) == @connected
  end

  test "without a kept room the connection wakes it, as before" do
    url = gateway(nil, multi_server())
    client = Client.open(url)
    # MultiServer's own, before the client sent anything
    assert [%{"password" => true}] = JSON.decode!(Client.next(client))
    assert_received :woke
    :ok = Client.send_text(client, connect("s3cr3t!"))
    assert Client.next(client) == @connected
  end

  test "what was kept for another seed is dropped, and a damaged room counts as none", %{tmp_dir: dir} do
    room = kept_room(dir)
    assert %KeptRoom.Kept{} = KeptRoom.read(room, @seed)
    assert KeptRoom.read(room, nil) == nil
    # The session has a new seed: the old one's room is gone
    assert KeptRoom.read(room, "AP_4712.zip") == nil
    refute File.exists?(Path.join(dir, "kept"))
    assert KeptRoom.read(room, @seed) == nil
    # A damaged index, a room whose game has no data package, a game's file cut short
    :ok = KeptRoom.keep(room, @seed, object(@room_info), packages(@packages))
    File.write!(Path.join(dir, "kept/room-info.json"), ~s({"seed":"#{@seed}","roomInfo":{"cmd":"Room))
    assert KeptRoom.read(room, @seed) == nil
    :ok = KeptRoom.keep(room, @seed, object(@room_info), packages(Map.take(@packages, ["Archipelago"])))
    assert KeptRoom.read(room, @seed) == nil
    :ok = KeptRoom.keep(room, @seed, object(@room_info), packages(@packages))
    kept = KeptRoom.read(room, @seed)
    assert %KeptRoom.Kept{} = kept

    for file <- Path.wildcard(Path.join(dir, "kept/game-*.json")) do
      File.write!(file, ~s({"item_name_to_id":{"Gr))
    end

    assert KeptRoom.data_package(kept, ["Hollow Knight"]) == nil
    # Nothing but its own files' names are read as paths
    :ok = KeptRoom.keep(room, @seed, object(@room_info), packages(@packages))
    index = File.read!(Path.join(dir, "kept/room-info.json"))
    File.write!(Path.join(dir, "kept/room-info.json"), String.replace(index, "game-0.json", "../room.json"))
    assert KeptRoom.read(room, @seed) == nil
  end

  test "MultiServer's RoomInfo after the kept one leaves only what changed" do
    sent = object(@room_info)
    assert KeptRoom.replayed_room_info("[#{@room_info}]", sent) == nil
    later = String.replace(@room_info, ~s("time":1763577600.5), ~s("time":1763580000.0))
    assert KeptRoom.replayed_room_info("[#{later}]", sent) == nil
    released = String.replace(later, ~s("release":2), ~s("release":1))

    assert JSON.decode!(KeptRoom.replayed_room_info("[#{released}]", sent)) == [
             %{"cmd" => "RoomUpdate", "permissions" => %{"release" => 1, "remaining" => 2, "collect" => 2}}
           ]

    # Other packets of the frame pass; what isn't JSON as it is
    assert KeptRoom.replayed_room_info(~s([#{@room_info},{"cmd":"Print"}]), sent) == ~s([{"cmd":"Print"}])
    assert KeptRoom.replayed_room_info("not json", sent) == "not json"
  end
end
