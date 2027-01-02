defmodule Randogeddon.Core.Models.ReleaseInfo do
  @moduledoc """
  One Archipelago release of the gateway: its games (each with where it comes from: the release itself, an APWorld put
  on the server by hand, one uploaded; its APWorld's file and its Python module, to find it in an error; the file, a
  ROM, without which it can't be generated, where the gateway hasn't got it), the APWorlds that didn't load, and `error`
  where the games couldn't be listed (Python failed). Part of `Randogeddon.Core.Models.ArchipelagoInfo`.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:version]
  defstruct [:version, games: [], failed: [], error: nil]

  @typedoc "Where a game of a release comes from."
  @type source :: :bundled | :manual | :uploaded

  @typedoc "A game a release can generate and serve."
  @type game :: %{
          game: String.t(),
          source: source(),
          apworld: String.t() | nil,
          module: String.t() | nil,
          needs_file: String.t() | nil
        }

  @typedoc "An APWorld that didn't load, and why, as Archipelago says: `name` the game or file."
  @type failed :: %{name: String.t(), reason: String.t()}

  @type t :: %__MODULE__{version: String.t(), games: [game()], failed: [failed()], error: String.t() | nil}

  @sources %{"bundled" => :bundled, "manual" => :manual, "uploaded" => :uploaded}

  @doc ~s{A source as JSON has it (`"bundled"`, `"manual"`, `"uploaded"`).}
  @spec source_name(source()) :: String.t()
  def source_name(source) when source in [:bundled, :manual, :uploaded], do: Atom.to_string(source)

  @doc "A source read from its JSON name."
  @spec source(term()) :: {:ok, source()} | {:error, String.t()}
  def source(value) do
    case Map.fetch(@sources, value) do
      {:ok, source} -> {:ok, source}
      :error -> {:error, "source: not a source"}
    end
  end

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = release), do: ApiJson.encode(to_map(release))

  @doc "Its fields as `ApiJson` writes them, for an object it is part of."
  @spec to_map(t()) :: ApiJson.object()
  def to_map(%__MODULE__{} = release) do
    ApiJson.compact(%{
      "version" => release.version,
      "games" => Enum.map(release.games, &game_map/1),
      "failed" => Enum.map(release.failed, &%{"name" => &1.name, "reason" => &1.reason}),
      "error" => release.error
    })
  end

  defp game_map(game) do
    ApiJson.compact(%{
      "game" => game.game,
      "source" => source_name(game.source),
      "apworld" => game.apworld,
      "module" => game.module,
      "needsFile" => game.needs_file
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
         {:ok, version} <- ApiJson.string(object, "version", :required),
         {:ok, games} <- ApiJson.list(object, "games", [], &game/1),
         {:ok, failed} <- ApiJson.list(object, "failed", [], &failed/1),
         {:ok, error} <- ApiJson.optional_string(object, "error") do
      {:ok, %__MODULE__{version: version, games: games, failed: failed, error: error}}
    end
  end

  defp game(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, game} <- ApiJson.string(object, "game", :required),
         {:ok, source} <- source(Map.get(object, "source")),
         {:ok, apworld} <- ApiJson.optional_string(object, "apworld"),
         {:ok, module} <- ApiJson.optional_string(object, "module"),
         {:ok, needs_file} <- ApiJson.optional_string(object, "needsFile") do
      {:ok, %{game: game, source: source, apworld: apworld, module: module, needs_file: needs_file}}
    end
  end

  defp failed(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, name} <- ApiJson.string(object, "name", :required),
         {:ok, reason} <- ApiJson.string(object, "reason", :required) do
      {:ok, %{name: name, reason: reason}}
    end
  end
end
