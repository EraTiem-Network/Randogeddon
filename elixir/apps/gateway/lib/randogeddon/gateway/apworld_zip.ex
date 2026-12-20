defmodule Randogeddon.Gateway.ApworldZip do
  @moduledoc """
  An APWorld as a file (Apworlds.kt's `apworldName`, `lookAt`, `apworldManifest` and their helpers): a library file's
  name, an upload's one pass over its entries, a manifest (`archipelago.json`) read without loading the world.

  Kotlin read an upload with `ZipInputStream` (its local headers, in their order); here the entries come from its
  central directory (Erlang's `:zip.list_dir/1`, in that directory's order, which is the files' as every zip program
  writes them), and each entry's data is inflated from its local header on, a piece at a time, every byte counted: a
  zip made to keep a core busy is refused as it inflates (`max_unpacked/0`), never held whole.
  """

  # The most an apworld may unpack to (its data packed well): more is no world, but a zip made to keep a core busy
  @max_unpacked 1024 * 1024 * 1024
  # An `archipelago.json` is a few lines: more is no manifest
  @manifest_bytes 64 * 1024
  # How much is inflated at once
  @piece 64 * 1024

  defmodule Manifest do
    @moduledoc """
    What an APWorld's `archipelago.json` says about it (Archipelago 0.6 and newer, Apworlds.kt's `ApworldManifest`):
    its game, its own version (`world_version`), the oldest release it needs (`minimum_ap_version`).
    """

    defstruct [:game, :version, :minimum_ap]

    @type t :: %__MODULE__{game: String.t() | nil, version: String.t() | nil, minimum_ap: String.t() | nil}
  end

  @typedoc """
  What one pass over an upload found (Kotlin's `ApworldLook`): what's wrong with it (`nil`: nothing), its world
  folder, its manifest.
  """
  @type look :: %{problem: String.t() | nil, world: String.t() | nil, manifest: Manifest.t() | nil}

  @doc "The most an APWorld may unpack to (bytes)."
  @spec max_unpacked() :: pos_integer()
  def max_unpacked, do: @max_unpacked

  @doc """
  A file name for the library: no path, only safe characters (`A-Z a-z 0-9 . _ -`, others become `_`), no leading
  dots, ending in `.apworld`; why not where nothing is left of it.
  """
  @spec name(String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def name(given) do
    stem =
      given
      |> last_part("/")
      |> last_part("\\")
      |> String.trim()
      |> remove_suffix(".apworld")
      |> remove_suffix(".zip")
      |> String.replace(~r/[^A-Za-z0-9._-]/u, "_")
      |> String.trim_leading(".")

    if stem == "", do: {:error, "Not a file name: #{given}"}, else: {:ok, stem <> ".apworld"}
  end

  defp last_part(text, separator), do: text |> String.split(separator) |> List.last()

  defp remove_suffix(text, suffix) do
    if String.ends_with?(text, suffix), do: binary_part(text, 0, byte_size(text) - byte_size(suffix)), else: text
  end

  @doc """
  Reads an uploaded APWorld once, entry by entry. It must be a zip with one world folder (`<world>/__init__.py`;
  Archipelago imports it by that name, so it must be one a Python module can have), no entry may lead out of it, and
  it may unpack to no more than `max_unpacked/0`. Its manifest is the one `manifest/1` reads from a file.
  """
  @spec look_at(binary()) :: look()
  def look_at(bytes) when is_binary(bytes) do
    case list({:bytes, bytes}) do
      {:ok, []} -> look("not a valid zip")
      {:ok, entries} -> walk(bytes, entries, %{unpacked: 0, worlds: [], manifest: nil})
      {:error, why} -> look("not a valid zip (#{why})")
    end
  end

  defp look(problem), do: %{problem: problem, world: nil, manifest: nil}

  defp walk(_bytes, [], seen) do
    worlds = Enum.reverse(seen.worlds)

    manifest =
      case seen.manifest do
        {_name, content} when is_binary(content) -> manifest_of(content)
        _none -> nil
      end

    %{problem: world_problem(worlds), world: List.first(worlds), manifest: manifest}
  end

  defp walk(bytes, [entry | rest], seen) do
    name = String.replace(entry.name, "\\", "/")

    if leads_out?(name) do
      look("an entry leads out of the APWorld (#{name})")
    else
      seen = %{seen | worlds: world_of(name, seen.worlds)}
      keep = manifest_entry?(name) and not String.ends_with?(name, "/") and shorter?(name, seen.manifest)

      case read_entry(bytes, entry, seen.unpacked, keep) do
        {:ok, unpacked, kept} -> walk(bytes, rest, %{seen | unpacked: unpacked, manifest: kept(name, kept, seen)})
        {:error, problem} -> look(problem)
      end
    end
  end

  defp leads_out?(name) do
    String.starts_with?(name, "/") or ".." in String.split(name, "/") or Regex.match?(~r/^[A-Za-z]:/, name)
  end

  defp world_of(name, worlds) do
    case Regex.run(~r{^([^/]+)/__init__\.py$}, name) do
      [_, world] -> if world in worlds, do: worlds, else: [world | worlds]
      nil -> worlds
    end
  end

  defp shorter?(_name, nil), do: true
  defp shorter?(name, {kept, _content}), do: String.length(name) < String.length(kept)

  # The manifest's entry so far, with its bytes (`nil`: too long for one)
  defp kept(_name, :none, seen), do: seen.manifest
  defp kept(name, content, _seen), do: {name, content}

  defp world_problem([]), do: "no world inside (an APWorld holds a folder with an __init__.py)"

  defp world_problem([_, _ | _] = worlds) do
    "more than one world inside (#{worlds |> Enum.sort() |> Enum.join(", ")})"
  end

  defp world_problem([world]) do
    if Regex.match?(~r/^[A-Za-z_][A-Za-z0-9_]*$/, world) do
      nil
    else
      "its world #{world} isn't a name Archipelago can load"
    end
  end

  # An entry (`/` as the separator) that can be an APWorld's manifest: `archipelago.json` at its top or one folder down
  defp manifest_entry?(name) do
    parts = String.split(name, "/")
    List.last(parts) == "archipelago.json" and length(parts) <= 2
  end

  # The entry's data inflated and counted (`unpacked`: all entries' so far); with `keep`, its bytes up to one more
  # than a manifest may have (`nil` beyond: no manifest), else `:none`
  defp read_entry(bytes, entry, unpacked, keep) do
    acc = %{unpacked: unpacked, kept: if(keep, do: [], else: :none), size: 0}

    with {:ok, data, method} <- entry_data(bytes, entry),
         {:ok, acc} <- unpack(method, data, acc) do
      {:ok, acc.unpacked, kept_bytes(acc)}
    end
  end

  defp kept_bytes(%{kept: :none}), do: :none
  defp kept_bytes(%{size: size}) when size > @manifest_bytes, do: nil
  defp kept_bytes(%{kept: kept}), do: IO.iodata_to_binary(kept)

  # Its data: after its local header (whose name and extra field may differ in length from the directory's)
  defp entry_data(bytes, %{offset: offset, compressed: compressed}) do
    with true <- offset + 30 <= byte_size(bytes),
         {:ok, method, skip} <- local_header(binary_part(bytes, offset, 30)),
         true <- offset + skip + compressed <= byte_size(bytes) do
      {:ok, binary_part(bytes, offset + skip, compressed), method}
    else
      _ -> {:error, "not a valid zip (an entry's header is broken)"}
    end
  end

  # A local header's method, and how far its data starts after it: its name and extra field
  defp local_header(header) do
    case header do
      <<"PK", 3, 4, _::32, method::little-16, _::128, name::little-16, extra::little-16, _::binary>> ->
        {:ok, method, 30 + name + extra}

      _ ->
        :error
    end
  end

  defp unpack(0, data, acc), do: stored(data, acc)
  defp unpack(8, data, acc), do: inflate(data, acc)
  defp unpack(method, _data, _acc), do: {:error, "not a valid zip (invalid compression method #{method})"}

  defp stored(<<>>, acc), do: {:ok, acc}

  defp stored(data, acc) do
    size = min(byte_size(data), @piece)
    <<piece::binary-size(^size), rest::binary>> = data
    with {:ok, acc} <- counted(piece, acc), do: stored(rest, acc)
  end

  defp inflate(data, acc) do
    z = :zlib.open()

    try do
      # Raw deflate (no zlib header), as in a zip
      :ok = :zlib.inflateInit(z, -15)

      with {:ok, acc} <- inflate_pieces(z, data, acc),
           :ok <- stream_end(z) do
        {:ok, acc}
      end
    after
      :zlib.close(z)
    end
  end

  defp inflate_pieces(_z, <<>>, acc), do: {:ok, acc}

  defp inflate_pieces(z, data, acc) do
    size = min(byte_size(data), @piece)
    <<piece::binary-size(^size), rest::binary>> = data
    with {:ok, acc} <- drain(z, piece, acc), do: inflate_pieces(z, rest, acc)
  end

  # Inflates the input and what is pending, a little at a time (safeInflate), until it needs more input:
  # safeInflate's `:finished` means the input given is used up, not the stream's end
  defp drain(z, input, acc) do
    case safe_inflate(z, input) do
      {:finished, output} ->
        counted(IO.iodata_to_binary(output), acc)

      {:continue, output} ->
        with {:ok, acc} <- counted(IO.iodata_to_binary(output), acc), do: drain(z, [], acc)

      :error ->
        {:error, "not a valid zip (an entry's data isn't deflated)"}
    end
  end

  defp safe_inflate(z, input) do
    case :zlib.safeInflate(z, input) do
      {:need_dictionary, _adler, _output} -> :error
      result -> result
    end
  rescue
    ErlangError -> :error
  end

  # Erlang's zlib says at the inflate's end whether the stream ended (data_error: it didn't)
  defp stream_end(z) do
    :zlib.inflateEnd(z)
    :ok
  rescue
    ErlangError -> {:error, "not a valid zip (an entry ends early)"}
  end

  defp counted(<<>>, acc), do: {:ok, acc}

  defp counted(data, acc) do
    unpacked = acc.unpacked + byte_size(data)

    if unpacked > @max_unpacked do
      {:error, "it unpacks to more than #{div(@max_unpacked, 1024 * 1024 * 1024)} GB"}
    else
      {:ok, keep(%{acc | unpacked: unpacked}, data)}
    end
  end

  # Of the manifest no more is kept than one may have (and one byte more, to tell it was longer)
  defp keep(%{kept: :none} = acc, _data), do: acc
  defp keep(%{size: size} = acc, _data) when size > @manifest_bytes, do: acc

  defp keep(acc, data) do
    piece = binary_part(data, 0, min(byte_size(data), @manifest_bytes + 1 - acc.size))
    %{acc | kept: [acc.kept, piece], size: acc.size + byte_size(piece)}
  end

  @doc """
  `apworld`'s `archipelago.json` (at its top or in its one directory, the shortest path), read without loading it;
  `nil` without one, one that isn't JSON or is too long for one, or no zip at all. Values that aren't short text are
  left out.
  """
  @spec manifest(Path.t()) :: Manifest.t() | nil
  def manifest(apworld) do
    with {:ok, entries} <- list({:path, apworld}),
         %{} = entry <- manifest_entry(entries),
         {:ok, content} <- read_file_entry(apworld, entry) do
      manifest_of(content)
    else
      _ -> nil
    end
  end

  defp manifest_entry(entries) do
    entries
    |> Enum.map(&%{&1 | name: String.replace(&1.name, "\\", "/")})
    |> Enum.filter(&(manifest_entry?(&1.name) and not String.ends_with?(&1.name, "/")))
    |> Enum.min_by(&String.length(&1.name), fn -> nil end)
  end

  # The entry's bytes read from the file at its offsets: its local header, then its data (a manifest's: a few KB)
  defp read_file_entry(_apworld, %{size: size}) when size > @manifest_bytes, do: :error
  defp read_file_entry(_apworld, %{compressed: compressed}) when compressed > 2 * @manifest_bytes + 1024, do: :error

  defp read_file_entry(apworld, entry) do
    case :file.open(apworld, [:read, :binary, :raw]) do
      {:ok, file} ->
        try do
          read_open_entry(file, entry)
        after
          _ = :file.close(file)
        end

      {:error, _reason} ->
        :error
    end
  end

  defp read_open_entry(file, %{offset: offset, compressed: compressed}) do
    with {:ok, header} <- :file.pread(file, offset, 30),
         {:ok, method, skip} <- local_header(header),
         {:ok, data} when byte_size(data) == compressed <- :file.pread(file, offset + skip, compressed),
         {:ok, %{kept: kept, size: size}} when size <= @manifest_bytes <-
           unpack(method, data, %{unpacked: 0, kept: [], size: 0}) do
      {:ok, IO.iodata_to_binary(kept)}
    else
      _ -> :error
    end
  end

  # A manifest's fields; `nil` for one that isn't a JSON object. Values that aren't short text are left out
  defp manifest_of(content) do
    case JSON.decode(content) do
      {:ok, fields} when is_map(fields) ->
        %Manifest{
          game: text(fields, "game"),
          version: text(fields, "world_version"),
          minimum_ap: text(fields, "minimum_ap_version")
        }

      _ ->
        nil
    end
  end

  defp text(fields, key) do
    case Map.get(fields, key) do
      value when is_binary(value) ->
        case value |> String.trim() |> String.slice(0, 80) do
          "" -> nil
          short -> short
        end

      _ ->
        nil
    end
  end

  # The zip's entries from its central directory: name, sizes and local header's offset
  # (`{:bytes, zip}` in memory, `{:path, file}` on disk)
  defp list(archive) do
    source =
      case archive do
        {:bytes, bytes} -> bytes
        {:path, path} -> String.to_charlist(path)
      end

    case :zip.list_dir(source) do
      {:ok, items} -> {:ok, for(item <- items, elem(item, 0) == :zip_file, do: entry(item))}
      {:error, reason} -> {:error, reason_text(reason)}
    end
  rescue
    e -> {:error, Exception.message(e)}
  catch
    kind, reason -> {:error, "#{kind}: #{inspect(reason)}"}
  end

  defp entry(item) do
    info = elem(item, 2)

    %{
      name: item |> elem(1) |> List.to_string(),
      offset: elem(item, 4),
      compressed: elem(item, 5),
      size: elem(info, 1)
    }
  end

  defp reason_text(reason) when is_atom(reason), do: Atom.to_string(reason)
  defp reason_text(reason), do: inspect(reason)
end
