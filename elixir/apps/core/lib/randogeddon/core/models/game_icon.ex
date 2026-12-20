defmodule Randogeddon.Core.Models.GameIcon do
  @moduledoc """
  A game's icon as the gateway keeps it (shared's GameIcons.kt `GameIcon`): the game by its name as the sessions have
  it, its file in `gameicons/` (`<hash>.<ending>`, named by the gateway, never by an upload), its media type told by
  its first bytes, its size in pixels and bytes, the start of its SHA-256 (its version, for a browser's cache) and
  when it was uploaded (epoch ms). The limits of an icon (shared's `GAME_ICON_*`, `GAME_NAME_MAX`) are here too.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:game, :file, :type, :width, :height, :size, :hash]
  defstruct [:game, :file, :type, :width, :height, :size, :hash, uploaded_at: 0]

  @type t :: %__MODULE__{
          game: String.t(),
          file: String.t(),
          type: String.t(),
          width: integer(),
          height: integer(),
          size: integer(),
          hash: String.t(),
          uploaded_at: integer()
        }

  @doc "The largest icon taken (bytes; shared's `GAME_ICON_MAX_BYTES`)."
  @spec max_bytes() :: pos_integer()
  def max_bytes, do: 4 * 1024 * 1024

  @doc "An icon's largest edge in pixels (shared's `GAME_ICON_MAX_EDGE`)."
  @spec max_edge() :: pos_integer()
  def max_edge, do: 2048

  @doc "An icon's smallest edge in pixels (shared's `GAME_ICON_MIN_EDGE`)."
  @spec min_edge() :: pos_integer()
  def min_edge, do: 16

  @doc "The longest game name (shared's `GAME_NAME_MAX`)."
  @spec max_name() :: pos_integer()
  def max_name, do: 200

  @doc "Its fields as `ApiJson` writes them (`uploadedAt` a `Long`), for an object it is part of."
  @spec to_map(t()) :: ApiJson.object()
  def to_map(%__MODULE__{} = icon) do
    %{
      "game" => icon.game,
      "file" => icon.file,
      "type" => icon.type,
      "width" => icon.width,
      "height" => icon.height,
      "size" => icon.size,
      "hash" => icon.hash,
      "uploadedAt" => icon.uploaded_at
    }
  end

  @doc "One read from a value of an object it is part of."
  @spec from_value(term()) :: {:ok, t()} | {:error, String.t()}
  def from_value(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, game} <- ApiJson.string(object, "game", :required),
         {:ok, file} <- ApiJson.string(object, "file", :required),
         {:ok, type} <- ApiJson.string(object, "type", :required),
         {:ok, width} <- ApiJson.integer(object, "width", :required),
         {:ok, height} <- ApiJson.integer(object, "height", :required),
         {:ok, size} <- ApiJson.integer(object, "size", :required),
         {:ok, hash} <- ApiJson.string(object, "hash", :required),
         {:ok, uploaded_at} <- ApiJson.integer(object, "uploadedAt", 0, 64) do
      {:ok,
       %__MODULE__{
         game: game,
         file: file,
         type: type,
         width: width,
         height: height,
         size: size,
         hash: hash,
         uploaded_at: uploaded_at
       }}
    end
  end
end
