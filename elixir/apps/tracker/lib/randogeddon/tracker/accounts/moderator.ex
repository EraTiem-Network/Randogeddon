defmodule Randogeddon.Tracker.Accounts.Moderator do
  @moduledoc """
  The client of the moderator, the container that looks at an uploaded picture (`POST /check` with its bytes, the shared
  key in `X-Key`) and makes the small WebP to keep: a picture goes nowhere else. Its answer is only taken whole: a
  moderator away, slow or broken, or a picture other than agreed, is `:unavailable`, never a picture let through.
  """

  alias Randogeddon.Core.ImageHeaders
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Sessions.GameIcons

  # It checks one picture at a time, in about a second: room for a few waiting before
  @timeout_ms 10_000
  @connect_ms 2_000
  # The picture it makes: its edge, and the most it takes
  @edge 256
  @max_bytes 256 * 1024
  @reasons ["sexual", "violence", "hate", "other"]

  @derive {Inspect, except: [:key]}
  @enforce_keys [:url, :key]
  defstruct [:url, :key, req_options: []]

  @type t :: %__MODULE__{url: String.t(), key: String.t(), req_options: keyword()}

  @typedoc "The clean picture; refused for its reasons (`reasons/0`); no picture it can read; or no answer (why)."
  @type result :: {:ok, binary()} | {:refused, [String.t()]} | :unreadable | {:unavailable, String.t()}

  @doc "Why a picture can be refused."
  @spec reasons() :: [String.t()]
  def reasons, do: @reasons

  @doc "The client of `config`; `nil`: no moderator is set up."
  @spec of(Config.t()) :: t() | nil
  def of(%Config{moderator_url: url, moderator_key: key}) do
    if url != "" and key != "", do: %__MODULE__{url: url, key: key}
  end

  @doc "Has `bytes` (a picture) checked."
  @spec check(t(), binary()) :: result()
  def check(%__MODULE__{} = moderator, bytes) do
    defaults = [
      method: :post,
      url: moderator.url <> "/check",
      headers: [{"x-key", moderator.key}, {"content-type", "application/octet-stream"}],
      body: bytes,
      connect_options: [timeout: @connect_ms],
      receive_timeout: @timeout_ms,
      retry: false,
      redirect: false,
      decode_body: false
    ]

    case Req.request(Keyword.merge(defaults, moderator.req_options)) do
      {:ok, %Req.Response{status: 200, body: body}} -> body |> IO.iodata_to_binary() |> answer()
      {:ok, %Req.Response{status: status}} when status in [400, 413, 415, 422] -> :unreadable
      # Also a wrong key (401), its queue full (503)
      {:ok, %Req.Response{status: status}} -> {:unavailable, "it answered #{status}"}
      {:error, exception} -> {:unavailable, Exception.message(exception)}
    end
  end

  defp answer(body) do
    case JSON.decode(body) do
      {:ok, %{"ok" => true, "image" => base64}} when is_binary(base64) -> picture(base64)
      {:ok, %{"ok" => false} = refused} -> {:refused, reasons_of(refused["reasons"])}
      _other -> {:unavailable, "its answer isn't one"}
    end
  end

  # Refused without a reason known here is refused all the same
  defp reasons_of(reasons) when is_list(reasons) do
    case Enum.filter(@reasons, &(&1 in reasons)) do
      [] -> ["other"]
      known -> known
    end
  end

  defp reasons_of(_none), do: ["other"]

  defp picture(base64) do
    with {:ok, bytes} <- Base.decode64(base64),
         true <- clean?(bytes) do
      {:ok, bytes}
    else
      _other -> {:unavailable, "its picture isn't the one agreed on"}
    end
  end

  @doc "Whether `bytes` is a picture as the moderator makes it: a small, whole WebP without metadata or animation."
  @spec clean?(binary()) :: boolean()
  def clean?(bytes) when byte_size(bytes) > @max_bytes, do: false

  def clean?(bytes) do
    case ImageHeaders.info(bytes) do
      %{type: "image/webp", width: @edge, height: @edge} ->
        GameIcons.complete?(bytes, "image/webp") and plain?(chunks(bytes))

      _other ->
        false
    end
  end

  # Only the picture itself: its header and flags, its transparency, its pixels
  defp plain?(chunks), do: chunks != [] and Enum.all?(chunks, &(&1 in ["VP8X", "ALPH", "VP8 ", "VP8L"]))

  # The names of a WebP's chunks (each with its length, padded to even); none if they don't end where it does
  defp chunks(<<_riff::binary-size(12), rest::binary>>), do: chunks(rest, [])

  defp chunks("", names), do: names

  defp chunks(<<name::binary-size(4), size::little-32, rest::binary>>, names) do
    padded = size + rem(size, 2)

    case rest do
      <<_chunk::binary-size(^padded), next::binary>> -> chunks(next, [name | names])
      _cut -> []
    end
  end

  defp chunks(_rest, _names), do: []
end
