defmodule Randogeddon.Gateway.InternalApiTest do
  # The internal API's frame: the token as InternalAuthTest.kt checks it, the answers' form, the two routes
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.Config
  alias Randogeddon.Gateway.InternalApi
  alias Randogeddon.Gateway.Starter

  @moduletag :tmp_dir

  setup %{tmp_dir: root} do
    for name <- ["0.6.2", "0.6.10", "0.6.8"] do
      File.mkdir_p!(Path.join(root, name))
      File.write!(Path.join([root, name, "MultiServer.py"]), "")
    end

    %{root: root}
  end

  defp api(token, versions, version \\ "0.26.2") do
    InternalApi.init(token: fn -> token end, version: fn -> version end, versions: versions)
  end

  defp call(options, method, path, authorization \\ nil) do
    conn = conn(method, path)
    conn = if authorization, do: put_req_header(conn, "authorization", authorization), else: conn
    InternalApi.call(conn, options)
  end

  test "a refused token is a 401 with nothing in it, on every path", %{root: root} do
    options = api("s3cret", fn -> Archipelago.versions(root) end)

    for header <- [nil, "Bearer nope", "Bearer s3cre", "Bearer s3cret2", "Basic s3cret", "Bearer  s3cret", ""],
        {method, path} <- [
          {:get, "/internal/version"},
          {:get, "/internal/versions"},
          {:get, "/internal/sessions/brave-otter"},
          {:delete, "/internal/sessions/brave-otter"},
          {:post, "/internal/sessions/brave-otter/server/command"},
          {:get, "/internal"},
          {:get, "/healthz"}
        ] do
      conn = call(options, method, path, header)
      assert {conn.status, conn.resp_body, conn.halted} == {401, "", true}, inspect({header, method, path})
    end
  end

  test "only the right token gets through", %{root: root} do
    options = api("s3cret", fn -> Archipelago.versions(root) end)
    conn = call(options, :get, "/internal/version", "Bearer s3cret")
    assert {conn.status, conn.resp_body} == {200, "0.26.2"}
    assert get_resp_header(conn, "content-type") == ["text/plain; charset=utf-8"]
    # As InternalApi.kt takes it: the header with `Bearer ` removed, so the token alone gets through too
    assert call(options, :get, "/internal/version", "s3cret").status == 200
  end

  test "without a configured token nothing gets through", %{root: root} do
    options = api("", fn -> Archipelago.versions(root) end)

    for header <- ["Bearer ", "", "Bearer s3cret", nil] do
      assert call(options, :get, "/internal/versions", header).status == 401
    end
  end

  test "the releases, newest first", %{root: root} do
    conn = call(api("s3cret", fn -> Archipelago.versions(root) end), :get, "/internal/versions", "Bearer s3cret")
    assert {conn.status, conn.resp_body} == {200, ~s(["0.6.10","0.6.8","0.6.2"])}
    assert get_resp_header(conn, "content-type") == ["application/json; charset=utf-8"]
  end

  test "no releases is an empty list", %{root: root} do
    missing = Path.join(root, "missing")
    conn = call(api("s3cret", fn -> Archipelago.versions(missing) end), :get, "/internal/versions", "Bearer s3cret")
    assert {conn.status, conn.resp_body} == {200, "[]"}
  end

  test "what has no route is its status alone", %{root: root} do
    options = api("s3cret", fn -> Archipelago.versions(root) end)
    missing = call(options, :get, "/internal/nothing-here", "Bearer s3cret")
    assert {missing.status, missing.resp_body} == {404, ""}
    other_method = call(options, :post, "/internal/versions", "Bearer s3cret")
    assert {other_method.status, other_method.resp_body} == {405, ""}
    assert get_resp_header(other_method, "allow") == ["GET"]
  end

  test "a failing route is a 500 with nothing in it" do
    options = api("s3cret", fn -> raise File.Error, reason: :eacces, action: "list directory", path: "/ap" end)

    assert_raise Plug.Conn.WrapperError, fn -> call(options, :get, "/internal/versions", "Bearer s3cret") end
    assert_received {_ref, {500, _headers, ""}}
  end

  test "an error is ApiError JSON" do
    conn = InternalApi.api_error(conn(:get, "/internal/x"), 400, "Not a session ID: Brave Otter")
    assert conn.status == 400
    assert get_resp_header(conn, "content-type") == ["application/json; charset=utf-8"]
    assert JSON.decode!(conn.resp_body) == %{"message" => "Not a session ID: Brave Otter", "args" => %{}}
  end

  test "the token comparison" do
    assert InternalApi.authorized?("Bearer t", "t")
    refute InternalApi.authorized?("Bearer t", "")
    refute InternalApi.authorized?(nil, "t")
    refute InternalApi.authorized?("Bearer ü", "u")
    assert InternalApi.authorized?("Bearer ü", "ü")
  end

  test "the internal API's Bandit holds no secret in its options", %{root: root} do
    env = %{"INTERNAL_TOKEN" => "api-secret", "AP_ROOT" => root, "INTERNAL_PORT" => "9001"}
    {:ok, config} = Config.from_env(env, 2)

    options = Starter.api_options(config, "0.26.2")
    assert options[:port] == 9001
    refute inspect(options, limit: :infinity) =~ "api-secret"
    {InternalApi, plug} = options[:plug]
    assert plug[:token].() == "api-secret"
    assert plug[:versions].() == ["0.6.10", "0.6.8", "0.6.2"]
  end
end
