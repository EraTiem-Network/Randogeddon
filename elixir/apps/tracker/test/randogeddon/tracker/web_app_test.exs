defmodule Randogeddon.Tracker.WebAppTest do
  # The web app's files as WebAppTest.kt checks them, each request through the security headers and the routes as the
  # endpoint has them (Plug.Test: what Bandit adds itself, the per-request gzip, is EndpointTest's)
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias Randogeddon.Tracker.Health
  alias Randogeddon.Tracker.InlineScripts
  alias Randogeddon.Tracker.SecurityHeaders
  alias Randogeddon.Tracker.WebApp

  @moduletag :tmp_dir

  # SvelteKit's start script, inline, and the hash a browser takes of it (openssl dgst -sha256 -binary | base64)
  @start ~s{console.log("start")}
  @start_hash "'sha256-aIvTeQdIJvkhQz8YKrSizr4Jr9rVjpjACSf2kbEYS60='"
  @lf_hash "'sha256-fhj3NzEbLcOy8mndeDlrA1HxT7Zu+oefdoyyMYGIPHg='"
  @head ~s(<!doctype html><html><head><script src="./theme-head.js"></script></head>)
  @body ~s(<body><div id="app"></div><script>#{@start}</script></body></html>)
  @index @head <> @body
  @script "_app/immutable/entry/start.0123abcd.js"
  # Stand-ins: what the build's brotli would write is just bytes to the server
  @brotli "brotli of the script"

  defp plain, do: binary_part(String.duplicate("const a = 1;\n", 316), 0, 4096)

  # A build as web/build has it; `compressed`: with the .br and .gz files the image build writes
  defp built(root, compressed \\ true) do
    dir = Path.join(root, "build")
    write(dir, "index.html", @index)
    write(dir, "theme-head.js", "// the theme before the first paint")
    write(dir, "sw.js", "// the service worker")
    write(dir, "manifest.webmanifest", ~s({"name":"Randogeddon","start_url":"./","scope":"./"}))
    write(dir, @script, plain())
    write(dir, "_app/version.json", ~s({"version":"1"}))
    # The default face in fonts/, the themes' in shared/fonts/ (copied from shared-js)
    write(dir, "fonts/roboto-regular.ttf", "roboto")
    write(dir, "shared/fonts/nes-regular.ttf", "press start")
    write(dir, "shared/fonts/licences/Press Start 2P.txt", "SIL Open Font License")

    if compressed do
      write(dir, "index.html.br", "brotli of the page")
      write(dir, @script <> ".br", @brotli)
      write(dir, @script <> ".gz", :zlib.gzip(plain()))
    end

    dir
  end

  defp write(dir, name, content) do
    path = Path.join(dir, name)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, content)
  end

  # As in the endpoint: the security headers on every answer, then the routes (the health route, /next, the web app)
  defp get(dir, path, headers \\ []) do
    conn = Enum.reduce(headers, conn(:get, path), fn {name, value}, conn -> put_req_header(conn, name, value) end)
    conn = SecurityHeaders.put(conn, true, fn -> InlineScripts.policy(Path.join(dir, "index.html")) end)

    case conn.path_info do
      ["healthz"] -> Health.call(conn, :show)
      ["next" | _rest] -> WebApp.old_next(conn)
      _other -> WebApp.serve(conn, dir)
    end
  end

  defp header(conn, name) do
    case get_resp_header(conn, name) do
      [value] -> value
      [] -> nil
    end
  end

  @identity [{"accept-encoding", "identity"}]

  test "the page is served at the root, revalidated, with its start script allowed by hash", %{tmp_dir: root} do
    dir = built(root)
    page = get(dir, "/", @identity)
    assert {page.status, page.resp_body} == {200, @index}
    assert header(page, "cache-control") == "no-cache"
    assert header(page, "content-type") == "text/html; charset=UTF-8"
    assert header(page, "content-security-policy") == SecurityHeaders.page_policy([@start_hash])
    # index.html by its name too
    assert get(dir, "/index.html", @identity).resp_body == @index
    # The API's answers without the page's hashes
    assert header(get(dir, "/api/me"), "content-security-policy") == SecurityHeaders.page_policy([])
  end

  test "next and everything below it lead to the root", %{tmp_dir: root} do
    dir = built(root)

    for path <- ["/next", "/next/", "/next/index.html", "/next/#{@script}", "/next/manifest.webmanifest"] do
      response = get(dir, path)
      assert {response.status, header(response, "location")} == {302, "/"}, path
    end

    # A path that only begins alike is no old address
    assert get(dir, "/nextdoor").status == 404
  end

  test "its immutable files are kept a year, the rest is revalidated, the service worker too", %{tmp_dir: root} do
    dir = built(root)
    immutable = get(dir, "/" <> @script)
    assert {immutable.status, header(immutable, "cache-control")} == {200, "max-age=31536000, public"}

    for path <- ["/_app/version.json", "/theme-head.js", "/sw.js", "/manifest.webmanifest"] do
      response = get(dir, path)
      assert {response.status, header(response, "cache-control")} == {200, "no-cache"}, path
    end

    assert header(get(dir, "/manifest.webmanifest"), "content-type") == "application/manifest+json"
    assert header(get(dir, "/sw.js"), "content-type") =~ "javascript"
    assert header(get(dir, "/_app/version.json"), "content-type") == "application/json"
  end

  test "a browser that takes Brotli gets the build's br file as it is", %{tmp_dir: root} do
    response = get(built(root), "/" <> @script, [{"accept-encoding", "gzip, deflate, br"}])
    assert {response.status, header(response, "content-encoding"), response.resp_body} == {200, "br", @brotli}
    # Its type is the script's, and a cache between keeps the encodings apart
    assert header(response, "content-type") =~ "javascript"
    assert header(response, "vary") == "accept-encoding"
    # The page has one too
    assert get(built(root), "/", [{"accept-encoding", "br"}]).resp_body == "brotli of the page"
  end

  test "one that takes only gzip gets the build's gz file, not one compressed again", %{tmp_dir: root} do
    response = get(built(root), "/" <> @script, [{"accept-encoding", "gzip"}])
    assert header(response, "content-encoding") == "gzip"
    assert :zlib.gunzip(response.resp_body) == plain()
    # Refused by its quality, Brotli isn't taken
    refused = get(built(root), "/" <> @script, [{"accept-encoding", "br;q=0, gzip"}])
    assert header(refused, "content-encoding") == "gzip"
  end

  test "one that takes neither gets the plain file", %{tmp_dir: root} do
    response = get(built(root), "/" <> @script, @identity)
    assert {header(response, "content-encoding"), response.resp_body} == {nil, plain()}
  end

  test "a local build without compressed files is sent whole, for Bandit to gzip", %{tmp_dir: root} do
    response = get(built(root, false), "/" <> @script, [{"accept-encoding", "gzip, br"}])
    assert {response.status, header(response, "content-encoding"), response.resp_body} == {200, nil, plain()}
  end

  test "the themes' fonts are at fonts as the old app had them, for Randogeddon Bridge", %{tmp_dir: root} do
    dir = built(root)
    theme = get(dir, "/fonts/nes-regular.ttf", @identity)
    assert {theme.status, theme.resp_body, header(theme, "cache-control")} == {200, "press start", "no-cache"}
    licence = get(dir, "/fonts/licences/Press%20Start%202P.txt", @identity)
    assert licence.resp_body == "SIL Open Font License"
    # Where the app itself has them, and the default face, which is in the build's own fonts/
    assert get(dir, "/shared/fonts/nes-regular.ttf").status == 200
    assert get(dir, "/fonts/roboto-regular.ttf", @identity).resp_body == "roboto"
    # Nothing else of shared/ by that way, and no font that isn't there
    assert get(dir, "/fonts/none-regular.ttf").status == 404
    assert get(dir, "/nes-regular.ttf").status == 404
  end

  test "without the app's build the tracker runs as before", %{tmp_dir: root} do
    dir = Path.join(root, "missing")
    assert get(dir, "/healthz").status == 200
    page = get(dir, "/")
    assert {page.status, page.resp_body} == {404, ""}
    assert header(page, "content-security-policy") == SecurityHeaders.page_policy([])
    assert get(dir, "/fonts/nes-regular.ttf").status == 404
    assert get(dir, "/next/").status == 302
  end

  test "nothing outside the folder, no folder without its index, nothing but GET", %{tmp_dir: root} do
    dir = built(root)
    File.write!(Path.join(root, "secret.txt"), "not the app's")
    # `..` stays inside the folder (as Ktor's combineSafe): there is no such file in it
    assert get(dir, "/../secret.txt").status == 404
    assert get(dir, "/%2e%2e/secret.txt").status == 404
    assert get(dir, "/fonts/..%2F..%2Fsecret.txt").status == 404
    # Inside, it is the file it names
    assert get(dir, "/fonts/../index.html", @identity).resp_body == @index
    assert get(dir, "/_app").status == 404
    assert get(dir, "/index.html%00.js").status == 404
    assert WebApp.serve(conn(:post, "/index.html"), dir).status == 404
    assert WebApp.serve(conn(:head, "/index.html"), dir).status == 404
  end

  test "a file not changed since the browser's copy is answered 304", %{tmp_dir: root} do
    dir = built(root)
    page = get(dir, "/", @identity)
    modified = header(page, "last-modified")
    assert [_seconds] = WebApp.parse_http_date(modified)
    again = get(dir, "/", [{"if-modified-since", modified} | @identity])
    assert {again.status, again.resp_body, header(again, "cache-control")} == {304, "", "no-cache"}
    # One changed since: the file
    [seconds] = WebApp.parse_http_date(modified)
    older = get(dir, "/", [{"if-modified-since", WebApp.http_date(seconds - 60)} | @identity])
    assert {older.status, older.resp_body} == {200, @index}
    # A precondition of no change since before it: 412; a time that can't be read counts as none
    assert get(dir, "/", [{"if-unmodified-since", WebApp.http_date(seconds - 60)}]).status == 412
    assert get(dir, "/", [{"if-modified-since", "yesterday"} | @identity]).status == 200
  end

  test "HTTP dates" do
    assert WebApp.http_date(784_111_777) == "Sun, 06 Nov 1994 08:49:37 GMT"
    assert WebApp.parse_http_date("Sun, 06 Nov 1994 08:49:37 GMT") == [784_111_777]
    assert WebApp.parse_http_date("Sunday, 06-Nov-94 08:49:37 GMT") == []
    assert WebApp.parse_http_date("") == []
  end

  test "the inline scripts' hashes, without the ones that name a file" do
    assert InlineScripts.hashes(@index) == [@start_hash]
    # Line ends as the browser's parser leaves them (LF), each script once, an empty one none
    assert InlineScripts.hashes("<script>a\nb</script>") == [@lf_hash]
    crlf = ~s{<SCRIPT type="module">a\r\nb</script><script>a\rb</script><script> </script>}
    assert InlineScripts.hashes(crlf) == [@lf_hash]
    assert InlineScripts.hashes(~s{<script type="module" src="/_app/start.js"></script>}) == []
  end

  test "a new build under a running tracker is read again", %{tmp_dir: root} do
    index = Path.join(built(root), "index.html")
    assert InlineScripts.policy(index) =~ @start_hash
    File.write!(index, "<html><script>a\nb</script></html>")
    # Another time than the first file's, as a later build's would be
    File.touch!(index, System.os_time(:second) + 10)
    policy = InlineScripts.policy(index)
    refute policy =~ @start_hash
    assert policy =~ @lf_hash
    File.rm!(index)
    assert InlineScripts.policy(index) == SecurityHeaders.page_policy([])
  end
end
