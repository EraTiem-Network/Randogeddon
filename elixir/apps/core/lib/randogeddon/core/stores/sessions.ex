defmodule Randogeddon.Core.Stores.Sessions do
  @moduledoc """
  The sessions by their IDs (SessionStores.kt's `SessionStore`: `all`, `byId`, `idOf`; and `legacySessionId`). The
  gateway's role reads `all` and `id_of`; `by_id` is the tracker's.
  """

  alias Randogeddon.Core.Database

  defmodule SessionRecord do
    @moduledoc """
    A session by its ID: its seed, when it was created and finished (UTC), its Archipelago release
    (SessionStores.kt's `SessionRecord`).
    """

    @enforce_keys [:id, :seed_name, :created_at, :ap_version, :finished_at]
    defstruct [:id, :seed_name, :created_at, :ap_version, :finished_at]

    @type t :: %__MODULE__{
            id: String.t(),
            seed_name: String.t(),
            created_at: NaiveDateTime.t(),
            ap_version: String.t() | nil,
            finished_at: NaiveDateTime.t() | nil
          }
  end

  @columns "SELECT public_id, seed_name, created_at, ap_version, finished_at FROM sessions"

  @doc "Every session, the newest first (not the options, the widest text)."
  @spec all() :: [SessionRecord.t()]
  def all do
    Database.transaction(fn ->
      "#{@columns} ORDER BY created_at DESC" |> Database.rows() |> Enum.map(&record/1)
    end)
  end

  @doc "The session `id` (its public ID); `nil`: there is none."
  @spec by_id(String.t()) :: SessionRecord.t() | nil
  def by_id(id) do
    Database.transaction(fn ->
      case Database.rows("#{@columns} WHERE public_id = $1", [id]) do
        [row] -> record(row)
        [] -> nil
      end
    end)
  end

  @doc "The ID of `seed_name`'s session; `nil` if there is none."
  @spec id_of(String.t()) :: String.t() | nil
  def id_of(seed_name) do
    Database.transaction(fn ->
      case Database.rows("SELECT public_id FROM sessions WHERE seed_name = $1", [seed_name]) do
        [[id]] -> id
        [] -> nil
      end
    end)
  end

  @doc """
  The ID a session of `seed_name` gets when nothing names it otherwise (a seed from before Phase 4): `s-<seed>`, as
  migration V6 gives them (SessionStores.kt's `legacySessionId`).
  """
  @spec legacy_session_id(String.t()) :: String.t()
  def legacy_session_id(seed_name) do
    words = seed_name |> String.downcase() |> String.replace(~r/[^a-z0-9]+/, "-") |> String.trim("-")
    "s-" <> String.slice(words, 0, 38)
  end

  defp record([id, seed_name, created_at, ap_version, finished_at]) do
    %SessionRecord{
      id: id,
      seed_name: seed_name,
      created_at: created_at,
      ap_version: ap_version,
      finished_at: finished_at
    }
  end
end
