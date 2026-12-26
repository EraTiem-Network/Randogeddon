defmodule Randogeddon.Tracker.Sessions.PackFiles do
  @moduledoc """
  The tracker packs the gateway prepared, as the tracker reads them (TrackerPacks.kt's `TrackerPackFiles`): from the
  data directory (`trackerpacks/<id>/pack.json`, mounted read-only), each file again only once it changed, so a slot's
  map costs no call to the gateway. A pack whose file doesn't read (or is larger than 64 MiB, a link, or another pack's
  than its directory's) is left out. The pack in use for a game: the first by ID.

  The files are kept by `Randogeddon.Tracker.Sessions.SharedFiles`, a pack in parts: what the pack's own logic needs of
  it (`:logic`: without its places and item layouts, asked for every few seconds), the whole (`:whole`, for a slot's
  map) and where its images are. An image is read from its pack's directory by the name the pack's file gives it (in
  `maps/` or `items/`, nothing more), never by a name from a request: a request only gives its index.
  """

  require Logger

  alias Randogeddon.Core.Models.PreparedPack
  alias Randogeddon.Tracker.Sessions.SharedFiles

  # The largest pack.json, map image and item image sheet read (the gateway makes none larger)
  @max_pack 64 * 1024 * 1024
  @max_image 32 * 1024 * 1024
  @max_sheet 16 * 1024 * 1024

  @typedoc "Where the packs are: the process that keeps their files, and their directory (`in_data/2`)."
  @type t :: {atom(), Path.t()}

  @typedoc "How much of a pack: what the pack's own logic needs of it, or the whole."
  @type part :: :logic | :whole

  @typedoc "Which of a pack's images: its maps' or its item image sheets."
  @type kind :: :maps | :sheets

  @typedoc "An image: its bytes, its media type, and its hash (its ETag)."
  @type image :: %{bytes: binary(), type: String.t(), hash: String.t()}

  @doc "The packs in the data directory `data_dir`, their files kept by `files`."
  @spec in_data(atom(), Path.t()) :: t()
  def in_data(files \\ SharedFiles, data_dir), do: {files, Path.join(data_dir, "trackerpacks")}

  @doc "The packs in use, by game, each as the pack's own logic needs it."
  @spec in_use(t()) :: %{optional(String.t()) => PreparedPack.t()}
  def in_use(packs) do
    for {game, dir} <- games(packs), pack = part(packs, dir, :logic), into: %{}, do: {game, pack}
  end

  @doc "The pack in use for `game`; `nil`: none."
  @spec of_game(t(), String.t(), part()) :: PreparedPack.t() | nil
  def of_game(packs, game, part) do
    case dir_of(packs, game) do
      nil -> nil
      dir -> part(packs, dir, part)
    end
  end

  @doc """
  The image `index` (from 0) of the pack in use for `game`, of its maps or its item image sheets; `nil`: no such pack or
  image, or its file isn't a regular one of the pack's (a name that leads elsewhere, a link, one too large).
  """
  @spec image(t(), String.t(), kind(), integer()) :: image() | nil
  def image(_packs, _game, _kind, index) when index < 0, do: nil

  def image({files, root} = packs, game, kind, index) do
    with dir when dir != nil <- dir_of(packs, game),
         %{^kind => images} <- part(packs, dir, :images),
         %{name: name} = image <- Enum.at(images, index),
         bytes when is_binary(bytes) <- bytes(files, Path.join([root, dir, name]), kind) do
      %{bytes: bytes, type: image.type, hash: image.hash}
    else
      _none -> nil
    end
  end

  defp bytes(files, path, kind) do
    max = if kind == :maps, do: @max_image, else: @max_sheet
    SharedFiles.part(files, path, max, :bytes, &%{bytes: &1})
  end

  @doc "A pack's directory name, as the gateway makes them."
  @spec pack_id?(String.t()) :: boolean()
  def pack_id?(name), do: Regex.match?(~r/\A[A-Za-z0-9][A-Za-z0-9._-]{0,119}\z/, name)

  # The directory of the pack in use for each game (a directory has its pack's ID as its name)
  defp games({_files, root} = packs) do
    root
    |> dirs()
    |> Enum.sort()
    |> Enum.reduce(%{}, fn dir, games ->
      case part(packs, dir, :head) do
        %{in_use: true, game: game} when is_binary(game) -> Map.put_new(games, game, dir)
        _not_in_use -> games
      end
    end)
  end

  defp dir_of(packs, game), do: packs |> games() |> Map.get(game)

  defp dirs(root) do
    case File.ls(root) do
      {:ok, names} -> Enum.filter(names, &(pack_id?(&1) and directory?(Path.join(root, &1))))
      {:error, _none} -> []
    end
  end

  defp directory?(path), do: match?({:ok, %File.Stat{type: :directory}}, File.lstat(path))

  defp part({files, root}, dir, part),
    do: SharedFiles.part(files, Path.join([root, dir, "pack.json"]), @max_pack, part, &read(&1, dir))

  defp read(text, dir) do
    case PreparedPack.from_json(text) do
      {:ok, %PreparedPack{id: ^dir} = pack} ->
        %{head: %{game: pack.game, in_use: pack.in_use}, logic: logic(pack), whole: pack, images: images(pack)}

      {:ok, %PreparedPack{}} ->
        %{}

      {:error, why} ->
        Logger.warning("Could not read the tracker pack #{dir}: #{why}")
        %{}
    end
  end

  defp logic(pack), do: %{pack | maps: Enum.map(pack.maps, &%{&1 | places: []}), items: nil, notes: []}

  # Each image's file, by its index; `nil` for a map without one, and for a name that leads elsewhere
  defp images(pack) do
    sheets = if pack.items, do: pack.items.sheets, else: []

    %{
      maps: Enum.map(pack.maps, &file(&1.image, "maps", &1.type || "application/octet-stream", &1.hash)),
      sheets: Enum.map(sheets, &file(&1.file, "items", &1.type, &1.hash))
    }
  end

  defp file(nil, _folder, _type, _hash), do: nil

  defp file(name, folder, type, hash) do
    if String.starts_with?(name, folder <> "/") and Regex.match?(~r{\A[a-z]+/[A-Za-z0-9][A-Za-z0-9._-]*\z}, name),
      do: %{name: name, type: type, hash: if(hash in [nil, ""], do: name, else: hash)}
  end
end
