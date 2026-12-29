defmodule Randogeddon.Gateway.InternalApiApworldsTest do
  # The internal API's routes of the APWorld library (/archipelago, /apworlds), the library
  # running a shell script in place of list_games.py
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias Randogeddon.Gateway.Apworlds
  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.InternalApi
  alias Randogeddon.Gateway.Test.ApworldFiles

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :shared_folder

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "archipelago")
    data = Path.join(tmp, "data")

    for version <- ["0.6.8", "0.6.7"] do
      home = Path.join(root, version)
      File.mkdir_p!(home)
      File.write!(Path.join(home, "MultiServer.py"), "")

      File.write!(Path.join(home, "list_games.py"), ~S"""
      games='{"game":"Hollow Knight","module":"worlds.hk"}'
      for f in custom_worlds/*.apworld; do
        [ -e "$f" ] || continue; n=$(basename "$f")
        games="$games,{\"game\":\"${n%.apworld}\",\"apworld\":\"$n\"}"
      done
      echo "{\"games\":[$games]}" > "$1"
      """)
    end

    library =
      start_supervised!(
        {Apworlds,
         ap_root: root,
         library: Path.join(data, "apworlds"),
         python: "sh",
         user: nil,
         temp_parent: Path.join(tmp, "temp")}
      )

    options =
      InternalApi.init(
        token: fn -> "s3cret" end,
        version: fn -> "0.26.7" end,
        versions: fn -> Archipelago.versions(root) end,
        apworlds: library
      )

    %{options: options}
  end

  defp call(options, method, path, body \\ nil) do
    method
    |> conn(path, body)
    |> put_req_header("authorization", "Bearer s3cret")
    |> put_req_header("content-type", "application/json")
    |> InternalApi.call(options)
  end

  defp json(conn), do: JSON.decode!(conn.resp_body)

  defp upload_body(release, name, bytes) do
    JSON.encode!(%{"release" => release, "files" => [%{"fileName" => name, "base64" => Base.encode64(bytes)}]})
  end

  test "the releases with their games, an upload, a try and a removal", %{options: options} do
    celeste = ApworldFiles.zip([{"celeste/__init__.py", "x"}])
    conn = call(options, :post, "/internal/apworlds", upload_body("0.6.7", "celeste.apworld", celeste))
    assert {conn.status, json(conn)} == {200, %{"results" => [%{"file" => "celeste.apworld", "games" => ["celeste"]}]}}

    info = json(call(options, :get, "/internal/archipelago"))
    assert Enum.map(info["releases"], & &1["version"]) == ["0.6.8", "0.6.7"]
    assert %{"game" => "Hollow Knight", "source" => "bundled", "module" => "worlds.hk"} in hd(info["releases"])["games"]
    assert [%{"file" => "celeste.apworld", "release" => "0.6.7", "source" => "uploaded"}] = info["apworlds"]

    request = ~s({"release":"0.6.8","from":"0.6.7","file":"celeste.apworld"})
    tried = call(options, :post, "/internal/apworlds/try", request)
    assert {tried.status, json(tried)} == {200, %{"file" => "celeste.apworld", "games" => ["celeste"]}}

    removal = ~s({"release":"0.6.8","files":["celeste.apworld"]})
    assert call(options, :post, "/internal/apworlds/remove", removal).status == 204
    again = call(options, :post, "/internal/apworlds/remove", removal)
    assert {again.status, json(again)["message"]} == {400, "celeste.apworld is not in the library of Archipelago 0.6.8"}
  end

  test "a change that can't be made is a 400 with why, a request that doesn't read one too", %{options: options} do
    refused = call(options, :post, "/internal/apworlds", upload_body("0.6.9", "x.apworld", "x"))
    assert {refused.status, json(refused)["message"]} == {400, "Archipelago 0.6.9 is not installed in this gateway"}
    request = ~s({"release":"0.6.8","from":"0.6.7","file":"nope.apworld"})
    nope = call(options, :post, "/internal/apworlds/try", request)
    assert {nope.status, json(nope)["message"]} == {400, "nope.apworld is not in the library of Archipelago 0.6.7"}
    unread = call(options, :post, "/internal/apworlds", ~s({"release":"0.6.8"}))
    assert {unread.status, json(unread)["message"]} == {400, "The request doesn't read: files: missing"}

    wrong = call(options, :get, "/internal/apworlds")
    assert {wrong.status, get_resp_header(wrong, "allow")} == {405, ["POST"]}

    assert call(options, :post, "/internal/archipelago").status == 405
  end
end
