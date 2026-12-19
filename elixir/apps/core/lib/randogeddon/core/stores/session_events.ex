defmodule Randogeddon.Core.Stores.SessionEvents do
  @moduledoc """
  What happens on the sessions' game servers, as the gateway hears it: added here, read by the tracker in order
  (SessionStores.kt's `SessionEventStore.append`). Only for a session that is there (V29's foreign key), and of the
  gateway's own kinds (`packet`, `start`, `stop`: the policy GatewayRole.kt makes); the role may add rows, never read
  them.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Parsing

  @type kind :: :packet | :start | :stop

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
end
