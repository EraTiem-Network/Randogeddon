defmodule Randogeddon.Core.SessionIds do
  @moduledoc """
  The ID of a session (shared's `SessionIds` in Api.kt): its address for game clients (`<id>.<domain>`) and in the
  dashboard's links. A DNS label that starts with a letter (so it never looks like a seed name), 3 to 40 lowercase
  letters, digits and hyphens, no two hyphens in a row, none of the words the API and the dashboard use themselves.
  """

  @reserved ~w(admin api email inspect invite login login-problem manage new reset sessions settings watch www)

  @doc "Whether `id` is a session's ID."
  @spec valid?(String.t()) :: boolean()
  def valid?(id) when is_binary(id) do
    String.match?(id, ~r/\A[a-z][a-z0-9-]{1,38}[a-z0-9]\z/) and not String.contains?(id, "--") and id not in @reserved
  end
end
