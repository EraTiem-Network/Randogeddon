defmodule Randogeddon.Tracker.Router do
  @moduledoc """
  The tracker's routes (Routings.kt): so far the health route, open for the container's healthcheck, and the web app
  at `/` (with `/next`, its address before 0.25.10, leading there): every path no other route answers. The API's
  routes (`/api/...`) and the bridge's come with the later steps, before the web app.
  """

  use Phoenix.Router, helpers: false

  alias Randogeddon.Tracker.Health
  alias Randogeddon.Tracker.WebApp

  get "/healthz", Health, :show

  get "/next", WebApp, :old_next
  get "/next/*rest", WebApp, :old_next
  match :*, "/", WebApp, :serve
  match :*, "/*path", WebApp, :serve
end
