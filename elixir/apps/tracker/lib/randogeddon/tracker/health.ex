defmodule Randogeddon.Tracker.Health do
  @moduledoc """
  `GET /healthz`: `{"ok":true}`, nothing about the sessions, open for the container's healthcheck (Routings.kt).
  """

  @behaviour Plug

  import Plug.Conn

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, _action) do
    conn
    |> put_resp_content_type("application/json", nil)
    |> send_resp(200, ~s({"ok":true}))
  end
end
