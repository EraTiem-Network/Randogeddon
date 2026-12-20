defmodule Randogeddon.Gateway.PopTrackerEntryTest do
  # The gateway's PopTrackers' way to their game server, over real sockets (PopTrackerEntryTest.kt): a stand-in
  # PopTracker (a WebSocket client with its run's key) through the gateway's entry to a stand-in MultiServer that
  # takes everyone in
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.Config
  alias Randogeddon.Gateway.PopTrackerEntry
  alias Randogeddon.Gateway.PopTrackers
  alias Randogeddon.Gateway.Processes
  alias Randogeddon.Gateway.Test.Client
  alias Randogeddon.Gateway.Test.StandInMultiServer

  @moduletag :tmp_dir
  @moduletag :capture_log

  @room_info ~s([{"cmd":"RoomInfo","password":true,"version":{"major":0,"minor":6,"build":8,"class":"Version"}}])
  @tracker_connect ~s([{"cmd":"Connect","name":"Alice-HK","password":"","game":"","tags":["Tracker"]}])

  defp launch(dir), do: %{session: "brave-otter", slot: "Alice-HK", pack: "meadow-1", copy: dir, variant: "", stamp: ""}

  # The gateway's entry with a stand-in MultiServer behind it, and a PopTracker's run started for it. `running`:
  # whether the session's game server runs (asked at each look); `answers: :refuse`: MultiServer refuses the
  # `Connect`; `close_after_connect`: it closes the connection right after it let it in
  defp entry(dir, opts \\ []) do
    multi_server =
      StandInMultiServer.child_spec(
        test: self(),
        room_info: @room_info,
        answers: Keyword.get(opts, :answers, :connect),
        close_after_connect: Keyword.get(opts, :close_after_connect, false),
        id: make_ref()
      )

    upstream = "ws://127.0.0.1:#{multi_server |> start_supervised!() |> StandInMultiServer.port()}/"
    {:ok, agent} = Agent.start_link(fn -> %{started: [], warnings: []} end)

    options = [
      config: %Config.PopTracker{binary: "/opt/poptracker/poptracker"},
      homes: Path.join(dir, "homes"),
      warn: fn line -> Agent.update(agent, &%{&1 | warnings: &1.warnings ++ [line]}) end,
      start: fn command, _home ->
        Agent.update(agent, &%{&1 | started: &1.started ++ [command]})
        Processes.start(["sleep", "30"], nil, user: nil)
      end,
      user: nil,
      sweep_every: nil
    ]

    trackers = start_supervised!(Supervisor.child_spec({PopTrackers, options}, id: make_ref()))
    running = Keyword.get(opts, :running, fn -> true end)

    game_server = fn id ->
      if running.() and id == "brave-otter", do: %{url: upstream, room_password: "r00m-9f2c4e1a"}
    end

    bandit = PopTrackerEntry.bandit_options(0, trackers: trackers, game_server: game_server, grace: 300)
    port = PopTrackerEntry.port(start_supervised!(Supervisor.child_spec({Bandit, bandit}, id: make_ref())))
    assert %{status: :starting} = PopTrackers.view(trackers, "brave-otter/1", launch(dir))
    [command] = Agent.get(agent, & &1.started)
    secret = command |> Enum.at(Enum.find_index(command, &(&1 == "--ap-host")) + 1) |> String.split("/") |> List.last()
    %{trackers: trackers, agent: agent, secret: secret, url: &PopTrackerEntry.url(port, &1)}
  end

  defp warnings(e), do: Agent.get(e.agent, & &1.warnings)

  # What the stand-in MultiServer got, each packet as its JSON: at least `n` (waited for), then nothing more for a
  # moment
  defp seen(n, packets \\ []) do
    if length(packets) >= n do
      refute_receive {:multi_server, :seen, _text}, 150
      packets
    else
      assert_receive {:multi_server, :seen, text}, 5_000
      seen(n, packets ++ JSON.decode!(text))
    end
  end

  defp next_packet(client) do
    assert [packet] = client |> Client.next() |> JSON.decode!()
    packet
  end

  defp code(client) do
    case Client.closed(client) do
      {code, _reason} -> code
      other -> other
    end
  end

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

  defp ended(e), do: wait_for(fn -> PopTrackers.running(e.trackers) == 0 end)

  @tag :linux
  test "the Connect goes on as a tracker's of the run's slot with the room's password, which PopTracker never had",
       %{tmp_dir: dir} do
    e = entry(dir)
    client = Client.open(e.url.(e.secret))
    # The room asks for no password: PopTracker has none to give
    assert next_packet(client)["password"] == false
    # As a pack with other flags could make it: another slot's name, a password, a game, tags of a game
    connect =
      ~s([{"cmd":"Connect","name":"Bob-Yacht","password":"guess","game":"Meadow Quest","uuid":"pt-1",) <>
        ~s("items_handling":7,"version":{"major":0,"minor":6,"build":8,"class":"Version"},) <>
        ~s("tags":["PopTracker","DeathLink","AP"],"slot_data":true}])

    :ok = Client.send_text(client, connect)
    assert next_packet(client)["cmd"] == "Connected"
    [connect] = seen(1)
    assert connect["password"] == "r00m-9f2c4e1a"
    assert connect["name"] == "Alice-HK"
    assert connect["game"] == ""
    assert connect["tags"] == ["PopTracker", "Tracker", "NoText"]
    assert connect["items_handling"] == 7
    assert connect["uuid"] == "pt-1"
    assert connect["version"] == %{"major" => 0, "minor" => 6, "build" => 8, "class" => "Version"}
    # The run counts as connected: it runs once it reported after this
    assert PopTrackers.view(e.trackers, "brave-otter/1", launch(dir)).status == :starting
    Client.close(client)
  end

  @tag :linux
  test "only what a tracker asks for goes on, the rest is dropped", %{tmp_dir: dir} do
    e = entry(dir)
    client = Client.open(e.url.(e.secret))
    _ = Client.next(client)
    :ok = Client.send_text(client, @tracker_connect)
    _ = Client.next(client)

    frame =
      ~s([{"cmd":"GetDataPackage","games":["Meadow Quest"]},{"cmd":"Sync"},{"cmd":"Get","keys":["room"]},) <>
        ~s({"cmd":"SetNotify","keys":["room"]},{"cmd":"LocationScouts","locations":[1],"create_as_hint":0},) <>
        ~s({"cmd":"LocationScouts","locations":[2]},{"cmd":"ConnectUpdate","items_handling":7,"tags":["DeathLink"]},) <>
        ~s({"cmd":"LocationChecks","locations":[1]},{"cmd":"Say","text":"!release"},) <>
        ~s({"cmd":"Set","key":"k","operations":[]},{"cmd":"Bounce","tags":["DeathLink"]},) <>
        ~s({"cmd":"StatusUpdate","status":30},{"cmd":"LocationScouts","locations":[3],"create_as_hint":2},) <>
        ~s({"nocmd":1},"text"])

    :ok = Client.send_text(client, frame)
    # A frame of only dropped ones: nothing reaches MultiServer
    :ok = Client.send_text(client, ~s([{"cmd":"LocationChecks","locations":[2]}]))
    :ok = Client.send_text(client, "not json")
    :ok = Client.send_text(client, ~s([{"cmd":"Sync"}]))
    packets = seen(9)

    assert Enum.map(packets, & &1["cmd"]) ==
             ~w(Connect GetDataPackage Sync Get SetNotify LocationScouts LocationScouts ConnectUpdate Sync)

    assert Enum.at(packets, 7)["tags"] == ["Tracker", "NoText"]
    refute Enum.any?(packets, &(&1["create_as_hint"] == 2))
    Client.close(client)
  end

  @tag :linux
  test "a wrong key, a used one and one whose run ended are refused", %{tmp_dir: dir} do
    e = entry(dir)
    assert e.url.("not-a-key") |> Client.open() |> code() == 1008
    client = Client.open(e.url.(e.secret))
    _ = Client.next(client)
    # The key is in use: a second connection with it gets nowhere
    assert e.url.(e.secret) |> Client.open() |> code() == 1008
    Client.close(client)
    # Its connection ended: the run with it, and its key is forgotten
    _ = ended(e)
    assert PopTrackers.running(e.trackers) == 0
    assert e.url.(e.secret) |> Client.open() |> code() == 1008
    refute_received {:multi_server, :seen, _text}
  end

  @tag :linux
  test "a game server that doesn't run isn't reached", %{tmp_dir: dir} do
    e = entry(dir, running: fn -> false end)
    assert e.url.(e.secret) |> Client.open() |> code() == 1013
    refute_received {:multi_server, :seen, _text}
    # Not the run's failure: it ended, and the next look starts it anew
    _ = ended(e)
    assert PopTrackers.view(e.trackers, "brave-otter/1", launch(dir)).status == :starting
    assert warnings(e) == []
  end

  @tag :linux
  test "a refused Connect fails the run", %{tmp_dir: dir} do
    e = entry(dir, answers: :refuse)
    client = Client.open(e.url.(e.secret))
    _ = Client.next(client)
    :ok = Client.send_text(client, @tracker_connect)
    assert next_packet(client)["cmd"] == "ConnectionRefused"
    Client.close(client)
    assert PopTrackers.view(e.trackers, "brave-otter/1", launch(dir)).status == :failed
    assert Enum.any?(warnings(e), &(&1 =~ "failed (failure 1 in a row): the game server refused it: InvalidSlot"))
  end

  @tag :linux
  test "PopTracker gets two minutes to answer the entry's ping, the ping itself as the gateway's WebSockets have it",
       %{tmp_dir: dir} do
    options = PopTrackerEntry.options(trackers: self(), game_server: fn _id -> nil end)
    assert options.ping_interval == 30_000
    assert PopTrackerEntry.upgrade_options(options)[:timeout] == 30_000 + PopTrackerEntry.answer_millis()
    assert PopTrackerEntry.answer_millis() == 120_000
    e = entry(dir)
    client = Client.open(e.url.(e.secret))
    _ = Client.next(client)
    Client.close(client)
    # It closed its connection by itself: the run failed, and says why
    _ = ended(e)
    assert PopTrackers.view(e.trackers, "brave-otter/1", launch(dir)).status == :failed
    closed = "failed (failure 1 in a row): it closed its connection"
    assert Enum.any?(warnings(e), &(&1 =~ closed)), inspect(warnings(e))
  end

  # Let in (after `room_info`, once the entry reached the game server), then ended by the entry
  defp connect_and_wait(client, room_info \\ fn -> :ok end) do
    _ = Client.next(client)
    room_info.()
    :ok = Client.send_text(client, @tracker_connect)
    assert next_packet(client)["cmd"] == "Connected"
    # The game server's side ended: the entry ends PopTracker's
    assert code(client) == 1013
  end

  @tag :linux
  test "the game server closing the connection fails the run while it runs on", %{tmp_dir: dir} do
    e = entry(dir, close_after_connect: true)
    e.url.(e.secret) |> Client.open() |> connect_and_wait()
    _ = ended(e)
    assert PopTrackers.view(e.trackers, "brave-otter/1", launch(dir)).status == :failed
    failed = "failed (failure 1 in a row): the game server closed the connection"
    assert Enum.any?(warnings(e), &(&1 =~ failed)), inspect(warnings(e))
  end

  @tag :linux
  test "the game server closing the connection where it went away is no failure", %{tmp_dir: dir} do
    running = :atomics.new(1, [])
    :ok = :atomics.put(running, 1, 1)
    e = entry(dir, running: fn -> :atomics.get(running, 1) == 1 end, close_after_connect: true)
    # It ended (or sleeps) in the meantime: no failure, the next look starts a run at once
    e.url.(e.secret) |> Client.open() |> connect_and_wait(fn -> :atomics.put(running, 1, 0) end)
    _ = ended(e)
    assert PopTrackers.view(e.trackers, "brave-otter/1", launch(dir)).status == :starting
    assert warnings(e) == []
  end

  test "the filter alone, and only this host's own addresses" do
    assert PopTrackerEntry.tracker_frame(~s([{"cmd":"Say","text":"hi"}]), "Alice-HK", "room") == {nil, ["Say"]}

    assert PopTrackerEntry.tracker_frame(~s({"cmd":"Sync"}), "Alice-HK", "room") ==
             {nil, ["a frame that isn't a JSON array of packets"]}

    given = ~s([{"cmd":"Connect","name":"x","tags":"Tracker","slot_data":"no","items_handling":"7"}])
    {text, []} = PopTrackerEntry.tracker_frame(given, "Alice-HK", "room")
    assert [connect] = JSON.decode!(text)
    assert connect["slot_data"] == true
    assert connect["items_handling"] == 7
    refute Map.has_key?(connect, "version")
    assert text =~ ~s("Tracker")
    assert PopTrackerEntry.for_pop_tracker(~s([{"cmd":"Connected"}])) == ~s([{"cmd":"Connected"}])
    assert PopTrackerEntry.connect_answer(~s([{"cmd":"ConnectionRefused"}])) == {:refused, ""}
    assert PopTrackerEntry.connect_answer(~s([{"cmd":"PrintJSON"}])) == nil

    for address <- ["127.0.0.1", "127.8.9.1", "::1", "0:0:0:0:0:0:0:1"] do
      assert PopTrackerEntry.loopback?(address), address
    end

    for address <- ["10.0.0.2", "172.18.0.5", "fe80::1", "", "localhost", "not an address"] do
      refute PopTrackerEntry.loopback?(address), address
    end
  end
end
