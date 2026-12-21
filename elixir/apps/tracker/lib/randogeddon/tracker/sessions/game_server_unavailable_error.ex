defmodule Randogeddon.Tracker.Sessions.GameServerUnavailableError do
  @moduledoc """
  The gateway didn't answer as expected (GameServerClient.kt's `GameServerUnavailable`): the status for the answer
  (502 when it can't be reached at all) and what its client said. The message names internal hosts and ports: the
  routes show it only to those who run the session (`Randogeddon.Tracker.Web.Refusals.api_call/2`), and log it.
  """

  defexception status: 502, message: "The gateway can't be reached"

  @type t :: %__MODULE__{status: pos_integer(), message: String.t()}
end
