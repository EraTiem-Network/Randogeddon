defmodule Randogeddon.Core.Stores.GameIcons do
  @moduledoc "The games' icons with their pictures, one per game. The tracker's alone."

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Models.GameIcon

  @endings %{"image/png" => "png", "image/jpeg" => "jpg", "image/gif" => "gif", "image/webp" => "webp"}

  @all "SELECT game, hash, type, width, height, octet_length(image), uploaded_at FROM game_icons"
  @insert "INSERT INTO game_icons (game, hash, type, width, height, uploaded_at, image) " <>
            "VALUES ($1, $2, $3, $4, $5, $6, $7) ON CONFLICT (game) DO "
  @replace @insert <>
             "UPDATE SET hash = EXCLUDED.hash, type = EXCLUDED.type, width = EXCLUDED.width, " <>
             "height = EXCLUDED.height, uploaded_at = EXCLUDED.uploaded_at, image = EXCLUDED.image"

  @doc "Every icon, by game without regard to case."
  @spec all() :: [GameIcon.t()]
  def all do
    fn -> Database.rows(@all) end
    |> Database.transaction()
    |> Enum.map(&icon/1)
    |> Enum.sort_by(&String.downcase(&1.game))
  end

  defp icon([game, hash, type, width, height, size, uploaded_at]) do
    %GameIcon{
      game: game,
      file: "#{hash}.#{Map.fetch!(@endings, type)}",
      type: type,
      width: width,
      height: height,
      size: size,
      hash: hash,
      uploaded_at: uploaded_at
    }
  end

  @doc "The picture whose hash is `hash`; `nil`: no game's."
  @spec image(String.t()) :: %{bytes: binary(), type: String.t(), hash: String.t()} | nil
  def image(hash) do
    fn -> Database.rows("SELECT type, image FROM game_icons WHERE hash = $1 LIMIT 1", [hash]) end
    |> Database.transaction()
    |> case do
      [[type, bytes]] -> %{bytes: bytes, type: type, hash: hash}
      [] -> nil
    end
  end

  @doc "`icon` with its picture as its game's, in place of the one it had."
  @spec put(GameIcon.t(), binary()) :: :ok
  def put(%GameIcon{} = icon, bytes), do: write(@replace, icon, bytes)

  @doc "As `put/2`, but a game that has an icon keeps it."
  @spec add(GameIcon.t(), binary()) :: :ok
  def add(%GameIcon{} = icon, bytes), do: write(@insert <> "NOTHING", icon, bytes)

  defp write(statement, icon, bytes) do
    Database.transaction(fn ->
      values = [icon.game, icon.hash, icon.type, icon.width, icon.height, icon.uploaded_at, bytes]
      _ = Database.rows(statement, values)
      :ok
    end)
  end

  @doc "Removes `game`'s icon; `false`: it had none."
  @spec remove(String.t()) :: boolean()
  def remove(game) do
    Database.transaction(fn -> Database.rows("DELETE FROM game_icons WHERE game = $1 RETURNING 1", [game]) != [] end)
  end
end
