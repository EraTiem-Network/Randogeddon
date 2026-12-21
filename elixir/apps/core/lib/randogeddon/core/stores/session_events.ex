defmodule Randogeddon.Core.Stores.SessionEvents do
  @moduledoc """
  What happens on the sessions' game servers, as the gateway hears it: added here, read by the tracker in order
  (SessionStores.kt's `SessionEventStore.append`). Only for a session that is there (V29's foreign key), and of the
  gateway's own kinds (`packet`, `start`, `stop`: the policy GatewayRole.kt makes); the role may add rows, never read
  them. The tracker reads them (`read_after/4`), adds its own kinds (`cheat`, `handout`) and deletes them (`delete/1`).
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Parsing

  defmodule SessionEvent do
    @moduledoc """
    One of a session's game server events: its ID, when (`at_ms`, epoch milliseconds), what `kind`, and for a packet
    its JSON (SessionStores.kt's `SessionEvent`).
    """

    @enforce_keys [:id, :at_ms, :kind, :packet]
    defstruct [:id, :at_ms, :kind, :packet]

    @type t :: %__MODULE__{id: integer(), at_ms: integer(), kind: String.t(), packet: String.t()}
  end

  @type kind :: :packet | :start | :stop | :cheat | :handout

  # How many bytes of packets one read takes at most (a row is 2 MiB at most: V29)
  @batch_bytes 16 * 1024 * 1024
  @read_after "SELECT id, at_ms, kind, packet FROM (SELECT id, at_ms, kind, packet, " <>
                "sum(octet_length(packet)) OVER (ORDER BY id) - octet_length(packet) " <>
                "AS before FROM (SELECT id, at_ms, kind, packet FROM session_events WHERE session = $1 AND id > $2 " <>
                "ORDER BY id LIMIT $3) e) b WHERE before < $4 ORDER BY id"

  # The first key of `append`'s lock (the second: the Java `hashCode` of the session's ID), as the Kotlin store's
  @append_lock 1_652_469
  @insert "INSERT INTO session_events (session, at_ms, kind, packet) VALUES ($1, $2, $3, $4)"

  @doc "The first key of the advisory lock every writer of a session's events takes (SessionStores.kt's)."
  @spec append_lock() :: integer()
  def append_lock, do: @append_lock

  @doc """
  Adds an event of `session` (its public ID): when (`at_ms`, epoch milliseconds), its `kind`, and for a packet its
  JSON. One writer of a session's events at a time, from before its ID is taken until it is committed: the IDs are
  taken in the order they become visible, so a reader that has seen one never misses an earlier one. The new row isn't
  asked back (an insert that returns it needs it readable). A `kind` given as text is written as it is (the policy
  refuses what isn't the gateway's).
  """
  @spec append(String.t(), integer(), kind() | String.t(), String.t()) :: :ok
  def append(session, at_ms, kind, packet \\ "") do
    kind = if is_atom(kind), do: Atom.to_string(kind), else: kind

    Database.transaction(fn ->
      _ = Database.rows("SELECT pg_advisory_xact_lock($1, $2)", [@append_lock, Parsing.java_string_hash(session)])

      _ = Database.rows(@insert, [session, at_ms, kind, packet])

      :ok
    end)
  end

  @doc """
  `session`'s events after the one with ID `after_id`, oldest first: `limit` at most, and no more than about `bytes`
  of packets (at least one event, however large): a batch fits into memory whatever was written (SessionStores.kt's
  `after`). The tracker's.
  """
  @spec read_after(String.t(), integer(), pos_integer(), pos_integer()) :: [SessionEvent.t()]
  def read_after(session, after_id, limit \\ 1000, bytes \\ @batch_bytes) do
    Database.transaction(fn ->
      @read_after
      |> Database.rows([session, after_id, limit, bytes])
      |> Enum.map(fn [id, at_ms, kind, packet] -> %SessionEvent{id: id, at_ms: at_ms, kind: kind, packet: packet} end)
    end)
  end

  @doc "`session`'s events go (they go with the session anyway: V29). The tracker's."
  @spec delete(String.t()) :: :ok
  def delete(session) do
    Database.transaction(fn ->
      _ = Database.rows("DELETE FROM session_events WHERE session = $1", [session])
      :ok
    end)
  end
end
