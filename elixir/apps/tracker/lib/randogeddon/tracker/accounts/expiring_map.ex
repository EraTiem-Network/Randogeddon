defmodule Randogeddon.Tracker.Accounts.ExpiringMap do
  @moduledoc """
  A map whose entries last `keep` milliseconds from when they were put (util/ExpiringMap.kt): one that old is gone for
  `get/3` and `remove/3`, and the old ones are dropped whenever one is put (no timer runs). A value, kept by the
  process that uses it; in memory, so a restart starts afresh.
  """

  @enforce_keys [:keep]
  defstruct [:keep, entries: %{}]

  @type t :: %__MODULE__{keep: pos_integer(), entries: %{optional(term()) => {term(), integer()}}}

  @doc "A map whose entries last `keep_ms`."
  @spec new(pos_integer()) :: t()
  def new(keep_ms), do: %__MODULE__{keep: keep_ms}

  @doc "`value` under `key` for `keep` from `now`, in place of what was there; the expired entries go first."
  @spec put(t(), term(), term(), integer()) :: t()
  def put(%__MODULE__{} = map, key, value, now) do
    map = forget_old(map, now)
    %{map | entries: Map.put(map.entries, key, {value, now + map.keep})}
  end

  @doc "As `put/4`, unless `key` has an entry that hasn't expired: `false` then, and that one stays as it is."
  @spec put_new(t(), term(), term(), integer()) :: {boolean(), t()}
  def put_new(%__MODULE__{} = map, key, value, now) do
    map = forget_old(map, now)
    if Map.has_key?(map.entries, key), do: {false, map}, else: {true, put(map, key, value, now)}
  end

  @doc "The value under `key`; `nil` once it expired (or if there is none)."
  @spec get(t(), term(), integer()) :: term() | nil
  def get(%__MODULE__{entries: entries}, key, now) do
    case Map.get(entries, key) do
      {value, expires_at} when expires_at > now -> value
      _ -> nil
    end
  end

  @doc "The value under `key` whatever its age: an expired one is there until the next put drops it."
  @spec peek(t(), term()) :: term() | nil
  def peek(%__MODULE__{entries: entries}, key) do
    case Map.get(entries, key) do
      {value, _expires_at} -> value
      nil -> nil
    end
  end

  @doc "Puts `value` under `key` keeping the entry's time; nothing if there is none."
  @spec replace(t(), term(), term()) :: t()
  def replace(%__MODULE__{entries: entries} = map, key, value) do
    case Map.get(entries, key) do
      {_old, expires_at} -> %{map | entries: Map.put(entries, key, {value, expires_at})}
      nil -> map
    end
  end

  @doc "Removes `key`'s entry; its value if it hadn't expired (else `nil`), and the map."
  @spec remove(t(), term(), integer()) :: {term() | nil, t()}
  def remove(%__MODULE__{} = map, key, now) do
    {value, entries} = Map.pop(map.entries, key)

    case value do
      {value, expires_at} when expires_at > now -> {value, %{map | entries: entries}}
      _ -> {nil, %{map | entries: entries}}
    end
  end

  @doc "Removes every entry whose value `matches`."
  @spec remove_if(t(), (term() -> boolean())) :: t()
  def remove_if(%__MODULE__{} = map, matches) do
    %{map | entries: Map.reject(map.entries, fn {_key, {value, _expires_at}} -> matches.(value) end)}
  end

  @doc "How many entries there are, expired ones not dropped yet too."
  @spec size(t()) :: non_neg_integer()
  def size(%__MODULE__{entries: entries}), do: map_size(entries)

  defp forget_old(map, now) do
    %{map | entries: Map.filter(map.entries, fn {_key, {_value, expires_at}} -> expires_at > now end)}
  end
end
