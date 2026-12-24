defmodule Randogeddon.Tracker.Sessions.SessionStatus do
  @moduledoc """
  Where a session is (shared's `SessionStatus`, PastSessions.kt's `statusOf` and `completed`): running (`:live`),
  about to end by itself because every slot is done (`:finishing`), or finished: paused before it was complete
  (`:paused`), ended after (`:ended`). The sessions' list shows it (`Randogeddon.Tracker.Sessions.PastSessions`).
  """

  alias Randogeddon.Core.Stores.SessionFinish.FinishState

  @type t :: :live | :finishing | :paused | :ended

  @doc "Every check of every slot is done."
  @spec completed?(number() | nil) :: boolean()
  def completed?(percent), do: (percent || 0.0) >= 100.0

  @doc "The status of a session with `finish` (`nil`: none known) and its checks `percent` done."
  @spec status_of(FinishState.t() | nil, number()) :: t()
  def status_of(%FinishState{finished_at: nil, due_at: due_at}, _percent), do: if(due_at, do: :finishing, else: :live)
  def status_of(%FinishState{}, percent), do: if(completed?(percent), do: :ended, else: :paused)
  def status_of(nil, _percent), do: :live

  @doc "Its serial name, as the API writes it."
  @spec name(t()) :: String.t()
  def name(status), do: Atom.to_string(status)
end
