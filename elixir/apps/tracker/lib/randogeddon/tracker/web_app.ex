defmodule Randogeddon.Tracker.WebApp do
  @moduledoc """
  The web app (web/, SvelteKit's static files) from `WEB_DIR` at `/`, as WebApp.kt serves it with Ktor's
  `staticFiles`, `ConditionalHeaders` and `Compression`:

    * a path is a file of the folder (`index.html` for the folder itself or a folder below it); nothing outside it
      (`..` stays inside, as Ktor's `combineSafe`), nothing but `GET`; no fallback to the page for other paths (the
      app's own addresses are `#/…`, which never reach the server): what isn't there answers 404, empty;
    * its `_app/immutable/` files are named after their content and never change: a year in the browser
      (`max-age=31536000, public`); everything else (index.html, the service worker `sw.js`, the manifest, the icons,
      the themes' files) is revalidated (`no-cache`, by its `Last-Modified`: `If-Modified-Since` answers 304,
      `If-Unmodified-Since` 412), so a new build is picked up on the next load;
    * the `.br` and `.gz` files the image build wrote beside them go out as they are, to a browser that takes them
      (Brotli first, then gzip, as Ktor's `preCompressed`), with `Vary: Accept-Encoding`; the others (a local build)
      are gzipped per request by Bandit where the browser takes it;
    * the content type by the file's ending, text with `charset=UTF-8`, the manifest as `application/manifest+json`;
    * the themes' fonts at `/fonts/<file>` too, where the old app had them (Randogeddon Bridge fetches them there):
      a file not in the build's own `fonts/` is looked for in `shared/fonts/` (revalidated as the rest);
    * `/next` and everything below it (the app's address before 0.25.10: bookmarks, the links in Discord's changelog
      posts) lead to `/` (302).

  Without the folder (a tracker run without the app's build) its paths answer 404; the rest is as ever.
  """

  @behaviour Plug

  import Plug.Conn

  # Ktor's preCompressed(BROTLI, GZIP): in this order, whatever the browser's order
  @compressed [{"br", ".br"}, {"gzip", ".gz"}]
  @year "max-age=31536000, public"
  @no_cache "no-cache"
  @days ~w(Mon Tue Wed Thu Fri Sat Sun)
  @months ~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec)

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, :old_next), do: old_next(conn)

  def call(conn, :serve) do
    endpoint = conn.private[:phoenix_endpoint] || Randogeddon.Tracker.Endpoint
    serve(conn, endpoint.config(:web_dir, ""))
  end

  @doc "`/next` and below: to `/` (302)."
  @spec old_next(Plug.Conn.t()) :: Plug.Conn.t()
  def old_next(conn) do
    conn
    |> put_resp_header("location", "/")
    |> send_resp(302, "")
  end

  @doc "The answer for `conn`'s path from the web app's folder `dir` (404 when it isn't one of its files)."
  @spec serve(Plug.Conn.t(), Path.t()) :: Plug.Conn.t()
  def serve(%Plug.Conn{method: "GET"} = conn, dir) when is_binary(dir) and dir != "" do
    case segments(conn.path_info) do
      {:ok, segments} -> serve_path(conn, dir, segments)
      :error -> not_found(conn)
    end
  end

  def serve(conn, _dir), do: not_found(conn)

  # The path's segments decoded and normalized as Ktor's combineSafe does it: `.` dropped, `..` takes the segment
  # before it away (none at the start: it stays inside the folder). A segment that can't be decoded, or holds a NUL,
  # is no file
  defp segments(path_info) do
    case Enum.reduce_while(path_info, {:ok, []}, &add_segment/2) do
      {:ok, kept} -> {:ok, Enum.reverse(kept)}
      :error -> :error
    end
  end

  defp add_segment(segment, {:ok, kept}) do
    case decoded(segment) do
      {:ok, parts} -> {:cont, {:ok, Enum.reduce(parts, kept, &normalized/2)}}
      :error -> {:halt, :error}
    end
  end

  defp decoded(segment) do
    text = URI.decode(segment)
    if String.contains?(text, <<0>>), do: :error, else: {:ok, String.split(text, "/")}
  rescue
    ArgumentError -> :error
  end

  defp normalized(part, kept) when part in ["", "."], do: kept
  defp normalized("..", []), do: []
  defp normalized("..", [_last | kept]), do: kept
  defp normalized(part, kept), do: [part | kept]

  defp serve_path(conn, dir, segments) do
    requested = Path.join([dir | segments])
    cache = if List.starts_with?(segments, ["_app", "immutable"]), do: @year, else: @no_cache

    file = if File.dir?(requested), do: Path.join(requested, "index.html"), else: requested

    case respond_file(conn, file, cache) do
      {:ok, conn} -> conn
      :none -> font_fallback(conn, dir, segments)
    end
  end

  # Not in the build's fonts/ (the default face's): a theme's font in shared/fonts/, revalidated as the rest
  defp font_fallback(conn, dir, ["fonts" | _rest] = segments) do
    case respond_file(conn, Path.join([dir, "shared" | segments]), @no_cache, false) do
      {:ok, conn} -> conn
      :none -> not_found(conn)
    end
  end

  defp font_fallback(conn, _dir, _segments), do: not_found(conn)

  # The file (or its build's compressed form, which Ktor looks for first); :none when there is neither
  defp respond_file(conn, file, cache, compressed? \\ true) do
    encoding = if compressed?, do: compressed(conn, file)

    case encoding do
      {name, path} -> {:ok, send_compressed(conn, file, name, path, cache)}
      nil -> send_plain(conn, file, cache)
    end
  end

  defp compressed(conn, file) do
    accepted = accepted_encodings(conn)

    Enum.find_value(@compressed, fn {name, ending} ->
      path = file <> ending
      if name in accepted and File.regular?(path), do: {name, path}
    end)
  end

  # The codings the browser takes (a q of 0 is one it doesn't)
  defp accepted_encodings(conn) do
    conn
    |> get_req_header("accept-encoding")
    |> Enum.flat_map(&Plug.Conn.Utils.list/1)
    |> Enum.flat_map(fn item ->
      [coding | parameters] = item |> String.split(";") |> Enum.map(&String.trim/1)
      if refused?(parameters), do: [], else: [String.downcase(coding)]
    end)
  end

  defp refused?(parameters) do
    Enum.any?(parameters, fn parameter ->
      case String.split(parameter, "=", parts: 2) do
        ["q", value] -> zero_quality?(value)
        _other -> false
      end
    end)
  end

  defp zero_quality?(value) do
    case Float.parse(value) do
      {quality, ""} -> quality == 0.0
      _other -> false
    end
  end

  defp send_compressed(conn, file, name, path, cache) do
    {:ok, stat} = File.stat(path, time: :posix)
    conn = headers(conn, file, cache, stat.mtime)

    case condition(conn, stat.mtime) do
      :ok ->
        conn
        |> put_resp_header("content-encoding", name)
        |> put_resp_header("vary", "accept-encoding")
        |> send_file(200, path)

      status ->
        send_resp(conn, status, "")
    end
  end

  # Whole, so that Bandit can gzip it for a browser that takes it (it doesn't compress a file it sends as a file)
  defp send_plain(conn, file, cache) do
    with {:ok, %File.Stat{type: :regular, mtime: mtime}} <- File.stat(file, time: :posix),
         {:ok, body} <- File.read(file) do
      conn = headers(conn, file, cache, mtime)

      case condition(conn, mtime) do
        :ok -> {:ok, send_resp(conn, 200, body)}
        status -> {:ok, send_resp(conn, status, "")}
      end
    else
      _none -> :none
    end
  end

  defp headers(conn, file, cache, mtime) do
    conn
    |> put_resp_header("content-type", content_type(file))
    |> put_resp_header("cache-control", cache)
    |> put_resp_header("last-modified", http_date(mtime))
  end

  @doc "The content type of `file` by its ending, text with its charset (as Ktor's); the manifest as JSON's."
  @spec content_type(Path.t()) :: String.t()
  def content_type(file) do
    case Path.extname(file) do
      ".webmanifest" -> "application/manifest+json"
      _other -> with_charset(MIME.from_path(file))
    end
  end

  defp with_charset("text/" <> _subtype = type), do: type <> "; charset=UTF-8"
  defp with_charset(type), do: type

  # ConditionalHeaders with Ktor's LastModifiedVersion: not modified since a time it names (or after it), 304; a
  # precondition of no change since a time before it, 412. A time that can't be read counts as none
  defp condition(conn, mtime) do
    cond do
      Enum.any?(dates(conn, "if-modified-since"), &(mtime <= &1)) -> 304
      Enum.any?(dates(conn, "if-unmodified-since"), &(mtime > &1)) -> 412
      true -> :ok
    end
  end

  defp dates(conn, header), do: conn |> get_req_header(header) |> Enum.flat_map(&parse_http_date/1)

  @doc "`seconds` (since 1970, UTC) as an HTTP date (`Sun, 06 Nov 1994 08:49:37 GMT`)."
  @spec http_date(integer()) :: String.t()
  def http_date(seconds) do
    datetime = DateTime.from_unix!(seconds)
    day = Enum.at(@days, Date.day_of_week(DateTime.to_date(datetime)) - 1)
    month = Enum.at(@months, datetime.month - 1)
    time = datetime |> DateTime.to_time() |> Time.to_string()
    "#{day}, #{pad(datetime.day)} #{month} #{datetime.year} #{time} GMT"
  end

  @doc "An HTTP date (the form browsers send, IMF-fixdate) as seconds since 1970; `[]` for anything else."
  @spec parse_http_date(String.t()) :: [integer()]
  def parse_http_date(text) do
    with [_day, day, month_name, year, time, "GMT"] <- String.split(String.trim(text), [" ", ", "], trim: true),
         month when is_integer(month) <- month_number(month_name),
         {:ok, date} <- Date.from_iso8601("#{year}-#{pad(month)}-#{day}"),
         {:ok, time} <- Time.from_iso8601(time),
         {:ok, datetime} <- DateTime.new(date, time) do
      [DateTime.to_unix(datetime)]
    else
      _unreadable -> []
    end
  end

  defp month_number(name) do
    case Enum.find_index(@months, &(&1 == name)) do
      nil -> nil
      index -> index + 1
    end
  end

  defp pad(number), do: number |> Integer.to_string() |> String.pad_leading(2, "0")

  defp not_found(conn), do: send_resp(conn, 404, "")
end
