defmodule Randogeddon.Gateway.Minecraft.DigSlots do
  @moduledoc """
  The Minecraft Dig slots of a seed (Minecraft.kt's `digSlots`): its patches `AP_<seed>_P<n>_<slot>.apmcdig`, each a
  zip with the slot's `data.json` (its settings and its connection), which the minecraft service gets to make the
  slot's server.

  The seed zip is read through `Randogeddon.Gateway.SeedZip` (never following a link Archipelago's user put there);
  of each patch at most `max_dig_patch/0` bytes are read, and in them its `data.json` is looked for entry by entry
  (the local headers, as Kotlin's `ZipInputStream` reads a patch as it comes), inflated to at most `max_dig_data/0`
  bytes. A patch that isn't a zip, one cut by the limit before its `data.json` ends, one whose `data.json` is longer,
  is no slot (the others still are).

  Unlike `ZipInputStream`, an entry before `data.json` that has no sizes in its local header (a data descriptor
  after its data, bit 3) ends the look: the patch is no slot. Python's `zipfile` writing to a file (Archipelago's
  patches) puts the sizes into the header; a `data.json` without them is still read where it is deflated.
  """

  import Bitwise

  alias Randogeddon.Gateway.SeedZip

  @dig_patch ~r/\AAP_[^_]+_P(\d+)_(.+)\.apmcdig\z/
  @max_dig_data 1024 * 1024
  @max_dig_patch 4 * 1024 * 1024
  @int_max 2_147_483_647

  @typedoc "One Minecraft Dig slot of a seed (`DigSlot`): its number, its name, its patch's `data.json`."
  @type slot :: %{number: non_neg_integer(), name: String.t(), data: String.t()}

  @doc """
  The most bytes of a patch's `data.json` that are read: a real one is a few KB; a longer one, which only a made-up
  seed has, is no slot.
  """
  @spec max_dig_data() :: pos_integer()
  def max_dig_data, do: @max_dig_data

  @doc "The most bytes of a patch that are read to find its `data.json`: a real patch is a few KB."
  @spec max_dig_patch() :: pos_integer()
  def max_dig_patch, do: @max_dig_patch

  @doc "The Minecraft Dig slots of the seed zip `seed` (a path), by their number; `{:error, reason}`: it can't be read."
  @spec read(Path.t()) :: {:ok, [slot()]} | {:error, term()}
  def read(seed) do
    dir = Path.dirname(seed)
    name = Path.basename(seed)

    with {:ok, entries} <- SeedZip.entries(dir, name) do
      slots =
        entries
        |> Enum.reject(& &1.directory)
        |> Enum.flat_map(&slot_of(dir, name, &1.name))
        |> Enum.sort_by(& &1.number)

      {:ok, slots}
    end
  end

  defp slot_of(dir, name, entry) do
    with [_all, number, slot] <- Regex.run(@dig_patch, entry |> String.split("/") |> List.last()),
         {number, ""} when number <= @int_max <- Integer.parse(number),
         {:ok, patch} <- patch_bytes(dir, name, entry),
         data when is_binary(data) <- data(patch) do
      [%{number: number, name: slot, data: data}]
    else
      _other -> []
    end
  end

  # At most @max_dig_patch bytes of the patch: the reading stops there (thrown out of SeedZip's, which closes the file)
  defp patch_bytes(dir, name, entry) do
    case SeedZip.reduce_entry(dir, name, entry, {[], 0}, &keep/2) do
      {:ok, {kept, _size}} -> {:ok, IO.iodata_to_binary(kept)}
      {:error, _reason} = error -> error
    end
  catch
    {__MODULE__, :enough, kept} -> {:ok, IO.iodata_to_binary(kept)}
  end

  defp keep(piece, {kept, size}) do
    take = min(byte_size(piece), @max_dig_patch - size)
    kept = [kept, binary_part(piece, 0, take)]
    if size + take >= @max_dig_patch, do: throw({__MODULE__, :enough, kept}), else: {kept, size + take}
  end

  @doc """
  The `data.json` of a patch's bytes `patch` (all of it, or its first `max_dig_patch/0` bytes) as text, its
  entries looked at one by one from the start; `nil`: none there whole, or a longer one than `max_dig_data/0`.
  """
  @spec data(binary()) :: String.t() | nil
  def data(patch) when is_binary(patch) do
    case entry(patch) do
      {:data, data} -> String.replace_invalid(data)
      _other -> nil
    end
  end

  # Each local header in turn: `data.json`, else the entry passed over by its size
  defp entry(
         <<"PK", 3, 4, _version::little-16, flags::little-16, method::little-16, _time::little-32, _crc::little-32,
           compressed::little-32, size::little-32, name_size::little-16, extra_size::little-16, rest::binary>>
       ) do
    case rest do
      <<"data.json", rest::binary>> when name_size == 9 -> data_json(skip(rest, extra_size), flags, method, compressed)
      _other -> next_entry(skip(rest, name_size + extra_size), flags, compressed, size)
    end
  end

  defp entry(_bytes), do: :none

  defp next_entry(nil, _flags, _compressed, _size), do: :none
  defp next_entry(_rest, flags, _compressed, _size) when (flags &&& 8) != 0, do: :none
  defp next_entry(_rest, _flags, 0xFFFF_FFFF, _size), do: :none
  defp next_entry(rest, _flags, compressed, _size), do: rest |> skip(compressed) |> entry_or_none()

  defp entry_or_none(nil), do: :none
  defp entry_or_none(rest), do: entry(rest)

  defp skip(bytes, count) when byte_size(bytes) < count, do: nil
  defp skip(bytes, count), do: binary_part(bytes, count, byte_size(bytes) - count)

  defp data_json(nil, _flags, _method, _compressed), do: :none

  # Stored: its size in the header, all of it there
  defp data_json(rest, flags, 0, compressed) when (flags &&& 8) == 0 do
    cond do
      compressed > @max_dig_data -> :none
      byte_size(rest) < compressed -> :none
      true -> {:data, binary_part(rest, 0, compressed)}
    end
  end

  # Deflated: its compressed bytes as the header says, or (a data descriptor after it) as far as the stream goes
  defp data_json(rest, flags, 8, compressed) do
    cond do
      (flags &&& 8) != 0 -> inflate(rest)
      byte_size(rest) < compressed -> :none
      true -> inflate(binary_part(rest, 0, compressed))
    end
  end

  defp data_json(_rest, _flags, _method, _compressed), do: :none

  # Raw deflate, inflated to at most @max_dig_data bytes; whole only where the stream ended
  defp inflate(input) do
    z = :zlib.open()

    try do
      :ok = :zlib.inflateInit(z, -15)
      inflated(z, more(z, :zlib.safeInflate(z, input), [], 0))
    rescue
      ErlangError -> :none
    after
      :zlib.close(z)
    end
  end

  defp inflated(z, {:ok, data}) do
    # Raises (data_error) where the stream didn't end: a data.json cut off
    :ok = :zlib.inflateEnd(z)
    {:data, data}
  end

  defp inflated(_z, :none), do: :none

  defp more(z, {:continue, output}, acc, size) do
    size = size + IO.iodata_length(output)
    if size > @max_dig_data, do: :none, else: more(z, :zlib.safeInflate(z, []), [acc, output], size)
  end

  defp more(_z, {:finished, output}, acc, size) do
    if size + IO.iodata_length(output) > @max_dig_data, do: :none, else: {:ok, IO.iodata_to_binary([acc, output])}
  end

  defp more(_z, _other, _acc, _size), do: :none
end
