defmodule Randogeddon.Tracker.Web.SpoilerRoutes do
  @moduledoc """
  A session's spoiler log (under `/api/sessions/{id}`, for its members: `LoginGuards`' `:session_member`; never by its
  share link): its playthrough at once with the steps already checked (`/spoiler`), its settings, placements and paths
  filtered and paged here (`/spoiler/settings`, `/spoiler/placements`, `/spoiler/paths`), and the log itself by pages
  and searched here (`/spoiler/log`, `/spoiler/search`): a big seed's is too long for a browser.

  A full spoiler: before a session is finished only Administrators, its Session-Managers and its support see any of it;
  everyone else is refused before the log is looked at (403, `SPOILER_LATER`, whether there is one or not). A session
  without a log: 404, `NO_SPOILER`.
  """

  @behaviour Plug

  alias Randogeddon.Core.Parsing
  alias Randogeddon.Tracker.Accounts.Text
  alias Randogeddon.Tracker.Cheats.Hints
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Spoiler.Log
  alias Randogeddon.Tracker.Spoiler.Logs
  alias Randogeddon.Tracker.Spoiler.Paths
  alias Randogeddon.Tracker.Spoiler.Placements
  alias Randogeddon.Tracker.Spoiler.Playthrough
  alias Randogeddon.Tracker.Spoiler.Searches
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site
  alias Randogeddon.Tracker.Web.SpoilerJson

  # The most placements, or paths, one answer has (SpoilerPlacements.MAX)
  @max_page 200

  # How long a search's text may be (SpoilerFindings.MIN_QUERY, MAX_QUERY)
  @min_query 2
  @max_query 100

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, action) do
    Refusals.api_call(conn, fn ->
      site = Site.of(conn)
      live = LiveSessions.require!(site.live_sessions, conn.path_params["id"])
      :ok = readable!(live, LoginGuards.actor(conn))
      log = log!(site, live)
      part = &Logs.part(site.spoilers, live.id, log, &1)
      answer(action, Plug.Conn.fetch_query_params(conn), %{site: site, live: live, log: log, part: part})
    end)
  end

  defp readable!(live, user) do
    helps = user.administrator or LiveSession.role_of(live, user) in ["manager", "support"]
    if helps or LiveSession.finished?(live), do: :ok, else: SessionProblemError.raise!(403, :spoiler_later)
  end

  defp log!(site, live) do
    case Logs.of(site.spoilers, site.game_server, live) do
      nil -> SessionProblemError.raise!(404, :no_spoiler, id: live.id)
      log -> log
    end
  end

  defp answer(:playthrough, conn, spoiler) do
    # The steps already checked, as the tracker sees them now
    playthrough = Playthrough.mark_checked(spoiler.part.(:playthrough), checked(spoiler))
    slots = Enum.map(spoiler.part.(:slots), & &1.name)
    placements = Placements.count(spoiler.part.(:placements))
    Answers.json(conn, SpoilerJson.playthrough(playthrough, slots, placements))
  end

  defp answer(:settings, conn, spoiler), do: Answers.json(conn, SpoilerJson.settings(spoiler.part.(:settings)))

  defp answer(:placements, conn, spoiler) do
    page = Placements.page(spoiler.part.(:placements), slot(conn), filter(conn), from(conn), count(conn))
    checked = checked(spoiler)
    keys = LiveViews.keys(spoiler.site.live_sessions, spoiler.live)
    # A key's receiver is the lock slot, none of the worlds
    opens = &if(is_map_key(checked, &1.receiver), do: [], else: Map.get(keys, &1.item, []))
    Answers.json(conn, SpoilerJson.placements(page, fn one -> {Hints.at?(checked, one), opens.(one)} end))
  end

  defp answer(:paths, conn, spoiler) do
    page = Paths.page(spoiler.part.(:paths), slot(conn), filter(conn), from(conn), count(conn))
    Answers.json(conn, SpoilerJson.paths(page))
  end

  defp answer(:log, conn, spoiler) do
    page = Log.page(spoiler.log, from(conn), number(conn, "count", Log.max_lines()))
    Answers.json(conn, SpoilerJson.lines(page))
  end

  defp answer(:search, conn, spoiler) do
    query = conn |> text("q") |> String.trim()

    if Text.units(query) in @min_query..@max_query,
      do: search(conn, spoiler, query),
      else: Refusals.refuse(conn, 400, :query_length, min: @min_query, max: @max_query)
  end

  # The search runs here, in the request's own process
  defp search(conn, %{site: site, log: log}, query) do
    case Searches.paced(site.searches, LoginGuards.logged_in(conn).user.id, fn -> Log.search(log, query) end) do
      {:ok, found} -> Answers.json(conn, SpoilerJson.findings(found))
      :busy -> Refusals.refuse(conn, 429, :too_many_searches, [])
    end
  end

  # Each world's checked locations, by its name
  defp checked(%{site: site, live: live}), do: LiveViews.checked(site.live_sessions, live)

  # --------------------------------------------------------------------------------------------------- the question

  # A list's `slot` (none: every slot) and `q` (what its rows contain; cut at the search's longest)
  defp slot(conn) do
    case text(conn, "slot") do
      "" -> nil
      slot -> slot
    end
  end

  defp filter(conn), do: conn |> text("q") |> String.trim() |> Text.take(@max_query)
  defp from(conn), do: number(conn, "from", 0)
  defp count(conn), do: conn |> number("count", @max_page) |> max(1) |> min(@max_page)

  defp number(conn, name, default) do
    case conn |> text(name) |> Parsing.int_or_nil() do
      nil -> default
      number -> number
    end
  end

  defp text(conn, name) do
    case conn.query_params[name] do
      value when is_binary(value) -> value
      _none -> ""
    end
  end
end
