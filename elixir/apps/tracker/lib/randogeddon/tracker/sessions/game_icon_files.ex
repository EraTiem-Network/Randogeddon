defmodule Randogeddon.Tracker.Sessions.GameIconFiles do
  @moduledoc """
  The games' icons the gateway keeps, read from its data directory (GameIcons.kt's `GameIconFiles`;
  `gameicons/index.json`, mounted read-only), the index and each picture kept by
  `Randogeddon.Tracker.Sessions.SharedFiles` until they change. A picture is found by its hash in the index and read by
  the file name the index gives it, never by a name from a request.
  """

  require Logger

  alias Randogeddon.Core.Models.GameIcon
  alias Randogeddon.Core.Models.GameIconIndex
  alias Randogeddon.Tracker.Sessions.PackFiles
  alias Randogeddon.Tracker.Sessions.SharedFiles

  @max_index 4 * 1024 * 1024

  # The media types an icon is served as: only the images the gateway takes
  @types ["image/png", "image/jpeg", "image/gif", "image/webp"]

  @doc "Every icon there is now; none while there is no index (or it doesn't read)."
  @spec all(atom(), Path.t()) :: [GameIcon.t()]
  def all(files \\ SharedFiles, data_dir) do
    case SharedFiles.part(files, path(data_dir, "index.json"), @max_index, :icons, &read/1) do
      nil -> []
      icons -> icons
    end
  end

  defp read(text) do
    case GameIconIndex.from_json(text) do
      {:ok, index} ->
        %{icons: index.icons}

      {:error, why} ->
        Logger.warning("Could not read the game icons' index: #{why}")
        %{}
    end
  end

  @doc """
  The picture of the icon whose hash is `hash`; `nil`: none, or its file isn't a regular one in `gameicons/` of a name
  and type the gateway gives (a link, one too large).
  """
  @spec image(atom(), Path.t(), String.t()) :: PackFiles.image() | nil
  def image(files \\ SharedFiles, data_dir, hash) do
    with %GameIcon{} = icon <- files |> all(data_dir) |> Enum.find(&(&1.hash == hash)),
         true <- icon.type in @types and Regex.match?(~r/\A[0-9a-f]{16,64}\.(png|jpg|gif|webp)\z/, icon.file),
         file = path(data_dir, icon.file),
         bytes when is_binary(bytes) <- SharedFiles.part(files, file, GameIcon.max_bytes(), :bytes, &bytes/1) do
      %{bytes: bytes, type: icon.type, hash: icon.hash}
    else
      _none -> nil
    end
  end

  defp bytes(bytes), do: %{bytes: bytes}

  defp path(data_dir, name), do: Path.join([data_dir, "gameicons", name])
end
