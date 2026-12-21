defmodule Randogeddon.Gateway.InternalApi do
  @moduledoc """
  The tracker's control of the gateway on `INTERNAL_PORT` (InternalApi.kt): every call carries
  `Authorization: Bearer <INTERNAL_TOKEN>`; with no token configured, nothing gets through. Never published or routed
  by Traefik: only the tracker reaches it, inside the compose network.

  A refused token is a 401 with nothing in it, before any route is looked at (InternalAuthTest.kt): on every path of
  this port, also one that has no route (Ktor answered that one with 404 before checking the token). As InternalApi.kt
  takes the header (`removePrefix("Bearer ")`), a header that is the token alone gets through as well. The token is
  compared in constant time.

  A refusal with its reason is `ApiError` JSON (`api_error/3`); what has no route, or another method, is its status
  alone; a failing route a 500 with nothing in it, its cause in the log (as Ktor without StatusPages).

  Options (the router's `init/1`): `:token` and `:version` (each a function giving it: a function's value isn't in a
  crash report), `:versions` (a function listing the Archipelago releases, newest first), `:generator` (the
  `Randogeddon.Gateway.Generator`), `:seeds` (the `Randogeddon.Gateway.UploadedSeeds`), `:session_added` (a function
  told the ID of a session that got its seed, as `Sessions.added` in InternalApi.kt: its game server is to wait for a
  start; the switch's step gives it), `:apworlds` (the `Randogeddon.Gateway.Apworlds`), `:game_icons` (the
  `Randogeddon.Gateway.GameIcons`), `:logic` (the `Randogeddon.Gateway.Logic`), `:remove_session` (a function given a
  session's ID and whether to purge it, which stops its game server and moves its files away, `true` where there was
  one: `Sessions.remove` in InternalApi.kt's deletion, the switch's; without it a deletion answers 404 after its logic
  and spoiler run are ended), `:poptracker_reports` (the options of `Randogeddon.Gateway.PopTrackerReports.report/4`,
  the switch's: its sessions' rooms and game servers; without them every slot's PopTracker report is a 404),
  `:minecraft` (the `Randogeddon.Gateway.Minecraft`; without it no Minecraft is hosted: no servers, a start refused,
  a stop a 404, no logs), `:slot_disconnect` (a function given a session's ID and a slot whose password is new, which
  reads the session's passwords again and closes the slot's connections, the switch's: how many it closed, `nil`
  where there is no such session; without it every such call is a 404), `:sessions` (the name of the
  `Randogeddon.Gateway.Sessions`: the game servers' list, state, control, log and console, the locks read again;
  without it no session is known), `:dirs` (the `Randogeddon.Gateway.SessionDirs`: a session's spoiler log and its
  slots' files).

  A body is read up to 128 MiB (an uploaded seed of 64 MB comes as base64): more is a 413 with nothing in it. One that
  isn't the route's JSON is a 400 with why (Ktor's `receive` answered a 400 too).
  """

  # The options `init/1` got, for the plugs: in `conn.assigns.internal_api` (Plug.Builder's `copy_opts_to_assign`)
  use Plug.Router, copy_opts_to_assign: :internal_api
  use Plug.ErrorHandler

  require Logger

  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Core.Models.ApworldRemoval
  alias Randogeddon.Core.Models.ApworldResults
  alias Randogeddon.Core.Models.ApworldTry
  alias Randogeddon.Core.Models.ApworldUpload
  alias Randogeddon.Core.Models.ArchipelagoInfo
  alias Randogeddon.Core.Models.AvailableAnswer
  alias Randogeddon.Core.Models.AvailableRequest
  alias Randogeddon.Core.Models.BlockedCheck
  alias Randogeddon.Core.Models.BlockedItemFound
  alias Randogeddon.Core.Models.BlockedItemRequest
  alias Randogeddon.Core.Models.BlockedRequest
  alias Randogeddon.Core.Models.CommandRequest
  alias Randogeddon.Core.Models.GameIconIndex
  alias Randogeddon.Core.Models.GameIconRemoval
  alias Randogeddon.Core.Models.GameIconResult
  alias Randogeddon.Core.Models.GameIconUpload
  alias Randogeddon.Core.Models.GenerateRequest
  alias Randogeddon.Core.Models.GenerateResult
  alias Randogeddon.Core.Models.GenerationProgress
  alias Randogeddon.Core.Models.LogLines
  alias Randogeddon.Core.Models.MinecraftLogs
  alias Randogeddon.Core.Models.MinecraftServers
  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Core.Models.SeedInfo
  alias Randogeddon.Core.Models.SeedInstall
  alias Randogeddon.Core.Models.SeedUpload
  alias Randogeddon.Core.Models.SessionServers
  alias Randogeddon.Core.Models.SlotFiles
  alias Randogeddon.Core.Models.Versions
  alias Randogeddon.Core.SessionIds
  alias Randogeddon.Gateway.Apworlds
  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.GameIcons
  alias Randogeddon.Gateway.GameServer
  alias Randogeddon.Gateway.Generator
  alias Randogeddon.Gateway.Logic
  alias Randogeddon.Gateway.Minecraft
  alias Randogeddon.Gateway.PopTrackerReports
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SessionFile
  alias Randogeddon.Gateway.Sessions
  alias Randogeddon.Gateway.UploadedSeeds

  # The most of a body that is read
  @max_body 128 * 1024 * 1024
  # How much of it at once
  @body_piece 1024 * 1024

  plug :authorize
  plug :match
  plug :dispatch

  # This gateway's own version (the panel shows it), as text
  get "/internal/version" do
    conn |> put_resp_content_type("text/plain") |> send_resp(200, conn.private.internal_api[:version].())
  end

  # The Archipelago releases, newest first
  get "/internal/versions" do
    send_json(conn, 200, Versions.to_json(conn.private.internal_api[:versions].()))
  end

  # A seed generated elsewhere, uploaded for a new session: checked, then kept under a token until its session is made
  # (POST /internal/sessions/:id/seed) or an hour has passed
  post "/internal/seeds" do
    with {:ok, upload, conn} <- read_json(conn, &SeedUpload.from_json/1) do
      case UploadedSeeds.take(option(conn, :seeds), upload) do
        {:ok, info} -> send_json(conn, 200, SeedInfo.to_json(info))
        {:error, why} -> api_error(conn, 400, why)
      end
    end
  end

  delete "/internal/seeds/:token" do
    send_resp(conn, if(UploadedSeeds.drop(option(conn, :seeds), token), do: 204, else: 404), "")
  end

  # Takes as long as Generate.py does (up to minutes); the new seed's game server waits for a start
  post "/internal/sessions/:id/generate" do
    with {:ok, id} <- session_id(conn, id),
         {:ok, request, conn} <- read_json(conn, &GenerateRequest.from_json/1) do
      generate(conn, id, request)
    end
  end

  # An uploaded seed becomes its seed; its game server waits for a start, as after a generation
  post "/internal/sessions/:id/seed" do
    with {:ok, id} <- session_id(conn, id),
         {:ok, install, conn} <- read_json(conn, &SeedInstall.from_json/1) do
      case UploadedSeeds.install(option(conn, :seeds), id, install.token) do
        {:ok, info} ->
          added(conn, id)
          send_json(conn, 200, SeedInfo.to_json(info))

        nil ->
          api_error(conn, 404, "No such uploaded seed (any more)")

        {:error, {:conflict, why}} ->
          api_error(conn, 409, why)
      end
    end
  end

  # How far its generation is, while it runs (no content: none runs)
  get "/internal/sessions/:id/progress" do
    with {:ok, id} <- session_id(conn, id) do
      case Generator.progress(option(conn, :generator), id) do
        nil -> send_resp(conn, 204, "")
        progress -> send_json(conn, 200, GenerationProgress.to_json(progress))
      end
    end
  end

  # Its last generation's log: lines after ?since= (at most ?max=), or all of it as text
  get "/internal/sessions/:id/generate/log" do
    with {:ok, id} <- session_id(conn, id) do
      conn = fetch_query_params(conn)
      lines(conn, Generator.log(option(conn, :generator), id, since(conn), max_lines(conn)))
    end
  end

  # Its spoiler log's background run: its lines after ?since=
  get "/internal/sessions/:id/spoiler-run/log" do
    with {:ok, id} <- session_id(conn, id) do
      conn = fetch_query_params(conn)
      lines(conn, Generator.spoiler_log(option(conn, :generator), id, since(conn), 1000))
    end
  end

  # Its spoiler log stopped: tried again from there
  post "/internal/sessions/:id/spoiler-run/retry" do
    with {:ok, id} <- session_id(conn, id) do
      send_resp(conn, if(Generator.retry_spoiler(option(conn, :generator), id), do: 204, else: 409), "")
    end
  end

  get "/internal/sessions/:id/generate/log.txt" do
    with {:ok, id} <- session_id(conn, id) do
      case Generator.log_text(option(conn, :generator), id) do
        nil -> send_resp(conn, 404, "")
        text -> conn |> put_resp_content_type("text/plain") |> send_resp(200, text)
      end
    end
  end

  # Ends its generation, also one waiting for its turn (the request that started it answers then)
  delete "/internal/sessions/:id/generate" do
    with {:ok, id} <- session_id(conn, id) do
      send_resp(conn, if(Generator.cancel(option(conn, :generator), id), do: 204, else: 404), "")
    end
  end

  # Every release with its games (the first listing of a release takes seconds) and the libraries
  get "/internal/archipelago" do
    send_json(conn, 200, ArchipelagoInfo.to_json(Apworlds.info(option(conn, :apworlds))))
  end

  # APWorlds into a release's library, together: one answer per file (refused, a conflict, its games)
  post "/internal/apworlds" do
    with {:ok, upload, conn} <- read_json(conn, &ApworldUpload.from_json/1) do
      library(conn, Apworlds.upload(option(conn, :apworlds), upload), &ApworldResults.to_json/1)
    end
  end

  # An APWorld of another release's library tried with this one: its one answer
  post "/internal/apworlds/try" do
    with {:ok, request, conn} <- read_json(conn, &ApworldTry.from_json/1) do
      library(conn, Apworlds.try_with(option(conn, :apworlds), request), &ApworldResults.result_json/1)
    end
  end

  post "/internal/apworlds/remove" do
    with {:ok, removal, conn} <- read_json(conn, &ApworldRemoval.from_json/1) do
      case Apworlds.remove(option(conn, :apworlds), removal) do
        :ok -> send_resp(conn, 204, "")
        {:error, why} -> api_error(conn, 400, why)
      end
    end
  end

  # The games' icons: the list, an upload (new or replacing), a removal. The upload answers with the icons and why it
  # wasn't taken, a removal with the icons
  get "/internal/gameicons" do
    icons(conn, GameIcons.list(option(conn, :game_icons)), &GameIconIndex.to_json/1)
  end

  post "/internal/gameicons" do
    with {:ok, upload, conn} <- read_json(conn, &GameIconUpload.from_json/1) do
      icons(conn, GameIcons.upload(option(conn, :game_icons), upload), &GameIconResult.to_json/1)
    end
  end

  post "/internal/gameicons/remove" do
    with {:ok, removal, conn} <- read_json(conn, &GameIconRemoval.from_json/1) do
      icons(conn, GameIcons.remove(option(conn, :game_icons), removal), &GameIconIndex.to_json/1)
    end
  end

  # The questions to a session's logic. How many of each slot's locations it can check now (no content: it isn't
  # running)
  post "/internal/sessions/:id/logic/available" do
    with {:ok, id} <- session_id(conn, id),
         {:ok, request, conn} <- read_json(conn, &AvailableRequest.from_json/1) do
      case Logic.available(option(conn, :logic), id, request) do
        nil -> send_resp(conn, 204, "")
        answer -> send_json(conn, 200, AvailableAnswer.to_json(answer))
      end
    end
  end

  # What blocks a slot's check (404: it isn't running, or it has no answer for that slot)
  post "/internal/sessions/:id/logic/blocked" do
    with {:ok, id} <- session_id(conn, id),
         {:ok, request, conn} <- read_json(conn, &BlockedRequest.from_json/1) do
      case Logic.blocked(option(conn, :logic), id, request) do
        nil -> no_logic_answer(conn, id)
        check -> send_json(conn, 200, BlockedCheck.to_json(check))
      end
    end
  end

  # Where an item of a slot still lies and what blocks those checks (404 as for what blocks a check)
  post "/internal/sessions/:id/logic/blocked-item" do
    with {:ok, id} <- session_id(conn, id),
         {:ok, request, conn} <- read_json(conn, &BlockedItemRequest.from_json/1) do
      case Logic.blocked_item(option(conn, :logic), id, request) do
        nil -> no_logic_answer(conn, id)
        found -> send_json(conn, 200, BlockedItemFound.to_json(found))
      end
    end
  end

  # The pack's own logic for its slot :slot (its number) from PopTracker, started where none runs (only while its
  # game server runs: never started or woken for it); ?background=true: the tracker's own question, nobody looking
  # (it takes only a free place, see PopTrackers.view/4); 404: no such session or player's slot
  get "/internal/sessions/:id/poptracker/:slot" do
    with {:ok, id} <- session_id(conn, id) do
      case Integer.parse(slot) do
        {number, ""} when number in -2_147_483_648..2_147_483_647 ->
          conn = fetch_query_params(conn)
          pop_tracker(conn, id, number, conn.query_params["background"] == "true")

        _other ->
          send_resp(conn, 400, "")
      end
    end
  end

  # Built again from the start (also after a failed build)
  post "/internal/sessions/:id/logic/rebuild" do
    with {:ok, id} <- session_id(conn, id) do
      send_resp(conn, if(Logic.rebuild(option(conn, :logic), id), do: 204, else: 404), "")
    end
  end

  # Its logic's log: lines after ?since=
  get "/internal/sessions/:id/logic/log" do
    with {:ok, id} <- session_id(conn, id) do
      conn = fetch_query_params(conn)
      lines(conn, Logic.log(option(conn, :logic), id, since(conn)))
    end
  end

  # Someone was taken off a slot (its password is new): the new one read at once, the slot's connections closed (they
  # connect again with the new one), its hosted Minecraft server connected again (the switch's `:slot_disconnect`:
  # without it, or without the session, a 404)
  post "/internal/sessions/:id/slots/:slot/disconnect" do
    with {:ok, id} <- session_id(conn, id) do
      disconnect(conn, id, slot)
    end
  end

  # Its Minecraft Dig slots' servers: their state; started and stopped by hand; their logs (by slot)
  get "/internal/sessions/:id/minecraft" do
    with {:ok, id} <- session_id(conn, id) do
      servers =
        case option(conn, :minecraft) do
          nil -> %MinecraftServers{}
          minecraft -> Minecraft.servers(minecraft, id)
        end

      send_json(conn, 200, MinecraftServers.to_json(servers))
    end
  end

  get "/internal/sessions/:id/minecraft/log" do
    with {:ok, id} <- session_id(conn, id) do
      conn = fetch_query_params(conn)

      logs =
        case option(conn, :minecraft) do
          nil -> %MinecraftLogs{}
          minecraft -> Minecraft.log(minecraft, id, since(conn))
        end

      send_json(conn, 200, MinecraftLogs.to_json(logs))
    end
  end

  post "/internal/sessions/:id/minecraft/:slot/start" do
    with {:ok, id} <- session_id(conn, id) do
      started =
        case option(conn, :minecraft) do
          nil -> {:error, "No Minecraft is hosted here"}
          minecraft -> Minecraft.start(minecraft, id, slot)
        end

      case started do
        :ok -> send_resp(conn, 204, "")
        {:error, why} -> api_error(conn, 409, why)
      end
    end
  end

  post "/internal/sessions/:id/minecraft/:slot/stop" do
    with {:ok, id} <- session_id(conn, id) do
      minecraft = option(conn, :minecraft)
      stopped = minecraft != nil and Minecraft.stop(minecraft, id, slot)
      send_resp(conn, if(stopped, do: 204, else: 404), "")
    end
  end

  # Stops its game server; its files go to data/old, or for good with ?purge=true. Its spoiler run and its logic end
  # first, its logic's log isn't handed to a new session of its ID
  delete "/internal/sessions/:id" do
    with {:ok, id} <- session_id(conn, id) do
      conn = fetch_query_params(conn)
      remove_session(conn, id, conn.query_params["purge"] == "true")
    end
  end

  # Every session's game server, with its spoiler log's background run and its logic
  get "/internal/sessions" do
    generator = option(conn, :generator)
    logic = option(conn, :logic)

    servers =
      for server <- sessions_list(option(conn, :sessions)) do
        %{
          server
          | spoiler: generator && Generator.spoiler(generator, server.id),
            logic: logic && Logic.progress(logic, server.id)
        }
      end

    send_json(conn, 200, SessionServers.to_json(servers))
  end

  # The tracker wrote its locked slots anew (a key was found): read at the next Connect, not up to 10 s later. Nobody
  # is disconnected; until then, and if this call never comes, the locks are read as always
  post "/internal/sessions/:id/slots/locks" do
    with {:ok, id} <- session_id(conn, id) do
      sessions = option(conn, :sessions)
      changed = sessions != nil and Sessions.locks_changed(sessions, id)
      send_resp(conn, if(changed, do: 204, else: 404), "")
    end
  end

  # Handed out in pieces as they are read: a large one is never whole in the gateway's memory
  get "/internal/sessions/:id/spoiler" do
    with {:ok, id} <- session_id(conn, id) do
      case SessionDirs.spoiler_log(option(conn, :dirs), id) do
        {:ok, file} -> stream(conn, "text/plain", file)
        :none -> api_error(conn, 404, "No spoiler log for this session")
        {:error, reason} -> raise "#{id}'s spoiler log can't be read: #{inspect(reason)}"
      end
    end
  end

  # The seed's files of the slots (patches, mods), for the players to download through the tracker
  get "/internal/sessions/:id/files" do
    with {:ok, id} <- session_id(conn, id) do
      case SessionDirs.slot_files(option(conn, :dirs), id) do
        {:ok, files} -> send_json(conn, 200, SlotFiles.to_json(files))
        {:error, reason} -> raise "#{id}'s files can't be listed: #{inspect(reason)}"
      end
    end
  end

  get "/internal/sessions/:id/files/:name" do
    with {:ok, id} <- session_id(conn, id) do
      case SessionDirs.slot_file(option(conn, :dirs), id, name) do
        {:ok, file} -> stream(conn, "application/octet-stream", file)
        :none -> api_error(conn, 404, "No such file")
        {:error, reason} -> raise "#{id}'s file can't be read: #{inspect(reason)}"
      end
    end
  end

  # Its game server: its state; started, stopped, started again (each answers with the new state: 404 for an unknown
  # session, 409 when as many run as are allowed); its log after ?since=; a line for its console
  get "/internal/sessions/:id/server" do
    with {:ok, session} <- game_server(conn, id) do
      send_json(conn, 200, SessionServers.state_to_json(Sessions.state(session)))
    end
  end

  post "/internal/sessions/:id/server/start" do
    with {:ok, id} <- session_id(conn, id), do: control(conn, id, &Sessions.start(&1, id))
  end

  post "/internal/sessions/:id/server/stop" do
    with {:ok, id} <- session_id(conn, id), do: control(conn, id, &Sessions.stop(&1, id))
  end

  post "/internal/sessions/:id/server/restart" do
    with {:ok, id} <- session_id(conn, id), do: control(conn, id, &Sessions.restart(&1, id))
  end

  get "/internal/sessions/:id/server/log" do
    with {:ok, session} <- game_server(conn, id) do
      conn = fetch_query_params(conn)
      send_json(conn, 200, LogLines.to_json(GameServer.log(session.server, since(conn))))
    end
  end

  post "/internal/sessions/:id/server/command" do
    with {:ok, session} <- game_server(conn, id),
         {:ok, request, conn} <- read_json(conn, &CommandRequest.from_json/1) do
      line = String.trim(request.line)

      cond do
        line == "" -> send_resp(conn, 400, "")
        GameServer.command(session.server, line) -> send_resp(conn, 204, "")
        # No server running to take it
        true -> send_resp(conn, 409, "")
      end
    end
  end

  # The tracker packs' routes (/trackerpacks) are a router of their own

  match "/internal/version", do: method_not_allowed(conn, "GET")
  match "/internal/versions", do: method_not_allowed(conn, "GET")
  match "/internal/archipelago", do: method_not_allowed(conn, "GET")
  match "/internal/apworlds", do: method_not_allowed(conn, "POST")
  match "/internal/apworlds/try", do: method_not_allowed(conn, "POST")
  match "/internal/apworlds/remove", do: method_not_allowed(conn, "POST")
  match "/internal/gameicons", do: method_not_allowed(conn, "GET, POST")
  match "/internal/gameicons/remove", do: method_not_allowed(conn, "POST")
  match "/internal/seeds", do: method_not_allowed(conn, "POST")
  match "/internal/seeds/:_token", do: method_not_allowed(conn, "DELETE")
  match "/internal/sessions/:_id/generate", do: method_not_allowed(conn, "POST, DELETE")
  match "/internal/sessions/:_id/seed", do: method_not_allowed(conn, "POST")
  match "/internal/sessions/:_id/progress", do: method_not_allowed(conn, "GET")
  match "/internal/sessions/:_id/generate/log", do: method_not_allowed(conn, "GET")
  match "/internal/sessions/:_id/generate/log.txt", do: method_not_allowed(conn, "GET")
  match "/internal/sessions/:_id/spoiler-run/log", do: method_not_allowed(conn, "GET")
  match "/internal/sessions/:_id/spoiler-run/retry", do: method_not_allowed(conn, "POST")
  match "/internal/sessions/:_id/logic/available", do: method_not_allowed(conn, "POST")
  match "/internal/sessions/:_id/logic/blocked", do: method_not_allowed(conn, "POST")
  match "/internal/sessions/:_id/logic/blocked-item", do: method_not_allowed(conn, "POST")
  match "/internal/sessions/:_id/logic/rebuild", do: method_not_allowed(conn, "POST")
  match "/internal/sessions/:_id/logic/log", do: method_not_allowed(conn, "GET")
  match "/internal/sessions/:_id/poptracker/:_slot", do: method_not_allowed(conn, "GET")
  match "/internal/sessions/:_id/slots/:_slot/disconnect", do: method_not_allowed(conn, "POST")
  match "/internal/sessions/:_id/minecraft", do: method_not_allowed(conn, "GET")
  match "/internal/sessions/:_id/minecraft/log", do: method_not_allowed(conn, "GET")
  match "/internal/sessions/:_id/minecraft/:_slot/start", do: method_not_allowed(conn, "POST")
  match "/internal/sessions/:_id/minecraft/:_slot/stop", do: method_not_allowed(conn, "POST")
  match "/internal/sessions", do: method_not_allowed(conn, "GET")
  match "/internal/sessions/:_id/slots/locks", do: method_not_allowed(conn, "POST")
  match "/internal/sessions/:_id/spoiler", do: method_not_allowed(conn, "GET")
  match "/internal/sessions/:_id/files", do: method_not_allowed(conn, "GET")
  match "/internal/sessions/:_id/files/:_name", do: method_not_allowed(conn, "GET")
  match "/internal/sessions/:_id/server", do: method_not_allowed(conn, "GET")
  match "/internal/sessions/:_id/server/start", do: method_not_allowed(conn, "POST")
  match "/internal/sessions/:_id/server/stop", do: method_not_allowed(conn, "POST")
  match "/internal/sessions/:_id/server/restart", do: method_not_allowed(conn, "POST")
  match "/internal/sessions/:_id/server/log", do: method_not_allowed(conn, "GET")
  match "/internal/sessions/:_id/server/command", do: method_not_allowed(conn, "POST")
  match "/internal/sessions/:_id", do: method_not_allowed(conn, "DELETE")
  # The tracker packs' routes, a router of their own (its options: `:tracker_packs`)
  forward "/internal/trackerpacks", to: Randogeddon.Gateway.InternalApi.TrackerPacks

  match _, do: send_resp(conn, 404, "")

  @doc "Whether `header` (a call's `Authorization`) carries `token`: never without a configured token."
  @spec authorized?(String.t() | nil, String.t()) :: boolean()
  def authorized?(nil, _token), do: false
  def authorized?(_header, ""), do: false

  def authorized?(header, token) when is_binary(header) and is_binary(token) do
    Plug.Crypto.secure_compare(String.replace_prefix(header, "Bearer ", ""), token)
  end

  @doc "A refusal with its reason, as the Kotlin gateway sends one: `ApiError(message)` with the status."
  @spec api_error(Plug.Conn.t(), Plug.Conn.status(), String.t()) :: Plug.Conn.t()
  def api_error(conn, status, message), do: send_json(conn, status, ApiError.to_json(%ApiError{message: message}))

  @impl Plug.ErrorHandler
  @spec handle_errors(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def handle_errors(conn, _error), do: send_resp(conn, conn.status, "")

  defp authorize(conn, _options) do
    options = conn.assigns.internal_api
    conn = put_private(conn, :internal_api, options)
    header = conn |> get_req_header("authorization") |> List.first()

    if authorized?(header, options[:token].()) do
      conn
    else
      conn |> send_resp(401, "") |> halt()
    end
  end

  defp method_not_allowed(conn, allowed), do: conn |> put_resp_header("allow", allowed) |> send_resp(405, "")

  defp option(conn, key), do: conn.private.internal_api[key]

  # An APWorld library's answer: a change refused is a 400 with the reason, for the admin panel
  defp library(conn, {:ok, value}, to_json), do: send_json(conn, 200, to_json.(value))
  defp library(conn, {:error, why}, _to_json), do: api_error(conn, 400, why)

  # A game icons' answer: a change refused is a 400 with its reason, a failure (a folder that can't be read or
  # written) a 500 with its cause, never a bare one
  defp icons(conn, {:ok, value}, to_json), do: send_json(conn, 200, to_json.(value))
  defp icons(conn, {:error, {:refused, why}}, _to_json), do: api_error(conn, 400, why)

  defp icons(conn, {:error, {:failed, why}}, _to_json) do
    api_error(conn, 500, "The gateway's game icons failed: #{why}")
  end

  # A generation's answer: only an installed release (its name becomes a path), answered as the generation would; a
  # session with a seed or a generation already is a conflict
  defp generate(conn, id, request) do
    installed = option(conn, :versions).()

    if request.ap_version in installed do
      generated(conn, id, Generator.generate(option(conn, :generator), id, request))
    else
      result = %GenerateResult{log: [Archipelago.not_installed(request.ap_version, installed)]}
      send_json(conn, 200, GenerateResult.to_json(result))
    end
  end

  defp generated(conn, id, {:ok, result}) do
    _ = if result.seed_name != nil, do: added(conn, id)
    send_json(conn, 200, GenerateResult.to_json(result))
  end

  defp generated(conn, _id, {:error, {:conflict, why}}), do: api_error(conn, 409, why)
  defp generated(_conn, id, {:error, {:failed, why}}), do: raise("Generating #{id} failed: #{why}")

  # A slot's PopTracker report (the switch's step gives the reports' options: without them, no session is known)
  defp pop_tracker(conn, id, slot, background) do
    report =
      case option(conn, :poptracker_reports) do
        nil -> nil
        opts -> PopTrackerReports.report(opts, id, slot, background)
      end

    case report do
      nil -> api_error(conn, 404, "No session #{id} with a player's slot #{slot}")
      report -> send_json(conn, 200, PopTrackerReport.to_json(report))
    end
  end

  # A slot's new password (the switch's: the session's passwords read again, the slot's connections closed, how many),
  # then its Minecraft server connected again with it
  defp disconnect(conn, id, slot) do
    closed =
      case option(conn, :slot_disconnect) do
        nil -> nil
        disconnect -> disconnect.(id, slot)
      end

    case closed do
      count when is_integer(count) ->
        minecraft = option(conn, :minecraft)
        _ = minecraft && Minecraft.reconnect(minecraft, id, slot)
        printable = ConnectionLimits.printable(slot)
        Logger.info("#{id}'s slot #{printable}: its password is new, #{count} connection(s) closed")
        send_resp(conn, 204, "")

      _none ->
        send_resp(conn, 404, "")
    end
  end

  defp no_logic_answer(conn, id), do: api_error(conn, 404, "No logic's answer for session #{id}")

  # A session's deletion: its spoiler run and its logic end, its logic's log is forgotten, then the session itself
  # goes (the switch's: its game server, its files); 404 where there was none
  defp remove_session(conn, id, purge) do
    generator = option(conn, :generator)
    _ = generator && Generator.drop_spoiler(generator, id)
    logic = option(conn, :logic)
    _ = logic && Logic.stop(logic, id)
    _ = logic && Logic.forget(logic, id)
    minecraft = option(conn, :minecraft)
    _ = minecraft && Minecraft.remove(minecraft, id)

    removed =
      case option(conn, :remove_session) do
        nil -> false
        remove -> remove.(id, purge) == true
      end

    send_resp(conn, if(removed, do: 204, else: 404), "")
  end

  # Every session's game server (none without the sessions)
  defp sessions_list(nil), do: []
  defp sessions_list(sessions), do: Sessions.list(sessions)

  # The session's game server, or the conn answered (400 not a session ID, 404 none)
  defp game_server(conn, id) do
    with {:ok, id} <- session_id(conn, id) do
      sessions = option(conn, :sessions)

      case sessions && Sessions.get(sessions, id) do
        nil -> api_error(conn, 404, "No session #{id}")
        session -> {:ok, session}
      end
    end
  end

  # A start, stop or restart: the new state; 404 for an unknown session, 409 when as many run as are allowed
  defp control(conn, id, action) do
    case option(conn, :sessions) do
      nil -> api_error(conn, 404, "No session #{id}")
      sessions -> controlled(conn, id, action.(sessions))
    end
  end

  defp controlled(conn, _id, {:ok, state}), do: send_json(conn, 200, SessionServers.state_to_json(state))
  defp controlled(conn, id, {:error, :not_found}), do: api_error(conn, 404, "No session #{id}")
  defp controlled(conn, _id, {:error, {:busy, why}}), do: api_error(conn, 409, why)
  defp controlled(_conn, id, {:error, {:failed, why}}), do: raise("#{id}'s game server didn't start: #{why}")

  # A file handed out in pieces as it is read; one that fails on the way ends where it is (its status is sent)
  defp stream(conn, type, file) do
    conn = conn |> put_resp_content_type(type) |> send_chunked(200)

    case SessionFile.reduce(file, conn, &piece/2) do
      {:ok, conn} ->
        conn

      {:error, reason} ->
        Logger.warning("A file stopped on its way to the tracker: #{inspect(reason)}")
        conn
    end
  end

  defp piece(data, conn) do
    case chunk(conn, data) do
      {:ok, conn} -> conn
      {:error, _closed} -> conn
    end
  end

  # Its game server is to wait for a start (the switch's step: the sessions)
  defp added(conn, id) do
    case option(conn, :session_added) do
      nil -> :ok
      added -> added.(id)
    end
  end

  # The path's session ID, or the conn answered with a 400
  defp session_id(conn, id) do
    if SessionIds.valid?(id), do: {:ok, id}, else: api_error(conn, 400, "Not a session ID: #{id}")
  end

  # `?since=`: only the lines after this number (0, or none given: all)
  defp since(conn) do
    case Integer.parse(conn.query_params["since"] || "") do
      {since, ""} when since >= 0 -> since
      _ -> 0
    end
  end

  # `?max=`: at most this many lines (1 to 5000; 1000 if none is given)
  defp max_lines(conn) do
    case Integer.parse(conn.query_params["max"] || "") do
      {max, ""} -> max |> max(1) |> min(5000)
      _ -> 1000
    end
  end

  defp lines(conn, nil), do: send_resp(conn, 404, "")
  defp lines(conn, lines), do: send_json(conn, 200, LogLines.to_json(lines))

  # The body as the route's JSON: `{:ok, value, conn}`, or the conn answered (413 too large, 400 not that JSON)
  defp read_json(conn, parse) do
    case read_all(conn, [], 0) do
      {:ok, body, conn} ->
        case parse.(body) do
          {:ok, value} -> {:ok, value, conn}
          {:error, why} -> api_error(conn, 400, "The request doesn't read: #{why}")
        end

      {:too_large, conn} ->
        send_resp(conn, 413, "")
    end
  end

  defp read_all(conn, read, size) do
    case read_body(conn, length: @body_piece, read_length: @body_piece) do
      {:error, reason} ->
        raise "The request's body can't be read: #{inspect(reason)}"

      {_more, data, conn} when size + byte_size(data) > @max_body ->
        {:too_large, conn}

      {:ok, data, conn} ->
        {:ok, IO.iodata_to_binary([read, data]), conn}

      {:more, data, conn} ->
        read_all(conn, [read, data], size + byte_size(data))
    end
  end

  # JSON as `ApiJson` writes it, as Ktor sends it (UTF-8)
  defp send_json(conn, status, json), do: conn |> put_resp_content_type("application/json") |> send_resp(status, json)
end
