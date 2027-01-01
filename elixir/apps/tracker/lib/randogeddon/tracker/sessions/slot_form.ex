defmodule Randogeddon.Tracker.Sessions.SlotForm do
  @moduledoc """
  A slot set in the web app's form: its name, its game and the options changed from their defaults (`SlotForm`), and the
  player YAML it stands for. Whether an option exists and takes its value, Generate.py says.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:name, :game, :options]
  defstruct [:name, :game, :options]

  @typedoc "An option's value: a text, a number, a switch, a list of these, or numbers and texts by their names."
  @type value :: String.t() | number() | boolean() | [value()] | %{optional(String.t()) => value()}
  @type t :: %__MODULE__{name: String.t(), game: String.t(), options: %{optional(String.t()) => value()}}

  @doc "As `ApiJson` reads it from an object."
  @spec from_object(term()) :: {:ok, t()} | {:error, String.t()}
  def from_object(object) when is_map(object) do
    with {:ok, name} <- ApiJson.string(object, "name", :required),
         {:ok, game} <- ApiJson.string(object, "game", :required),
         {:ok, options} <- ApiJson.map(object, "options", %{}, &value/1) do
      {:ok, %__MODULE__{name: String.trim(name), game: game, options: options}}
    end
  end

  def from_object(_other), do: {:error, "form: not an object"}

  defp value(value) when is_binary(value) or is_number(value) or is_boolean(value), do: {:ok, value}

  defp value(values) when is_list(values),
    do: if(Enum.all?(values, &plain?/1), do: {:ok, values}, else: {:error, "not an option's value"})

  defp value(values) when is_map(values),
    do:
      if(Enum.all?(values, fn {_key, one} -> plain?(one) end),
        do: {:ok, values},
        else: {:error, "not an option's value"}
      )

  defp value(_other), do: {:error, "not an option's value"}

  defp plain?(value), do: is_binary(value) or is_number(value) or is_boolean(value)

  @doc "As an answer's object."
  @spec to_object(t()) :: ApiJson.object()
  def to_object(%__MODULE__{} = form), do: %{"name" => form.name, "game" => form.game, "options" => form.options}

  @doc "Its player YAML."
  @spec yaml(t()) :: String.t()
  def yaml(%__MODULE__{name: name, game: game, options: options}) do
    lines = for {option, value} <- Enum.sort(options), do: "  #{text(option)}: #{written(value)}\n"
    body = if lines == [], do: " {}\n", else: ["\n" | lines]
    IO.iodata_to_binary(["name: ", text(name), "\ngame: ", text(game), "\n", text(game), ":", body])
  end

  defp written(value) when is_binary(value), do: text(value)
  defp written(values) when is_list(values), do: "[#{Enum.map_join(values, ", ", &written/1)}]"

  defp written(values) when is_map(values),
    do: "{#{values |> Enum.sort() |> Enum.map_join(", ", fn {key, value} -> "#{text(key)}: #{written(value)}" end)}}"

  defp written(value), do: JSON.encode!(value)

  # A JSON text is a quoted YAML one; what YAML doesn't take as it is, escaped
  defp text(text) do
    Regex.replace(~r/[\x{7F}-\x{9F}\x{2028}\x{2029}\x{FEFF}]/u, JSON.encode!(text), fn <<char::utf8>> ->
      "\\u" <> (char |> Integer.to_string(16) |> String.pad_leading(4, "0"))
    end)
  end
end
