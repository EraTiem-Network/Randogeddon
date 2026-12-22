defmodule Randogeddon.Tracker.Sessions.GameServerClient do
  @moduledoc """
  The gateway's internal API (gateway/.../InternalApi.kt, the Elixir gateway's `InternalApi`) for the tracker
  (GameServerClient.kt), over Req: each session's game server (state, start/stop/restart, its log and console),
  generating a session's seed, deleting its files, its spoiler log and its slots' files; the releases and the apworld
  library; the tracker packs and the games' icons. The same paths, bodies and headers as Kotlin's: every request with
  `Authorization: Bearer <INTERNAL_TOKEN>`, a body as `ApiJson` writes it (`content-type: application/json`), each
  answer read as shared's model (the core's `Randogeddon.Core.Models`).

  What can go wrong, as Kotlin throws it:

    * the gateway can't be reached, or answers what it shouldn't (or what can't be read):
      `GameServerUnavailableError` (502);
    * a start without a free game server, a library change or an icon it refuses: `SessionProblemError` with its
      status and the gateway's own message as the refusal's detail;
    * a route it should have answers 404 (a gateway older than the tracker): `GatewayLacksRouteError`.

  A timeout is Req's `receive_timeout` (Ktor's `requestTimeoutMillis` is the whole request's): 45 s, longer where the
  gateway takes its time (a generation up to 4 hours, the library minutes, a fully resolved Blocked check 420 s),
  shorter where it is only asked briefly (a slot's PopTracker, changed locks: 5 s). A client is a value
  (`of/1`, `new/3`); `req_options` are added to every request (a test's `plug:`).
  """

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
  alias Randogeddon.Core.Models.TrackerPackList
  alias Randogeddon.Core.Models.TrackerPackResult
  alias Randogeddon.Core.Models.TrackerPackSetting
  alias Randogeddon.Core.Models.TrackerPackUpload
  alias Randogeddon.Core.Models.Versions
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Sessions.GameServerUnavailableError
  alias Randogeddon.Tracker.Sessions.GatewayLacksRouteError
  alias Randogeddon.Tracker.Sessions.SessionProblemError

  @enforce_keys [:api, :token]
  defstruct [:api, :token, req_options: []]

  @typedoc "The gateway's internal API at `api` (no `/` at its end), with the internal `token`."
  @type t :: %__MODULE__{api: String.t(), token: String.t(), req_options: keyword()}

  # How long the gateway is given (Kotlin's constants)
  @timeout_ms 45_000
  @versions_kept_ms 30_000
  @poptracker_timeout_ms 5_000
  @locks_timeout_ms 5_000
  @blocked_timeout_ms 40_000
  @blocked_full_timeout_ms 420_000
  @generate_timeout_ms 4 * 60 * 60_000
  @seed_timeout_ms 5 * 60_000
  @library_timeout_ms 4 * 60_000
  @icon_timeout_ms 60_000

  # Kotlin's `Char.isISOControl`: C0, DEL and C1
  @control ~r/[\x{0}-\x{1F}\x{7F}-\x{9F}]/u

  @doc "The tracker's client: `GAME_SERVER_API` with `INTERNAL_TOKEN`."
  @spec of(Config.t()) :: t()
  def of(%Config{} = config), do: new(config.game_server_api, config.internal_token)

  @doc "A client of the gateway's internal API at `api` with `token`; `req_options` added to every request."
  @spec new(String.t(), String.t(), keyword()) :: t()
  def new(api, token, req_options \\ []) do
    %__MODULE__{api: String.trim_trailing(api, "/"), token: token, req_options: req_options}
  end

  # ------------------------------------------------------------------------------------------------ game servers

  @doc "Every session the gateway has files of, with its game server."
  @spec sessions(t()) :: [SessionServers.server()]
  def sessions(client), do: client |> call(:get, "/internal/sessions") |> read!(&SessionServers.from_json/1)

  @doc "Session `id`'s game server's state."
  @spec state(t(), String.t()) :: SessionServers.state()
  def state(client, id), do: client |> call(:get, session(id, "/server")) |> read!(&SessionServers.state_from_json/1)

  @doc """
  `action` (`"start"`, `"stop"` or `"restart"`) for session `id`'s game server; the gateway's 409 or 404 (no free game
  server, no seed) is a `SessionProblemError` with that status (`GATEWAY_ANSWERED`, its message as the detail).
  """
  @spec control(t(), String.t(), String.t()) :: SessionServers.state()
  def control(client, id, action) when action in ["start", "stop", "restart"] do
    response = request(client, :post, session(id, "/server/#{action}"))

    cond do
      response.status in [404, 409] -> answered!(response.status, response)
      success?(response) -> read!(response.body, &SessionServers.state_from_json/1)
      true -> unexpected!(response)
    end
  end

  @doc "Session `id`'s game server's log lines after `since`."
  @spec log(t(), String.t(), integer()) :: LogLines.t()
  def log(client, id, since) do
    client |> call(:get, session(id, "/server/log?since=#{since}")) |> read!(&LogLines.from_json/1)
  end

  @doc """
  The Archipelago releases the gateway has, newest first. They change only with the gateway's image, so the answer
  is kept for 30 seconds (the panel's overview asks every 15 s), per gateway.
  """
  @spec versions(t()) :: [String.t()]
  def versions(client) do
    key = {__MODULE__, :versions, client.api}
    now = System.monotonic_time(:millisecond)

    case :persistent_term.get(key, nil) do
      {at, versions} when now - at < @versions_kept_ms ->
        versions

      _none ->
        versions = client |> call(:get, "/internal/versions") |> read!(&Versions.from_json/1)
        :ok = :persistent_term.put(key, {now, versions})
        versions
    end
  end

  @doc "The gateway's own version."
  @spec gateway_version(t()) :: String.t()
  def gateway_version(client), do: client |> call(:get, "/internal/version") |> String.trim()

  @doc "Generates session `id`'s seed (served once its game server starts): up to hours, as the gateway lets it take."
  @spec generate(t(), String.t(), GenerateRequest.t()) :: GenerateResult.t()
  def generate(client, id, %GenerateRequest{} = generate) do
    options = json(GenerateRequest.to_json(generate), @generate_timeout_ms)
    client |> call(:post, session(id, "/generate"), options) |> read!(&GenerateResult.from_json/1)
  end

  @doc "Session `id`'s last generation's log lines after `since` (at most 1000 at a time); `nil`: none."
  @spec generation_log(t(), String.t(), integer()) :: LogLines.t() | nil
  def generation_log(client, id, since) do
    path = session(id, "/generate/log?since=#{since}&max=1000")
    client |> optional(:get, path) |> read_optional(&LogLines.from_json/1)
  end

  @doc "Session `id`'s last generation's whole log as text (what ran, then its output); `nil`: none."
  @spec generation_log_text(t(), String.t()) :: String.t() | nil
  def generation_log_text(client, id), do: optional(client, :get, session(id, "/generate/log.txt"))

  @doc "Ends session `id`'s generation; `false`: none runs there (not yet, or no more)."
  @spec cancel_generation(t(), String.t()) :: boolean()
  def cancel_generation(client, id), do: done?(request(client, :delete, session(id, "/generate")), [404])

  @doc "How far session `id`'s generation is; `nil`: none runs (an empty answer)."
  @spec generation_progress(t(), String.t()) :: GenerationProgress.t() | nil
  def generation_progress(client, id) do
    case client |> call(:get, session(id, "/progress")) |> String.trim() do
      "" -> nil
      text -> read!(text, &GenerationProgress.from_json/1)
    end
  end

  # --------------------------------------------------------------------------------------------------- seeds

  @doc "A seed generated elsewhere: the gateway checks it and keeps it for its session (its refusal says why not)."
  @spec upload_seed(t(), SeedUpload.t()) :: SeedInfo.t()
  def upload_seed(client, %SeedUpload{} = upload) do
    options = json(SeedUpload.to_json(upload), @seed_timeout_ms)
    client |> library(:post, "/internal/seeds", options) |> read!(&SeedInfo.from_json/1)
  end

  @doc "The uploaded seed kept under `token` won't become a session: the gateway deletes it (if it still has it)."
  @spec drop_seed(t(), String.t()) :: :ok
  def drop_seed(client, token) do
    _response = request(client, :delete, "/internal/seeds/#{segment(token)}")
    :ok
  end

  @doc "The uploaded seed kept under `token` becomes session `id`'s; `nil`: the gateway has no such one (any more)."
  @spec install_seed(t(), String.t(), String.t()) :: SeedInfo.t() | nil
  def install_seed(client, id, token) do
    options = json(SeedInstall.to_json(%SeedInstall{token: token}))
    client |> optional(:post, session(id, "/seed"), options) |> read_optional(&SeedInfo.from_json/1)
  end

  @doc "Session `id`'s stopped spoiler log is tried again; `false`: it didn't stop (or goes on already)."
  @spec retry_spoiler_run(t(), String.t()) :: boolean()
  def retry_spoiler_run(client, id), do: done?(request(client, :post, session(id, "/spoiler-run/retry")), [404, 409])

  @doc "Session `id`'s spoiler log's background run: its log lines after `since`; `nil`: none."
  @spec spoiler_run_log(t(), String.t(), integer()) :: LogLines.t() | nil
  def spoiler_run_log(client, id, since) do
    client |> optional(:get, session(id, "/spoiler-run/log?since=#{since}")) |> read_optional(&LogLines.from_json/1)
  end

  # ----------------------------------------------------------------------------------------------------- slots

  @doc "Session `id`'s slot `slot` has a new password: the gateway reads it at once and closes its connections."
  @spec disconnect_slot(t(), String.t(), String.t()) :: :ok
  def disconnect_slot(client, id, slot) do
    true = done?(request(client, :post, session(id, "/slots/#{segment(slot)}/disconnect")), [])
    :ok
  end

  @doc """
  Session `id`'s locked slots were written anew: the gateway reads them at its next Connect instead of up to 10 s
  later (nobody is disconnected). `false`: it has no such session. Asked briefly (5 s): without an answer the gateway
  reads them in its own time (a `GameServerUnavailableError` for the caller to let go).
  """
  @spec locks_changed(t(), String.t()) :: boolean()
  def locks_changed(client, id) do
    done?(request(client, :post, session(id, "/slots/locks"), receive_timeout: @locks_timeout_ms), [404])
  end

  # ------------------------------------------------------------------------------------------------- minecraft

  @doc "Session `id`'s Minecraft Dig slots' hosted servers."
  @spec minecraft(t(), String.t()) :: MinecraftServers.t()
  def minecraft(client, id), do: client |> call(:get, session(id, "/minecraft")) |> read!(&MinecraftServers.from_json/1)

  @doc "Starts session `id`'s slot `slot`'s Minecraft server; `nil`, or why it can't."
  @spec start_minecraft(t(), String.t(), String.t()) :: String.t() | nil
  def start_minecraft(client, id, slot) do
    response = request(client, :post, session(id, "/minecraft/#{segment(slot)}/start"))

    cond do
      success?(response) -> nil
      response.status == 409 -> gateway_message(response) || "It can't start"
      true -> unexpected!(response)
    end
  end

  @doc "Stops session `id`'s slot `slot`'s Minecraft server (it saves its world first); `false`: no such slot."
  @spec stop_minecraft(t(), String.t(), String.t()) :: boolean()
  def stop_minecraft(client, id, slot) do
    done?(request(client, :post, session(id, "/minecraft/#{segment(slot)}/stop")), [404])
  end

  @doc "Session `id`'s Minecraft servers' log lines after `since`, by slot."
  @spec minecraft_log(t(), String.t(), integer()) :: MinecraftLogs.t()
  def minecraft_log(client, id, since) do
    client |> call(:get, session(id, "/minecraft/log?since=#{since}")) |> read!(&MinecraftLogs.from_json/1)
  end

  # ----------------------------------------------------------------------------------------------------- logic

  @doc "Session `id`'s logic: each asked slot's available checks; `nil`: it isn't running (204)."
  @spec available(t(), String.t(), AvailableRequest.t()) :: AvailableAnswer.t() | nil
  def available(client, id, %AvailableRequest{} = asked) do
    response = request(client, :post, session(id, "/logic/available"), json(AvailableRequest.to_json(asked)))

    cond do
      response.status == 204 -> nil
      success?(response) -> read!(response.body, &AvailableAnswer.from_json/1)
      true -> unexpected!(response)
    end
  end

  @doc """
  What blocks a check, as session `id`'s logic works it out; `nil`: it has no running logic or no answer for that
  slot (404), or the gateway can't be reached or didn't answer in time (40 s; resolved fully 420 s).
  """
  @spec blocked(t(), String.t(), BlockedRequest.t()) :: BlockedCheck.t() | nil
  def blocked(client, id, %BlockedRequest{} = asked) do
    options = json(BlockedRequest.to_json(asked), blocked_timeout(asked.full))
    logic_question(client, session(id, "/logic/blocked"), options, &BlockedCheck.from_json/1)
  end

  @doc "Where an item still lies and what blocks those checks; `nil` as for `blocked/3`, with the same time given."
  @spec blocked_item(t(), String.t(), BlockedItemRequest.t()) :: BlockedItemFound.t() | nil
  def blocked_item(client, id, %BlockedItemRequest{} = asked) do
    options = json(BlockedItemRequest.to_json(asked), blocked_timeout(asked.full))
    logic_question(client, session(id, "/logic/blocked-item"), options, &BlockedItemFound.from_json/1)
  end

  defp blocked_timeout(true), do: @blocked_full_timeout_ms
  defp blocked_timeout(_full), do: @blocked_timeout_ms

  # The logic's answer; `nil` for none (404), or when the gateway can't be reached or doesn't answer in time. Any
  # other answer, or one that can't be read, is one it shouldn't give
  defp logic_question(client, path, options, read) do
    case asked(client, path, options) do
      nil -> nil
      %Req.Response{status: 404} -> nil
      response -> if success?(response), do: readable(response, read), else: unexpected!(response)
    end
  end

  defp asked(client, path, options) do
    request(client, :post, path, options)
  rescue
    GameServerUnavailableError -> nil
  end

  defp readable(response, read) do
    case read.(response.body) do
      {:ok, value} -> value
      {:error, _why} -> unexpected!(response)
    end
  end

  @doc """
  What session `id`'s slot `slot` (its number) has of its pack's own logic from PopTracker (the gateway starts it
  where none runs, while the game server runs). `background`: the tracker's own regular question, nobody looking.
  Asked briefly (5 s). The gateway's own 404 (no such slot yet) is a game server that doesn't run; one without the
  route is a `GatewayLacksRouteError`.
  """
  @spec pop_tracker(t(), String.t(), integer(), boolean()) :: PopTrackerReport.t()
  def pop_tracker(client, id, slot, background \\ false) do
    query = if background, do: "?background=true", else: ""
    path = session(id, "/poptracker/#{slot}#{query}")
    response = request(client, :get, path, receive_timeout: @poptracker_timeout_ms)

    cond do
      response.status == 404 and gateway_error?(response) -> %PopTrackerReport{status: :server_not_running}
      response.status == 404 -> raise GatewayLacksRouteError, path: "/internal/sessions/{id}/poptracker/{slot}"
      success?(response) -> read!(response.body, &PopTrackerReport.from_json/1)
      true -> unexpected!(response)
    end
  end

  @doc "Session `id`'s logic is built again from the start; `false`: it can have none."
  @spec rebuild_logic(t(), String.t()) :: boolean()
  def rebuild_logic(client, id), do: done?(request(client, :post, session(id, "/logic/rebuild")), [404])

  @doc "Session `id`'s logic's log lines after `since`; `nil`: none."
  @spec logic_log(t(), String.t(), integer()) :: LogLines.t() | nil
  def logic_log(client, id, since) do
    client |> optional(:get, session(id, "/logic/log?since=#{since}")) |> read_optional(&LogLines.from_json/1)
  end

  # --------------------------------------------------------------------------------------------------- library

  @doc "The releases with their games, and the apworld library. The first listing of a release takes seconds."
  @spec archipelago(t()) :: ArchipelagoInfo.t()
  def archipelago(client) do
    client
    |> call(:get, "/internal/archipelago", receive_timeout: @library_timeout_ms)
    |> read!(&ArchipelagoInfo.from_json/1)
  end

  @doc "Adds apworlds to a release's library; lists the release again (once for all), so it takes seconds."
  @spec upload_apworlds(t(), ApworldUpload.t()) :: ApworldResults.t()
  def upload_apworlds(client, %ApworldUpload{} = upload) do
    options = json(ApworldUpload.to_json(upload), @library_timeout_ms)
    client |> library(:post, "/internal/apworlds", options) |> read!(&ApworldResults.from_json/1)
  end

  @doc "Whether an apworld works with a release, without keeping it."
  @spec try_apworld(t(), ApworldTry.t()) :: ApworldResults.result()
  def try_apworld(client, %ApworldTry{} = asked) do
    options = json(ApworldTry.to_json(asked), @library_timeout_ms)
    client |> library(:post, "/internal/apworlds/try", options) |> read!(&ApworldResults.result_from_json/1)
  end

  @doc "Removes apworlds from a release's library."
  @spec remove_apworlds(t(), ApworldRemoval.t()) :: :ok
  def remove_apworlds(client, %ApworldRemoval{} = removal) do
    options = json(ApworldRemoval.to_json(removal), @library_timeout_ms)
    _body = library(client, :post, "/internal/apworlds/remove", options)
    :ok
  end

  @doc "The tracker packs, and the games they can be for (listing those takes seconds the first time)."
  @spec tracker_packs(t()) :: TrackerPackList.t()
  def tracker_packs(client) do
    client
    |> call(:get, "/internal/trackerpacks", receive_timeout: @library_timeout_ms)
    |> read!(&TrackerPackList.from_json/1)
  end

  @doc "A tracker pack taken in (Archipelago reads its game's locations: seconds), or why not."
  @spec upload_tracker_pack(t(), TrackerPackUpload.t()) :: TrackerPackResult.t()
  def upload_tracker_pack(client, %TrackerPackUpload{} = upload) do
    options = json(TrackerPackUpload.to_json(upload), @library_timeout_ms)
    client |> library(:post, "/internal/trackerpacks", options) |> read!(&TrackerPackResult.from_json/1)
  end

  @doc "Tracker pack `id`'s game, variant and use (prepared again where they change: seconds); the list after."
  @spec set_tracker_pack(t(), String.t(), TrackerPackSetting.t()) :: TrackerPackList.t()
  def set_tracker_pack(client, id, %TrackerPackSetting{} = setting) do
    options = json(TrackerPackSetting.to_json(setting), @library_timeout_ms)
    client |> library(:put, tracker_pack(id), options) |> read!(&TrackerPackList.from_json/1)
  end

  @doc "Deletes tracker pack `id`; the list after."
  @spec delete_tracker_pack(t(), String.t()) :: TrackerPackList.t()
  def delete_tracker_pack(client, id) do
    client |> library(:delete, tracker_pack(id), []) |> read!(&TrackerPackList.from_json/1)
  end

  defp tracker_pack(id), do: "/internal/trackerpacks/#{segment(id)}"

  @doc "The games' icons, as the gateway keeps them."
  @spec game_icons(t()) :: GameIconIndex.t()
  def game_icons(client) do
    client |> game_icon_call(:get, "/internal/gameicons", []) |> read!(&GameIconIndex.from_json/1)
  end

  @doc "A game's icon taken in (new or replacing its one), or why not."
  @spec upload_game_icon(t(), GameIconUpload.t()) :: GameIconResult.t()
  def upload_game_icon(client, %GameIconUpload{} = upload) do
    options = json(GameIconUpload.to_json(upload), @icon_timeout_ms)
    client |> game_icon_call(:post, "/internal/gameicons", options) |> read!(&GameIconResult.from_json/1)
  end

  @doc "A game's icon removed; the icons after (a game without one: a refusal)."
  @spec remove_game_icon(t(), GameIconRemoval.t()) :: GameIconIndex.t()
  def remove_game_icon(client, %GameIconRemoval{} = removal) do
    options = json(GameIconRemoval.to_json(removal), @icon_timeout_ms)
    client |> game_icon_call(:post, "/internal/gameicons/remove", options) |> read!(&GameIconIndex.from_json/1)
  end

  # A 404 is a gateway without the route, a 400 its refusal with the reason, any other failure a 502 with the status
  defp game_icon_call(client, method, path, options) do
    response = request(client, method, path, options)

    cond do
      success?(response) -> response.body
      response.status == 404 -> raise GatewayLacksRouteError, path: path
      response.status == 400 -> refused!(response)
      true -> answered!(502, response)
    end
  end

  # ---------------------------------------------------------------------------------------------- session files

  @doc "Stops session `id`'s game server; its files go to the gateway's `old/`, or for good (`purge`)."
  @spec delete(t(), String.t(), boolean()) :: boolean()
  def delete(client, id, purge) do
    done?(request(client, :delete, session(id, if(purge, do: "?purge=true", else: ""))), [404])
  end

  @doc "The session's spoiler log; `nil` if there is none (generated without one, or its files are gone)."
  @spec spoiler(t(), String.t()) :: String.t() | nil
  def spoiler(client, id), do: optional(client, :get, session(id, "/spoiler"))

  @doc "Every slot's files in the session's seed (patches, mods); empty without a seed."
  @spec slot_files(t(), String.t()) :: [SlotFiles.file()]
  def slot_files(client, id), do: client |> call(:get, session(id, "/files")) |> read!(&SlotFiles.from_json/1)

  @doc "One of `slot_files/2`, its bytes; `nil` if the seed has no such file."
  @spec slot_file(t(), String.t(), String.t()) :: binary() | nil
  def slot_file(client, id, name), do: optional(client, :get, session(id, "/files/#{segment(name)}"))

  @doc """
  A line for session `id`'s game server's console; `false` if no game server is running to take it. A line with a
  control character (a line break would be a second command) is refused (400, `COMMAND_CONTROL`), as the route
  refuses it.
  """
  @spec command(t(), String.t(), String.t()) :: boolean()
  def command(client, id, line) do
    if control_characters?(line), do: SessionProblemError.raise!(400, :command_control)
    options = json(CommandRequest.to_json(%CommandRequest{line: line}))
    done?(request(client, :post, session(id, "/server/command"), options), [409])
  end

  @doc "Whether `text` has a control character (Kotlin's `Char.isISOControl`: C0, DEL and C1)."
  @spec control_characters?(String.t()) :: boolean()
  def control_characters?(text), do: Regex.match?(@control, text)

  # -------------------------------------------------------------------------------------------------- requests

  defp session(id, rest), do: "/internal/sessions/#{segment(id)}#{rest}"

  # A path segment as Ktor's `encodeURLPathPart` writes it: everything but the unreserved characters escaped
  defp segment(text), do: URI.encode(text, &URI.char_unreserved?/1)

  # A JSON body (as `ApiJson` wrote it), with a timeout of its own
  defp json(body, timeout_ms \\ @timeout_ms), do: [body: body, json_body: true, receive_timeout: timeout_ms]

  # Any answer the gateway gives, its body as bytes; one it can't be reached for is a `GameServerUnavailableError`
  defp request(client, method, path, options \\ []) do
    {json_body, options} = Keyword.pop(options, :json_body, false)
    auth = [{"authorization", "Bearer " <> client.token}]
    headers = if json_body, do: [{"content-type", "application/json"} | auth], else: auth

    defaults = [
      method: method,
      url: client.api <> path,
      headers: headers,
      receive_timeout: @timeout_ms,
      retry: false,
      decode_body: false
    ]

    case Req.request(defaults |> Keyword.merge(options) |> Keyword.merge(client.req_options)) do
      {:ok, %Req.Response{} = response} -> %{response | body: IO.iodata_to_binary(response.body)}
      {:error, exception} -> unreachable!(exception)
    end
  end

  @spec unreachable!(Exception.t()) :: no_return()
  defp unreachable!(exception) do
    message = "The gateway can't be reached: #{Exception.message(exception)}"
    raise GameServerUnavailableError, status: 502, message: message
  end

  # The body of a success; anything else is an answer the gateway shouldn't give
  defp call(client, method, path, options \\ []) do
    response = request(client, method, path, options)
    if success?(response), do: response.body, else: unexpected!(response)
  end

  # The body of a success; `nil` for a 404 (there is none of it)
  defp optional(client, method, path, options \\ []) do
    response = request(client, method, path, options)

    cond do
      response.status == 404 -> nil
      success?(response) -> response.body
      true -> unexpected!(response)
    end
  end

  # Whether it was done: `false` for the answers `no` (it couldn't be), `true` for a success
  defp done?(response, no) do
    cond do
      response.status in no -> false
      success?(response) -> true
      true -> unexpected!(response)
    end
  end

  # A library change the gateway refuses (400) is a `SessionProblemError` with its reason
  defp library(client, method, path, options) do
    response = request(client, method, path, options)

    cond do
      response.status == 400 -> refused!(response)
      success?(response) -> response.body
      true -> unexpected!(response)
    end
  end

  # The gateway refused it (400): its own message as the detail
  @spec refused!(Req.Response.t()) :: no_return()
  defp refused!(response) do
    SessionProblemError.raise!(400, Refusal.of(:gateway_refused, [], gateway_message(response)))
  end

  # The gateway answered `response.status`, refused with `status`: its own message as the detail
  @spec answered!(pos_integer(), Req.Response.t()) :: no_return()
  defp answered!(status, response) do
    refusal = Refusal.of(:gateway_answered, [status: response.status], gateway_message(response))
    SessionProblemError.raise!(status, refusal)
  end

  defp success?(%Req.Response{status: status}), do: status in 200..299

  # The gateway's own refusal (`ApiError`) says why; `nil` for any other body
  defp gateway_message(response) do
    case ApiError.from_json(response.body) do
      {:ok, %ApiError{message: message}} -> message
      {:error, _why} -> nil
    end
  end

  defp gateway_error?(response), do: match?({:ok, _error}, ApiError.from_json(response.body))

  @spec unexpected!(Req.Response.t()) :: no_return()
  defp unexpected!(%Req.Response{status: status}) do
    raise GameServerUnavailableError, status: 502, message: "The gateway answered #{status_text(status)}"
  end

  # As Ktor writes a status: `404 Not Found`
  defp status_text(status) do
    "#{status} #{Plug.Conn.Status.reason_phrase(status)}"
  rescue
    ArgumentError -> Integer.to_string(status)
  end

  # An answer as shared's model; one that can't be read is an answer the gateway shouldn't give
  defp read!(body, read) do
    case read.(body) do
      {:ok, value} ->
        value

      {:error, why} ->
        raise GameServerUnavailableError, status: 502, message: "The gateway's answer can't be read: #{why}"
    end
  end

  defp read_optional(nil, _read), do: nil
  defp read_optional(body, read), do: read!(body, read)
end
