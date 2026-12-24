defmodule Randogeddon.Tracker.Sessions.WorldPlan do
  @moduledoc """
  One slot of a session (shared's Sessions.kt `WorldPlan`): who plays it (`user_ids`, the accounts a new session is
  created with; `users`, the names the panel shows of an existing one), whether it starts `locked` or that is left to
  chance (`random`), the SyncLock it opens with (`sync_lock`, a number), its own number of `keys`, whether it is
  `hosted` (its game runs as a server of its own), of these `direct` (Randogeddon runs its Minecraft server), and
  `open` to all of the session's players.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.GenerateRequest

  @enforce_keys [:name]
  defstruct [
    :name,
    users: [],
    user_ids: [],
    locked: false,
    random: false,
    sync_lock: nil,
    keys: nil,
    hosted: false,
    direct: false,
    open: false
  ]

  @type t :: %__MODULE__{
          name: String.t(),
          users: [String.t()],
          user_ids: [String.t()],
          locked: boolean(),
          random: boolean(),
          sync_lock: integer() | nil,
          keys: GenerateRequest.key_range() | nil,
          hosted: boolean(),
          direct: boolean(),
          open: boolean()
        }

  # The most keys one locked world gets (the APWorld's MAX_KEYS_A_WORLD)
  @max_keys 16

  @doc "The most keys one locked world gets."
  @spec max_keys() :: pos_integer()
  def max_keys, do: @max_keys

  @doc "Between 1 and `max_keys/0`, the least not above the most (`KeyRange.isValid`)."
  @spec valid_keys?(GenerateRequest.key_range()) :: boolean()
  def valid_keys?(%{min: min, max: max}), do: min in 1..@max_keys and max >= min and max <= @max_keys

  @doc "As an answer's object: without its SyncLock and keys where it has none."
  @spec to_object(t()) :: ApiJson.object()
  def to_object(%__MODULE__{} = plan) do
    ApiJson.compact(%{
      "name" => plan.name,
      "users" => plan.users,
      "userIds" => plan.user_ids,
      "locked" => plan.locked,
      "random" => plan.random,
      "syncLock" => plan.sync_lock,
      "keys" => plan.keys && %{"min" => plan.keys.min, "max" => plan.keys.max},
      "hosted" => plan.hosted,
      "direct" => plan.direct,
      "open" => plan.open
    })
  end

  @doc "As `ApiJson` reads it from an object: unknown keys ignored, the types strictly."
  @spec from_object(term()) :: {:ok, t()} | {:error, String.t()}
  def from_object(object) when is_map(object) do
    with {:ok, name} <- ApiJson.string(object, "name", :required),
         {:ok, users} <- ApiJson.list(object, "users", [], &ApiJson.string_value/1),
         {:ok, user_ids} <- ApiJson.list(object, "userIds", [], &ApiJson.string_value/1),
         {:ok, sync_lock} <- ApiJson.optional_integer(object, "syncLock"),
         {:ok, keys} <- keys(object["keys"]),
         {:ok, flags} <- flags(object) do
      plan = %__MODULE__{name: name, users: users, user_ids: user_ids, sync_lock: sync_lock, keys: keys}
      {:ok, Map.merge(plan, flags)}
    end
  end

  def from_object(_other), do: {:error, "not an object"}

  defp flags(object) do
    with {:ok, locked} <- ApiJson.boolean(object, "locked", false),
         {:ok, random} <- ApiJson.boolean(object, "random", false),
         {:ok, hosted} <- ApiJson.boolean(object, "hosted", false),
         {:ok, direct} <- ApiJson.boolean(object, "direct", false),
         {:ok, open} <- ApiJson.boolean(object, "open", false) do
      {:ok, %{locked: locked, random: random, hosted: hosted, direct: direct, open: open}}
    end
  end

  defp keys(nil), do: {:ok, nil}

  # KeyRange: max defaults to min
  defp keys(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, min} <- ApiJson.integer(object, "min", :required),
         {:ok, max} <- ApiJson.integer(object, "max", min) do
      {:ok, %{min: min, max: max}}
    end
  end
end
