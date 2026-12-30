defmodule Randogeddon.Tracker.Sessions.PackFiles do
  @moduledoc """
  The tracker packs the gateway prepared, as the tracker reads them: from the database
  (`Randogeddon.Core.Stores.PreparedPacks`), each again only once it changed, so a slot's map costs no call to the
  gateway. A pack that doesn't read (or is another's than its ID) is left out. The pack in use for a game: the first by
  ID.

  The files are kept by `Randogeddon.Tracker.Sessions.SharedFiles` (`t:t/0`), a pack in parts: what the pack's own logic
  needs of it (`:logic`: without its places and item layouts, asked for every few seconds), the whole (`:whole`, for a
  slot's map) and its images' names. An image is read by the name the pack gives it (in `maps/` or `items/`, nothing
  more), never by a name from a request: a request only gives its index.
  """

  require Logger

  alias Randogeddon.Core.Models.PreparedPack
  alias Randogeddon.Core.Stores.PreparedPacks
  alias Randogeddon.Tracker.Sessions.SharedFiles

  @typedoc "The process that keeps the packs' files."
  @type t :: atom()

  @typedoc "How much of a pack: what the pack's own logic needs of it, or the whole."
  @type part :: :logic | :whole

  @typedoc "Which of a pack's images: its maps' or its item image sheets."
  @type kind :: :maps | :sheets

  @typedoc "An image: its bytes, its media type, and its hash (its ETag)."
  @type image :: %{bytes: binary(), type: String.t(), hash: String.t()}

  @doc "The packs in use, by game, each as the pack's own logic needs it."
  @spec in_use(t()) :: %{optional(String.t()) => PreparedPack.t()}
  def in_use(files) do
    for {game, head} <- games(files), pack = part(files, head, :logic), into: %{}, do: {game, pack}
  end

  @doc "The pack in use for `game`; `nil`: none."
  @spec of_game(t(), String.t(), part()) :: PreparedPack.t() | nil
  def of_game(files, game, part) do
    with {_id, _hash} = head <- games(files)[game], do: part(files, head, part)
  end

  @doc """
  The image `index` (from 0) of the pack in use for `game`, of its maps or its item image sheets; `nil`: no such pack or
  image, or its name leads elsewhere.
  """
  @spec image(t(), String.t(), kind(), integer()) :: image() | nil
  def image(_files, _game, _kind, index) when index < 0, do: nil

  def image(files, game, kind, index) do
    with {id, _hash} = head <- games(files)[game],
         %{^kind => images} <- part(files, head, :images),
         %{name: name} = image <- Enum.at(images, index),
         bytes when is_binary(bytes) <- SharedFiles.part(files, {id, name}, :bytes, fn -> bytes(id, name) end) do
      %{bytes: bytes, type: image.type, hash: image.hash}
    else
      _none -> nil
    end
  end

  # An image's name has its hash: another image is another name
  defp bytes(id, name) do
    with bytes when is_binary(bytes) <- PreparedPacks.image(id, name), do: %{bytes: bytes}
  end

  # The pack in use for each game: its ID and its hash
  defp games(files) do
    PreparedPacks.heads()
    |> Enum.sort()
    |> Enum.reduce(%{}, fn head, games ->
      case part(files, head, :head) do
        %{in_use: true, game: game} when is_binary(game) -> Map.put_new(games, game, head)
        _not_in_use -> games
      end
    end)
  end

  defp part(files, {id, _hash} = head, part), do: SharedFiles.part(files, head, part, fn -> pack(id) end)

  defp pack(id) do
    with json when is_binary(json) <- PreparedPacks.json(id), do: read(json, id)
  end

  defp read(json, id) do
    case PreparedPack.from_json(json) do
      {:ok, %PreparedPack{id: ^id} = pack} ->
        %{head: %{game: pack.game, in_use: pack.in_use}, logic: logic(pack), whole: pack, images: images(pack)}

      {:ok, %PreparedPack{}} ->
        %{}

      {:error, why} ->
        Logger.warning("Could not read the tracker pack #{id}: #{why}")
        %{}
    end
  end

  defp logic(pack), do: %{pack | maps: Enum.map(pack.maps, &%{&1 | places: []}), items: nil, notes: []}

  # Each image, by its index; `nil` for a map without one, and for a name that leads elsewhere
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
