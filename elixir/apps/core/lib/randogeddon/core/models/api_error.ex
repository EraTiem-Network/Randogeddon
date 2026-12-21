defmodule Randogeddon.Core.Models.ApiError do
  @moduledoc """
  An answer that isn't data: why something was refused (shared's Api.kt `ApiError`). The gateway sends `message` alone;
  `code` is one of shared's `Problem` names (Problem.kt), kept as text here until the gateway sends one. Its sample:
  contract/gateway/api_error*.json.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:message]
  defstruct [:message, code: nil, args: %{}, detail: nil]

  @type t :: %__MODULE__{
          message: String.t(),
          code: String.t() | nil,
          args: %{optional(String.t()) => String.t()},
          detail: String.t() | nil
        }

  @doc "As `ApiJson` writes it: `code` and `detail` left out when `nil`, `args` always."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = error) do
    ApiJson.encode_object(%{
      "message" => error.message,
      "code" => error.code,
      "args" => error.args,
      "detail" => error.detail
    })
  end

  @doc "As `ApiJson` reads it: unknown keys ignored, the types strictly."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, message} <- ApiJson.required_string(object, "message"),
         {:ok, code} <- ApiJson.optional_string(object, "code"),
         {:ok, args} <- ApiJson.string_map(object, "args", %{}),
         {:ok, detail} <- ApiJson.optional_string(object, "detail") do
      {:ok, %__MODULE__{message: message, code: code, args: args, detail: detail}}
    end
  end
end
