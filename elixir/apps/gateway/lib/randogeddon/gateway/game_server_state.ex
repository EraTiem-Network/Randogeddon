defmodule Randogeddon.Gateway.GameServerState do
  @moduledoc """
  A session's game server (MultiServer, run by the gateway) as the admin panel shows it (shared's GameServer.kt:
  `GameServerState`, `GameServerStatus`, `SAVE_UNREADABLE_EXIT`, `saveUnreadable`). The statuses by their names in
  the API (`status_name/1`):

    * `:no_seed` - no seed in the data directory yet
    * `:starting`, `:running`
    * `:stopped` - stopped by an admin; stays stopped until started again
    * `:crashed` - ended on its own; the gateway starts it again after a pause
    * `:failed` - ended on its own again and again, each soon after its start, or once because its save can't be read
      (`save_unreadable?/1`): stays stopped until started again
    * `:idle` - stopped while nobody played (or not started since the gateway's start): starts when a player connects
  """

  defstruct status: :stopped, seed: nil, since: nil, last_exit_code: nil, restarts: 0

  @type status :: :no_seed | :starting | :running | :stopped | :crashed | :failed | :idle

  @typedoc """
  `seed`: the file name of the seed it serves (or last served); `since`: epoch milliseconds of the current start,
  while starting or running; `last_exit_code`: the exit code of its last end on its own (a crash, or one that gave up;
  `nil` also where it isn't known: a game server whose zygote had ended), kept across starts until it ends on its own
  again; `restarts`: the starts the gateway made by itself after crashes since the last start by an admin.
  """
  @type t :: %__MODULE__{
          status: status(),
          seed: String.t() | nil,
          since: integer() | nil,
          last_exit_code: integer() | nil,
          restarts: non_neg_integer()
        }

  # The exit code of archipelago/serve.py when the save can't be read: it keeps the save (and a copy) and ends, its
  # last line says why. It ends so for no other reason (Python's own codes are 1 and 2)
  @save_unreadable_exit 3

  @doc "serve.py's exit code when the save can't be read."
  @spec save_unreadable_exit() :: 3
  def save_unreadable_exit, do: @save_unreadable_exit

  @doc """
  It stays stopped because its save can't be read (`save_unreadable_exit/0`), at the first start: not a server that
  crashed again and again.
  """
  @spec save_unreadable?(t()) :: boolean()
  def save_unreadable?(%__MODULE__{status: status, last_exit_code: code}),
    do: status == :failed and code == @save_unreadable_exit

  @doc "The status's name in the API (shared's `@SerialName`)."
  @spec status_name(status()) :: String.t()
  def status_name(status) when is_atom(status), do: Atom.to_string(status)
end
