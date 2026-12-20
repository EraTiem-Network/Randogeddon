defmodule Randogeddon.Gateway.InternalApiMinecraftTest do
  # The internal API's Minecraft routes (InternalApi.kt's /minecraft, /minecraft/{slot}/start and /stop,
  # /minecraft/log), a slot's new password (/slots/{slot}/disconnect: its server connected again) and a session's
  # deletion (its servers too), against a stand-in minecraft service
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias Randogeddon.Gateway.InternalApi
  alias Randogeddon.Gateway.Minecraft
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.Test.StandInMinecraftService

  @moduletag :tmp_dir

  defp api(extra) do
    InternalApi.init([token: fn -> "t" end, version: fn -> "0.26.10" end, versions: fn -> [] end] ++ extra)
  end

  defp call(options, method, path) do
    method |> conn(path) |> put_req_header("authorization", "Bearer t") |> InternalApi.call(options)
  end

  defp asked(acc \\ []) do
    receive do
      {:minecraft_service, method, target, _authorization, body} -> asked([{method, target, body} | acc])
    after
      200 -> Enum.reverse(acc)
    end
  end

  test "without Minecraft: no servers, a start refused, a stop not found, no logs" do
    options = api([])
    conn = call(options, :get, "/internal/sessions/brave-otter/minecraft")
    assert {conn.status, JSON.decode!(conn.resp_body)} == {200, %{"servers" => [], "hosting" => false}}
    assert get_resp_header(conn, "content-type") == ["application/json; charset=utf-8"]
    conn = call(options, :post, "/internal/sessions/brave-otter/minecraft/Erin-Dig/start")
    assert {conn.status, JSON.decode!(conn.resp_body)["message"]} == {409, "No Minecraft is hosted here"}
    assert call(options, :post, "/internal/sessions/brave-otter/minecraft/Erin-Dig/stop").status == 404
    conn = call(options, :get, "/internal/sessions/brave-otter/minecraft/log?since=3")
    assert {conn.status, JSON.decode!(conn.resp_body)} == {200, %{"logs" => %{}}}
    # Without the switch's part, no session's slot can be disconnected
    assert call(options, :post, "/internal/sessions/brave-otter/slots/Erin-Dig/disconnect").status == 404
  end

  test "another method is a 405, a bad ID a 400" do
    options = api([])
    conn = call(options, :post, "/internal/sessions/brave-otter/minecraft")
    assert {conn.status, get_resp_header(conn, "allow")} == {405, ["GET"]}
    assert call(options, :post, "/internal/sessions/brave-otter/minecraft/log").status == 405
    assert call(options, :get, "/internal/sessions/brave-otter/minecraft/Erin-Dig/start").status == 405
    assert call(options, :get, "/internal/sessions/brave-otter/minecraft/Erin-Dig/stop").status == 405
    assert call(options, :get, "/internal/sessions/brave-otter/slots/Erin-Dig/disconnect").status == 405
    assert call(options, :get, "/internal/sessions/Brave_Otter/minecraft").status == 400
  end

  @tag :linux
  @tag :shared_folder
  test "a session's servers, their start and stop, their logs, a new password and the deletion", %{tmp_dir: data} do
    dir = Path.join([data, "sessions", "brave-otter"])
    File.mkdir_p!(dir)
    {:ok, {_name, patch}} = :zip.create(~c"patch.zip", [{~c"data.json", "{}"}], [:memory])
    {:ok, {_name, seed}} = :zip.create(~c"seed.zip", [{~c"AP_seed7_P7_Erin Dig.apmcdig", patch}], [:memory])
    File.write!(Path.join(dir, "AP_seed7.zip"), seed)
    running = ~s({"servers":[{"key":"brave-otter-p7","status":"running","since":1766217600000,"relay":39000}]})
    log = ~s({"lines":[{"n":1,"ts":1766217600000,"text":"Done"}],"last":1})

    service =
      start_supervised!(
        {StandInMinecraftService,
         test: self(),
         answer: fn
           "GET", ["servers"], _body -> {200, running}
           "GET", ["servers", "brave-otter-p7", "log"], _body -> {200, log}
           "POST", ["servers", _key, "stop"], _body -> {202, "{}"}
           "POST", ["servers", _key, "command"], _body -> {204, ""}
           "DELETE", ["servers", _key], _body -> {204, ""}
         end}
      )

    minecraft =
      start_supervised!(
        {Minecraft,
         api: StandInMinecraftService.url(service),
         token: "mc-token",
         dirs: SessionDirs.new(data),
         eula: fn -> false end,
         passwords: fn _id -> %{"Erin Dig" => "new-pw"} end,
         idle_minutes: fn -> 30 end,
         rules: fn _id -> %{hosted: ["Erin Dig"], direct: ["Erin Dig"]} end,
         look_every: nil}
      )

    :ok = Minecraft.look(minecraft)

    disconnect = fn
      "brave-otter", "Erin Dig" -> 2
      _id, _slot -> nil
    end

    options = api(minecraft: minecraft, slot_disconnect: disconnect)

    conn = call(options, :get, "/internal/sessions/brave-otter/minecraft")
    view = %{"slot" => "Erin Dig", "status" => "running", "since" => 1_766_217_600_000, "players" => []}
    view = Map.put(view, "direct", true)
    assert JSON.decode!(conn.resp_body) == %{"servers" => [view], "hosting" => false}

    # Running already: nothing to start (the EULA is asked only for a start)
    assert call(options, :post, "/internal/sessions/brave-otter/minecraft/Erin%20Dig/start").status == 204
    conn = call(options, :post, "/internal/sessions/brave-otter/minecraft/Nobody/start")
    assert JSON.decode!(conn.resp_body)["message"] == "Nobody isn't a Minecraft Dig slot of this session"
    assert call(options, :post, "/internal/sessions/brave-otter/minecraft/Erin%20Dig/stop").status == 204
    assert call(options, :post, "/internal/sessions/brave-otter/minecraft/Nobody/stop").status == 404

    conn = call(options, :get, "/internal/sessions/brave-otter/minecraft/log?since=0")
    lines = %{"lines" => [%{"n" => 1, "ts" => 1_766_217_600_000, "text" => "Done"}], "last" => 1}
    assert JSON.decode!(conn.resp_body) == %{"logs" => %{"Erin Dig" => lines}}

    # A new password: the server connects again with it
    assert call(options, :post, "/internal/sessions/brave-otter/slots/Erin%20Dig/disconnect").status == 204
    assert call(options, :post, "/internal/sessions/calm-heron/slots/Erin%20Dig/disconnect").status == 404
    commands = for {"POST", "/servers/brave-otter-p7/command", body} <- asked(), do: JSON.decode!(body)
    assert commands == [%{"line" => ~s(connect 127.0.0.1 39000 "new-pw")}]
    # The deletion: its servers go too (the session itself is the switch's: without it, a 404)
    assert call(options, :delete, "/internal/sessions/brave-otter").status == 404
    assert [{"DELETE", "/servers/brave-otter-p7", ""}] = asked()
  end
end
