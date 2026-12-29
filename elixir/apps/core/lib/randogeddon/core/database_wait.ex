defmodule Randogeddon.Core.DatabaseWait do
  @moduledoc """
  The start's wait for the database without errors in the log for what it waits for. At a start the pool's
  connections fail as expected until the tracker has made the database and given the role its password; DBConnection
  logs each of these failures as an error, which it can't be told not to do. Between `quiet/0` (before the pool
  starts) and `loud/0` (when `Randogeddon.Core.Database.await_ready/1` is over) a filter of the logger's drops these
  reports and keeps the last one's reason (`refusal/0`): the wait says once what it waits for, and names the reason if
  it runs out. Any other report is logged as before, and every report after the wait (a password changed under a
  running program shows).
  """

  alias DBConnection.ConnectionError
  alias Randogeddon.Core.DatabaseError

  @filter __MODULE__
  @refusal {__MODULE__, :refusal}

  # PostgreSQL's states of a database that isn't ready yet: the role without its password (PostgreSQL says the same for
  # a role that isn't there yet when it asks for a password), the role not there yet (without a password asked), the
  # server still starting, the database not made yet
  @not_ready_states ["28P01", "28000", "57P03", "3D000"]

  @doc "From now on, DBConnection's reports of a database not ready yet are dropped (twice is the same as once)."
  @spec quiet() :: :ok
  def quiet do
    case :logger.add_primary_filter(@filter, {&__MODULE__.filter/2, nil}) do
      :ok -> :ok
      {:error, {:already_exist, @filter}} -> :ok
    end
  end

  @doc "Every report logged again, the kept reason forgotten."
  @spec loud() :: :ok
  def loud do
    _ = :logger.remove_primary_filter(@filter)
    _ = :persistent_term.erase(@refusal)
    :ok
  end

  @doc "Why the last connection dropped since `quiet/0` failed (without PostgreSQL's details); nil without one."
  @spec refusal() :: String.t() | nil
  def refusal, do: :persistent_term.get(@refusal, nil)

  @doc """
  The filter's decision on a log `event`: a report of a failed connection for a database not ready yet (its error as
  DBConnection gives it, `crash_reason`) is dropped and its reason kept; anything else is left to the other filters.
  """
  @spec filter(:logger.log_event(), term()) :: :logger.filter_return()
  def filter(%{level: :error, meta: %{crash_reason: {error, _stacktrace}}}, _extra) do
    if not_ready?(error) do
      remember(DatabaseError.from(error).message)
      :stop
    else
      :ignore
    end
  end

  def filter(_event, _extra), do: :ignore

  @doc """
  Whether a failed connection's `error` means a database not ready yet: one of PostgreSQL's states above, or no
  connection to the server at all (refused, its name not known yet: Postgrex's "tcp connect" and "ssl connect").
  """
  @spec not_ready?(term()) :: boolean()
  def not_ready?(%Postgrex.Error{postgres: %{pg_code: state}}), do: state in @not_ready_states

  def not_ready?(%ConnectionError{message: message}) when is_binary(message),
    do: String.starts_with?(message, ["tcp connect", "ssl connect"])

  def not_ready?(_error), do: false

  # Written only when it changes: a connection tries again every few seconds with the same reason
  defp remember(message) do
    if refusal() != message, do: :persistent_term.put(@refusal, message)
    :ok
  end
end
