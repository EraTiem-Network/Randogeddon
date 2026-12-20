defmodule Randogeddon.Core.Models.ApworldResults do
  @moduledoc """
  What an APWorld upload (or a try) did (shared's Apworlds.kt `ApworldResults`, `ApworldResult`, `ApworldConflict`):
  one result per file, in their order: the games the file adds, or why it didn't load (`error`); or, with `conflict`,
  that it would replace something and wasn't added (sent again with `replace`, it is): a file of the same name in the
  library (`same_file`), and/or the uploaded `other_file` of its `game`. Its sample:
  contract/gateway/apworld_results.json.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:results]
  defstruct [:results]

  @typedoc "What an upload would replace (shared's `ApworldConflict`)."
  @type conflict :: %{same_file: boolean(), game: String.t() | nil, other_file: String.t() | nil}

  @typedoc "One file's result (shared's `ApworldResult`)."
  @type result :: %{
          file: String.t(),
          games: [String.t()],
          error: String.t() | nil,
          conflict: conflict() | nil
        }

  @type t :: %__MODULE__{results: [result()]}

  @doc "A file's result with its defaults (no games, no error, no conflict) and `fields` given."
  @spec result(String.t(), keyword()) :: result()
  def result(file, fields \\ []) do
    Map.merge(%{file: file, games: [], error: nil, conflict: nil}, Map.new(fields))
  end

  @doc "A conflict with its defaults (not the same file, no other game's file) and `fields` given."
  @spec conflict(keyword()) :: conflict()
  def conflict(fields \\ []), do: Map.merge(%{same_file: false, game: nil, other_file: nil}, Map.new(fields))

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{results: results}) do
    ApiJson.encode_object(%{"results" => Enum.map(results, &result_map/1)})
  end

  @doc "One result as `ApiJson` writes it (`POST /internal/apworlds/try` answers with one)."
  @spec result_json(result()) :: String.t()
  def result_json(result), do: ApiJson.encode(result_map(result))

  defp result_map(result) do
    ApiJson.compact(%{
      "file" => result.file,
      "games" => result.games,
      "error" => result.error,
      "conflict" => conflict_map(result.conflict)
    })
  end

  defp conflict_map(nil), do: nil

  defp conflict_map(conflict) do
    ApiJson.compact(%{"sameFile" => conflict.same_file, "game" => conflict.game, "otherFile" => conflict.other_file})
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, results} <- ApiJson.list(object, "results", :required, &result_value/1) do
      {:ok, %__MODULE__{results: results}}
    end
  end

  @doc "One result as `ApiJson` reads it."
  @spec result_from_json(String.t()) :: {:ok, result()} | {:error, String.t()}
  def result_from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text), do: result_value(object)
  end

  defp result_value(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, file} <- ApiJson.string(object, "file", :required),
         {:ok, games} <- ApiJson.list(object, "games", [], &ApiJson.string_value/1),
         {:ok, error} <- ApiJson.optional_string(object, "error"),
         {:ok, conflict} <- conflict_value(Map.get(object, "conflict")) do
      {:ok, %{file: file, games: games, error: error, conflict: conflict}}
    end
  end

  defp conflict_value(nil), do: {:ok, nil}

  defp conflict_value(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, same_file} <- ApiJson.boolean(object, "sameFile", false),
         {:ok, game} <- ApiJson.optional_string(object, "game"),
         {:ok, other_file} <- ApiJson.optional_string(object, "otherFile") do
      {:ok, %{same_file: same_file, game: game, other_file: other_file}}
    else
      {:error, why} -> {:error, "conflict: #{why}"}
    end
  end
end
