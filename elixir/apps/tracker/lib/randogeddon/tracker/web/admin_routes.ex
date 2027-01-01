defmodule Randogeddon.Tracker.Web.AdminRoutes do
  @moduledoc """
  The admin panel (under `/api/admin`, for Administrators whose login may act as one): every session with its game
  server and what a new one needs; what runs (the tracker, the gateway, its releases); whether a session's game server
  keeps running without players; what applies to everyone (the settings); each Archipelago release's apworld library and
  the tracker packs, both kept by the gateway. Every action is logged with the Administrator's name. A plug per action,
  as `Randogeddon.Tracker.Health`.

  The accounts are `Randogeddon.Tracker.Web.AdminUserRoutes`, the games' icons `Randogeddon.Tracker.Web.GameIconRoutes`.
  """

  @behaviour Plug

  require Logger

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.ApworldRemoval
  alias Randogeddon.Core.Models.ApworldResults
  alias Randogeddon.Core.Models.ApworldTry
  alias Randogeddon.Core.Models.ApworldUpload
  alias Randogeddon.Core.Models.ArchipelagoInfo
  alias Randogeddon.Core.Models.TrackerPackList
  alias Randogeddon.Core.Models.TrackerPackResult
  alias Randogeddon.Core.Models.TrackerPackSetting
  alias Randogeddon.Core.Models.TrackerPackUpload
  alias Randogeddon.Core.Stores.AppSettings
  alias Randogeddon.Tracker.Accounts.AccountService
  alias Randogeddon.Tracker.Accounts.Text
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.NightlyDump
  alias Randogeddon.Tracker.Sessions.SessionAdmin
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Sessions.SessionRequests
  alias Randogeddon.Tracker.Web.AdminJson
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.MeRoute
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site

  # The largest uploads as base64, as the gateway takes them: an apworld selection's files together (64 MB; the panel
  # sends larger selections in several), one tracker pack (96 MB)
  @max_base64 div(64 * 1024 * 1024, 3) * 4 + 4
  @max_pack_base64 div(96 * 1024 * 1024, 3) * 4 + 4

  # A tracker pack's ID, as the gateway makes them: nothing else goes on to it
  @pack_id ~r/\A[A-Za-z0-9][A-Za-z0-9._-]{0,119}\z/

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, action) do
    Refusals.api_call(conn, fn -> answer(action, conn, Site.admin(conn), LoginGuards.logged_in(conn).user) end)
  end

  # Every session with its game server, and what a new one needs (releases, logins, a free ID)
  defp answer(:sessions, conn, admin, by),
    do: Answers.json(conn, AdminJson.overview(SessionAdmin.overview(admin, by)))

  # What runs now: this tracker, the gateway (if it answers) and its releases
  defp answer(:versions, conn, admin, _by) do
    gateway = asked(fn -> GameServerClient.gateway_version(admin.client) end, nil)
    releases = asked(fn -> GameServerClient.versions(admin.client) end, [])
    Answers.json(conn, AdminJson.versions(Randogeddon.Tracker.version(), gateway, releases))
  end

  # Its game server keeps running without players, or sleeps when idle
  defp answer(:keep_running, conn, admin, by) do
    Answers.with_body(conn, &SessionRequests.switch(&1, "keepRunning"), fn conn, keep ->
      :ok = SessionAdmin.set_keep_running(admin, conn.path_params["id"], keep, by.name)
      Answers.no_content(conn)
    end)
  end

  defp answer(:settings, conn, _admin, _by) do
    settings = %{
      sessions_per_user: MeRoute.default_limit(),
      game_servers: AppSettings.game_servers(),
      idle_minutes: AppSettings.idle_minutes(),
      minecraft_idle_minutes: AppSettings.minecraft_idle_minutes(),
      watch_streams: AppSettings.watch_streams()
    }

    Answers.json(conn, AdminJson.settings(settings))
  end

  defp answer(:set_settings, conn, _admin, by) do
    Answers.with_body(conn, &settings/1, fn conn, settings ->
      :ok = valid_settings!(settings)
      :ok = AppSettings.set(MeRoute.sessions_per_user_key(), Integer.to_string(settings.sessions_per_user))
      :ok = AppSettings.set(AppSettings.game_servers_key(), Integer.to_string(settings.game_servers))
      :ok = AppSettings.set(AppSettings.idle_minutes_key(), Integer.to_string(settings.idle_minutes))
      minecraft_idle = Integer.to_string(settings.minecraft_idle_minutes)
      :ok = AppSettings.set(AppSettings.minecraft_idle_minutes_key(), minecraft_idle)
      :ok = AppSettings.set(AppSettings.watch_streams_key(), Integer.to_string(settings.watch_streams))
      Logger.info("#{by.name} set #{told(settings)}")
      Answers.no_content(conn)
    end)
  end

  # How the nightly dump of the database stands
  defp answer(:backup, conn, _admin, _by), do: Answers.json(conn, AdminJson.backup(NightlyDump.stands()))

  # The apworld library of each Archipelago release
  defp answer(:apworlds, conn, admin, _by),
    do: Answers.raw_json(conn, 200, ArchipelagoInfo.to_json(GameServerClient.archipelago(admin.client)))

  defp answer(:upload_apworlds, conn, admin, by) do
    Answers.with_model(conn, &ApworldUpload.from_json/1, fn conn, upload ->
      size = Enum.sum_by(upload.files, &byte_size(&1.base64))
      if size > @max_base64, do: SessionProblemError.raise!(413, :apworld_too_large)
      files = Enum.map_join(upload.files, ", ", & &1.file_name)
      Logger.info("#{by.name} uploads #{Text.logged(files)} for Archipelago #{Text.logged(upload.release)}")
      Answers.raw_json(conn, 200, ApworldResults.to_json(GameServerClient.upload_apworlds(admin.client, upload)))
    end)
  end

  defp answer(:try_apworld, conn, admin, by) do
    Answers.with_model(conn, &ApworldTry.from_json/1, fn conn, asked ->
      Logger.info("#{by.name} tries #{Text.logged("#{asked.file} of Archipelago #{asked.from} with #{asked.release}")}")
      Answers.raw_json(conn, 200, ApworldResults.result_json(GameServerClient.try_apworld(admin.client, asked)))
    end)
  end

  defp answer(:remove_apworlds, conn, admin, by) do
    Answers.with_model(conn, &ApworldRemoval.from_json/1, fn conn, removal ->
      files = Enum.join(removal.files ++ Enum.map(removal.versions, &"the older #{String.slice(&1, 0, 7)}"), ", ")
      Logger.info("#{by.name} removes #{Text.logged(files)} from Archipelago #{Text.logged(removal.release)}")
      :ok = GameServerClient.remove_apworlds(admin.client, removal)
      Answers.no_content(conn)
    end)
  end

  # The tracker packs (PopTracker packs for the games' maps): kept and prepared by the gateway
  defp answer(:packs, conn, admin, _by), do: packs(conn, GameServerClient.tracker_packs(admin.client))

  defp answer(:upload_pack, conn, admin, by) do
    Answers.with_model(conn, &TrackerPackUpload.from_json/1, fn conn, upload ->
      if byte_size(upload.base64) > @max_pack_base64, do: SessionProblemError.raise!(413, :tracker_pack_too_large)
      replacing = if upload.replace, do: " (replacing)", else: ""
      Logger.info("#{by.name} uploads the tracker pack #{Text.logged(upload.file_name)}#{replacing}")
      result = GameServerClient.upload_tracker_pack(admin.client, upload)
      Answers.raw_json(conn, 200, TrackerPackResult.to_json(result))
    end)
  end

  defp answer(:set_pack, conn, admin, by) do
    id = pack_id!(conn)

    Answers.with_model(conn, &TrackerPackSetting.from_json/1, fn conn, setting ->
      what = "game #{setting.game || "none"}, variant #{setting.variant || "the first"}"
      use = if setting.in_use, do: "in use", else: "not in use"
      Logger.info("#{by.name} sets the tracker pack #{id}: #{Text.logged(what)}, #{use}")
      packs(conn, GameServerClient.set_tracker_pack(admin.client, id, setting))
    end)
  end

  defp answer(:delete_pack, conn, admin, by) do
    id = pack_id!(conn)
    Logger.info("#{by.name} deletes the tracker pack #{id}")
    packs(conn, GameServerClient.delete_tracker_pack(admin.client, id))
  end

  # ---------------------------------------------------------------------------------------------------- its parts

  defp packs(conn, list), do: Answers.raw_json(conn, 200, TrackerPackList.to_json(list))

  defp asked(question, otherwise) do
    question.()
  rescue
    _unavailable -> otherwise
  end

  # The path's `{pack}`, if it is a tracker pack's ID
  defp pack_id!(conn) do
    id = conn.path_params["pack"] || ""
    if Regex.match?(@pack_id, id), do: id, else: SessionProblemError.raise!(404, :no_tracker_pack)
  end

  @doc "What applies to everyone (`AppSettings`), read from its JSON object."
  @spec settings(ApiJson.object()) :: {:ok, map()} | {:error, String.t()}
  def settings(object) do
    with {:ok, sessions} <- ApiJson.integer(object, "sessionsPerUser", 1),
         {:ok, servers} <- ApiJson.integer(object, "gameServers", 8),
         {:ok, idle} <- ApiJson.integer(object, "idleMinutes", 30),
         {:ok, minecraft_idle} <- ApiJson.integer(object, "minecraftIdleMinutes", 5),
         {:ok, streams} <- ApiJson.integer(object, "watchStreams", 20) do
      {:ok,
       %{
         sessions_per_user: sessions,
         game_servers: servers,
         idle_minutes: idle,
         minecraft_idle_minutes: minecraft_idle,
         watch_streams: streams
       }}
    end
  end

  defp valid_settings!(settings) do
    Enum.each(
      [
        sessions_per_user: AccountService.max_sessions_per_user(),
        game_servers: AppSettings.max_game_servers(),
        idle_minutes: AppSettings.max_idle_minutes(),
        minecraft_idle_minutes: AppSettings.max_idle_minutes(),
        watch_streams: AppSettings.max_watch_streams()
      ],
      fn {setting, max} ->
        if Map.fetch!(settings, setting) not in 0..max, do: SessionProblemError.raise!(400, setting, max: max)
      end
    )
  end

  defp told(settings) do
    "the sessions per user to #{settings.sessions_per_user}, the game servers at once to " <>
      "#{limit(settings.game_servers)}, their sleep after #{idle(settings.idle_minutes)}, a Minecraft server's " <>
      "after #{idle(settings.minecraft_idle_minutes)}, the share-link streams per address to " <>
      limit(settings.watch_streams)
  end

  defp idle(0), do: "never"
  defp idle(minutes), do: "#{minutes} minutes without players"

  defp limit(0), do: "no limit"
  defp limit(number), do: Integer.to_string(number)
end
