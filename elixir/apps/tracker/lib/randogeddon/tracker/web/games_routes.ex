defmodule Randogeddon.Tracker.Web.GamesRoutes do
  @moduledoc """
  The games' pages, for everyone logged in: the games one can generate with (`GET /api/games`), one of them
  (`GET /api/games/guide?game=`: what it is, its options, YAML template and guides from its world, and the links
  Administrators added) and its APWorld's file (`GET /api/games/apworld?game=`). Administrators set its links
  (`PUT /api/admin/games/links`).
  """

  @behaviour Plug

  import Plug.Conn

  require Logger

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Stores.GameLinks
  alias Randogeddon.Tracker.Accounts.Text
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site

  @most_links 12
  @most_title 80
  @most_url 500
  @most_game 200

  @type action :: :index | :guide | :apworld | :set_links

  @impl Plug
  @spec init(action()) :: action()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), action()) :: Plug.Conn.t()
  def call(conn, action) do
    conn = fetch_query_params(conn)
    Refusals.api_call(conn, fn -> answer(action, conn, Site.of(conn).game_server) end)
  end

  defp answer(:index, conn, client), do: Answers.raw_json(conn, 200, GameServerClient.games(client))

  defp answer(:guide, conn, client) do
    game = game(conn)
    guide = GameServerClient.game_guide(client, game) || SessionProblemError.raise!(404, :no_game)
    Answers.json(conn, guide |> JSON.decode!() |> Map.put("links", Enum.map(GameLinks.of(game), &link_json/1)))
  end

  defp answer(:apworld, conn, client) do
    game = game(conn)
    file = file_name(client, game)
    bytes = (file && GameServerClient.game_apworld(client, game)) || SessionProblemError.raise!(404, :no_game_apworld)

    conn
    |> Answers.attachment(file)
    |> put_resp_content_type("application/octet-stream", nil)
    |> send_resp(200, bytes)
  end

  defp answer(:set_links, conn, _client) do
    Answers.with_body(conn, &links/1, fn conn, %{game: game, links: links} ->
      if not Enum.all?(links, &link?/1) or length(links) > @most_links or String.length(game) > @most_game,
        do: SessionProblemError.raise!(400, :game_links, max: @most_links)

      Logger.info("#{LoginGuards.logged_in(conn).user.name} sets #{length(links)} links of #{Text.logged(game)}")
      :ok = GameLinks.set(game, links)
      Answers.no_content(conn)
    end)
  end

  defp game(conn) do
    case conn.query_params["game"] do
      game when is_binary(game) and game != "" -> game
      _none -> SessionProblemError.raise!(404, :no_game)
    end
  end

  # The name of its APWorld's file, as the index has it
  defp file_name(client, game) do
    %{"games" => games} = client |> GameServerClient.games() |> JSON.decode!()
    Enum.find_value(games, fn entry -> entry["game"] == game && entry["apworld"] end)
  end

  defp links(object) do
    with {:ok, game} <- ApiJson.string(object, "game", :required),
         {:ok, links} <- ApiJson.list(object, "links", :required, &link/1),
         do: {:ok, %{game: game, links: links}}
  end

  defp link(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, title} <- ApiJson.string(object, "title", :required),
         {:ok, url} <- ApiJson.string(object, "url", :required),
         do: {:ok, %{title: String.trim(title), url: String.trim(url)}}
  end

  # Only a web address: nothing that runs in the page
  defp link?(%{title: title, url: url}) do
    title != "" and String.length(title) <= @most_title and String.length(url) <= @most_url and
      match?(
        {:ok, %URI{scheme: scheme, host: host}} when scheme in ["http", "https"] and host not in [nil, ""],
        URI.new(url)
      )
  end

  defp link_json(%{title: title, url: url}), do: %{"title" => title, "url" => url}
end
