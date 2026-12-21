defmodule Randogeddon.Tracker.ErrorJSON do
  @moduledoc """
  What an error that reaches Phoenix is answered with (config/config.exs: `render_errors`): its status's words as
  JSON (`{"message":"Internal Server Error"}`), nothing of the error itself. The Kotlin tracker answers such an error
  with its status alone (Ktor without StatusPages); the routes' own refusals come with their steps.
  """

  @doc "The answer for the error page `template` (`500.json`)."
  @spec render(String.t(), map()) :: %{message: String.t()}
  def render(template, _assigns), do: %{message: Phoenix.Controller.status_message_from_template(template)}
end
