defmodule Randogeddon.Tracker.Sessions.SessionProblemError do
  @moduledoc """
  A session's step refused (SessionAdmin.kt's `SessionProblem`): the HTTP status to answer with (as a number) and why
  (`Refusal`). Raised by the sessions' services and the gateway's client as Kotlin throws it; the routes
  (`Randogeddon.Tracker.Web.Refusals.api_call/2`) turn it into their answer.
  """

  alias Randogeddon.Tracker.Accounts.Refusal

  defexception [:status, :refusal]

  @type t :: %__MODULE__{status: pos_integer(), refusal: Refusal.t()}

  @impl true
  def message(%__MODULE__{status: status, refusal: refusal}) do
    "#{status} #{Refusal.code(refusal)}" <> if(refusal.args == %{}, do: "", else: " #{inspect(refusal.args)}")
  end

  @doc "Raises the problem `problem` (an atom, or a `Refusal`) with `status`, without values."
  @spec raise!(pos_integer(), atom() | Refusal.t()) :: no_return()
  def raise!(status, problem), do: raise!(status, problem, [])

  @doc "Raises the problem `problem` (an atom, or a `Refusal`) with `status` and the problem's values `args`."
  @spec raise!(pos_integer(), atom() | Refusal.t(), keyword()) :: no_return()
  def raise!(status, %Refusal{} = refusal, _args), do: raise(__MODULE__, status: status, refusal: refusal)

  def raise!(status, problem, args) when is_atom(problem) do
    raise __MODULE__, status: status, refusal: Refusal.of(problem, args)
  end

  @doc "A session's ID that can't be one, or one there is no session of: 404, `NO_SESSION` (AdminRoutes.kt's `id()`)."
  @spec no_session!(String.t() | nil) :: no_return()
  def no_session!(id), do: raise!(404, :no_session, id: id)
end
