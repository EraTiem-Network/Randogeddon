defmodule Randogeddon.Gateway.InternalApiGenerationTest do
  # The internal API's routes of the generation and the uploaded seeds, with the generator and the uploaded seeds'
  # keeper running shell scripts in place of Generate.py and seed_info.py (InternalApi.kt's /generate, /seed, /seeds)
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.Generator
  alias Randogeddon.Gateway.InternalApi
  alias Randogeddon.Gateway.UploadedSeeds

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :shared_folder

  setup %{tmp_dir: tmp} do
    root = Path.join(tmp, "archipelago")
    home = Path.join(root, "0.6.8")
    File.mkdir_p!(home)
    File.write!(Path.join(home, "MultiServer.py"), "")
    File.write!(Path.join(home, "Generate.py"), "echo \"Creating MultiWorld.\"\ntouch \"$4/AP_77.zip\"\n")

    answer = ~s({"seed_name":"123","version":"0.6.8","slots":[{"slot":1,"name":"Alice","game":"APQuest"}]})
    File.write!(Path.join(home, "seed_info.py"), "echo '#{answer}' > \"$2\"\n")
    data = Path.join(tmp, "data")
    temp = Path.join(tmp, "temp")
    common = [ap_root: root, data_dir: data, python: "sh", user: nil, temp_parent: temp]
    generator = start_supervised!({Generator, common ++ [at_once: 1, look_every: 600_000]})
    seeds = start_supervised!({UploadedSeeds, common})
    test = self()

    options =
      InternalApi.init(
        token: fn -> "s3cret" end,
        version: fn -> "0.26.6" end,
        versions: fn -> Archipelago.versions(root) end,
        generator: generator,
        seeds: seeds,
        session_added: fn id -> send(test, {:added, id}) end
      )

    %{options: options, data: data, home: home}
  end

  defp call(options, method, path, body \\ nil) do
    method
    |> conn(path, body)
    |> put_req_header("authorization", "Bearer s3cret")
    |> put_req_header("content-type", "application/json")
    |> InternalApi.call(options)
  end

  defp json(conn), do: JSON.decode!(conn.resp_body)

  @request ~s({"yamls":[{"fileName":"a.yaml","content":"name: A"}],"apVersion":"0.6.8"})

  test "a generation answers with its seed, and its session is told", %{options: options, data: data} do
    conn = call(options, :post, "/internal/sessions/brave-otter/generate", @request)
    assert conn.status == 200
    assert %{"seedName" => "77", "seedFile" => "AP_77.zip", "log" => _} = json(conn)
    assert File.regular?(Path.join(data, "sessions/brave-otter/AP_77.zip"))
    assert_received {:added, "brave-otter"}

    again = call(options, :post, "/internal/sessions/brave-otter/generate", @request)
    assert {again.status, json(again)["message"]} == {409, "Session brave-otter has a seed already"}

    log = call(options, :get, "/internal/sessions/brave-otter/generate/log?since=0&max=2")
    assert %{"lines" => [%{"n" => 1, "text" => "$ cd " <> _}, %{"n" => 2}], "last" => 2} = json(log)
    text = call(options, :get, "/internal/sessions/brave-otter/generate/log.txt")
    assert {text.status, get_resp_header(text, "content-type")} == {200, ["text/plain; charset=utf-8"]}
    assert text.resp_body =~ "Creating MultiWorld."
    assert call(options, :get, "/internal/sessions/quiet-fox/generate/log").status == 404
    assert call(options, :get, "/internal/sessions/quiet-fox/generate/log.txt").status == 404
    assert call(options, :get, "/internal/sessions/brave-otter/progress").status == 204
    assert call(options, :delete, "/internal/sessions/brave-otter/generate").status == 404
    assert call(options, :get, "/internal/sessions/brave-otter/spoiler-run/log").status == 404
    assert call(options, :post, "/internal/sessions/brave-otter/spoiler-run/retry").status == 409
  end

  test "a release the gateway doesn't have is answered as the generation would", %{options: options} do
    body = String.replace(@request, "0.6.8", "1.0.0")
    conn = call(options, :post, "/internal/sessions/brave-otter/generate", body)
    assert conn.status == 200
    assert json(conn)["log"] == ["Archipelago 1.0.0 is not installed in this gateway (it has 0.6.8)"]
    refute_received {:added, _}
  end

  test "a request that doesn't read, or a session ID that isn't one, is a 400", %{options: options} do
    bad_id = call(options, :post, "/internal/sessions/Brave%20Otter/generate", @request)
    assert bad_id.status == 400
    assert json(bad_id)["message"] =~ "Not a session ID: Brave"
    bad_body = call(options, :post, "/internal/sessions/brave-otter/generate", ~s({"yamls":[]}))
    assert bad_body.status == 400
    assert json(bad_body)["message"] =~ "The request doesn't read: "
    assert call(options, :get, "/internal/sessions/Brave%20Otter/progress").status == 400
    wrong = call(options, :get, "/internal/sessions/brave-otter/generate")
    assert {wrong.status, get_resp_header(wrong, "allow")} == {405, ["POST, DELETE"]}
  end

  test "a generation that runs tells how far it is, and can be cancelled", %{options: options, home: home} do
    File.write!(Path.join(home, "Generate.py"), "echo \"Creating MultiWorld.\"\nsleep 30\n")
    run = Task.async(fn -> call(options, :post, "/internal/sessions/brave-otter/generate", @request) end)
    await(fn -> call(options, :get, "/internal/sessions/brave-otter/progress").status == 200 end)
    progress = call(options, :get, "/internal/sessions/brave-otter/progress")
    assert %{"stage" => stage, "percent" => _} = json(progress)
    assert stage in ["WAITING", "STARTING", "CREATING"]
    assert call(options, :delete, "/internal/sessions/brave-otter/generate").status == 204
    conn = Task.await(run, 10_000)
    assert {conn.status, json(conn)["cancelled"]} == {200, true}
    refute_received {:added, _}
  end

  test "an uploaded seed waits under its token and becomes a session's", %{options: options, data: data} do
    upload = ~s({"fileName":"AP_123.zip","base64":"#{Base.encode64(seed_zip())}"})
    conn = call(options, :post, "/internal/seeds", upload)
    assert conn.status == 200
    assert %{"token" => token, "seedName" => "123", "release" => "0.6.8"} = json(conn)
    assert [%{"name" => "Alice", "game" => "APQuest"}] = json(conn)["slots"]

    missing = call(options, :post, "/internal/sessions/brave-otter/seed", ~s({"token":"nope"}))
    assert {missing.status, json(missing)["message"]} == {404, "No such uploaded seed (any more)"}
    installed = call(options, :post, "/internal/sessions/brave-otter/seed", ~s({"token":"#{token}"}))
    assert {installed.status, json(installed)["seedName"]} == {200, "123"}
    assert File.regular?(Path.join(data, "sessions/brave-otter/AP_123.zip"))
    assert_received {:added, "brave-otter"}

    refused = call(options, :post, "/internal/seeds", ~s({"fileName":"AP_1.zip","base64":"bm90IGEgemlw"}))
    assert refused.status == 400
    assert json(refused)["message"] == "it isn't a zip file (the AP_….zip from Archipelago's output folder is)"

    second = json(call(options, :post, "/internal/seeds", upload))["token"]
    assert call(options, :delete, "/internal/seeds/#{second}").status == 204
    assert call(options, :delete, "/internal/seeds/#{second}").status == 404
  end

  # A seed zip with only its multidata, stored (sizes in its header)
  defp seed_zip do
    name = "AP_123.archipelago"
    content = "multidata"
    crc = :erlang.crc32(content)
    size = byte_size(content)
    sizes = <<crc::little-32, size::little-32, size::little-32, byte_size(name)::little-16, 0::16>>
    local = [<<"PK", 3, 4, 20::little-16, 0::16, 0::16, 0::32>>, sizes, name, content]
    tail = <<0::16, 0::16, 0::16, 0::32, 0::32>>
    central = [<<"PK", 1, 2, 20::little-16, 20::little-16, 0::16, 0::16, 0::32>>, sizes, tail, name]
    at = IO.iodata_length(local)
    length = IO.iodata_length(central)
    closing = <<"PK", 5, 6, 0::32, 1::little-16, 1::little-16, length::little-32, at::little-32, 0::16>>
    IO.iodata_to_binary([local, central, closing])
  end

  defp await(what, tries \\ 400) do
    cond do
      what.() -> :ok
      tries == 0 -> flunk("waited in vain")
      true -> wait_more(what, tries)
    end
  end

  defp wait_more(what, tries) do
    Process.sleep(50)
    await(what, tries - 1)
  end
end
