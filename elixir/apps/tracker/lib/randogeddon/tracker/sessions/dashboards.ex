defmodule Randogeddon.Tracker.Sessions.Dashboards do
  @moduledoc """
  The big parts of the sessions, read without a copy: what was kept of a running session's dashboard for while its
  tracker isn't connected (`Randogeddon.Tracker.Sessions.LiveSessions`), and the finished ones' archives
  (`Randogeddon.Tracker.Sessions.Archives`). Each holds a session's whole feed and every slot's details: tens of MB
  for a long session.

  A table (ETS) or a process hands out a copy at every question, so a login's check of whose session it is copied all
  of it, and so did each watcher at each look (found with a copy of live's data, 0.26.25: 950 MB). They are persistent
  terms instead, which every process reads where they lie. Changing one has every process look through its memory for
  it, which is fine for what changes every few minutes at most: never keep something here that changes more often.

  Each belongs to an owner (the process that keeps it, by its name) and a session.
  """

  @doc "What `owner` keeps of session `id`; `nil`: nothing."
  @spec get(atom(), String.t()) :: term()
  def get(owner, id), do: :persistent_term.get(key(owner, id), nil)

  @doc "`owner` keeps `term` of session `id` from now on (in place of the one before); `nil`: nothing any more."
  @spec put(atom(), String.t(), term()) :: :ok
  def put(owner, id, nil), do: forget(owner, id)
  def put(owner, id, term), do: :persistent_term.put(key(owner, id), term)

  @doc "`owner` keeps nothing of session `id` any more."
  @spec forget(atom(), String.t()) :: :ok
  def forget(owner, id) do
    _ = :persistent_term.erase(key(owner, id))
    :ok
  end

  defp key(owner, id), do: {__MODULE__, owner, id}
end
