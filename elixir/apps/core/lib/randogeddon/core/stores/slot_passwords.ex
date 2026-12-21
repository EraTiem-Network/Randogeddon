defmodule Randogeddon.Core.Stores.SlotPasswords do
  @moduledoc """
  The game passwords of each seed's slots (SessionStores.kt's `SlotPasswordStore`). The gateway's role reads
  `sessions` and `slot_passwords` (GatewayRole.kt): `passwords/1` and `locked/1`; the rest is the tracker's.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.AccountRows
  alias Randogeddon.Core.Stores.SessionRows
  alias Randogeddon.Core.Stores.Sessions

  @passwords "SELECT p.slot_name, p.password FROM sessions s JOIN slot_passwords p ON p.session_id = s.id " <>
               "WHERE s.seed_name = $1"
  @locked "SELECT p.slot_name FROM sessions s JOIN slot_passwords p ON p.session_id = s.id " <>
            "WHERE s.seed_name = $1 AND p.locked"
  @insert "INSERT INTO slot_passwords (session_id, slot_name, password) VALUES ($1, $2, $3) ON CONFLICT DO NOTHING"
  @lock "UPDATE slot_passwords SET locked = (slot_name = ANY($2)) WHERE session_id = $1"
  @renew "UPDATE slot_passwords SET password = $3 WHERE session_id = $1 AND slot_name = $2"

  @doc "Slot name => password of `seed_name`; empty if the seed is unknown (`passwords`)."
  @spec passwords(String.t()) :: %{optional(String.t()) => String.t()}
  def passwords(seed_name) do
    Database.transaction(fn ->
      @passwords |> Database.rows([seed_name]) |> Map.new(fn [slot, password] -> {slot, password} end)
    end)
  end

  @doc "The slots of `seed_name` that are still locked (their key isn't found yet); empty for an unknown seed."
  @spec locked(String.t()) :: MapSet.t(String.t())
  def locked(seed_name) do
    Database.transaction(fn -> @locked |> Database.rows([seed_name]) |> MapSet.new(fn [slot] -> slot end) end)
  end

  @doc """
  The passwords of `seed_name`, with a password (`generate`'s) for every slot of `slots` that has none yet. Slots
  keep their password across restarts; a new seed gets new ones. Without a session of the seed: empty, or with
  `create: true` (the host's CLI, for a seed from before Phase 4) a bare session `s-<seed>`
  (`Sessions.legacy_session_id/1`) made for it at `now:`. Called for the same seed at once, each slot gets one password
  (the first one made).
  """
  @spec ensure(String.t(), [String.t()], (-> String.t()), keyword()) :: %{optional(String.t()) => String.t()}
  def ensure(seed_name, slots, generate, options \\ []) do
    now = options |> Keyword.get(:now, DateTime.utc_now()) |> SessionRows.stored()
    create = Keyword.get(options, :create, false)

    Database.transaction(fn ->
      case SessionRows.key_of_seed(seed_name) do
        nil when create -> fill(bare(seed_name, now), slots, generate)
        nil -> %{}
        key -> fill(key, slots, generate)
      end
    end)
  end

  defp bare(seed_name, now), do: SessionRows.insert(seed_name, now, Sessions.legacy_session_id(seed_name))

  defp fill(key, slots, generate) do
    existing = passwords_of(key)

    slots
    |> Enum.uniq()
    |> Enum.reject(&Map.has_key?(existing, &1))
    |> Enum.each(fn slot -> Database.rows(@insert, [key, slot, generate.()]) end)

    passwords_of(key)
  end

  defp passwords_of(key) do
    "SELECT slot_name, password FROM slot_passwords WHERE session_id = $1"
    |> Database.rows([key])
    |> Map.new(fn [slot, password] -> {slot, password} end)
  end

  @doc "Marks exactly `locked` of `seed_name`'s slots as locked, the others as open."
  @spec set_locked(String.t(), Enumerable.t(String.t())) :: :ok
  def set_locked(seed_name, locked) do
    Database.transaction(fn ->
      case SessionRows.key_of_seed(seed_name) do
        nil -> :ok
        key -> locked_now(key, Enum.to_list(locked))
      end
    end)
  end

  defp locked_now(key, locked) do
    _ = Database.rows(@lock, [key, locked])
    :ok
  end

  @doc "`seed_name`'s slot `slot` gets `password` in place of its own (someone lost it); `false`: no such slot."
  @spec renew(String.t(), String.t(), String.t()) :: boolean()
  def renew(seed_name, slot, password) do
    Database.transaction(fn ->
      case SessionRows.key_of_seed(seed_name) do
        nil -> false
        key -> AccountRows.count(@renew, [key, slot, password]) > 0
      end
    end)
  end
end
