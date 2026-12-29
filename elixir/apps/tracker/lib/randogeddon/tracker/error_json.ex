defmodule Randogeddon.Tracker.ErrorJSON do
  @moduledoc """
  What an error that reaches Phoenix is answered with (config/config.exs: `render_errors`): its status's words as JSON
  (`{"message":"Internal Server Error"}`), nothing of the error itself. The routes' own refusals:
  `Randogeddon.Tracker.Web.Refusals`.
  """

  @doc "The answer for the error page `template` (`500.json`)."
  @spec render(String.t(), map()) :: %{message: String.t()}
  def render(template, _assigns), do: %{message: Phoenix.Controller.status_message_from_template(template)}
end
