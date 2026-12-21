defmodule Randogeddon.Tracker.Endpoint do
  @moduledoc """
  The tracker's HTTP endpoint (Application.kt's Netty server, Installs.kt's plugins): Phoenix without LiveView, HTML
  views or assets, on Bandit (config/config.exs), at `PORT`. Every answer carries the security headers
  (`Randogeddon.Tracker.SecurityHeaders`), then the router (`Randogeddon.Tracker.Router`) answers. Answers are
  gzipped by Bandit where the client takes it (Installs.kt's Compression, gzip only: `Running.endpoint_options/1`);
  the web app's own `.br` and `.gz` files go out as they are (`Randogeddon.Tracker.WebApp`).

  Installs.kt's other plugins come with the steps that need them: the request bodies' limits, the cross-site guard,
  the forwarded headers and the clients' addresses, the rate limits (accounts and login), the streams (the live
  state).
  """

  use Phoenix.Endpoint, otp_app: :tracker

  plug Randogeddon.Tracker.SecurityHeaders
  plug Randogeddon.Tracker.Router
end
