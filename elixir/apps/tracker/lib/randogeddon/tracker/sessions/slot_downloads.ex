defmodule Randogeddon.Tracker.Sessions.SlotDownloads do
  @moduledoc """
  The seed's files of the slots (patches, mods) as their players download them (SlotDownloads.kt): each player those of
  their own slots (a slot played together: each of its players; a hosted slot they get: to patch the game whose server
  they join) once the slot is open (a locked slot's wait for its key, like its password), Session-Managers and
  Administrators every slot's; support and watchers none. For as long as the session exists, finished ones too. The
  files come from the gateway, which reads them from the seed's zip; their slot numbers get their names from the
  spoiler log, or else from the session's summary.

  A name asked for is only ever compared with the ones of the list someone may have (`file/4`): it is no path here, and
  the gateway is asked for a file of the list alone.
  """

  require Logger

  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Spoiler.Logs

  @typedoc "What it asks: the gateway's client, the live sessions and the spoiler logs."
  @type source :: %{client: GameServerClient.t(), sessions: atom(), spoilers: atom()}

  @typedoc "A slot's file (shared's `SlotFile`); `slot_name` and `game`: `nil` for a slot nobody knows the name of."
  @type file :: %{
          name: String.t(),
          slot: integer(),
          size: non_neg_integer(),
          slot_name: String.t() | nil,
          game: String.t() | nil
        }

  @doc """
  Whether someone may download the file of the slot `slot_name`: who runs the session (`manages`) every slot's, a player
  those of `my_slots` (the slots they play or get); support and watchers have none.
  """
  @spec may_download?(boolean(), [String.t()], String.t() | nil) :: boolean()
  def may_download?(manages, my_slots, slot_name), do: manages or (slot_name != nil and slot_name in my_slots)

  @doc "The files of the session `live` that `user` may download, with their slots' names and games."
  @spec of(source(), LiveSession.t(), User.t()) :: [file()]
  def of(source, %LiveSession{} = live, %User{} = user) do
    case GameServerClient.slot_files(source.client, live.id) do
      [] -> []
      files -> files |> named(slots(source, live)) |> allowed(source, live, user)
    end
  end

  defp named(files, slots) do
    Enum.map(files, fn file ->
      {name, game} = Map.get(slots, file.slot, {nil, nil})
      %{name: file.name, slot: file.slot, size: file.size, slot_name: name, game: game}
    end)
  end

  defp allowed(files, source, live, user) do
    manages = LiveSession.managed_by?(live, user)
    person = LiveSession.person_of(live, user)
    mine = LiveSession.played_by(live, person) ++ LiveSession.hosted_for(live, person)
    # Still locked (their key not found yet): nothing to start a game with, for who doesn't run the session
    locked = if manages, do: [], else: LiveViews.locked_slots(source.sessions, live)
    Enum.filter(files, &(may_download?(manages, mine, &1.slot_name) and &1.slot_name not in locked))
  end

  @doc """
  One of `of/3`'s files, with its bytes; `NO_FILE` (404) for one `user` may not have, as for one that doesn't exist.
  """
  @spec file(source(), LiveSession.t(), String.t(), User.t()) :: {file(), binary()}
  def file(source, %LiveSession{} = live, name, %User{} = user) do
    with %{name: listed} = file <- source |> of(live, user) |> Enum.find(&(&1.name == name)),
         bytes when is_binary(bytes) <- GameServerClient.slot_file(source.client, live.id, listed) do
      Logger.info("#{user.name} downloaded #{listed} of #{live.id}")
      {file, bytes}
    else
      nil -> SessionProblemError.raise!(404, :no_file)
    end
  end

  # The seed's slots by number, each its name and game: from the spoiler log, or else as the tracker knows them
  defp slots(source, live) do
    case logged_slots(source, live) do
      [] -> shown_slots(source, live)
      slots -> Map.new(slots, &{&1.number, {&1.name, &1.game}})
    end
  end

  defp shown_slots(source, live) do
    players = Map.get(LiveViews.shown(source.sessions, live).summary, "players", [])
    Map.new(players, &{&1["slot"], {&1["name"], &1["game"]}})
  end

  # None without a log, and where it can't be read: the summary knows the names too
  defp logged_slots(source, live) do
    case Logs.of(source.spoilers, source.client, live) do
      nil -> []
      log -> Logs.part(source.spoilers, live.id, log, :slots)
    end
  rescue
    problem ->
      Logger.debug("No spoiler log for the files of #{live.id}: #{Exception.message(problem)}")
      []
  end
end
