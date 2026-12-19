defmodule Randogeddon.Core.Stores.SessionSetup do
  @moduledoc """
  What the gateway needs of a session's setup, from `sessions` and `session_hosted_slots` alone: its role reads nothing
  of the accounts (SessionStores.kt's `SessionSetupStore`, `launchOf` and `idleRules`).
  """

  alias Randogeddon.Core.Database

  defmodule IdleRules do
    @moduledoc """
    Whether a session's game server may sleep without players (`keep_running`), its hosted slots (they don't count as
    players) and of them the `direct` ones, whose Minecraft server the gateway runs (SessionStores.kt's `IdleRules`).
    """

    @enforce_keys [:keep_running, :hosted]
    defstruct [:keep_running, :hosted, direct: MapSet.new()]

    @type t :: %__MODULE__{keep_running: boolean(), hosted: MapSet.t(String.t()), direct: MapSet.t(String.t())}
  end

  @doc """
  What `seed_name`'s game server starts with: its Archipelago version and its options (JSON), each `nil` when not set;
  `nil`: no such session.
  """
  @spec launch_of(String.t()) :: {String.t() | nil, String.t() | nil} | nil
  def launch_of(seed_name) do
    Database.transaction(fn ->
      case Database.rows("SELECT ap_version, options FROM sessions WHERE seed_name = $1", [seed_name]) do
        [[version, options]] -> {version, options}
        [] -> nil
      end
    end)
  end

  @doc "Whether `seed_name`'s game server may sleep without players, and its hosted slots; `nil`: no such session."
  @spec idle_rules(String.t()) :: IdleRules.t() | nil
  def idle_rules(seed_name) do
    Database.transaction(fn ->
      case Database.rows("SELECT id, keep_running FROM sessions WHERE seed_name = $1", [seed_name]) do
        [[id, keep_running]] ->
          slots = Database.rows("SELECT slot_name, direct FROM session_hosted_slots WHERE session_id = $1", [id])

          %IdleRules{
            keep_running: keep_running,
            hosted: MapSet.new(slots, fn [slot, _direct] -> slot end),
            direct: slots |> Enum.filter(fn [_slot, direct] -> direct end) |> MapSet.new(fn [slot, _direct] -> slot end)
          }

        [] ->
          nil
      end
    end)
  end
end
