defmodule Randogeddon.Tracker.Web.OwnHintRoutes do
  @moduledoc """
  A player's own hints, under a session's routes (its members'): theirs (`GET /hints`), what a slot's hint can name
  (`GET /hints/items?slot=`; 400 without one) and a pick (`POST /hints`, 204); `Randogeddon.Tracker.Cheats.OwnHints`.
  A plug per action, as `Randogeddon.Tracker.Health`.
  """

  @behaviour Plug

  alias Randogeddon.Tracker.Cheats.OwnHints
  alias Randogeddon.Tracker.Cheats.Source
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.CheatJson
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Requests
  alias Randogeddon.Tracker.Web.Site

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, action) do
    site = Site.of(conn)
    source = %Source{client: site.game_server, sessions: site.live_sessions, spoilers: site.spoilers}
    user = LoginGuards.logged_in(conn).user
    Refusals.api_call(conn, fn -> answer(action, conn, source, conn.path_params["id"], user) end)
  end

  defp answer(:view, conn, source, id, user),
    do: Answers.json(conn, CheatJson.own_hints(OwnHints.view(source, id, user)))

  defp answer(:items, conn, source, id, user) do
    case Plug.Conn.fetch_query_params(conn).query_params["slot"] do
      slot when is_binary(slot) -> Answers.json(conn, CheatJson.own_items(OwnHints.items(source, id, user, slot)))
      _none -> Answers.bad_request(conn)
    end
  end

  defp answer(:pick, conn, source, id, user) do
    Answers.with_body(conn, &Requests.own_hint/1, fn conn, request ->
      :ok = OwnHints.pick(source, id, user, request)
      Answers.no_content(conn)
    end)
  end
end
