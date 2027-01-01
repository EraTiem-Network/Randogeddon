defmodule Randogeddon.Tracker.Web.RequestLimits do
  @moduledoc """
  No request brings more than its path may: refused by its `Content-Length` before the body is read (413,
  `REQUEST_TOO_LARGE` with the limit), and one that names no length but sends a body (chunked) as well, so the limit
  can't be gone around. Small by default (256 KB), more where files come in. A plug of the endpoint, after the security
  headers.
  """

  @behaviour Plug

  alias Randogeddon.Tracker.Web.Refusals

  @kib 1024

  @with_body ["POST", "PUT", "PATCH", "DELETE"]

  # A draft's slot, with its YAML
  @draft_slot ~r"\A/api/drafts/[^/]+/slots(/[^/]+)?\z"

  @doc "The largest body a request to `path` may have."
  @spec body_limit(String.t()) :: pos_integer()
  def body_limit(path) do
    case String.trim_trailing(path, "/") do
      # As base64 in JSON: the apworlds (64 MB of files), a tracker pack (a zip of 96 MB)
      "/api/admin/apworlds" -> 96 * @kib * @kib
      "/api/admin/trackerpacks" -> 136 * @kib * @kib
      # A game's icon as base64 (4 MB) in JSON
      "/api/admin/gameicons" -> 6 * @kib * @kib
      # An avatar as base64 (2 MB) in JSON
      "/api/account/avatar" -> 3 * @kib * @kib
      # A new session's YAMLs
      "/api/sessions" -> 8 * @kib * @kib
      "/api/sessions/new/inspect" -> 8 * @kib * @kib
      # A seed generated elsewhere as base64 (64 MB of zip) in JSON
      "/api/sessions/new/seed" -> 96 * @kib * @kib
      other -> other_limit(other =~ @draft_slot)
    end
  end

  defp other_limit(true = _draft_slot), do: @kib * @kib
  defp other_limit(false), do: 256 * @kib

  @doc "`bytes` as the refusal names it: `256 KB`, `8 MB`."
  @spec size(pos_integer()) :: String.t()
  def size(bytes) when bytes >= @kib * @kib, do: "#{div(bytes, @kib * @kib)} MB"
  def size(bytes), do: "#{div(bytes, @kib)} KB"

  @doc """
  Whether a request's body is more than `limit`, by its headers (`content_length`, `transfer_encoding`: `nil` when it
  has none): a length past it, or none while it sends one (chunked, or a length that isn't a number). Only for the
  methods that bring a body.
  """
  @spec too_large?(String.t(), pos_integer(), String.t() | nil, String.t() | nil) :: boolean()
  def too_large?(method, _limit, _content_length, _transfer_encoding) when method not in @with_body, do: false

  def too_large?(_method, limit, content_length, transfer_encoding) do
    case content_length && Integer.parse(String.trim(content_length)) do
      {length, ""} -> length > limit
      _no_number -> content_length != nil or transfer_encoding != nil
    end
  end

  @impl Plug
  @spec init(term()) :: term()
  def init(options), do: options

  @impl Plug
  @spec call(Plug.Conn.t(), term()) :: Plug.Conn.t()
  def call(conn, _options) do
    limit = body_limit(conn.request_path)
    length = header(conn, "content-length")
    encoding = header(conn, "transfer-encoding")

    if too_large?(conn.method, limit, length, encoding),
      do: Refusals.refuse(conn, 413, :request_too_large, max: size(limit)),
      else: conn
  end

  defp header(conn, name) do
    case Plug.Conn.get_req_header(conn, name) do
      [value | _rest] -> value
      [] -> nil
    end
  end
end
