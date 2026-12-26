defmodule Randogeddon.Tracker.Web.GameIconRoutes do
  @moduledoc """
  The games' icons (GameIconRoutes.kt). For everyone logged in: which games have one (`GET /api/gameicons`, each at the
  path of its hash, so a new picture is a new path) and an icon's picture (`GET /api/gameicons/{hash}`), which a browser
  keeps and asks for again by its ETag. A hash from a path is checked against its form and looked up in the index, never
  used as a path.

  For Administrators (`/api/admin/gameicons`): every icon and the games of current and past sessions without one, an
  upload (new or replacing) and a removal (`POST …/remove`), kept by the gateway; every change is logged with who made
  it. A gateway that can't be asked is no bare 500: the list then has the tracker's own read of the files and why, a
  change is refused with it (one older than the tracker: both versions named; only Administrators see the cause).
  """

  @behaviour Plug

  require Logger

  alias Randogeddon.Core.Models.GameIcon
  alias Randogeddon.Core.Models.GameIconIndex
  alias Randogeddon.Core.Models.GameIconRemoval
  alias Randogeddon.Core.Models.GameIconResult
  alias Randogeddon.Core.Models.GameIconUpload
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Accounts.Text
  alias Randogeddon.Tracker.Sessions.GameIconFiles
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.GameServerUnavailableError
  alias Randogeddon.Tracker.Sessions.GatewayLacksRouteError
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.Images
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site

  # The largest icon as base64 (the gateway takes 4 MB files)
  @max_base64 div(4 * 1024 * 1024, 3) * 4 + 4

  @type action :: :refs | :image | :list | :upload | :remove

  @impl Plug
  @spec init(action()) :: action()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), action()) :: Plug.Conn.t()
  def call(conn, action) when action in [:refs, :image], do: answer(action, conn, Site.of(conn))
  def call(conn, action), do: in_panel(action, conn, Site.of(conn))

  # Any failure is a refusal the panel shows, never a bare 500
  defp in_panel(action, conn, site) do
    answer(action, conn, site)
  rescue
    problem -> Refusals.refuse(conn, status(problem), refusal(site.game_server, problem, __STACKTRACE__))
  end

  # ------------------------------------------------------------------------------------------------- for everyone

  defp answer(:refs, conn, site), do: Answers.json(conn, refs(GameIconFiles.all(site.files, site.config.data_dir)))

  defp answer(:image, conn, site) do
    hash = conn.path_params["hash"]

    case Regex.match?(~r/\A[0-9a-f]{16,64}\z/, hash) && GameIconFiles.image(site.files, site.config.data_dir, hash) do
      %{bytes: _bytes} = image -> Images.answer(conn, image)
      _none -> Refusals.refuse(conn, 404, :no_game_icon, [])
    end
  end

  # ------------------------------------------------------------------------------------------- for Administrators

  defp answer(:list, conn, site) do
    {icons, problem} = icons(conn, site)
    Answers.json(conn, admin_list(icons, missing(session_games(site.live_sessions), icons), problem))
  end

  defp answer(:upload, conn, site) do
    with_model(conn, &GameIconUpload.from_json/1, fn conn, upload ->
      if byte_size(upload.base64) > @max_base64, do: SessionProblemError.raise!(413, :game_icon_too_large)
      Logger.info("#{name(conn)} uploads the icon of #{Text.logged(upload.game)}")
      Answers.raw_json(conn, 200, GameIconResult.to_json(GameServerClient.upload_game_icon(site.game_server, upload)))
    end)
  end

  defp answer(:remove, conn, site) do
    with_model(conn, &GameIconRemoval.from_json/1, fn conn, removal ->
      Logger.info("#{name(conn)} removes the icon of #{Text.logged(removal.game)}")
      Answers.raw_json(conn, 200, GameIconIndex.to_json(GameServerClient.remove_game_icon(site.game_server, removal)))
    end)
  end

  # The gateway's icons; without it, the tracker's own read of its files, and why the gateway's aren't there
  defp icons(conn, site) do
    {GameServerClient.game_icons(site.game_server).icons, nil}
  rescue
    problem ->
      error = Refusals.api_error(conn, refusal(site.game_server, problem, __STACKTRACE__))
      why = [error.message, error.detail] |> Enum.reject(&is_nil/1) |> Enum.join("\n")
      {GameIconFiles.all(site.files, site.config.data_dir), why}
  end

  # The games of current and past sessions
  defp session_games(sessions) do
    for live <- LiveSessions.all(sessions),
        %{"game" => game} <- Map.get(LiveViews.shown(sessions, live).summary, "players", []),
        uniq: true,
        do: game
  rescue
    problem ->
      Logger.warning("Could not read the sessions' games: #{Exception.message(problem)}")
      []
  end

  @doc "Of the sessions' `games` those without an icon among `icons`, sorted without regard to case."
  @spec missing([String.t()], [GameIcon.t()]) :: [String.t()]
  def missing(games, icons) do
    known = ["Archipelago" | Model.lock_games()] ++ Enum.map(icons, & &1.game)
    games |> Enum.reject(&(&1 in known or String.trim(&1) == "")) |> Enum.sort_by(&String.downcase/1)
  end

  @doc "Which games have an icon, and where, relative to the page (shared's `GameIconRef`s)."
  @spec refs([GameIcon.t()]) :: [%{optional(String.t()) => String.t()}]
  def refs(icons), do: Enum.map(icons, &%{"game" => &1.game, "image" => "api/gameicons/#{&1.hash}"})

  @doc "The panel's list (shared's `GameIconAdminList`); `problem`: why it isn't the gateway's (`nil`: it is)."
  @spec admin_list([GameIcon.t()], [String.t()], String.t() | nil) :: %{optional(String.t()) => term()}
  def admin_list(icons, missing, problem) do
    list = %{"icons" => Enum.map(icons, &GameIcon.to_map/1), "missing" => missing}
    if problem, do: Map.put(list, "problem", problem), else: list
  end

  defp name(conn), do: LoginGuards.logged_in(conn).user.name

  # A body that isn't what the route takes: refused as the panel shows it, not only by its status
  defp with_model(conn, from_json, answer) do
    with {:ok, body, conn} <- Answers.read_all(conn, ""),
         {:ok, model} <- from_json.(body) do
      answer.(conn, model)
    else
      _unreadable -> Refusals.refuse(conn, 400, :not_possible, [])
    end
  end

  # ---------------------------------------------------------------------------------------------- what went wrong

  defp status(%SessionProblemError{status: status}), do: status
  defp status(%GatewayLacksRouteError{}), do: 502
  defp status(%GameServerUnavailableError{}), do: 502
  defp status(_problem), do: 500

  # A gateway without the route is older than the tracker (both versions named), one that can't be reached says so with
  # its client's words, a refusal is passed on; anything else with its cause (only Administrators see it)
  defp refusal(client, %GatewayLacksRouteError{path: path}, _stacktrace) do
    {gateway, tracker} = {gateway_version(client), Randogeddon.Tracker.version()}

    Logger.error(
      "Game icons: the gateway (#{gateway}) has no #{path}: deploy the gateway's image of the tracker's version " <>
        tracker
    )

    Refusal.of(:gateway_too_old, gateway: gateway, tracker: tracker)
  end

  defp refusal(_client, %GameServerUnavailableError{message: message}, _stacktrace) do
    Logger.warning("Game icons: #{message}")
    Refusal.of(:gateway_unreachable, [], message)
  end

  defp refusal(_client, %SessionProblemError{refusal: refusal} = problem, _stacktrace) do
    Logger.warning("Game icons: #{Exception.message(problem)}")
    refusal
  end

  defp refusal(_client, problem, stacktrace) do
    Logger.error("Game icons failed: " <> Exception.format(:error, problem, stacktrace))
    Refusal.of(:game_icons_failed, [], "#{inspect(problem.__struct__)}: #{Exception.message(problem)}")
  end

  defp gateway_version(client) do
    GameServerClient.gateway_version(client)
  rescue
    _unavailable -> "?"
  end
end
