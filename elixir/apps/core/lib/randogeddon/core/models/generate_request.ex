defmodule Randogeddon.Core.Models.GenerateRequest do
  @moduledoc """
  `POST /internal/sessions/{id}/generate`: generate a session's seed from these YAMLs; a Lockageddon slot is added from
  `locked`, `sync_locks` and the keys' settings. The plando modules are their names as Generate.py takes them, in the
  order they came, each once; only the four there are. `versions`: an older APWorld for a game, by its SHA-256. Its sample:
  contract/gateway/generate_request.json.

  `keys_per_slot` is a map: its order is lost, which the Lockageddon YAML doesn't depend on.
  """

  alias Randogeddon.Core.ApiJson

  @plando ~w(bosses connections texts items)
  @default_plando ~w(bosses connections texts)

  @enforce_keys [:yamls, :ap_version]
  defstruct yamls: [],
            locked: [],
            early_keys: false,
            sync_locks: [],
            keys: %{min: 1, max: 1},
            keys_per_slot: %{},
            progression_balancing: 50,
            accessibility: "full",
            ap_version: nil,
            games: [],
            versions: %{},
            plando: @default_plando,
            skip_balancing: false,
            race: false

  @typedoc "A player's YAML as uploaded."
  @type yaml :: %{file_name: String.t(), content: String.t()}

  @typedoc "How many keys a locked world gets: a fixed number (both the same) or a range."
  @type key_range :: %{min: integer(), max: integer()}

  @type t :: %__MODULE__{
          yamls: [yaml()],
          locked: [String.t()],
          early_keys: boolean(),
          sync_locks: [[String.t()]],
          keys: key_range(),
          keys_per_slot: %{optional(String.t()) => key_range()},
          progression_balancing: integer(),
          accessibility: String.t(),
          ap_version: String.t(),
          games: [String.t()],
          versions: %{optional(String.t()) => String.t()},
          plando: [String.t()],
          skip_balancing: boolean(),
          race: boolean()
        }

  @doc "Archipelago's plando modules, in their order (`PlandoModule`'s)."
  @spec plando_modules() :: [String.t()]
  def plando_modules, do: @plando

  @doc "As `ApiJson` writes it: every field, its defaults too."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = request) do
    ApiJson.encode_object(%{
      "yamls" => Enum.map(request.yamls, &%{"fileName" => &1.file_name, "content" => &1.content}),
      "locked" => request.locked,
      "earlyKeys" => request.early_keys,
      "syncLocks" => request.sync_locks,
      "keys" => range_json(request.keys),
      "keysPerSlot" => Map.new(request.keys_per_slot, fn {slot, range} -> {slot, range_json(range)} end),
      "progressionBalancing" => request.progression_balancing,
      "accessibility" => request.accessibility,
      "apVersion" => request.ap_version,
      "games" => request.games,
      "versions" => request.versions,
      "plando" => request.plando,
      "skipBalancing" => request.skip_balancing,
      "race" => request.race
    })
  end

  defp range_json(%{min: min, max: max}), do: %{"min" => min, "max" => max}

  @doc "As `ApiJson` reads it: unknown keys ignored, the types strictly."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, yamls} <- ApiJson.list(object, "yamls", :required, &yaml/1),
         {:ok, locked} <- ApiJson.list(object, "locked", [], &ApiJson.string_value/1),
         {:ok, early_keys} <- ApiJson.boolean(object, "earlyKeys", false),
         {:ok, sync_locks} <- ApiJson.list(object, "syncLocks", [], &names/1),
         {:ok, keys} <- keys(object),
         {:ok, keys_per_slot} <- ApiJson.map(object, "keysPerSlot", %{}, &key_range/1),
         {:ok, balancing} <- ApiJson.integer(object, "progressionBalancing", 50),
         {:ok, accessibility} <- ApiJson.string(object, "accessibility", "full"),
         {:ok, ap_version} <- ApiJson.string(object, "apVersion", :required),
         {:ok, games} <- ApiJson.list(object, "games", [], &ApiJson.string_value/1),
         {:ok, versions} <- ApiJson.string_map(object, "versions", %{}),
         {:ok, plando} <- ApiJson.list(object, "plando", @default_plando, &plando_module/1),
         {:ok, skip_balancing} <- ApiJson.boolean(object, "skipBalancing", false),
         {:ok, race} <- ApiJson.boolean(object, "race", false) do
      {:ok,
       %__MODULE__{
         yamls: yamls,
         locked: locked,
         early_keys: early_keys,
         sync_locks: sync_locks,
         keys: keys,
         keys_per_slot: keys_per_slot,
         progression_balancing: balancing,
         accessibility: accessibility,
         ap_version: ap_version,
         games: games,
         versions: versions,
         plando: Enum.uniq(plando),
         skip_balancing: skip_balancing,
         race: race
       }}
    end
  end

  defp yaml(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, file_name} <- ApiJson.string(object, "fileName", :required),
         {:ok, content} <- ApiJson.string(object, "content", :required) do
      {:ok, %{file_name: file_name, content: content}}
    end
  end

  defp names(value) do
    if is_list(value) and Enum.all?(value, &is_binary/1), do: {:ok, value}, else: {:error, "not a list of strings"}
  end

  defp keys(object) do
    case Map.fetch(object, "keys") do
      {:ok, value} -> key_range(value)
      :error -> {:ok, %{min: 1, max: 1}}
    end
  end

  # KeyRange: max defaults to min
  defp key_range(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, min} <- ApiJson.integer(object, "min", :required),
         {:ok, max} <- ApiJson.integer(object, "max", min) do
      {:ok, %{min: min, max: max}}
    end
  end

  defp plando_module(value) when value in @plando, do: {:ok, value}
  defp plando_module(_value), do: {:error, "not a plando module"}
end
