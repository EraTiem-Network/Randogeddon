defmodule Randogeddon.Gateway.RunningTest do
  # The gateway's whole start (Randogeddon.Gateway.Running) with a test's settings: an empty Archipelago root, a data
  # directory of its own, any free ports, the run's database (Randogeddon.Core.TestDatabase; without
  # TEST_DATABASE_URL left out). Its internal API and its relay answer; its stop ends everything
  use ExUnit.Case, async: false

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.TestDatabase
  alias Randogeddon.Gateway.Config
  alias Randogeddon.Gateway.Running
  alias Randogeddon.Gateway.WsClient

  @moduletag :database
  @moduletag :linux
  @moduletag :shared_folder
  @moduletag :tmp_dir

  @token "start-test-token"
  @version "0.26.11-test"

  setup_all do
    if TestDatabase.url() == "" do
      :ok
    else
      database = TestDatabase.create()
      on_exit(fn -> TestDatabase.drop(database) end)
      # Not `database`: the module's tag of that name would stand in its place in the context
      %{test_database: database}
    end
  end

  defp settings(dir, database) do
    login = TestDatabase.gateway_config(database)

    env = %{
      "PORT" => "0",
      "INTERNAL_PORT" => "0",
      "INTERNAL_TOKEN" => @token,
      "AP_ROOT" => Path.join(dir, "archipelago"),
      "DATA_DIR" => Path.join(dir, "data"),
      "CUSTOM_WORLDS" => Path.join(dir, "custom_worlds"),
      "DB_URL" => login.url,
      "DB_USER" => login.user,
      "DB_PASSWORD" => login.password
    }

    File.mkdir_p!(env["AP_ROOT"])
    {:ok, config} = Config.from_env(env, 2)
    config
  end

  # A plain HTTP/1.1 call to the internal API: its whole answer as text
  defp http(port, path) do
    {:ok, socket} = :gen_tcp.connect({127, 0, 0, 1}, port, [:binary, active: false])
    request = "GET #{path} HTTP/1.1\r\nhost: localhost\r\nauthorization: Bearer #{@token}\r\nconnection: close\r\n\r\n"
    :ok = :gen_tcp.send(socket, request)
    answer = read_all(socket, "")
    :ok = :gen_tcp.close(socket)
    answer
  end

  defp read_all(socket, read) do
    case :gen_tcp.recv(socket, 0, 5_000) do
      {:ok, data} -> read_all(socket, read <> data)
      {:error, _closed} -> read
    end
  end

  # The close frame a WebSocket ends with
  defp closed(client, [{:close, code, reason} | _rest]), do: {client, code, reason}
  defp closed(client, [_frame | rest]), do: closed(client, rest)

  defp closed(client, []) do
    case WsClient.recv(client, 5_000) do
      {:ok, client, frames} -> closed(client, frames)
      {:error, client, reason, frames} -> if frames == [], do: {client, :error, reason}, else: closed(client, frames)
    end
  end

  test "everything starts: the internal API and the relay answer, and the stop ends it", %{tmp_dir: dir} = context do
    config = settings(dir, context.test_database)
    {:ok, connect} = DatabaseConfig.connect(config.database)
    Repo.put_connect_options(Database.repo_options(connect, 2))
    _ = start_supervised!(Repo)
    :ok = Database.await_ready(10_000)
    _ = start_supervised!({Running, {config, @version}})

    api = Running.port(:internal_api)
    relay = Running.port(:relay)
    assert is_integer(api) and is_integer(relay)
    # Without PopTracker no entry runs
    assert Running.port(:poptracker_entry) == nil

    version = http(api, "/internal/version")
    assert version =~ ~r{^HTTP/1\.1 200 }
    assert String.ends_with?(version, "\r\n\r\n" <> @version)
    sessions = http(api, "/internal/sessions")
    assert sessions =~ ~r{^HTTP/1\.1 200 }
    assert String.ends_with?(sessions, ~s({"sessions":[]}))
    assert http(api, "/internal/sessions/brave-otter/server") =~ ~r{^HTTP/1\.1 404 }

    # A game client of a session that isn't there: let in and closed with why, as Ktor's relay did
    {:ok, client, frames} = WsClient.connect("ws://127.0.0.1:#{relay}/brave-otter")
    {client, code, reason} = closed(client, frames)
    :ok = WsClient.close(client)
    assert {code, reason} == {1013, "Session brave-otter isn't running"}

    # The stop: the game servers' (none here), then the ports and the rest
    assert :ok = stop_supervised(Running)
    assert Process.whereis(Running) == nil
  end
end
