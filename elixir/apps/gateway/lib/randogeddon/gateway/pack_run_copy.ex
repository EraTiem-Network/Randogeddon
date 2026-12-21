defmodule Randogeddon.Gateway.PackRunCopy do
  @moduledoc """
  The copy of a tracker pack PopTracker runs on (PopTrackers.kt's `runCopy`, `sectionsLua`, `itemsLua`): every file of
  the pack's zip below its root, the pack's `scripts/init.lua` (its variant's and the root's) renamed
  `scripts/rg_pack_init.lua` with ours in its place (`priv/poptracker/randogeddon.lua`, a copy of the Kotlin gateway's
  `poptracker/randogeddon.lua`, kept the same by a test), the pack's sections with their visibility rules
  (`scripts/rg_sections.lua`) and the codes of the items to report (`scripts/rg_items.lua`) beside it, and the manifest
  without its `versions_url` (PopTracker would ask the internet for updates, and where its host isn't one PopTracker
  trusts, ask on its console first, without end), read as the pack reader reads it: a byte order mark before it taken
  away. The zip was checked at its upload (its size, its entries, no path out of it); an entry leading out is skipped
  even so.

  `Randogeddon.Gateway.TrackerPacks.run_copy/3` writes one per pack, variant and preparation; `revision/0` is in its
  folder's name (PopTrackers.kt's `RUN_COPY`): a copy an earlier revision wrote is written anew once.
  2: the manifest without its `versions_url` also where it starts with a byte order mark.
  """

  alias Randogeddon.Gateway.PackJson
  alias Randogeddon.Gateway.PackReader
  alias Randogeddon.Gateway.PackZip

  @revision 2
  # The most codes a run copy asks PopTracker about, and the most item states taken of its line
  @max_item_codes 4_000
  # The most entries a pack's zip may have (PackReader's)
  @max_entries 5_000

  @typedoc "A section of the pack as PopTracker names it, with the visibility rule sets that hold for it."
  @type section :: %{code: String.t(), visibility: [[[String.t()]]]}

  @doc "The revision of what `write/6` writes."
  @spec revision() :: pos_integer()
  def revision, do: @revision

  @doc "The most item codes a run copy names."
  @spec max_item_codes() :: pos_integer()
  def max_item_codes, do: @max_item_codes

  @doc "Our Lua file, run before the pack's own `init.lua`: the gateway's `priv/poptracker/randogeddon.lua`."
  @spec our_lua() :: binary()
  def our_lua, do: File.read!(our_lua_path())

  @doc "Where our Lua file is (the gateway's `priv/`)."
  @spec our_lua_path() :: Path.t()
  def our_lua_path do
    case :code.priv_dir(:gateway) do
      {:error, _reason} -> raise "poptracker/randogeddon.lua is missing: the gateway has no priv/"
      dir -> Path.join(to_string(dir), "poptracker/randogeddon.lua")
    end
  end

  @doc """
  Writes the copy of the pack's zip `bytes` (its `root`, `\"\"` or its one folder) for `variant` in `dest`, made anew
  (beside it first, `<dest>.new`, then moved there): with our Lua, the `sections` and the codes of the `items` to
  report. Raises where it can't be written.
  """
  @spec write(binary(), String.t(), String.t(), [section()], Path.t(), [String.t()]) :: :ok
  def write(bytes, root, variant, sections, dest, items) do
    dest = Path.expand(dest)
    fresh = dest <> ".new"
    _ = File.rm_rf(fresh)
    File.mkdir_p!(fresh)

    prefix =
      case String.trim_trailing(root, "/") do
        "" -> ""
        trimmed -> trimmed <> "/"
      end

    copy_entries(bytes, prefix, fresh)
    lua = our_lua()
    folders = if variant == "", do: [""], else: [variant, ""]
    Enum.each(folders, &ours(fresh, &1, {lua, sections_lua(sections), items_lua(items)}))
    without_update_check(Path.join(fresh, "manifest.json"))
    _ = File.rm_rf(dest)
    File.rename!(fresh, dest)
  end

  defp copy_entries(bytes, prefix, fresh) do
    case PackZip.entries(bytes, @max_entries) do
      {:ok, entries} -> Enum.each(entries, &copy_entry(bytes, &1, prefix, fresh))
      {:error, why} -> raise "the pack's zip can't be read: #{why}"
      {:too_many, count} -> raise "the pack's zip holds #{count} files"
    end
  end

  defp copy_entry(bytes, entry, prefix, fresh) do
    name = String.replace(entry.name, "\\", "/")
    path = below(name, prefix)

    if not entry.directory and path not in [nil, ""] and PackReader.pack_path(path) == path do
      target = Path.expand(path, fresh)
      _ = if String.starts_with?(target, fresh <> "/"), do: unpack(bytes, entry, target)
    end

    :ok
  end

  defp below(name, prefix) do
    if String.starts_with?(name, prefix), do: binary_part(name, byte_size(prefix), byte_size(name) - byte_size(prefix))
  end

  defp unpack(bytes, entry, target) do
    File.mkdir_p!(Path.dirname(target))

    written =
      File.open!(target, [:write, :binary], fn file ->
        PackZip.reduce(bytes, entry, :ok, fn
          piece, :ok -> {:cont, IO.binwrite(file, piece)}
          _piece, error -> {:halt, error}
        end)
      end)

    case written do
      {:ok, :ok} -> :ok
      other -> raise "#{entry.name} can't be unpacked: #{inspect(other)}"
    end
  end

  # Our init.lua in place of the folder's own, which it runs after its own start
  defp ours(fresh, folder, {lua, sections, items}) do
    scripts = if folder == "", do: Path.join(fresh, "scripts"), else: Path.join([fresh, folder, "scripts"])
    init = Path.join(scripts, "init.lua")

    if File.exists?(init) do
      File.rename!(init, Path.join(scripts, "rg_pack_init.lua"))
      File.write!(init, lua)
      File.write!(Path.join(scripts, "rg_sections.lua"), sections)
      File.write!(Path.join(scripts, "rg_items.lua"), items)
    end

    :ok
  end

  # As the pack reader reads it: with a byte order mark before it, it wouldn't parse and would keep its versions_url
  defp without_update_check(manifest) do
    if File.exists?(manifest) do
      text = manifest |> File.read!() |> String.replace_invalid() |> String.replace_prefix("\uFEFF", "")

      case PackJson.parse(text) do
        {:ok, {:obj, pairs}} ->
          kept = Enum.reject(pairs, &versions_url?/1)
          File.write!(manifest, encode({:obj, kept}))

        _other ->
          :ok
      end
    end

    :ok
  end

  defp versions_url?({key, _value}), do: key == "versions_url"

  # A pack's JSON written back compact, as kotlinx.serialization's `JsonElement.toString` writes it: a value the pack
  # wrote without quotes as it was written
  defp encode({:obj, pairs}) do
    ["{", Enum.map_intersperse(pairs, ",", fn {key, value} -> [JSON.encode!(key), ":", encode(value)] end), "}"]
  end

  defp encode(list) when is_list(list), do: ["[", Enum.map_intersperse(list, ",", &encode/1), "]"]
  defp encode({:lit, text}), do: text
  defp encode(nil), do: "null"
  defp encode(text) when is_binary(text), do: JSON.encode!(text)

  @doc "`text` as a Lua string literal: quotes and backslashes escaped, control characters as `\\ddd`."
  @spec lua_string(String.t()) :: String.t()
  def lua_string(text) do
    escaped = for <<c::utf8 <- text>>, into: "", do: lua_char(c)
    "\"" <> escaped <> "\""
  end

  defp lua_char(c) when c in [?", ?\\], do: <<?\\, c>>
  defp lua_char(c) when c < 0x20, do: "\\" <> String.pad_leading(Integer.to_string(c), 3, "0")
  defp lua_char(c), do: <<c::utf8>>

  @doc "`scripts/rg_sections.lua` of a run copy: `RG_SECTIONS`, each section's code and its visibility's rule sets."
  @spec sections_lua([section()]) :: String.t()
  def sections_lua(sections) do
    lines =
      for section <- sections do
        ["  {", lua_string(section.code), ", {", Enum.map_intersperse(section.visibility, ", ", &rule_set/1), "}},\n"]
      end

    IO.iodata_to_binary([
      "-- Written by Randogeddon's gateway: the pack's sections and their visibility rules (randogeddon.lua)\n",
      "RG_SECTIONS = {\n",
      lines,
      "}\n"
    ])
  end

  defp rule_set(set), do: ["{", Enum.map_intersperse(set, ", ", &rule/1), "}"]
  defp rule(rule), do: ["{", Enum.map_intersperse(rule, ", ", &lua_string/1), "}"]

  @doc """
  `scripts/rg_items.lua` of a run copy: `RG_ITEMS`, the codes of the items to report (randogeddon.lua), each once,
  empty ones left out, `max_item_codes/0` at most.
  """
  @spec items_lua([String.t()]) :: String.t()
  def items_lua(items) do
    codes = items |> Enum.reject(&(&1 == "")) |> Enum.uniq() |> Enum.take(@max_item_codes)

    IO.iodata_to_binary([
      "-- Written by Randogeddon's gateway: the codes of the items the pack's item grids name (randogeddon.lua)\n",
      "RG_ITEMS = {\n",
      Enum.map(codes, &["  ", lua_string(&1), ",\n"]),
      "}\n"
    ])
  end
end
