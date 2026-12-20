defmodule Randogeddon.Gateway.InternalApiPopTrackerTest do
  # The internal API's route of a slot's PopTracker report (InternalApi.kt's /poptracker/{slot}): its slot number, its
  # 404 for no session or player's slot, its JSON
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias Randogeddon.Gateway.Config
  alias Randogeddon.Gateway.InternalApi
  alias Randogeddon.Gateway.PopTrackers
  alias Randogeddon.Gateway.RoomJson

  @moduletag :tmp_dir

  @room ~s({"seed_name": "111", "slots": [{"slot": 1, "name": "Alice-HK", "game": "Meadow Quest", "type": 1}]})

  defp api(reports) do
    base = [token: fn -> "t" end, version: fn -> "0.26.9" end, versions: fn -> [] end]
    InternalApi.init(if reports, do: [{:poptracker_reports, reports} | base], else: base)
  end

  defp call(options, method, path) do
    method |> conn(path) |> put_req_header("authorization", "Bearer t") |> InternalApi.call(options)
  end

  # A gateway without PopTracker (nothing is started), its session brave-otter with the room `@room`
  defp reports(dir) do
    room = Path.join(dir, "room.json")
    File.write!(room, @room)
    options = [config: %Config.PopTracker{binary: ""}, homes: dir, user: nil, sweep_every: nil]
    trackers = start_supervised!({PopTrackers, options})

    session = fn
      "brave-otter" -> %{room: RoomJson.new(room), running: true}
      _other -> nil
    end

    [session: session, trackers: trackers, packs: self(), copies: Path.join(dir, "packs")]
  end

  test "a slot that isn't a number is a 400 with nothing in it, another method a 405, a bad ID a 400" do
    options = api(nil)
    conn = call(options, :get, "/internal/sessions/brave-otter/poptracker/one")
    assert {conn.status, conn.resp_body} == {400, ""}
    conn = call(options, :post, "/internal/sessions/brave-otter/poptracker/1")
    assert {conn.status, get_resp_header(conn, "allow")} == {405, ["GET"]}
    assert call(options, :get, "/internal/sessions/Brave_Otter/poptracker/1").status == 400
  end

  test "without the reports, or without the session, a 404 that says so", %{tmp_dir: dir} do
    conn = call(api(nil), :get, "/internal/sessions/brave-otter/poptracker/1")
    assert conn.status == 404
    assert JSON.decode!(conn.resp_body)["message"] == "No session brave-otter with a player's slot 1"
    conn = call(api(reports(dir)), :get, "/internal/sessions/quiet-fox/poptracker/1?background=true")
    assert conn.status == 404
    assert JSON.decode!(conn.resp_body)["message"] == "No session quiet-fox with a player's slot 1"
  end

  @tag :shared_folder
  test "a player's slot is answered with its report", %{tmp_dir: dir} do
    options = api(reports(dir))
    conn = call(options, :get, "/internal/sessions/brave-otter/poptracker/1?background=true")
    assert conn.status == 200
    assert get_resp_header(conn, "content-type") == ["application/json; charset=utf-8"]

    assert JSON.decode!(conn.resp_body) == %{
             "status" => "NO_POPTRACKER",
             "sections" => %{},
             "tabs" => [],
             "items" => %{}
           }

    # A group's slot, or one the room doesn't have
    assert call(options, :get, "/internal/sessions/brave-otter/poptracker/2").status == 404
  end
end
