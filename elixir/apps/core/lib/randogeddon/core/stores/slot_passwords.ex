defmodule Randogeddon.Core.Stores.SlotPasswords do
  @moduledoc """
  The game passwords of each seed's slots, only read here (SessionStores.kt's `SlotPasswordStore`, the parts the
  gateway uses: its role reads `sessions` and `slot_passwords`, GatewayRole.kt).
  """

  alias Randogeddon.Core.Database

  @passwords "SELECT p.slot_name, p.password FROM sessions s JOIN slot_passwords p ON p.session_id = s.id " <>
               "WHERE s.seed_name = $1"
  @locked "SELECT p.slot_name FROM sessions s JOIN slot_passwords p ON p.session_id = s.id " <>
            "WHERE s.seed_name = $1 AND p.locked"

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
end
