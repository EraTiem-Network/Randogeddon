defmodule Randogeddon.Gateway.InternalApi do
  @moduledoc """
  The tracker's control of the gateway on `INTERNAL_PORT` (InternalApi.kt): every call carries
  `Authorization: Bearer <INTERNAL_TOKEN>`; with no token configured, nothing gets through. Never published or routed
  by Traefik: only the tracker reaches it, inside the compose network.

  A refused token is a 401 with nothing in it, before any route is looked at (InternalAuthTest.kt): on every path of
  this port, also one that has no route (Ktor answered that one with 404 before checking the token). As InternalApi.kt
  takes the header (`removePrefix("Bearer ")`), a header that is the token alone gets through as well. The token is
  compared in constant time.

  A refusal with its reason is `ApiError` JSON (`api_error/3`); what has no route, or another method, is its status
  alone; a failing route a 500 with nothing in it, its cause in the log (as Ktor without StatusPages).

  Options (the router's `init/1`): `:token` and `:version` (each a function giving it: a function's value isn't in a
  crash report), `:versions` (a function listing the Archipelago releases, newest first).
  """

  # The options `init/1` got, for the plugs: in `conn.assigns.internal_api` (Plug.Builder's `copy_opts_to_assign`)
  use Plug.Router, copy_opts_to_assign: :internal_api
  use Plug.ErrorHandler

  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Core.Models.Versions

  plug :authorize
  plug :match
  plug :dispatch

  # This gateway's own version (the panel shows it), as text
  get "/internal/version" do
    conn |> put_resp_content_type("text/plain") |> send_resp(200, conn.private.internal_api[:version].())
  end

  # The Archipelago releases, newest first
  get "/internal/versions" do
    send_json(conn, 200, Versions.to_json(conn.private.internal_api[:versions].()))
  end

  # The later steps' routes go here, each under /internal as in InternalApi.kt: /archipelago, /apworlds,
  # /trackerpacks, /gameicons, /seeds, /sessions/...

  match "/internal/version", do: method_not_allowed(conn, "GET")
  match "/internal/versions", do: method_not_allowed(conn, "GET")
  match _, do: send_resp(conn, 404, "")

  @doc "Whether `header` (a call's `Authorization`) carries `token`: never without a configured token."
  @spec authorized?(String.t() | nil, String.t()) :: boolean()
  def authorized?(nil, _token), do: false
  def authorized?(_header, ""), do: false

  def authorized?(header, token) when is_binary(header) and is_binary(token) do
    Plug.Crypto.secure_compare(String.replace_prefix(header, "Bearer ", ""), token)
  end

  @doc "A refusal with its reason, as the Kotlin gateway sends one: `ApiError(message)` with the status."
  @spec api_error(Plug.Conn.t(), Plug.Conn.status(), String.t()) :: Plug.Conn.t()
  def api_error(conn, status, message), do: send_json(conn, status, ApiError.to_json(%ApiError{message: message}))

  @impl Plug.ErrorHandler
  @spec handle_errors(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def handle_errors(conn, _error), do: send_resp(conn, conn.status, "")

  defp authorize(conn, _options) do
    options = conn.assigns.internal_api
    conn = put_private(conn, :internal_api, options)
    header = conn |> get_req_header("authorization") |> List.first()

    if authorized?(header, options[:token].()) do
      conn
    else
      conn |> send_resp(401, "") |> halt()
    end
  end

  defp method_not_allowed(conn, allowed), do: conn |> put_resp_header("allow", allowed) |> send_resp(405, "")

  # JSON as `ApiJson` writes it, as Ktor sends it (UTF-8)
  defp send_json(conn, status, json), do: conn |> put_resp_content_type("application/json") |> send_resp(status, json)
end
