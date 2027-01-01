defmodule Randogeddon.Core.Models.ApworldVersion do
  @moduledoc """
  An APWorld a newer upload replaced, kept for the sessions generated with it: its file, its SHA-256, its game and
  version (its `archipelago.json`), and the `sessions` that use it. Part of `Randogeddon.Core.Models.ArchipelagoInfo`.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:file, :release, :hash]
  defstruct [:file, :release, :hash, game: nil, version: nil, size: 0, sessions: []]

  @type t :: %__MODULE__{
          file: String.t(),
          release: String.t(),
          hash: String.t(),
          game: String.t() | nil,
          version: String.t() | nil,
          size: integer(),
          sessions: [String.t()]
        }

  @doc "Its fields as `ApiJson` writes them, for an object it is part of."
  @spec to_map(t()) :: ApiJson.object()
  def to_map(%__MODULE__{} = one) do
    ApiJson.compact(%{
      "file" => one.file,
      "release" => one.release,
      "hash" => one.hash,
      "game" => one.game,
      "version" => one.version,
      "size" => one.size,
      "sessions" => one.sessions
    })
  end

  @doc "One read from a value of an object it is part of."
  @spec from_value(term()) :: {:ok, t()} | {:error, String.t()}
  def from_value(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, file} <- ApiJson.string(object, "file", :required),
         {:ok, release} <- ApiJson.string(object, "release", :required),
         {:ok, hash} <- ApiJson.string(object, "hash", :required),
         {:ok, game} <- ApiJson.optional_string(object, "game"),
         {:ok, version} <- ApiJson.optional_string(object, "version"),
         {:ok, size} <- ApiJson.integer(object, "size", 0, 64),
         {:ok, sessions} <- ApiJson.list(object, "sessions", [], &ApiJson.string_value/1) do
      {:ok,
       %__MODULE__{
         file: file,
         release: release,
         hash: hash,
         game: game,
         version: version,
         size: size,
         sessions: sessions
       }}
    end
  end
end
