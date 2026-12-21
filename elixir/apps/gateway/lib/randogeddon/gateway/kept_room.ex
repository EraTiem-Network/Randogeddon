defmodule Randogeddon.Gateway.KeptRoom do
  @moduledoc """
  What a game client needs of a session's game server before it joins, kept in its folder (`sessions/<id>/kept/`)
  while the server runs, so the gateway can answer the client itself while the server sleeps and wake it only for a
  `Connect` with a slot's password (KeptRoom.kt): the `RoomInfo` MultiServer sends every new connection, and the data
  package of every game of the room (what `GetDataPackage` is answered from). Kept per seed (the seed file's name):
  what was kept for another seed is dropped. Read when a client needs it, never held: a data package is megabytes.

  The session's directory is Archipelago's user's to write too: what is kept is read and written there without
  following a link (`Randogeddon.Gateway.SharedFolder`), under the folder's name. Its files are the Kotlin gateway's:
  `room-info.json` (the seed, the `RoomInfo`, each game's file), written last, and `game-<n>.json`, each a game's data
  package. Kept anew, they are written beside the ones of before (`kept.new`), which they then replace at once.

  Kotlin read at most 4 data package answers at once (a semaphore); here the shared folders' helper serves its
  requests one at a time anyway, so the reads queue there.
  """

  require Logger

  alias Randogeddon.Gateway.ConnectCheck
  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.ProtocolJson
  alias Randogeddon.Gateway.SharedFolder
  alias Randogeddon.Gateway.WsClient

  # The file that names the seed, holds the RoomInfo and lists the games' files; written last
  @index "room-info.json"
  # The most a kept file is read of: a game's data package is a few MB at most, the index less
  @max_kept_file 64 * 1024 * 1024
  # The fields of a RoomInfo that can differ between two runs of a seed's game server: the session's options, given to
  # MultiServer at each start (or changed on its console). The rest is the seed's and the release's
  @session_options ["permissions", "hint_cost", "location_check_points"]
  # The start of a data package answer, as MultiServer writes it
  @data_package ~s([{"cmd":"DataPackage","data":{"games":{)

  @enforce_keys [:root, :name]
  defstruct [:root, :name]

  @typedoc "A session's kept room: the folder `name` in the session's directory `root`."
  @type t :: %__MODULE__{root: Path.t(), name: String.t()}

  defmodule Kept do
    @moduledoc """
    What is kept for the seed a sleeping game server serves, read for one client's connection: the `RoomInfo` (as
    MultiServer sent it) and where each game's data package is (its name under `root`).
    """

    @enforce_keys [:room_info, :root, :games]
    defstruct [:room_info, :root, :games]

    @type t :: %__MODULE__{
            room_info: Randogeddon.Gateway.ProtocolJson.object(),
            root: Path.t(),
            games: %{optional(String.t()) => String.t()}
          }
  end

  @doc "The kept room in folder `dir`."
  @spec new(Path.t()) :: t()
  def new(dir) do
    dir = Path.expand(dir)
    %__MODULE__{root: Path.dirname(dir), name: Path.basename(dir)}
  end

  @doc "A session's, in its directory `session_dir`."
  @spec of(Path.t()) :: t()
  def of(session_dir), do: new(Path.join(session_dir, "kept"))

  @doc """
  Keeps `room_info` and the data packages of `games` (a JSON object: game name => its package) for `seed`: written
  beside the kept files of before, which they then replace at once (a client reading meanwhile reads the one or the
  other).
  """
  @spec keep(t(), String.t(), ProtocolJson.object(), ProtocolJson.object()) :: :ok | {:error, SharedFolder.reason()}
  def keep(%__MODULE__{root: root, name: name}, seed, room_info, {:object, games}) do
    fresh = name <> ".new"
    files = games |> Enum.with_index() |> Enum.map(fn {{game, package}, i} -> {game, "game-#{i}.json", package} end)
    named = {:object, Enum.map(files, fn {game, file, _package} -> {game, file} end)}
    index = {:object, [{"seed", seed}, {"roomInfo", room_info}, {"games", named}]}

    with :ok <- absent(SharedFolder.delete(root, fresh)),
         :ok <- SharedFolder.folder(root, fresh),
         :ok <- write_games(root, fresh, files),
         :ok <- SharedFolder.write(root, "#{fresh}/#{@index}", ProtocolJson.encode(index)),
         :ok <- absent(SharedFolder.delete(root, name)) do
      SharedFolder.move(root, fresh, name)
    end
  end

  defp absent({:error, :enoent}), do: :ok
  defp absent(result), do: result

  defp write_games(root, folder, files) do
    Enum.reduce_while(files, :ok, fn {_game, file, package}, :ok ->
      case SharedFolder.write(root, "#{folder}/#{file}", ProtocolJson.encode(package)) do
        :ok -> {:cont, :ok}
        error -> {:halt, error}
      end
    end)
  end

  @doc """
  What is kept for `seed` (the seed file the game server serves when it wakes); `nil`: nothing, or not all of it (a
  game of the room without its data package), or damaged. What was kept for another seed is dropped.
  """
  @spec read(t(), String.t() | nil) :: Kept.t() | nil
  def read(_kept_room, nil), do: nil

  def read(%__MODULE__{root: root, name: name} = kept_room, seed) do
    with {:ok, text} <- SharedFolder.read_text(root, "#{name}/#{@index}", @max_kept_file),
         {:ok, {:object, _} = index} <- ProtocolJson.decode(text),
         kept_for when is_binary(kept_for) <- ProtocolJson.string(index, "seed"),
         :same <- same_seed(kept_room, kept_for, seed) do
      kept(index, root, name)
    else
      _ -> nil
    end
  end

  defp same_seed(_kept_room, seed, seed), do: :same

  defp same_seed(%__MODULE__{root: root, name: name}, kept_for, seed) do
    Logger.info(
      "Dropping the room kept for #{ConnectionLimits.printable(kept_for)}: the session serves " <>
        "#{ConnectionLimits.printable(seed)} now"
    )

    _ = SharedFolder.delete(root, name)
    :dropped
  end

  defp kept(index, root, name) do
    room_info = ProtocolJson.get(index, "roomInfo")

    with true <- ProtocolJson.object?(room_info) and ProtocolJson.string(room_info, "cmd") == "RoomInfo",
         {:object, files} <- ProtocolJson.get(index, "games"),
         {:ok, games} <- game_files(files, name),
         room_games when is_list(room_games) <- ProtocolJson.get(room_info, "games"),
         names = Enum.map(room_games, &ProtocolJson.content/1),
         true <- Enum.all?(names, &(&1 != nil and Map.has_key?(games, &1))) do
      %Kept{room_info: room_info, root: root, games: games}
    else
      _ -> nil
    end
  end

  # Each game's file, as `keep/4` names them: nothing else of the index is read as a path
  defp game_files(files, name) do
    Enum.reduce_while(files, {:ok, %{}}, fn {game, file}, {:ok, games} ->
      if is_binary(file) and String.match?(file, ~r/\Agame-[0-9]+\.json\z/),
        do: {:cont, {:ok, Map.put(games, game, "#{name}/#{file}")}},
        else: {:halt, :error}
    end)
  end

  @doc """
  The `RoomInfo` frame as the client gets it: asking for the slot's password, like MultiServer's own through the
  relay (`Randogeddon.Gateway.ConnectCheck.asking_for_password/1`), its `time` now (MultiServer sends its clock).
  """
  @spec room_info_frame(Kept.t()) :: String.t()
  def room_info_frame(%Kept{room_info: room_info}) do
    now = System.os_time(:millisecond) / 1000
    ConnectCheck.asking_for_password(ProtocolJson.encode([ProtocolJson.put(room_info, "time", now)]))
  end

  @doc """
  The answer to a `GetDataPackage` for `asked`, as MultiServer gives it: the data packages of the games asked for that
  are in the room, the others left out. `nil`: a file is missing or damaged (the kept room isn't used then).
  """
  @spec data_package(Kept.t(), [String.t()]) :: String.t() | nil
  def data_package(%Kept{root: root, games: games}, asked) do
    asked
    |> Enum.uniq()
    |> Enum.filter(&Map.has_key?(games, &1))
    |> Enum.reduce_while([], fn game, parts ->
      case package(root, Map.fetch!(games, game)) do
        nil -> {:halt, nil}
        text -> {:cont, [[JSON.encode_to_iodata!(game), ?:, text] | parts]}
      end
    end)
    |> case do
      nil -> nil
      parts -> IO.iodata_to_binary([@data_package, parts |> Enum.reverse() |> Enum.intersperse(?,), "}}}]"])
    end
  end

  # Written whole from a parsed object: a file cut short doesn't end as one
  defp package(root, file) do
    case SharedFolder.read_text(root, file, @max_kept_file) do
      {:ok, "{" <> _ = text} -> if String.ends_with?(text, "}"), do: text
      _ -> nil
    end
  end

  @doc """
  Asks the game server at `url` (it runs `seed`) for what is kept, and keeps it (`ask_room/2`); a few tries, as it may
  be busy right after its start (`pause` ms between them, 5 s). What was kept stays when none answers.
  """
  @spec capture(t(), String.t(), String.t(), keyword()) :: :ok
  def capture(%__MODULE__{} = kept_room, url, seed, opts \\ []) do
    capture(kept_room, url, seed, Keyword.get(opts, :tries, 3), Keyword.get(opts, :pause, 5_000))
  end

  defp capture(_kept_room, _url, _seed, 0, _pause), do: :ok

  defp capture(kept_room, url, seed, tries, pause) do
    case ask_room(url) do
      {:ok, {room_info, {:object, games} = packages}} ->
        case keep(kept_room, seed, room_info, packages) do
          :ok -> Logger.info("Kept the room of #{ConnectionLimits.printable(seed)} (#{length(games)} games)")
          {:error, why} -> Logger.warning("Could not keep the room of #{ConnectionLimits.printable(seed)}: #{why}")
        end

      {:error, why} ->
        Logger.info("Asking #{url} for its room: #{inspect(why)}")
        _ = if tries > 1, do: Process.sleep(pause)
        capture(kept_room, url, seed, tries - 1, pause)
    end
  end

  @doc """
  The `RoomInfo` and the data package of every game of the room (an object: game name => its package) from the game
  server at `url`, over a connection of the gateway's own: the `RoomInfo` MultiServer sends first, then a
  `GetDataPackage` for the room's games, which it answers without a `Connect`. An error: it didn't answer within
  `within` ms, or not with every game.
  """
  @spec ask_room(String.t(), timeout()) :: {:ok, {ProtocolJson.object(), ProtocolJson.object()}} | {:error, term()}
  def ask_room(url, within \\ 120_000) do
    deadline = System.monotonic_time(:millisecond) + within

    case WsClient.connect(url, timeout: within) do
      {:ok, client, frames} ->
        {result, client} = asking(client, frames, deadline)
        :ok = WsClient.close(client)
        result

      {:error, _reason} = error ->
        error
    end
  end

  defp asking(client, frames, deadline) do
    with {:ok, room_info, client} <- first_room_info(client, frames, deadline),
         games = room_info |> ProtocolJson.get("games") |> list() |> Enum.map(&ProtocolJson.content/1),
         games = Enum.reject(games, &is_nil/1),
         ask = {:object, [{"cmd", "GetDataPackage"}, {"games", games}]},
         {:ok, client} <- sent(WsClient.send_text(client, ProtocolJson.encode([ask]))),
         {:ok, packages, client} <- data_packages(client, [], deadline),
         :ok <- every_game(packages, games, client) do
      {{:ok, {room_info, packages}}, client}
    else
      {:error, reason, client} -> {{:error, reason}, client}
    end
  end

  defp sent({:ok, client}), do: {:ok, client}
  defp sent({:error, client, reason}), do: {:error, reason, client}

  defp every_game(packages, games, client) do
    if Enum.all?(games, &(ProtocolJson.get(packages, &1) != :missing)), do: :ok, else: {:error, :games_missing, client}
  end

  defp list(value) when is_list(value), do: value
  defp list(_value), do: []

  # MultiServer's first text frame: its RoomInfo, or nothing
  defp first_room_info(client, frames, deadline) do
    case next_packets(client, frames, deadline) do
      {:ok, packets, _rest, client} ->
        case Enum.find(packets, &(ProtocolJson.string(&1, "cmd") == "RoomInfo")) do
          nil -> {:error, :no_room_info, client}
          room_info -> {:ok, room_info, client}
        end

      error ->
        error
    end
  end

  defp data_packages(client, frames, deadline) do
    case next_packets(client, frames, deadline) do
      {:ok, packets, rest, client} ->
        case Enum.find(packets, &(ProtocolJson.string(&1, "cmd") == "DataPackage")) do
          nil -> data_packages(client, rest, deadline)
          package -> games_of(package, client)
        end

      error ->
        error
    end
  end

  defp games_of(package, client) do
    case package |> ProtocolJson.get("data") |> ProtocolJson.get("games") do
      {:object, _} = games -> {:ok, games, client}
      _ -> {:error, :no_games, client}
    end
  end

  # The packets of the next text frame (from `frames`, else read), and the frames after it
  defp next_packets(client, [{:text, text} | rest], _deadline) do
    case ProtocolJson.decode(text) do
      {:ok, packets} when is_list(packets) -> {:ok, packets, rest, client}
      _ -> {:error, :not_packets, client}
    end
  end

  defp next_packets(client, [{:ping, data} | rest], deadline) do
    case WsClient.pong(client, data) do
      {:ok, client} -> next_packets(client, rest, deadline)
      {:error, client, reason} -> {:error, reason, client}
    end
  end

  defp next_packets(client, [{:close, _code, _reason} | _rest], _deadline), do: {:error, :closed, client}
  defp next_packets(client, [_frame | rest], deadline), do: next_packets(client, rest, deadline)

  defp next_packets(client, [], deadline) do
    remaining = deadline - System.monotonic_time(:millisecond)

    if remaining <= 0 do
      {:error, :timeout, client}
    else
      case WsClient.recv(client, remaining) do
        {:ok, client, frames} -> next_packets(client, frames, deadline)
        {:error, client, reason, _frames} -> {:error, reason, client}
      end
    end
  end

  @doc """
  MultiServer's first frame to a connection the gateway answered from a kept room, whose `RoomInfo` (`sent`) the
  client got already: without that `RoomInfo` (a client takes one per connection), but with a `RoomUpdate` of the
  session's options that changed since it was kept; `nil`: nothing left to pass on. A frame that isn't a JSON array
  passes as it is.
  """
  @spec replayed_room_info(String.t(), ProtocolJson.object()) :: String.t() | nil
  def replayed_room_info(server, sent) do
    case ProtocolJson.decode(server) do
      {:ok, packets} when is_list(packets) ->
        case Enum.flat_map(packets, &replayed(&1, sent)) do
          [] -> nil
          left -> ProtocolJson.encode(left)
        end

      _ ->
        server
    end
  end

  defp replayed(packet, sent) do
    if ProtocolJson.object?(packet) and ProtocolJson.string(packet, "cmd") == "RoomInfo" do
      changed =
        Enum.filter(@session_options, fn option ->
          value = ProtocolJson.get(packet, option)
          value != :missing and ProtocolJson.normalize(value) != ProtocolJson.normalize(ProtocolJson.get(sent, option))
        end)

      if changed == [],
        do: [],
        else: [{:object, [{"cmd", "RoomUpdate"} | Enum.map(changed, &{&1, ProtocolJson.get(packet, &1)})]}]
    else
      [packet]
    end
  end
end
