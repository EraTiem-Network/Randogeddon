defmodule Randogeddon.Tracker.Web.GameIconRoutes do
  @moduledoc """
  The games' icons (`Randogeddon.Tracker.Sessions.GameIcons`). For everyone logged in: which games have one
  (`GET /api/gameicons`, each at the path of its hash, so a new picture is a new path) and an icon's picture
  (`GET /api/gameicons/{hash}`), which a browser keeps and asks for again by its ETag.

  For Administrators (`/api/admin/gameicons`): every icon and the games of current and past sessions without one, an
  upload (new or replacing) and a removal (`POST …/remove`); every change is logged with who made it. A failure is
  refused with its cause, no bare 500.
  """

  @behaviour Plug

  require Logger

  alias Randogeddon.Core.Models.GameIcon
  alias Randogeddon.Core.Models.GameIconIndex
  alias Randogeddon.Core.Models.GameIconRemoval
  alias Randogeddon.Core.Models.GameIconResult
  alias Randogeddon.Core.Models.GameIconUpload
  alias Randogeddon.Core.Stores.GameIcons, as: Store
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Accounts.Text
  alias Randogeddon.Tracker.Sessions.GameIcons
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.Images
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site

  # The largest icon as base64 (4 MB as a file)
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
    problem in SessionProblemError ->
      Refusals.refuse(conn, problem.status, problem.refusal)

    problem ->
      Logger.error("Game icons failed: " <> Exception.format(:error, problem, __STACKTRACE__))
      cause = "#{inspect(problem.__struct__)}: #{Exception.message(problem)}"
      Refusals.refuse(conn, 500, Refusal.of(:game_icons_failed, [], cause))
  end

  # ------------------------------------------------------------------------------------------------- for everyone

  defp answer(:refs, conn, _site), do: Answers.json(conn, refs(Store.all()))

  defp answer(:image, conn, _site) do
    hash = conn.path_params["hash"]

    case Regex.match?(~r/\A[0-9a-f]{16,64}\z/, hash) && Store.image(hash) do
      %{bytes: _bytes} = image -> Images.answer(conn, image)
      _none -> Refusals.refuse(conn, 404, :no_game_icon, [])
    end
  end

  # ------------------------------------------------------------------------------------------- for Administrators

  defp answer(:list, conn, site) do
    icons = Store.all()
    Answers.json(conn, admin_list(icons, missing(session_games(site.live_sessions), icons)))
  end

  defp answer(:upload, conn, _site) do
    with_model(conn, &GameIconUpload.from_json/1, fn conn, upload ->
      if byte_size(upload.base64) > @max_base64, do: SessionProblemError.raise!(413, :game_icon_too_large)
      Logger.info("#{name(conn)} uploads the icon of #{Text.logged(upload.game)}")
      Answers.raw_json(conn, 200, GameIconResult.to_json(GameIcons.upload(upload)))
    end)
  end

  defp answer(:remove, conn, _site) do
    with_model(conn, &GameIconRemoval.from_json/1, fn conn, removal ->
      Logger.info("#{name(conn)} removes the icon of #{Text.logged(removal.game)}")
      if not Store.remove(removal.game), do: SessionProblemError.raise!(404, :no_game_icon)
      Answers.raw_json(conn, 200, GameIconIndex.to_json(%GameIconIndex{icons: Store.all()}))
    end)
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

  @doc "Which games have an icon, and where, relative to the page."
  @spec refs([GameIcon.t()]) :: [%{optional(String.t()) => String.t()}]
  def refs(icons), do: Enum.map(icons, &%{"game" => &1.game, "image" => "api/gameicons/#{&1.hash}"})

  @doc "The panel's list."
  @spec admin_list([GameIcon.t()], [String.t()]) :: %{optional(String.t()) => term()}
  def admin_list(icons, missing), do: %{"icons" => Enum.map(icons, &GameIcon.to_map/1), "missing" => missing}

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
end
