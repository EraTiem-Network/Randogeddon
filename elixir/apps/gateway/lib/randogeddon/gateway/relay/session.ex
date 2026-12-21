defmodule Randogeddon.Gateway.Relay.Session do
  @moduledoc """
  What the relay needs of the session a game client connects to: the seam between the relay and the sessions' game
  servers (Application.kt's arguments to `serve`). The relay's `route` gives one for each connection
  (`Randogeddon.Gateway.Relay`); its functions run in the connection's process (`upstream` in a task of it).

    * `upstream` - wakes the session's game server if it sleeps, waits until it accepts clients, and gives the URL a
      player's connection takes (`Randogeddon.Gateway.GameServer.player_url/1`: no path, so MultiServer tells the
      clients of the player's joining); `{:error, reason}`: there's none, the client is closed with `reason` (every
      game server in use, it didn't start, the session isn't running). Asked once the connection has its place among
      the waiting ones, so a wake counts against their limits (the places, the time); with a kept room only after a
      `Connect` passed. Required
    * `passwords`, `locked` - the slots' passwords and the slots still locked
      (`Randogeddon.Gateway.SlotPasswordCache.current/1`, `locked/1`)
    * `room_password` - the room password of the MultiServer that runs now
      (`Randogeddon.Gateway.GameServer.room_password/1`), put into every `Connect` that passed in place of the slot's;
      `nil`: the `Connect` passes as it came
    * `kept` - what was kept of the game server while it sleeps (`Randogeddon.Gateway.KeptRoom.read/2` for the seed it
      will serve); `nil`: it doesn't sleep, or nothing is kept: the connection wakes it then
    * `joined` - a client is in `slot` (its `Connect` passed): what it gives is called when the client leaves it, or
      connects again (`nil`: nothing to call, as for a hosted slot, which keeps nothing awake)
    * `clients` - the session's `Randogeddon.Gateway.Relay.SlotClients` (`nil`: none kept)
    * `id` - for the log
  """

  alias Randogeddon.Gateway.KeptRoom

  @enforce_keys [:upstream]
  defstruct [
    :upstream,
    id: nil,
    passwords: &__MODULE__.no_passwords/0,
    locked: &__MODULE__.none_locked/0,
    room_password: &__MODULE__.no_room_password/0,
    kept: &__MODULE__.nothing_kept/0,
    joined: &__MODULE__.nothing_to_call/1,
    clients: nil
  ]

  @type t :: %__MODULE__{
          upstream: (-> {:ok, String.t()} | {:error, String.t()}),
          id: String.t() | nil,
          passwords: (-> %{optional(String.t()) => String.t()}),
          locked: (-> MapSet.t(String.t()) | :all),
          room_password: (-> String.t() | nil),
          kept: (-> KeptRoom.Kept.t() | nil),
          joined: (String.t() -> (-> any()) | nil),
          clients: GenServer.server() | nil
        }

  @doc false
  @spec no_passwords() :: %{}
  def no_passwords, do: %{}

  @doc false
  @spec none_locked() :: MapSet.t(String.t())
  def none_locked, do: MapSet.new()

  @doc false
  @spec no_room_password() :: nil
  def no_room_password, do: nil

  @doc false
  @spec nothing_kept() :: nil
  def nothing_kept, do: nil

  @doc false
  @spec nothing_to_call(String.t()) :: nil
  def nothing_to_call(_slot), do: nil
end
