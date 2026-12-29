defmodule Randogeddon.Tracker.EndpointTest do
  # The endpoint as the tracker runs it (Running.endpoint_options/1 from the settings): Bandit on a free port, asked
  # over a plain TCP connection, so what Bandit itself adds shows too (the per-request gzip of a local build). The
  # endpoint's configuration is the application's: not async
  use ExUnit.Case, async: false

  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Endpoint
  alias Randogeddon.Tracker.Running
  alias Randogeddon.Tracker.SecurityHeaders

  @moduletag :tmp_dir

  @script "_app/immutable/entry/start.0123abcd.js"

  defp plain, do: binary_part(String.duplicate("const a = 1;\n", 316), 0, 4096)

  setup %{tmp_dir: root} do
    dir = Path.join(root, "build")
    File.mkdir_p!(Path.join(dir, Path.dirname(@script)))
    File.write!(Path.join(dir, "index.html"), "<!doctype html><html><body><script>start()</script></body></html>")
    File.write!(Path.join(dir, @script), plain())
    File.write!(Path.join(dir, "sw.js"), plain())
    File.write!(Path.join(dir, "sw.js.br"), "brotli of the worker")

    before = Application.get_env(:tracker, Endpoint, [])
    on_exit(fn -> Application.put_env(:tracker, Endpoint, before) end)

    {:ok, config} = Config.from_env(%{"PORT" => "0", "WEB_DIR" => dir, "COOKIE_SECURE" => "false"})
    :ok = Running.configure_endpoint(Running.endpoint_options(config))
    start_supervised!(Endpoint)
    {:ok, {_address, port}} = Bandit.PhoenixAdapter.server_info(Endpoint, :http)
    %{port: port}
  end

  # One request on its own connection (closed after the answer): status, headers (names in lower case), body
  defp request(port, path, headers \\ []) do
    {:ok, socket} = :gen_tcp.connect(~c"127.0.0.1", port, [:binary, active: false])
    extra = Enum.map(headers, fn {name, value} -> "#{name}: #{value}" end)
    lines = ["GET #{path} HTTP/1.1", "host: localhost", "connection: close" | extra]
    :ok = :gen_tcp.send(socket, Enum.join(lines, "\r\n") <> "\r\n\r\n")
    response = received(socket, "")
    :ok = :gen_tcp.close(socket)
    [head, body] = String.split(response, "\r\n\r\n", parts: 2)
    [status_line | header_lines] = String.split(head, "\r\n")
    [_version, status | _reason] = String.split(status_line, " ")

    answer_headers =
      Map.new(header_lines, fn line ->
        [name, value] = String.split(line, ":", parts: 2)
        {String.downcase(name), String.trim(value)}
      end)

    {String.to_integer(status), answer_headers, body}
  end

  defp received(socket, received) do
    case :gen_tcp.recv(socket, 0, 5_000) do
      {:ok, data} -> received(socket, received <> data)
      {:error, :closed} -> received
    end
  end

  test "the health route, with every answer's headers", %{port: port} do
    {status, headers, body} = request(port, "/healthz")
    assert {status, body} == {200, ~s({"ok":true})}
    assert headers["content-type"] == "application/json"
    assert headers["x-content-type-options"] == "nosniff"
    assert headers["content-security-policy"] =~ "default-src 'self'"
    assert headers["permissions-policy"] == SecurityHeaders.permissions_policy()
    # COOKIE_SECURE=false (a local demo): nothing promises HTTPS; the health route is no API answer: no cache rule
    refute Map.has_key?(headers, "strict-transport-security")
    refute Map.has_key?(headers, "cache-control")
  end

  test "the page with its start script allowed by hash", %{port: port} do
    {status, headers, body} = request(port, "/")
    assert {status, body} == {200, "<!doctype html><html><body><script>start()</script></body></html>"}
    hash = "'sha256-#{Base.encode64(:crypto.hash(:sha256, "start()"))}'"
    assert headers["content-security-policy"] == SecurityHeaders.page_policy([hash])
    assert headers["cache-control"] == "no-cache"
  end

  test "a local build's files are gzipped per request for a browser that takes it", %{port: port} do
    {status, headers, body} = request(port, "/" <> @script, [{"accept-encoding", "gzip, deflate, br, zstd"}])
    assert {status, headers["content-encoding"]} == {200, "gzip"}
    assert :zlib.gunzip(body) == plain()
    assert headers["vary"] =~ "accept-encoding"
    assert headers["cache-control"] == "max-age=31536000, public"
    # Not for one that doesn't
    {200, plain_headers, plain_body} = request(port, "/" <> @script)
    assert {plain_headers["content-encoding"], plain_body} == {nil, plain()}
  end

  test "the build's own compressed file goes out as it is", %{port: port} do
    {status, headers, body} = request(port, "/sw.js", [{"accept-encoding", "gzip, br"}])
    assert {status, headers["content-encoding"], body} == {200, "br", "brotli of the worker"}
    assert headers["vary"] == "accept-encoding"
  end

  test "what isn't there, and the old address", %{port: port} do
    {status, headers, body} = request(port, "/nothing-here")
    assert {status, body} == {404, ""}
    assert headers["x-frame-options"] == "DENY"
    {status, headers, _body} = request(port, "/next/index.html")
    assert {status, headers["location"]} == {302, "/"}
    {status, headers, _body} = request(port, "/api/nothing-here")
    assert {status, headers["cache-control"]} == {404, "no-store"}
    assert headers["content-security-policy"] == SecurityHeaders.api_policy()
  end
end
