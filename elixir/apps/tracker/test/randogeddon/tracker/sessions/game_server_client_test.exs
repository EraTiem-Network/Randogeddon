defmodule Randogeddon.Tracker.Sessions.GameServerClientTest do
  # GameServerClient.kt against a fake gateway (Req's `plug:`, no port): the paths, the internal token, the bodies;
  # its answers read as shared's models (the samples of contract/gateway/), its refusals and its failures. And
  # GameServerLimitTest.kt, SessionLimit's standing
  use ExUnit.Case, async: true

  alias Plug.Conn
  alias Randogeddon.Core.Models.ApworldRemoval
  alias Randogeddon.Core.Models.BlockedCheck
  alias Randogeddon.Core.Models.BlockedRequest
  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.GameServerLimit
  alias Randogeddon.Tracker.Sessions.GameServerUnavailableError
  alias Randogeddon.Tracker.Sessions.GatewayLacksRouteError
  alias Randogeddon.Tracker.Sessions.SessionLimit.Standing
  alias Randogeddon.Tracker.Sessions.SessionProblemError

  @contract Path.expand("../../../../../../../contract/gateway", __DIR__)
  @session "/internal/sessions/brave-otter"

  defp sample(name), do: @contract |> Path.join(name) |> File.read!()

  # A gateway that answers `routes` ({method, path with its query} => {status, body}; anything else 404 without a
  # body); each request it is asked is sent to the test
  defp client(routes, api \\ "http://gateway.test/") do
    me = self()

    plug = fn conn ->
      {:ok, body, conn} = Conn.read_body(conn)
      path = if conn.query_string == "", do: conn.request_path, else: "#{conn.request_path}?#{conn.query_string}"
      auth = Conn.get_req_header(conn, "authorization")
      send(me, {:asked, conn.method, path, auth, Conn.get_req_header(conn, "content-type"), body})
      {status, answer} = Map.get(routes, {conn.method, path}, {404, ""})
      Conn.send_resp(conn, status, answer)
    end

    GameServerClient.new(api, "internal-token", plug: plug)
  end

  # A gateway that isn't there
  defp away, do: GameServerClient.new("http://127.0.0.1:1", "internal-token")

  test "every request carries the internal token, the answers are read as shared's models" do
    client =
      client(%{
        {"GET", "/internal/sessions"} => {200, sample("session_servers.json")},
        {"GET", "#{@session}/server"} => {200, sample("session_server_state.json")},
        {"GET", "#{@session}/server/log?since=40"} => {200, sample("log_lines.json")},
        {"GET", "#{@session}/files"} => {200, sample("slot_files.json")},
        {"GET", "/internal/version"} => {200, "0.26.17\n"}
      })

    assert [%{id: "brave-otter", port: 40_001}, %{id: "quiet-fox", port: nil}] = GameServerClient.sessions(client)
    assert_received {:asked, "GET", "/internal/sessions", ["Bearer internal-token"], [], ""}
    assert %{status: :failed, last_exit_code: 3} = GameServerClient.state(client, "brave-otter")
    assert GameServerClient.log(client, "brave-otter", 40).last == 41
    assert [%{slot: 1, size: 1234}, %{slot: 2}] = GameServerClient.slot_files(client, "brave-otter")
    assert GameServerClient.gateway_version(client) == "0.26.17"
  end

  test "a session's ID and a slot's name are one path segment each" do
    path = "#{@session}/slots/Bob%27s%20SM64%2Fx/disconnect"
    client = client(%{{"POST", path} => {204, ""}})
    assert GameServerClient.disconnect_slot(client, "brave-otter", "Bob's SM64/x") == :ok
    assert_received {:asked, "POST", ^path, ["Bearer internal-token"], _type, ""}
  end

  test "a start the gateway refuses is a session's problem with its status and the gateway's message" do
    refused = ~s({"message":"All 8 game servers are in use","args":{}})
    client = client(%{{"POST", "#{@session}/server/start"} => {409, refused}})
    problem = assert_raise SessionProblemError, fn -> GameServerClient.control(client, "brave-otter", "start") end
    assert problem.status == 409
    assert problem.refusal == Refusal.of(:gateway_answered, [status: 409], "All 8 game servers are in use")
  end

  test "a console line goes as JSON, one line without control characters, and isn't taken without a game server" do
    client = client(%{{"POST", "#{@session}/server/command"} => {409, ""}})

    for line <- ["a\n2026-11-22 INFO Ada deleted session x", "a\rb", "a\tb", "a\u0000b", "a\u001bb", "a\u0085b"] do
      problem = assert_raise SessionProblemError, fn -> GameServerClient.command(client, "brave-otter", line) end
      assert {problem.status, problem.refusal.problem} == {400, :command_control}, inspect(line)
    end

    refute_received {:asked, _method, _path, _auth, _type, _body}
    assert GameServerClient.command(client, "brave-otter", "/hint \"Ada\" \"Ein Schlüssel\"") == false
    assert_received {:asked, "POST", "/internal/sessions/brave-otter/server/command", _auth, ["application/json"], body}
    assert JSON.decode!(body) == %{"line" => "/hint \"Ada\" \"Ein Schlüssel\""}
  end

  test "what the gateway shouldn't answer, and a gateway away, are unavailable (502)" do
    client = client(%{{"GET", "/internal/sessions"} => {500, "boom"}, {"GET", "#{@session}/server"} => {200, "{"}})
    failed = assert_raise GameServerUnavailableError, fn -> GameServerClient.sessions(client) end
    assert {failed.status, failed.message} == {502, "The gateway answered 500 Internal Server Error"}
    unread = assert_raise GameServerUnavailableError, fn -> GameServerClient.state(client, "brave-otter") end
    assert unread.message =~ "The gateway's answer can't be read"
    gone = assert_raise GameServerUnavailableError, fn -> GameServerClient.sessions(away()) end
    assert {gone.status, String.starts_with?(gone.message, "The gateway can't be reached: ")} == {502, true}
  end

  test "what isn't there is nil or false" do
    client =
      client(%{
        {"GET", "#{@session}/spoiler"} => {200, "Spoiler"},
        {"GET", "#{@session}/progress"} => {200, ""},
        {"POST", "#{@session}/minecraft/Dig/start"} => {409, ~s({"message":"No world yet","args":{}})},
        {"POST", "#{@session}/minecraft/Dig2/start"} => {409, ""},
        {"DELETE", "#{@session}?purge=true"} => {200, ""},
        {"POST", "#{@session}/spoiler-run/retry"} => {409, ""}
      })

    assert GameServerClient.spoiler(client, "brave-otter") == "Spoiler"
    assert GameServerClient.spoiler(client, "quiet-fox") == nil
    assert GameServerClient.generation_log_text(client, "brave-otter") == nil
    assert GameServerClient.slot_file(client, "brave-otter", "AP_1.apz") == nil
    assert GameServerClient.generation_progress(client, "brave-otter") == nil
    assert GameServerClient.start_minecraft(client, "brave-otter", "Dig") == "No world yet"
    assert GameServerClient.start_minecraft(client, "brave-otter", "Dig2") == "It can't start"
    assert GameServerClient.stop_minecraft(client, "brave-otter", "Dig") == false
    assert GameServerClient.delete(client, "brave-otter", true)
    refute GameServerClient.delete(client, "brave-otter", false)
    refute GameServerClient.locks_changed(client, "brave-otter")
    refute GameServerClient.cancel_generation(client, "brave-otter")
    refute GameServerClient.retry_spoiler_run(client, "brave-otter")
  end

  test "the logic's questions: none for a 404 and for a gateway away; PopTracker's own 404 is a server not running" do
    {:ok, asked} = BlockedRequest.from_json(sample("logic_blocked_request.json"))
    {:ok, check} = BlockedCheck.from_json(sample("logic_blocked_check.json"))

    client =
      client(%{
        {"POST", "/internal/sessions/brave-otter/logic/blocked"} => {200, sample("logic_blocked_check.json")},
        {"POST", "/internal/sessions/broken/logic/blocked"} => {500, ""},
        {"GET", "#{@session}/poptracker/2"} => {404, sample("api_error.json")}
      })

    assert GameServerClient.blocked(client, "brave-otter", asked) == check
    assert GameServerClient.blocked(client, "quiet-fox", asked) == nil
    assert GameServerClient.blocked(away(), "brave-otter", asked) == nil
    assert_raise GameServerUnavailableError, fn -> GameServerClient.blocked(client, "broken", asked) end

    assert GameServerClient.pop_tracker(client, "brave-otter", 2) == %PopTrackerReport{status: :server_not_running}
    # Without the gateway's own answer: a gateway older than the tracker
    assert_raise GatewayLacksRouteError, fn -> GameServerClient.pop_tracker(client, "brave-otter", 3, true) end
    assert_received {:asked, "GET", "/internal/sessions/brave-otter/poptracker/3?background=true", _auth, _type, _b}
  end

  test "a library change or an icon the gateway refuses is a refusal with its reason" do
    {:ok, removal} = ApworldRemoval.from_json(sample("apworld_removal.json"))
    refused = ~s({"message":"No such apworld","args":{}})
    client = client(%{{"POST", "/internal/apworlds/remove"} => {400, refused}})
    problem = assert_raise SessionProblemError, fn -> GameServerClient.remove_apworlds(client, removal) end
    assert {problem.status, problem.refusal} == {400, Refusal.of(:gateway_refused, [], "No such apworld")}
    assert_received {:asked, "POST", "/internal/apworlds/remove", _auth, ["application/json"], body}
    assert JSON.decode!(body) == JSON.decode!(sample("apworld_removal.json"))

    lacking = assert_raise GatewayLacksRouteError, fn -> GameServerClient.game_icons(client) end
    assert lacking.path == "/internal/gameicons"
    failing = client(%{{"GET", "/internal/gameicons"} => {500, sample("api_error.json")}})
    problem = assert_raise SessionProblemError, fn -> GameServerClient.game_icons(failing) end
    assert {problem.status, problem.refusal.problem} == {502, :gateway_answered}
    assert {problem.refusal.args, problem.refusal.detail} == {%{"status" => "500"}, "Not a session ID: Brave Otter"}
  end

  test "the releases are kept for a while: the gateway is asked once" do
    client = client(%{{"GET", "/internal/versions"} => {200, sample("versions.json")}}, "http://versions.test")
    assert GameServerClient.versions(client) == ["0.6.10", "0.6.8", "0.6.2"]
    assert GameServerClient.versions(client) == ["0.6.10", "0.6.8", "0.6.2"]
    assert_received {:asked, "GET", "/internal/versions", _auth, _type, _body}
    refute_received {:asked, "GET", "/internal/versions", _auth, _type, _body}
  end

  test "one more game server may start below the limit, never at it, and always without one" do
    assert GameServerLimit.room_for_one_more?(0, 1)
    assert GameServerLimit.room_for_one_more?(7, 8)
    refute GameServerLimit.room_for_one_more?(8, 8)
    refute GameServerLimit.room_for_one_more?(9, 8)
    # 0: no limit
    assert GameServerLimit.room_for_one_more?(50, 0)
  end

  test "the limit counts the gateway's running game servers but the session's own, and those about to start" do
    # brave-otter runs (it has a port), quiet-fox doesn't
    client = client(%{{"GET", "/internal/sessions"} => {200, sample("session_servers.json")}})
    assert GameServerLimit.check(client, nil, 0, 2) == :ok
    assert GameServerLimit.check(client, "brave-otter", 1, 2) == :ok
    problem = assert_raise SessionProblemError, fn -> GameServerLimit.check(client, nil, 1, 2) end
    assert {problem.status, problem.refusal} == {409, Refusal.of(:servers_in_use, capacity: 2)}
    # Without a limit the gateway isn't asked
    assert_received {:asked, "GET", "/internal/sessions", _auth, _type, _body}
    assert_received {:asked, "GET", "/internal/sessions", _auth, _type, _body}
    assert_received {:asked, "GET", "/internal/sessions", _auth, _type, _body}
    assert GameServerLimit.check(client, nil, 5, 0) == :ok
    refute_received {:asked, _method, _path, _auth, _type, _body}
  end

  test "someone's standing: at the limit no more, an Administrator without one" do
    assert Standing.reached?(%Standing{name: "Ida", running: 1, limit: 1, unlimited: false})
    refute Standing.reached?(%Standing{name: "Ida", running: 0, limit: 1, unlimited: false})
    refute Standing.reached?(%Standing{name: "Ada", running: 9, limit: 1, unlimited: true})
    assert Standing.left(%Standing{name: "Ida", running: 3, limit: 1, unlimited: false}) == 0
    assert Standing.left(%Standing{name: "Ida", running: 1, limit: 3, unlimited: false}) == 2
    assert Standing.left(%Standing{name: "Ada", running: 1, limit: 3, unlimited: true}) == nil
  end
end
