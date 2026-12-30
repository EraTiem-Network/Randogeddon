defmodule Randogeddon.Tracker.Sessions.GameIcons do
  @moduledoc """
  The games' icons, uploaded in the admin panel and kept in the database (`Randogeddon.Core.Stores.GameIcons`). One is
  taken only as a PNG, JPEG, GIF or WebP told by its bytes (`Randogeddon.Core.ImageHeaders`: never an SVG, which could
  carry scripts), whole (`complete?/2`), of at most `GameIcon.max_bytes/0` and `GameIcon.min_edge/0` to
  `GameIcon.max_edge/0` pixels each way.
  """

  alias Randogeddon.Core.ImageHeaders
  alias Randogeddon.Core.Models.GameIcon
  alias Randogeddon.Core.Models.GameIconResult
  alias Randogeddon.Core.Models.GameIconUpload
  alias Randogeddon.Core.Stores.GameIcons, as: Store

  @doc "Takes `upload` as its game's icon (replacing the one it had), or says why not; the icons as they are after it."
  @spec upload(GameIconUpload.t()) :: GameIconResult.t()
  def upload(%GameIconUpload{} = upload) do
    with {:ok, game} <- game_name(upload.game),
         {:ok, bytes} <- decoded(upload.base64),
         {:ok, icon} <- check(game, bytes, System.os_time(:millisecond)) do
      :ok = Store.put(icon, bytes)
      %GameIconResult{icons: Store.all()}
    else
      {:error, why} -> %GameIconResult{icons: Store.all(), error: why}
    end
  end

  defp decoded(base64) do
    case Base.decode64(base64, padding: false) do
      {:ok, bytes} -> {:ok, bytes}
      :error -> {:error, "It is not base64"}
    end
  end

  @doc "`name` as a game's name: trimmed, not empty, not too long, nothing unprintable; else why not."
  @spec game_name(String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def game_name(name) do
    game = String.trim(name)

    cond do
      game == "" ->
        {:error, "Name the game"}

      utf16_length(game) > GameIcon.max_name() ->
        {:error, "A game's name has at most #{GameIcon.max_name()} characters"}

      Regex.match?(~r/[\x{00}-\x{1F}\x{7F}-\x{9F}]/u, game) ->
        {:error, "A game's name has no control characters"}

      true ->
        {:ok, game}
    end
  end

  # Its length in UTF-16 units
  defp utf16_length(text), do: text |> :unicode.characters_to_binary(:utf8, :utf16) |> byte_size() |> div(2)

  @doc "`bytes`, uploaded at `at` (ms), as `game`'s icon: checked, and named by its hash; or the reason it isn't taken."
  @spec check(String.t(), binary(), integer()) :: {:ok, GameIcon.t()} | {:error, String.t()}
  def check(game, bytes, at) do
    with :ok <- if(byte_size(bytes) > GameIcon.max_bytes(), do: {:error, too_large()}, else: :ok),
         {:ok, info} <- image(bytes),
         :ok <- if(complete?(bytes, info.type), do: :ok, else: {:error, "The image is incomplete or damaged"}),
         :ok <- edges(info) do
      hash = :sha256 |> :crypto.hash(bytes) |> Base.encode16(case: :lower) |> binary_part(0, 32)

      {:ok,
       %GameIcon{
         game: game,
         file: "#{hash}.#{info.ending}",
         type: info.type,
         width: info.width,
         height: info.height,
         size: byte_size(bytes),
         hash: hash,
         uploaded_at: at
       }}
    end
  end

  defp image(bytes) do
    case ImageHeaders.info(bytes) do
      nil -> {:error, "It is no PNG, JPEG, GIF or WebP image"}
      info -> {:ok, info}
    end
  end

  defp edges(%{width: width, height: height}) do
    {min, max} = {GameIcon.min_edge(), GameIcon.max_edge()}

    if width in min..max and height in min..max do
      :ok
    else
      {:error, "It is #{width}x#{height} pixels: from #{min} to #{max} each way are taken"}
    end
  end

  defp too_large, do: "It is larger than #{div(GameIcon.max_bytes(), 1024 * 1024)} MB"

  @doc """
  Whether `bytes`, an image of `type` by its header, holds together to its end: a PNG's last chunk is `IEND`, a JPEG
  ends with its EOI marker (`FF D9`), a GIF with its trailer (`3B`), a WebP's RIFF size is the file's. What follows an
  image's end (a script or an archive appended) or a cut-off file is not taken.
  """
  @spec complete?(binary(), String.t()) :: boolean()
  def complete?(bytes, "image/png") do
    n = byte_size(bytes)
    n >= 20 and binary_part(bytes, n - 8, 4) == "IEND" and png_chunks?(bytes, 8)
  end

  def complete?(bytes, "image/jpeg") do
    n = byte_size(bytes)
    n >= 4 and binary_part(bytes, n - 2, 2) == <<0xFF, 0xD9>>
  end

  def complete?(bytes, "image/gif") do
    n = byte_size(bytes)
    n >= 14 and binary_part(bytes, n - 1, 1) == <<0x3B>>
  end

  def complete?(<<"RIFF", size::little-32, _::binary>> = bytes, "image/webp"),
    do: byte_size(bytes) >= 12 and size + 8 == byte_size(bytes)

  def complete?(_bytes, _type), do: false

  # A PNG's chunks, after its signature, follow each other by their lengths to IEND, the last one, at its end
  defp png_chunks?(bytes, at) when at + 12 <= byte_size(bytes) do
    <<_::binary-size(^at), length::32, type::binary-size(4), _::binary>> = bytes
    next = at + 12 + length

    cond do
      next > byte_size(bytes) -> false
      type == "IEND" -> next == byte_size(bytes)
      true -> png_chunks?(bytes, next)
    end
  end

  defp png_chunks?(_bytes, _at), do: false
end
