defmodule Randogeddon.Core.Models.SeedInfo do
  @moduledoc """
  What the gateway found in an uploaded seed, kept under `token` for an hour to become a session's (shared's Seeds.kt
  `SeedInfo`, with `SeedSlot`): the seed's name, the `release` that serves it and the Archipelago it was
  `generated_with`, its players' slots, whether it brings a `spoiler` log, and how many `files` for the players it
  has. Its sample: contract/gateway/seed_info.json.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:token, :seed_name, :release, :generated_with, :slots]
  defstruct [:token, :seed_name, :release, :generated_with, :slots, spoiler: false, files: 0]

  @typedoc "A player's slot of the seed (shared's `SeedSlot`)."
  @type slot :: %{name: String.t(), game: String.t()}

  @type t :: %__MODULE__{
          token: String.t(),
          seed_name: String.t(),
          release: String.t(),
          generated_with: String.t(),
          slots: [slot()],
          spoiler: boolean(),
          files: integer()
        }

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = info) do
    ApiJson.encode_object(%{
      "token" => info.token,
      "seedName" => info.seed_name,
      "release" => info.release,
      "generatedWith" => info.generated_with,
      "slots" => Enum.map(info.slots, &%{"name" => &1.name, "game" => &1.game}),
      "spoiler" => info.spoiler,
      "files" => info.files
    })
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, token} <- ApiJson.string(object, "token", :required),
         {:ok, seed_name} <- ApiJson.string(object, "seedName", :required),
         {:ok, release} <- ApiJson.string(object, "release", :required),
         {:ok, generated_with} <- ApiJson.string(object, "generatedWith", :required),
         {:ok, slots} <- ApiJson.list(object, "slots", :required, &slot/1),
         {:ok, spoiler} <- ApiJson.boolean(object, "spoiler", false),
         {:ok, files} <- ApiJson.integer(object, "files", 0) do
      {:ok,
       %__MODULE__{
         token: token,
         seed_name: seed_name,
         release: release,
         generated_with: generated_with,
         slots: slots,
         spoiler: spoiler,
         files: files
       }}
    end
  end

  defp slot(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, name} <- ApiJson.string(object, "name", :required),
         {:ok, game} <- ApiJson.string(object, "game", :required) do
      {:ok, %{name: name, game: game}}
    end
  end
end
