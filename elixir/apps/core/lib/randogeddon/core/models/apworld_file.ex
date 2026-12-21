defmodule Randogeddon.Core.Models.ApworldFile do
  @moduledoc """
  An APWorld file of a release's library (shared's Apworlds.kt `ApworldFile`): uploaded in the admin panel, or put in
  `custom_worlds/` by hand (listed under every release); `from` the release it was copied from ("try with": not
  tested with `release`), its `size`, and what its `archipelago.json` says (its game, its own version, the oldest
  Archipelago it needs). Part of `Randogeddon.Core.Models.ArchipelagoInfo`.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.ReleaseInfo

  @enforce_keys [:file, :release, :source]
  defstruct [:file, :release, :source, from: nil, size: 0, game: nil, version: nil, minimum_ap: nil]

  @type t :: %__MODULE__{
          file: String.t(),
          release: String.t(),
          source: ReleaseInfo.source(),
          from: String.t() | nil,
          size: integer(),
          game: String.t() | nil,
          version: String.t() | nil,
          minimum_ap: String.t() | nil
        }

  @doc "As `ApiJson` writes it (`size` a `Long`)."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = file), do: ApiJson.encode(to_map(file))

  @doc "Its fields as `ApiJson` writes them, for an object it is part of."
  @spec to_map(t()) :: ApiJson.object()
  def to_map(%__MODULE__{} = file) do
    ApiJson.compact(%{
      "file" => file.file,
      "release" => file.release,
      "source" => ReleaseInfo.source_name(file.source),
      "from" => file.from,
      "size" => file.size,
      "game" => file.game,
      "version" => file.version,
      "minimumAp" => file.minimum_ap
    })
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text), do: from_value(object)
  end

  @doc "One read from a value of an object it is part of."
  @spec from_value(term()) :: {:ok, t()} | {:error, String.t()}
  def from_value(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, file} <- ApiJson.string(object, "file", :required),
         {:ok, release} <- ApiJson.string(object, "release", :required),
         {:ok, source} <- ReleaseInfo.source(Map.get(object, "source")),
         {:ok, from} <- ApiJson.optional_string(object, "from"),
         {:ok, size} <- ApiJson.integer(object, "size", 0, 64),
         {:ok, game} <- ApiJson.optional_string(object, "game"),
         {:ok, version} <- ApiJson.optional_string(object, "version"),
         {:ok, minimum_ap} <- ApiJson.optional_string(object, "minimumAp") do
      {:ok,
       %__MODULE__{
         file: file,
         release: release,
         source: source,
         from: from,
         size: size,
         game: game,
         version: version,
         minimum_ap: minimum_ap
       }}
    end
  end
end
