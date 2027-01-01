defmodule Randogeddon.Tracker.Web.AdminJson do
  @moduledoc """
  The answers of the sessions' administration as the web app reads them: names in camelCase, a `nil` left out, every
  default written, enums by their names. Each gives the object as a map for `Randogeddon.Tracker.Web.Answers.json/3`,
  from what the services answer (`SessionAdmin`, `Creations`, `NewSession`, `PastSessions`).
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Core.Models.GenerationProgress
  alias Randogeddon.Core.Models.LogicProgress
  alias Randogeddon.Core.Models.SessionServers
  alias Randogeddon.Core.Models.SpoilerProgress
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Sessions.Creations
  alias Randogeddon.Tracker.Sessions.NewSession
  alias Randogeddon.Tracker.Sessions.PastSessions
  alias Randogeddon.Tracker.Sessions.PlayerYamls
  alias Randogeddon.Tracker.Sessions.SessionAdmin
  alias Randogeddon.Tracker.Sessions.SessionOptions
  alias Randogeddon.Tracker.Sessions.WorldPlan
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.ViewJson

  @type object :: ApiJson.object()

  @doc "A session in the lists (`SessionEntry`)."
  @spec entry(PastSessions.entry()) :: object()
  def entry(entry) do
    ApiJson.compact(%{
      "id" => entry.id,
      "seedName" => entry.seed_name,
      "spoilerReady" => entry.spoiler_ready,
      "title" => entry.title,
      "status" => Atom.to_string(entry.status),
      "createdAt" => entry.created_at,
      "finishedAt" => entry.finished_at,
      "finishedBy" => entry.finished_by,
      "players" => entry.players,
      "avatars" => entry.avatars,
      "mySlots" => entry.my_slots,
      "myRole" => entry.my_role,
      "slots" => entry.slots,
      "percent" => entry.percent,
      "checked" => entry.checked,
      "total" => entry.total,
      "goals" => entry.goals,
      "online" => entry.online,
      "reopenUntil" => entry.reopen_until,
      "keep" => entry.keep,
      "deletesAt" => entry.deletes_at,
      "server" => entry.server && SessionServers.state_fields(entry.server)
    })
  end

  @doc "`GET /api/manage` and `/api/admin/sessions` (`AdminOverview`)."
  @spec overview(SessionAdmin.overview()) :: object()
  def overview(overview) do
    ApiJson.compact(%{
      "sessions" => Enum.map(overview.sessions, &entry/1),
      "apVersions" => overview.ap_versions,
      "users" => overview.users,
      "people" => Enum.map(overview.people, &ViewJson.user_ref/1),
      "capacity" => overview.capacity,
      "suggestedId" => overview.suggested_id,
      "taken" => overview.taken,
      "inUse" => overview.in_use,
      "left" => overview.left
    })
  end

  @doc "`GET /api/sessions/new` (`NewSessionView`)."
  @spec new_session(SessionAdmin.new_session()) :: object()
  def new_session(view) do
    ApiJson.compact(%{
      "apVersions" => view.ap_versions,
      "suggestedId" => view.suggested_id,
      "people" => Enum.map(view.people, &ViewJson.user_ref/1),
      "left" => view.left,
      "capacity" => view.capacity,
      "running" => view.running,
      "taken" => view.taken
    })
  end

  @doc "`GET /api/sessions/{id}/manage`."
  @spec session_view(SessionAdmin.view()) :: object()
  def session_view(view) do
    %{
      "session" => session_info(view.session),
      "apVersions" => view.ap_versions,
      "users" => view.users,
      "people" => Enum.map(view.people, &ViewJson.user_ref/1)
    }
  end

  defp session_info(info) do
    ApiJson.compact(%{
      "id" => info.id,
      "seedName" => info.seed_name,
      "apVersion" => info.ap_version,
      "createdAt" => info.created_at,
      "options" => info.options && SessionOptions.to_object(info.options),
      "worlds" => Enum.map(info.worlds, &WorldPlan.to_object/1),
      "finishesAt" => info.finishes_at,
      "finishedAt" => info.finished_at,
      "reopenUntil" => info.reopen_until,
      "keep" => info.keep,
      "keepRunning" => info.keep_running,
      "deletesAt" => info.deletes_at,
      "percent" => info.percent,
      "checked" => info.checked,
      "total" => info.total
    })
  end

  @doc """
  `POST /api/sessions/new/inspect`: the YAMLs' slots, what's wrong with them (worded in English, with their codes and
  values: the web app words them itself).
  """
  @spec inspected(PlayerYamls.result()) :: object()
  def inspected(result) do
    %{
      "worlds" => Enum.map(result.worlds, &%{"fileName" => &1.file_name, "name" => &1.name, "game" => &1.game}),
      "problems" => Enum.map(result.problems, &problem/1),
      "invalid" => result.invalid,
      "versions" => Enum.map(result.versions, &game_versions/1)
    }
  end

  defp game_versions(%{game: game, newest: newest, older: older}) do
    older = for one <- older, do: ApiJson.compact(%{"hash" => one.hash, "version" => one.version})
    ApiJson.compact(%{"game" => game, "newest" => newest, "older" => older})
  end

  @doc "A refusal inside an answer (`ApiError`), worded in English."
  @spec problem(Refusal.t()) :: object()
  def problem(%Refusal{} = refusal), do: error(Refusals.worded(refusal, "en"))

  defp error(%ApiError{} = error) do
    ApiJson.compact(%{
      "message" => error.message,
      "code" => error.code,
      "args" => error.args,
      "detail" => error.detail
    })
  end

  @doc "A new session's creation (`Creation`)."
  @spec creation(Creations.creation()) :: object()
  def creation(creation) do
    ApiJson.compact(%{
      "id" => creation.id,
      "state" => Atom.to_string(creation.state),
      "progress" => creation.progress && progress(creation.progress),
      "created" => creation.created && created(creation.created),
      "error" => creation.error && problem(creation.error),
      "creator" => creation.creator,
      "startedAt" => creation.started_at
    })
  end

  defp progress(%GenerationProgress{} = progress),
    do: ApiJson.compact(%{"stage" => progress.stage, "percent" => progress.percent, "cpu" => progress.cpu})

  @doc "The session made."
  @spec created(NewSession.created()) :: object()
  def created(created), do: %{"id" => created.id, "seedName" => created.seed_name, "locked" => created.locked}

  @doc "`GET .../manage/logic`."
  @spec logic(LogicProgress.t() | nil) :: object()
  def logic(progress), do: ApiJson.compact(%{"progress" => progress && LogicProgress.fields(progress)})

  @doc "`GET .../manage/spoiler-run`."
  @spec spoiler_run(SpoilerProgress.t() | nil) :: object()
  def spoiler_run(progress), do: ApiJson.compact(%{"progress" => progress && SpoilerProgress.fields(progress)})

  @doc "`GET /api/admin/backup`: how the nightly dump stands, and when the last good one was made (`nil`: none known)."
  @spec backup(Randogeddon.Tracker.Sessions.NightlyDump.stands()) :: object()
  def backup({state, at}), do: %{"state" => Atom.to_string(state), "at" => at}

  @doc "`GET /api/admin/versions` (`Versions`): the tracker's, the gateway's (`nil`: it doesn't answer)."
  @spec versions(String.t(), String.t() | nil, [String.t()]) :: object()
  def versions(tracker, gateway, releases),
    do: ApiJson.compact(%{"tracker" => tracker, "gateway" => gateway, "releases" => releases})

  @doc "What applies to everyone (`AppSettings`)."
  @spec settings(%{
          sessions_per_user: integer(),
          game_servers: integer(),
          idle_minutes: integer(),
          minecraft_idle_minutes: integer(),
          watch_streams: integer()
        }) :: object()
  def settings(settings) do
    %{
      "sessionsPerUser" => settings.sessions_per_user,
      "gameServers" => settings.game_servers,
      "idleMinutes" => settings.idle_minutes,
      "minecraftIdleMinutes" => settings.minecraft_idle_minutes,
      "watchStreams" => settings.watch_streams
    }
  end
end
