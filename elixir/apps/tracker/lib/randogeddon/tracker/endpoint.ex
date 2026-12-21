defmodule Randogeddon.Tracker.Endpoint do
  @moduledoc """
  The tracker's HTTP endpoint (Application.kt's Netty server, Installs.kt's plugins): Phoenix without LiveView, HTML
  views or assets, on Bandit (config/config.exs), at `PORT`. In Installs.kt's order: every answer carries the
  security headers (`Randogeddon.Tracker.SecurityHeaders`); the site's settings and services go into the request
  (`Randogeddon.Tracker.Web.Site`); a request's body is limited by its path (`Randogeddon.Tracker.Web.RequestLimits`);
  no change comes from another site's page (`Randogeddon.Tracker.Web.CrossSite`, which also names the login cookie);
  the client's address is worked out behind the trusted proxies (`Randogeddon.Tracker.Web.ClientAddresses`); then the
  router (`Randogeddon.Tracker.Router`, with the rate limits and the login guards in its pipelines) answers. Answers
  are gzipped by Bandit where the client takes it (Installs.kt's Compression, gzip only: `Running.endpoint_options/1`);
  the web app's own `.br` and `.gz` files go out as they are (`Randogeddon.Tracker.WebApp`).

  Installs.kt's other plugins come with the steps that need them: the forwarded headers for the request's own
  address (nothing of this step reads it), the streams (the live state).
  """

  use Phoenix.Endpoint, otp_app: :tracker

  plug Randogeddon.Tracker.SecurityHeaders
  plug Randogeddon.Tracker.Web.Site
  plug Randogeddon.Tracker.Web.RequestLimits
  plug Randogeddon.Tracker.Web.CrossSite
  plug Randogeddon.Tracker.Web.ClientAddresses
  plug Randogeddon.Tracker.Router
end
