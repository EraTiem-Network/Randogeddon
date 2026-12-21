defmodule Randogeddon.Tracker.Web.RateLimit do
  @moduledoc """
  A rate limit in a route's pipeline (`plug RateLimit, :login`; Ktor's `rateLimit(…)` around routes): takes one request
  of the client's count (`Randogeddon.Tracker.Web.RateLimits`, the site's process). A request past the limit is
  answered 429 without a body and with `Retry-After` (whole seconds); one within it gets `X-RateLimit-Limit`,
  `X-RateLimit-Remaining` and `X-RateLimit-Reset` (when the count starts again, in seconds since 1970), as Ktor
  answers.
  """

  @behaviour Plug

  import Plug.Conn

  alias Randogeddon.Tracker.Web.ClientAddresses
  alias Randogeddon.Tracker.Web.RateLimits
  alias Randogeddon.Tracker.Web.Site

  @impl Plug
  @spec init(RateLimits.name()) :: RateLimits.name()
  def init(name) when is_atom(name), do: name

  @impl Plug
  @spec call(Plug.Conn.t(), RateLimits.name()) :: Plug.Conn.t()
  def call(%Plug.Conn{halted: true} = conn, _name), do: conn

  def call(conn, name) do
    case RateLimits.take(Site.of(conn).rate_limits, name, ClientAddresses.key(conn)) do
      {:ok, limit, remaining, reset} ->
        merge_resp_headers(conn, [
          {"x-ratelimit-limit", Integer.to_string(limit)},
          {"x-ratelimit-remaining", Integer.to_string(remaining)},
          {"x-ratelimit-reset", Integer.to_string(div(reset, 1000))}
        ])

      {:refused, wait} ->
        conn |> put_resp_header("retry-after", Integer.to_string(div(wait, 1000))) |> send_resp(429, "") |> halt()
    end
  end
end
