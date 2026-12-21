defmodule Randogeddon.Gateway.GameIcons do
  @moduledoc """
  The games' icons, uploaded in the admin panel (GameIcons.kt), under `dir` (`gameicons/` of the data directory):
  each in a file named by the gateway after its content's hash (`<hash>.<ending>`, nothing from the upload), and
  `index.json` (a `Randogeddon.Core.Models.GameIconIndex`) naming each game's. An icon is taken only as a PNG, JPEG,
  GIF or WebP told by its bytes (`Randogeddon.Gateway.ImageHeaders`: never an SVG, which could carry scripts, nor
  anything else under an image's name), whole (`complete?/2`), of at most `GameIcon.max_bytes/0` and
  `GameIcon.min_edge/0` to `GameIcon.max_edge/0` pixels each way. Every file is written beside its place first and
  moved there then (`Randogeddon.Gateway.SharedFolder`), so the tracker reads the one before or this one.

  This process makes the changes, one at a time (Kotlin's mutex); the list is read in it too. A change refused is
  `{:error, {:refused, why}}` (the internal API's 400), a folder that can't be read or written `{:error, {:failed,
  why}}` (its 500, logged).

  Options (`start_link/1`): `dir` (required), `clock` (ms, for the tests), `name`. Nothing starts it yet: the switch's
  step wires it (`Randogeddon.Gateway.InternalApi`'s `:game_icons`), with `prepare/1` at the gateway's start.
  """

  use GenServer

  require Logger

  alias Randogeddon.Core.Models.GameIcon
  alias Randogeddon.Core.Models.GameIconIndex
  alias Randogeddon.Core.Models.GameIconRemoval
  alias Randogeddon.Core.Models.GameIconResult
  alias Randogeddon.Core.Models.GameIconUpload
  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.ImageHeaders
  alias Randogeddon.Gateway.SharedFolder

  # The game icons' folder: the gateway's to write, its group's (the tracker reads it as the same uid) to read
  @folder_mode 0o750
  # The largest index.json read
  @max_index 4 * 1024 * 1024
  @call_timeout 120_000

  @typedoc "Why a call has no answer: a change refused (with its reason, for the admin panel), or a failure."
  @type error :: {:refused, String.t()} | {:failed, String.t()}

  @type option :: {:dir, Path.t()} | {:clock, (-> integer())} | {:name, GenServer.name()}

  @doc "The icons' process."
  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts) do
    case Keyword.fetch(opts, :name) do
      {:ok, name} -> GenServer.start_link(__MODULE__, opts, name: name)
      :error -> GenServer.start_link(__MODULE__, opts)
    end
  end

  @doc """
  At the gateway's start: the folder made where it is missing, and whether the gateway can read and write it; `nil`:
  it can, else why not (logged with the folder's owner and rights, for the admin panel too).
  """
  @spec prepare(GenServer.server()) :: String.t() | nil
  def prepare(server), do: GenServer.call(server, :prepare, @call_timeout)

  @doc "Every icon, by game; a folder that can't be made or read fails it, rather than look empty."
  @spec list(GenServer.server()) :: {:ok, GameIconIndex.t()} | {:error, error()}
  def list(server), do: GenServer.call(server, :list, @call_timeout)

  @doc "Takes `upload` as its game's icon (replacing the one it had), or says why not; the icons as they are after it."
  @spec upload(GenServer.server(), GameIconUpload.t()) :: {:ok, GameIconResult.t()} | {:error, error()}
  def upload(server, %GameIconUpload{} = upload), do: GenServer.call(server, {:upload, upload}, @call_timeout)

  @doc "Removes game `removal`'s icon (its file too, unless another game has it); the icons after."
  @spec remove(GenServer.server(), GameIconRemoval.t()) :: {:ok, GameIconIndex.t()} | {:error, error()}
  def remove(server, %GameIconRemoval{} = removal), do: GenServer.call(server, {:remove, removal}, @call_timeout)

  @impl true
  @spec init([option()]) :: {:ok, map()}
  def init(opts) do
    {:ok, %{dir: Keyword.fetch!(opts, :dir), clock: Keyword.get(opts, :clock, fn -> System.os_time(:millisecond) end)}}
  end

  @impl true
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()}
  def handle_call(:prepare, _from, state), do: {:reply, prepared(state.dir), state}
  def handle_call(:list, _from, state), do: {:reply, failing(fn -> {:ok, read!(state.dir)} end), state}

  def handle_call({:upload, upload}, _from, state) do
    {:reply, failing(fn -> {:ok, take(state, upload)} end), state}
  end

  def handle_call({:remove, removal}, _from, state) do
    {:reply, failing(fn -> drop(state.dir, removal) end), state}
  end

  # A folder that can't be made, read or written is a failure with its cause, logged (Kotlin's 500)
  defp failing(fun) do
    fun.()
  rescue
    e ->
      Logger.error("Game icons failed: #{Exception.message(e)}")
      {:error, {:failed, Exception.message(e)}}
  end

  # The folder, made where it is missing: the gateway's own, which only it writes and its group (the tracker's user)
  # reads. Its rights set after it is made: a mode given to mkdir is cut by the process's umask
  defp made!(dir) do
    unless File.dir?(dir) do
      File.mkdir_p!(Path.dirname(dir))

      case File.mkdir(dir) do
        :ok -> File.chmod!(dir, @folder_mode)
        {:error, :eexist} -> :ok
        {:error, reason} -> raise File.Error, reason: reason, action: "make directory", path: dir
      end

      File.dir?(dir) or raise File.Error, reason: :enotdir, action: "make directory", path: dir
    end

    dir
  end

  defp prepared(dir) do
    problem =
      try do
        _ = made!(dir)
        access_problem(dir)
      rescue
        e -> "can't be made (#{inspect(e.__struct__)}: #{Exception.message(e)})"
      end

    if problem == nil do
      count = try_count(dir)
      Logger.info("Game icons in #{dir} (#{owner(dir)} #{mode(dir)}): #{count} icons")
      nil
    else
      Logger.error(
        "Game icons: #{dir} #{problem} by the gateway's user (#{owner(dir)} #{mode(dir)}): give it to the gateway's " <>
          "user (uid 1000), mode rwxr-x---"
      )

      "#{dir} #{problem}"
    end
  end

  defp access_problem(dir) do
    case {File.stat(dir), File.ls(dir)} do
      {{:ok, %File.Stat{access: access}}, {:ok, _names}} when access in [:read, :none] -> "can't be written"
      {{:ok, %File.Stat{}}, {:ok, _names}} -> nil
      _ -> "can't be read"
    end
  end

  defp try_count(dir) do
    length(read!(dir).icons)
  rescue
    _ -> 0
  end

  defp owner(dir) do
    case File.stat(dir) do
      {:ok, %File.Stat{uid: uid, gid: gid}} -> "uid #{uid}, gid #{gid}"
      {:error, _reason} -> "?"
    end
  end

  defp mode(dir) do
    case File.stat(dir) do
      {:ok, %File.Stat{mode: mode}} -> "0" <> Integer.to_string(Bitwise.band(mode, 0o777), 8)
      {:error, _reason} -> "?"
    end
  end

  # The index; none while there is no index.json yet. One that doesn't read is logged and taken as none
  defp read!(dir) do
    _ = made!(dir)

    with %{} <- SharedFolder.file(dir, "index.json"),
         {:ok, text} <- SharedFolder.read_text(dir, "index.json", @max_index),
         {:ok, index} <- GameIconIndex.from_json(text) do
      index
    else
      nil ->
        %GameIconIndex{}

      {:error, why} ->
        Logger.warning("Could not read #{Path.join(dir, "index.json")}: #{inspect(why)}")
        %GameIconIndex{}
    end
  end

  defp write!(dir, %GameIconIndex{icons: icons}) do
    sorted = %GameIconIndex{icons: sorted(icons)}
    ok!(SharedFolder.write(dir, "index.json", GameIconIndex.to_json(sorted)), "index.json")
    sorted
  end

  defp sorted(icons), do: Enum.sort_by(icons, &String.downcase(&1.game))

  defp ok!(:ok, _name), do: :ok
  defp ok!({:error, reason}, name), do: raise("#{name} can't be written: #{inspect(reason)}")

  defp take(state, upload) do
    with {:ok, game} <- game_name(upload.game),
         {:ok, bytes} <- decoded(upload.base64),
         {:ok, icon} <- check(game, bytes, state.clock) do
      index = store!(state.dir, icon, bytes)
      Logger.info("Game icon of #{game}: #{icon.file} (#{icon.width}x#{icon.height}, #{icon.size} bytes)")
      %GameIconResult{icons: index.icons}
    else
      {:error, why} -> %GameIconResult{icons: read!(state.dir).icons, error: why}
    end
  end

  defp decoded(base64) do
    if byte_size(base64) > div(GameIcon.max_bytes(), 3) * 4 + 4 do
      {:error, too_large()}
    else
      case Base.decode64(base64, padding: false) do
        {:ok, bytes} -> {:ok, bytes}
        :error -> {:error, "It is not base64"}
      end
    end
  end

  defp store!(dir, icon, bytes) do
    before = read!(dir)
    ok!(SharedFolder.write(dir, icon.file, bytes), icon.file)
    after_upload = write!(dir, %GameIconIndex{icons: Enum.reject(before.icons, &(&1.game == icon.game)) ++ [icon]})
    # The one replaced goes, unless another game has the very same picture
    new_file = icon.file

    case Enum.find(before.icons, &(&1.game == icon.game)) do
      %GameIcon{file: old} when old != new_file -> drop_unused(dir, old, after_upload)
      _ -> :ok
    end

    after_upload
  end

  defp drop_unused(dir, file, index) do
    # A picture that can't go just stays, unused (Kotlin's runCatching)
    _ = if not Enum.any?(index.icons, &(&1.file == file)), do: SharedFolder.delete(dir, file)
    :ok
  end

  defp drop(dir, %GameIconRemoval{game: game}) do
    before = read!(dir)

    case Enum.find(before.icons, &(&1.game == game)) do
      nil ->
        {:error, {:refused, "#{ConnectionLimits.printable(game)} has no icon"}}

      icon ->
        index = write!(dir, %GameIconIndex{icons: List.delete(before.icons, icon)})
        :ok = drop_unused(dir, icon.file, index)
        Logger.info("Game icon of #{icon.game} removed")
        {:ok, index}
    end
  end

  @doc "`name` as a game's name: trimmed, not empty, not too long, nothing unprintable; else why not."
  @spec game_name(String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def game_name(name) do
    game = String.trim(name)

    cond do
      game == "" ->
        {:error, "Name the game"}

      utf16_length(game) > GameIcon.max_name() ->
        {:error, "A game's name has at most #{GameIcon.max_name()} characters"}

      Regex.match?(~r/[\x{00}-\x{1F}\x{7F}-\x{9F}]/u, game) ->
        {:error, "A game's name has no control characters"}

      true ->
        {:ok, game}
    end
  end

  # Its length as Kotlin counts it (UTF-16 units)
  defp utf16_length(text), do: text |> :unicode.characters_to_binary(:utf8, :utf16) |> byte_size() |> div(2)

  @doc "`bytes` as `game`'s icon: checked, and named by its hash; or the reason it isn't taken."
  @spec check(String.t(), binary(), (-> integer())) :: {:ok, GameIcon.t()} | {:error, String.t()}
  def check(game, bytes, clock) do
    with :ok <- if(byte_size(bytes) > GameIcon.max_bytes(), do: {:error, too_large()}, else: :ok),
         {:ok, info} <- image(bytes),
         :ok <- if(complete?(bytes, info.type), do: :ok, else: {:error, "The image is incomplete or damaged"}),
         :ok <- edges(info) do
      hash = :sha256 |> :crypto.hash(bytes) |> Base.encode16(case: :lower) |> binary_part(0, 32)

      {:ok,
       %GameIcon{
         game: game,
         file: "#{hash}.#{info.ending}",
         type: info.type,
         width: info.width,
         height: info.height,
         size: byte_size(bytes),
         hash: hash,
         uploaded_at: clock.()
       }}
    end
  end

  defp image(bytes) do
    case ImageHeaders.info(bytes) do
      nil -> {:error, "It is no PNG, JPEG, GIF or WebP image"}
      info -> {:ok, info}
    end
  end

  defp edges(%{width: width, height: height}) do
    {min, max} = {GameIcon.min_edge(), GameIcon.max_edge()}

    if width in min..max and height in min..max do
      :ok
    else
      {:error, "It is #{width}x#{height} pixels: from #{min} to #{max} each way are taken"}
    end
  end

  defp too_large, do: "It is larger than #{div(GameIcon.max_bytes(), 1024 * 1024)} MB"

  @doc """
  Whether `bytes`, an image of `type` by its header, holds together to its end: a PNG's last chunk is `IEND`, a JPEG
  ends with its EOI marker (`FF D9`), a GIF with its trailer (`3B`), a WebP's RIFF size is the file's. What follows an
  image's end (a script or an archive appended) or a cut-off file is not taken.
  """
  @spec complete?(binary(), String.t()) :: boolean()
  def complete?(bytes, "image/png") do
    n = byte_size(bytes)
    n >= 20 and binary_part(bytes, n - 8, 4) == "IEND" and png_chunks?(bytes, 8)
  end

  def complete?(bytes, "image/jpeg") do
    n = byte_size(bytes)
    n >= 4 and binary_part(bytes, n - 2, 2) == <<0xFF, 0xD9>>
  end

  def complete?(bytes, "image/gif") do
    n = byte_size(bytes)
    n >= 14 and binary_part(bytes, n - 1, 1) == <<0x3B>>
  end

  def complete?(<<"RIFF", size::little-32, _::binary>> = bytes, "image/webp"),
    do: byte_size(bytes) >= 12 and size + 8 == byte_size(bytes)

  def complete?(_bytes, _type), do: false

  # A PNG's chunks, after its signature, follow each other by their lengths to IEND, the last one, at its end
  defp png_chunks?(bytes, at) when at + 12 <= byte_size(bytes) do
    <<_::binary-size(^at), length::32, type::binary-size(4), _::binary>> = bytes
    next = at + 12 + length

    cond do
      next > byte_size(bytes) -> false
      type == "IEND" -> next == byte_size(bytes)
      true -> png_chunks?(bytes, next)
    end
  end

  defp png_chunks?(_bytes, _at), do: false
end
