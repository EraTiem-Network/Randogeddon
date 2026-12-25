defmodule Randogeddon.Tracker.Web.Answers do
  @moduledoc """
  How the routes answer, as Ktor does it for the Kotlin tracker: JSON as `application/json` without a charset
  (kotlinx.serialization's converter, `ApiJson`), `204` and redirects without a body, text as `text/plain;
  charset=UTF-8`, a download named by `Content-Disposition: attachment; filename=…`; and a request's JSON body read
  into its model (`Randogeddon.Tracker.Web.Requests`): one that isn't what the model takes is answered `400` without
  a body, as Ktor's `receive` does it without StatusPages.
  """

  import Plug.Conn

  alias Randogeddon.Core.ApiJson

  # What a header's value can't have outside quotes, and how it is written inside them (as Ktor's
  # HeaderValueWithParameters)
  @separators ["(", ")", "<", ">", "@", ",", ";", ":", "\\", "\"", "/", "[", "]", "?", "=", "{", "}"] ++
                [" ", "\t", "\n", "\r"]
  @escapes %{"\\" => "\\\\", "\"" => "\\\"", "\n" => "\\n", "\r" => "\\r", "\t" => "\\t"}

  @typedoc "How a request's body is read into its model."
  @type decoder :: (map() -> {:ok, term()} | {:error, String.t()})

  @typedoc "How a core model reads its JSON's text (`from_json/1`)."
  @type reader :: (String.t() -> {:ok, struct()} | {:error, String.t()})

  @doc "`value` as JSON, `200` (`json/3`)."
  @spec json(Plug.Conn.t(), term()) :: Plug.Conn.t()
  def json(conn, value), do: json(conn, 200, value)

  @doc "`value` (maps with the API's names, lists, strings, numbers) as JSON, with `status`."
  @spec json(Plug.Conn.t(), pos_integer(), term()) :: Plug.Conn.t()
  def json(conn, status, value), do: raw_json(conn, status, JSON.encode!(value))

  @doc "`text`, JSON already, with `status`."
  @spec raw_json(Plug.Conn.t(), pos_integer(), String.t()) :: Plug.Conn.t()
  def raw_json(conn, status, text) do
    conn |> put_resp_content_type("application/json", nil) |> send_resp(status, text)
  end

  @doc "`204 No Content`."
  @spec no_content(Plug.Conn.t()) :: Plug.Conn.t()
  def no_content(conn), do: send_resp(conn, 204, "")

  @doc "`200` without a body."
  @spec ok(Plug.Conn.t()) :: Plug.Conn.t()
  def ok(conn), do: send_resp(conn, 200, "")

  @doc "`302 Found` to `url`, without a body (Ktor's `respondRedirect`)."
  @spec redirect(Plug.Conn.t(), String.t()) :: Plug.Conn.t()
  def redirect(conn, url), do: conn |> put_resp_header("location", url) |> send_resp(302, "")

  @doc "`text` as `text/plain; charset=UTF-8`."
  @spec text(Plug.Conn.t(), String.t()) :: Plug.Conn.t()
  def text(conn, text), do: conn |> put_resp_content_type("text/plain", "UTF-8") |> send_resp(200, text)

  @doc """
  The answer is a download, saved as `name` (Routings.kt's `attachment`): the name as Ktor writes a header's value, in
  quotes where one of its characters would end it (a space, a bracket, a quote, a line break), those escaped.
  """
  @spec attachment(Plug.Conn.t(), String.t()) :: Plug.Conn.t()
  def attachment(conn, name) do
    put_resp_header(conn, "content-disposition", "attachment; filename=" <> header_value(name))
  end

  defp header_value(name) do
    if name == "" or String.contains?(name, @separators),
      do: "\"" <> String.replace(name, Map.keys(@escapes), &Map.fetch!(@escapes, &1)) <> "\"",
      else: name
  end

  @doc "`400 Bad Request` without a body: the request's body isn't what its route takes."
  @spec bad_request(Plug.Conn.t()) :: Plug.Conn.t()
  def bad_request(conn), do: send_resp(conn, 400, "")

  @doc """
  The request's body as a JSON object, read by `decoder` (`{:ok, request}` or `{:error, why}`), then `answer` with it;
  `400` without a body when it can't be read. The body's size was checked before
  (`Randogeddon.Tracker.Web.RequestLimits`).
  """
  @spec with_body(Plug.Conn.t(), decoder(), (Plug.Conn.t(), term() -> Plug.Conn.t())) :: Plug.Conn.t()
  def with_body(conn, decoder, answer) do
    with {:ok, body, conn} <- read_all(conn, ""),
         {:ok, object} <- ApiJson.decode_object(body),
         {:ok, request} <- decoder.(object) do
      answer.(conn, request)
    else
      _unreadable -> bad_request(conn)
    end
  end

  @doc "As `with_body/3`, for a model the gateway takes too, which reads its JSON's text itself (`from_json/1`)."
  @spec with_model(Plug.Conn.t(), reader(), (Plug.Conn.t(), struct() -> Plug.Conn.t())) :: Plug.Conn.t()
  def with_model(conn, from_json, answer) do
    with {:ok, body, conn} <- read_all(conn, ""),
         {:ok, model} <- from_json.(body) do
      answer.(conn, model)
    else
      _unreadable -> bad_request(conn)
    end
  end

  @doc "The request's whole body (its size was checked before)."
  @spec read_all(Plug.Conn.t(), binary()) :: {:ok, binary(), Plug.Conn.t()} | {:error, term()}
  def read_all(conn, acc) do
    case read_body(conn) do
      {:ok, body, conn} -> {:ok, acc <> body, conn}
      {:more, body, conn} -> read_all(conn, acc <> body)
      {:error, reason} -> {:error, reason}
    end
  end
end
