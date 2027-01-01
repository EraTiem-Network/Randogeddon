defmodule Randogeddon.Core.SessionIds do
  @moduledoc """
  The ID of a session: its address for game clients (`<id>.<domain>`) and in the dashboard's links. A DNS label that
  starts with a letter (so it never looks like a seed name), 3 to 40 lowercase letters, digits and hyphens, no two
  hyphens in a row, none of the words the API and the dashboard use themselves. What is typed into a session ID's field
  (`typed/1`, `trim_end/1`) and what is wrong with one (`problem/1`).
  """

  @min_length 3
  @max_length 40
  @reserved ~w(admin api email games inspect invite login login-problem manage new reset sessions settings) ++
              ~w(together watch www)

  @typedoc "What is wrong with an ID: the problem's code (the web app's `PROBLEMS`, in lower case) and its values."
  @type problem :: {atom(), keyword()}

  @doc "The shortest ID."
  @spec min_length() :: pos_integer()
  def min_length, do: @min_length

  @doc "The longest ID."
  @spec max_length() :: pos_integer()
  def max_length, do: @max_length

  @doc "Whether `id` is a session's ID."
  @spec valid?(String.t()) :: boolean()
  def valid?(id) when is_binary(id) do
    String.match?(id, ~r/\A[a-z][a-z0-9-]{1,38}[a-z0-9]\z/) and not String.contains?(id, "--") and id not in @reserved
  end

  @doc """
  `text` as typed into a session ID's field, kept to what a subdomain allows: capitals small, a space, `_` or `.` a
  hyphen, anything else left out, nothing before its first letter, no two hyphens in a row, at most 40 characters. A
  hyphen at the end stays while typing (the next word needs it); the ID itself is without it (`trim_end/1`).
  """
  @spec typed(String.t()) :: String.t()
  def typed(text) do
    text
    |> String.downcase()
    |> String.to_charlist()
    |> Enum.map(&hyphen/1)
    |> Enum.filter(&(&1 in ?a..?z or &1 in ?0..?9 or &1 == ?-))
    |> Enum.drop_while(&(&1 not in ?a..?z))
    |> List.to_string()
    |> String.replace(~r/-{2,}/, "-")
    |> String.slice(0, @max_length)
  end

  defp hyphen(char) when char in [?\s, ?_, ?.], do: ?-
  defp hyphen(char), do: char

  @doc "The ID `typed` (`typed/1`) stands for: without a hyphen at its end."
  @spec trim_end(String.t()) :: String.t()
  def trim_end(typed), do: String.trim_trailing(typed, "-")

  @doc "What's wrong with `id` as a session ID; `nil`: nothing."
  @spec problem(String.t()) :: problem() | nil
  def problem(id) do
    cond do
      String.length(id) < @min_length -> {:id_too_short, []}
      String.length(id) > @max_length -> {:id_too_long, []}
      not String.match?(id, ~r/\A[a-z]/) -> {:id_letter_first, []}
      not String.match?(id, ~r/\A[a-z0-9-]*\z/) -> {:id_characters, []}
      String.ends_with?(id, "-") -> {:id_trailing_dash, []}
      String.contains?(id, "--") -> {:id_double_dash, []}
      id in @reserved -> {:id_reserved, [id: id]}
      true -> nil
    end
  end
end
