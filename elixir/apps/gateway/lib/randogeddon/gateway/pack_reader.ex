defmodule Randogeddon.Gateway.PackReader do
  @moduledoc """
  A PopTracker pack read as data, by its documented format (PopTracker's doc/PACKS.md; PackReader.kt): its manifest,
  its maps, its locations with where they are on the maps (`Randogeddon.Gateway.PackReader.Locations`), its layouts'
  tabs (`Randogeddon.Gateway.PackReader.Tabs`) and its items (`Randogeddon.Gateway.PackItemsReader`). Nothing of it
  runs: its Lua is only searched for the calls that name its maps, locations, layouts and items files, for its table
  of Archipelago location IDs and for the numbers it assigns to names (`Randogeddon.Gateway.PackReader.Lua`). No code
  of PopTracker is used.

  `read_pack/1` reads an uploaded pack once (`Randogeddon.Gateway.PackZip`): a zip of at most 5000 files that unpack
  to at most 512 MB, none of them leading out of it, with a `manifest.json` that names the pack (at its top, or in its
  one folder: that folder is then its root). Its JSON (`.json`, `.jsonc`) and Lua files are kept (each up to 8 MB, up
  to 64 MB in all: a larger one is noted and left out); of the rest only the paths. Its JSON files are parsed once,
  there (`Randogeddon.Gateway.PackJson`): Kotlin parsed each the first time it was asked for, which an immutable
  `t:contents/0` can't remember, so every one is parsed at once (64 MB at most); a file that doesn't parse is named in
  the notes of the reading that looks at it, as in Kotlin.

  `reader/0` is the version of what this reader takes of a pack (PackReader.kt's `PACK_READER`, kept in each prepared
  pack: a pack an older one prepared is prepared again by itself, `Randogeddon.Gateway.TrackerPacks`):
  1: `.jsonc` files read as JSON, numbers written as strings taken, a place's map found in other case.
  2: the ID table also as `Locations.MAPPING`.
  3: the ID table's keys also as a name the Lua assigns a number (`[BASE + 1]`), locations without a name taken, and
  the tabs of the pack's layouts with the maps each one shows.
  4: each matched location's section code, for the pack's own logic from PopTracker.
  5: the pack's items and item layouts, its item images on sheets.
  """

  alias Randogeddon.Gateway.PackJson
  alias Randogeddon.Gateway.PackReader.Locations
  alias Randogeddon.Gateway.PackReader.Lua
  alias Randogeddon.Gateway.PackZip

  @reader 5
  @max_pack_bytes 64 * 1024 * 1024
  # The most files a pack may hold, and unpack to: more is no tracker pack, but a zip made to keep a core busy
  @max_entries 5_000
  @max_unpacked 512 * 1024 * 1024
  # The largest JSON or Lua file read, and how much of them is read in all
  @max_text_file 8 * 1024 * 1024
  @max_texts 64 * 1024 * 1024
  # The largest map image read, and the most pixels one may have (more is listed without its image)
  @max_pack_image 32 * 1024 * 1024
  @max_map_pixels 25_000_000
  # A square's edge and its border where a map gives none (ours: PopTracker's documentation names no defaults)
  @default_location_size 16
  @default_border 1
  # How many notes a pack keeps at most (the rest are counted in a last one)
  @max_notes 40

  defmodule PackError do
    @moduledoc """
    A tracker pack that can't be taken, or a change to one that can't be made: what to tell the Administrator
    (PackReader.kt's `TrackerPackProblem`).
    """
    defexception [:message]
  end

  defmodule Contents do
    @moduledoc """
    A pack's zip, read once (`Randogeddon.Gateway.PackReader.read_pack/1`): its bytes, its root (where its manifest
    is: `\"\"`, or its one folder with a `/`), its manifest, its JSON and Lua files' texts and every file's path, both
    below its root, the JSON files parsed, and what wasn't read.
    """

    @enforce_keys [:bytes, :root, :manifest, :texts, :files, :notes, :parsed]
    defstruct [:bytes, :root, :manifest, :texts, :files, :notes, :parsed, file_set: MapSet.new(), lower: []]

    @typedoc "A variant of a pack (its manifest's `variants`): its key, which is also its folder, its name and flags."
    @type variant :: %{key: String.t(), name: String.t(), flags: [String.t()]}

    @typedoc "What a pack's `manifest.json` says of it."
    @type manifest :: %{
            name: String.t(),
            game_name: String.t() | nil,
            uid: String.t() | nil,
            version: String.t() | nil,
            variants: [variant()]
          }

    @type t :: %__MODULE__{
            bytes: binary(),
            root: String.t(),
            manifest: manifest(),
            texts: %{optional(String.t()) => String.t()},
            files: [String.t()],
            notes: [String.t()],
            parsed: %{optional(String.t()) => {:ok, PackJson.value()} | {:error, String.t()}},
            file_set: MapSet.t(String.t()),
            lower: [{String.t(), String.t()}]
          }
  end

  @typedoc "A pack read once."
  @type contents :: Contents.t()

  @typedoc "The kinds of JSON files a pack's Lua names, each by its call (`Tracker:AddMaps(\"…\")`)."
  @type kind :: :maps | :locations | :layouts | :items

  @typedoc "A map of the pack's maps file: its name, its image's path, its squares' default edge and border."
  @type map_def :: %{name: String.t(), image: String.t(), size: integer(), border: integer()}

  @doc "The version of what this reader takes of a pack."
  @spec reader() :: pos_integer()
  def reader, do: @reader

  @doc "The largest pack taken (bytes): the panel's picker and the tracker's limit are the same."
  @spec max_pack_bytes() :: pos_integer()
  def max_pack_bytes, do: @max_pack_bytes

  @doc "The largest map image read (bytes)."
  @spec max_pack_image() :: pos_integer()
  def max_pack_image, do: @max_pack_image

  @doc "The most pixels a map's image may have."
  @spec max_map_pixels() :: pos_integer()
  def max_map_pixels, do: @max_map_pixels

  @doc "Reads an uploaded pack once; why not (as the admin panel shows it) for one that isn't taken."
  @spec read_pack(binary()) :: {:ok, contents()} | {:error, String.t()}
  def read_pack(bytes) when byte_size(bytes) > @max_pack_bytes do
    {:error, "it is larger than #{div(@max_pack_bytes, 1024 * 1024)} MB"}
  end

  def read_pack(bytes) do
    case PackZip.entries(bytes, @max_entries) do
      {:too_many, _count} -> {:error, "it holds more than #{@max_entries} files"}
      {:error, why} -> {:error, "it is no valid zip (#{why})"}
      {:ok, []} -> {:error, "it is no valid zip"}
      {:ok, entries} -> unpacked(bytes, entries)
    end
  end

  @doc "As `read_pack/1`, raising `Randogeddon.Gateway.PackReader.PackError` for a pack that isn't taken."
  @spec read_pack!(binary()) :: contents()
  def read_pack!(bytes) do
    case read_pack(bytes) do
      {:ok, contents} -> contents
      {:error, why} -> raise PackError, why
    end
  end

  defp unpacked(bytes, entries) do
    start = %{unpacked: 0, text_bytes: 0, names: [], seen: MapSet.new(), texts: %{}, notes: []}

    with {:ok, read} <- each_entry(bytes, entries, start),
         {:ok, manifest_entry} <- manifest_entry(Enum.reverse(read.names)),
         {:ok, manifest} <- manifest(read.texts, manifest_entry) do
      {:ok, contents(bytes, String.replace_suffix(manifest_entry, "manifest.json", ""), manifest, read)}
    end
  end

  defp each_entry(_bytes, [], read), do: {:ok, read}

  defp each_entry(bytes, [entry | rest], read) do
    name = String.replace(entry.name, "\\", "/")

    if leads_out?(name) do
      {:error, "an entry leads out of the pack (#{name})"}
    else
      with {:ok, read} <- take_entry(bytes, entry, name, read), do: each_entry(bytes, rest, read)
    end
  end

  defp take_entry(bytes, entry, name, read) do
    keep = not entry.directory and text?(name)

    with {:ok, kept, size, unpacked} <- unpack_entry(bytes, entry, keep, read.unpacked) do
      read = %{read | unpacked: unpacked}
      {:ok, if(entry.directory, do: read, else: took(read, name, keep, kept, size))}
    end
  end

  # Every entry is counted as it unpacks; of a text no more is kept than one may have
  defp unpack_entry(bytes, entry, keep, unpacked) do
    fun = fn piece, {kept, size, total} ->
      total = total + byte_size(piece)
      size = size + byte_size(piece)

      cond do
        total > @max_unpacked -> {:halt, :over}
        keep and size <= @max_text_file -> {:cont, {[kept, piece], size, total}}
        true -> {:cont, {kept, size, total}}
      end
    end

    case PackZip.reduce(bytes, entry, {[], 0, unpacked}, fun) do
      {:ok, {kept, size, total}} -> {:ok, kept, size, total}
      {:halted, :over} -> {:error, "it unpacks to more than #{div(@max_unpacked, 1024 * 1024)} MB"}
      {:error, why} -> {:error, "it is no valid zip (#{why})"}
    end
  end

  defp took(read, name, keep, kept, size) do
    read =
      if MapSet.member?(read.seen, name),
        do: read,
        else: %{read | names: [name | read.names], seen: MapSet.put(read.seen, name)}

    cond do
      not keep ->
        read

      size > @max_text_file ->
        note(read, "#{name}: larger than #{div(@max_text_file, 1024 * 1024)} MB, not read")

      read.text_bytes + size > @max_texts ->
        mb = div(@max_texts, 1024 * 1024)
        note(read, "#{name}: not read (the pack's JSON and Lua files are over #{mb} MB together)")

      true ->
        text = kept |> IO.iodata_to_binary() |> String.replace_invalid() |> String.replace_prefix("\uFEFF", "")
        %{read | text_bytes: read.text_bytes + size, texts: Map.put(read.texts, name, text)}
    end
  end

  defp note(read, text), do: %{read | notes: [text | read.notes]}

  # Its manifest: at its top, or in its one folder (the shortest such path, the first of them)
  defp manifest_entry(names) do
    found =
      names
      |> Enum.filter(fn name ->
        parts = String.split(name, "/")
        List.last(parts) == "manifest.json" and length(parts) <= 2
      end)
      |> Enum.min_by(&String.length/1, fn -> nil end)

    if found do
      {:ok, found}
    else
      {:error, "it has no manifest.json (at its top or in its one folder): no PopTracker pack"}
    end
  end

  defp manifest(texts, entry) do
    with {:ok, text} <- Map.fetch(texts, entry),
         {:ok, element} <- PackJson.parse(text),
         %{} = manifest <- manifest_of(element) do
      {:ok, manifest}
    else
      :error -> {:error, "its manifest.json can't be read"}
      _ -> {:error, "its manifest.json names no pack (it needs a name)"}
    end
  end

  # A manifest's facts; `nil` without a name. Values that aren't short text are left out
  defp manifest_of(element) do
    case PackJson.text(element, "name") do
      nil ->
        nil

      name ->
        %{
          name: name,
          game_name: PackJson.text(element, "game_name"),
          uid: PackJson.text(element, "package_uid"),
          version: PackJson.text(element, "package_version"),
          variants: element |> PackJson.get("variants") |> PackJson.pairs() |> Enum.flat_map(&variant/1)
        }
    end
  end

  # Its key is a folder of the pack
  defp variant({key, value}) do
    if String.trim(key) == "" or pack_path(key) != key or String.contains?(key, "/") do
      []
    else
      [%{key: key, name: PackJson.text(value, "display_name") || key, flags: texts(PackJson.get(value, "flags"))}]
    end
  end

  defp texts(value) do
    for text <- PackJson.list(value), is_binary(text), do: String.slice(text, 0, 80)
  end

  defp contents(bytes, root, manifest, read) do
    texts = for {name, text} <- read.texts, String.starts_with?(name, root), into: %{}, do: {strip(name, root), text}
    files = for name <- Enum.reverse(read.names), String.starts_with?(name, root), do: strip(name, root)
    parsed = for {path, text} <- texts, json?(path), into: %{}, do: {path, parse(text)}

    %Contents{
      bytes: bytes,
      root: root,
      manifest: manifest,
      texts: texts,
      files: files,
      notes: Enum.reverse(read.notes),
      parsed: parsed,
      file_set: MapSet.new(files),
      lower: Enum.map(files, &{String.downcase(&1), &1})
    }
  end

  defp strip(name, root), do: binary_part(name, byte_size(root), byte_size(name) - byte_size(root))

  defp parse(text) do
    case PackJson.parse(text) do
      {:ok, value} -> {:ok, value}
      {:error, why} -> {:error, why |> String.split("\n") |> hd() |> String.slice(0, 160)}
    end
  end

  # An entry's name that leads out of where it is unpacked: absolute, `..`, a drive
  defp leads_out?(name) do
    String.starts_with?(name, "/") or ".." in String.split(name, "/") or Regex.match?(~r/\A[A-Za-z]:/, name)
  end

  @doc "A JSON file of a pack: `.json`, or `.jsonc` (JSON with comments, as many packs name theirs)."
  @spec json?(String.t()) :: boolean()
  def json?(name), do: name |> String.downcase() |> String.ends_with?([".json", ".jsonc"])

  @doc "A Lua file of a pack."
  @spec lua?(String.t()) :: boolean()
  def lua?(name), do: name |> String.downcase() |> String.ends_with?(".lua")

  defp text?(name), do: json?(name) or lua?(name)

  @doc "A path as a pack names it, below its root: `\\` as `/`, no `./` or leading `/`; `nil` for one that leads out."
  @spec pack_path(String.t()) :: String.t() | nil
  def pack_path(given) do
    parts = given |> String.trim() |> String.replace("\\", "/") |> String.split("/") |> Enum.reject(&(&1 in ["", "."]))

    cond do
      parts == [] -> nil
      ".." in parts -> nil
      Regex.match?(~r/\A[A-Za-z]:/, hd(parts)) -> nil
      true -> Enum.join(parts, "/")
    end
  end

  @doc "The variants to choose from: the manifest's, or the root alone where it names none."
  @spec variants(contents()) :: [Contents.variant()]
  def variants(%Contents{manifest: %{variants: []} = manifest}), do: [%{key: "", name: manifest.name, flags: []}]
  def variants(%Contents{manifest: manifest}), do: manifest.variants

  @doc "The JSON file `path` (below the root) parsed; `nil` where it isn't one, or doesn't parse."
  @spec json(contents(), String.t()) :: PackJson.value()
  def json(contents, path) do
    case parsed(contents, path) do
      {:ok, value} -> value
      _other -> nil
    end
  end

  # A JSON file's parse (one the Lua names that isn't `.json` is parsed here, each time it is asked for)
  defp parsed(contents, path) do
    case Map.fetch(contents.parsed, path) do
      {:ok, parsed} -> parsed
      :error -> if Map.has_key?(contents.texts, path), do: parse(contents.texts[path]), else: nil
    end
  end

  @doc "The notes for the files among `looked` that don't parse, each once, in that order."
  @spec unparsed_notes(contents(), [String.t()]) :: [String.t()]
  def unparsed_notes(contents, looked) do
    for path <- Enum.uniq(looked), {:error, why} <- [parsed(contents, path)] do
      "#{path} doesn't parse, left out: #{why}"
    end
  end

  @doc "Whether `path` is in another variant's folder than `variant` (the root's files are every variant's)."
  @spec elsewhere?(contents(), String.t(), String.t()) :: boolean()
  def elsewhere?(contents, path, variant) do
    Enum.any?(contents.manifest.variants, &(&1.key != variant and String.starts_with?(path, &1.key <> "/")))
  end

  @doc """
  The file a pack names as `path` for `variant`: in the variant's folder first, then at the root (PopTracker looks in
  both); by the exact path, else one that differs only in case. `nil`: none.
  """
  @spec find(contents(), String.t(), String.t()) :: String.t() | nil
  def find(contents, path, variant) do
    case pack_path(path) do
      nil ->
        nil

      clean ->
        tried = if variant == "", do: [clean], else: [variant <> "/" <> clean, clean]
        Enum.find(tried, &MapSet.member?(contents.file_set, &1)) || find_case(contents, tried)
    end
  end

  defp find_case(contents, tried) do
    Enum.find_value(tried, &file_of_case(contents.lower, String.downcase(&1)))
  end

  defp file_of_case(files, lower) do
    case List.keyfind(files, lower, 0) do
      {_lower, file} -> file
      nil -> nil
    end
  end

  @doc """
  The bytes of `paths` (below the root), each at most `max` (`nil` for one larger): read from the zip once more, only
  these. A path that isn't there (or can't be read) has no key.
  """
  @spec read(contents(), MapSet.t(String.t()) | [String.t()], non_neg_integer()) ::
          %{optional(String.t()) => binary() | nil}
  def read(contents, paths, max) do
    paths = MapSet.new(paths)

    case PackZip.entries(contents.bytes, @max_entries) do
      {:ok, entries} -> read_entries(contents, entries, paths, max, %{})
      _other -> %{}
    end
  end

  defp read_entries(_contents, [], _paths, _max, found), do: found

  defp read_entries(contents, [entry | rest], paths, max, found) do
    if map_size(found) >= MapSet.size(paths) do
      found
    else
      name = String.replace(entry.name, "\\", "/")
      relative = if String.starts_with?(name, contents.root), do: strip(name, contents.root)
      wanted = relative != nil and not entry.directory and MapSet.member?(paths, relative)

      found =
        if wanted and not Map.has_key?(found, relative),
          do: read_one(contents, entry, relative, max, found),
          else: found

      read_entries(contents, rest, paths, max, found)
    end
  end

  defp read_one(contents, entry, relative, max, found) do
    fun = fn piece, {data, size} ->
      size = size + byte_size(piece)
      if size > max, do: {:halt, :over}, else: {:cont, {[data, piece], size}}
    end

    case PackZip.reduce(contents.bytes, entry, {[], 0}, fun) do
      {:ok, {data, _size}} -> Map.put(found, relative, IO.iodata_to_binary(data))
      {:halted, :over} -> Map.put(found, relative, nil)
      {:error, _why} -> found
    end
  end

  # ------------------------------------------------------------------------------------------- the files of a kind

  @doc """
  The files of one kind `variant` has: the ones its Lua names (where they are there), else the JSON files that look
  like it (`looks_like`); notes for named ones that aren't there, or weren't read, and for the files taken by their
  content instead; and the files looked at (for `unparsed_notes/2`).
  """
  @spec files_of(contents(), String.t(), kind(), (PackJson.value() -> boolean())) ::
          {[String.t()], [String.t()], [String.t()]}
  def files_of(contents, variant, kind, looks_like) do
    luas = Map.filter(contents.texts, fn {path, _text} -> lua?(path) and not elsewhere?(contents, path, variant) end)
    named = luas |> Lua.declared_files(kind) |> Enum.uniq()
    {found, notes} = named_files(contents, variant, kind, named)

    if found != [] do
      {found, notes, found}
    else
      visible = visible_json(contents, variant)
      looking = Enum.filter(visible, &looks_like.(json(contents, &1)))

      notes =
        if named != [] and looking != [] do
          notes ++
            [
              "None of the #{label(kind)}s its Lua names was read: taken by their content instead, " <>
                Enum.join(Enum.take(looking, 5), ", ")
            ]
        else
          notes
        end

      {looking, notes, visible}
    end
  end

  defp named_files(contents, variant, kind, named) do
    {found, notes} =
      Enum.reduce(named, {[], []}, fn path, {found, notes} ->
        file = find(contents, path, variant)

        notes =
          cond do
            file == nil -> ["Its Lua names the #{label(kind)} #{path}, which isn't in the pack" | notes]
            not Map.has_key?(contents.texts, file) and not json?(file) -> [not_read(kind, path) | notes]
            true -> notes
          end

        found = if file != nil and Map.has_key?(contents.texts, file), do: [file | found], else: found
        {found, notes}
      end)

    {found |> Enum.reverse() |> Enum.uniq(), Enum.reverse(notes)}
  end

  defp not_read(kind, path),
    do: "Its Lua names the #{label(kind)} #{path}, which isn't a .json or .jsonc file: not read"

  @doc "A kind of file as the notes name it."
  @spec label(kind()) :: String.t()
  def label(:maps), do: "maps file"
  def label(:locations), do: "locations file"
  def label(:layouts), do: "layouts file"
  def label(:items), do: "items file"

  # The JSON files `variant` sees, by their path below the root: its folder's over the root's of the same path
  defp visible_json(contents, variant) do
    root = contents.texts |> Map.keys() |> Enum.filter(&(json?(&1) and not elsewhere?(contents, &1, variant)))
    prefix = variant <> "/"
    own = if variant == "", do: [], else: Enum.filter(root, &String.starts_with?(&1, prefix))
    overridden = MapSet.new(own, &strip(&1, prefix))
    others = Enum.filter(root, &(variant == "" or not String.starts_with?(&1, prefix)))

    (own ++ Enum.reject(others, &MapSet.member?(overridden, &1)))
    |> Enum.reject(&(&1 == "manifest.json"))
    |> Enum.sort()
  end

  # ---------------------------------------------------------------------------------------------------------- maps

  @doc """
  The maps of `variant`, in the order of its maps files and of each one's list (a second map of a name is left out),
  with the notes of finding its maps files and the files looked at.
  """
  @spec maps_of(contents(), String.t()) :: {[map_def()], [String.t()], [String.t()]}
  def maps_of(contents, variant) do
    {files, notes, looked} = files_of(contents, variant, :maps, &looks_like_maps?/1)

    maps =
      files
      |> Enum.flat_map(&PackJson.list(json(contents, &1)))
      |> Enum.flat_map(&map_def/1)
      |> Enum.uniq_by(& &1.name)

    {maps, notes, looked}
  end

  defp map_def(map) do
    name = PackJson.text(map, "name")
    image = PackJson.text(map, "img")

    if name != nil and image != nil do
      size = rounded_if(PackJson.number(map, "location_size"), &(&1 > 0)) || @default_location_size
      border = rounded_if(PackJson.number(map, "location_border_thickness"), &(&1 >= 0)) || @default_border
      [%{name: name, image: image, size: size, border: border}]
    else
      []
    end
  end

  @doc "`number` rounded (as `roundToInt`) where the result is one `keep` takes; `nil` else, or for no number."
  @spec rounded_if(float() | nil, (integer() -> boolean())) :: integer() | nil
  def rounded_if(nil, _keep), do: nil

  def rounded_if(number, keep) do
    rounded = PackJson.round_int(number)
    if keep.(rounded), do: rounded
  end

  # A maps file: a list of objects, each with a name and an image, none of them an item (`type`, `codes`)
  defp looks_like_maps?(element) do
    is_list(element) and element != [] and
      Enum.all?(element, fn map ->
        PackJson.object?(map) and PackJson.text(map, "name") != nil and PackJson.text(map, "img") != nil and
          not PackJson.has?(map, "type") and not PackJson.has?(map, "codes")
      end)
  end

  @doc """
  A pack's rules (`access_rules`, `visibility_rules`): any one of them holds (an empty list: always), each a list of
  codes that must all hold. PopTracker takes a rule as a string of codes separated by commas or as a list of them.
  """
  @spec rules_of(PackJson.value()) :: [[String.t()]]
  def rules_of(element) do
    element |> PackJson.list() |> Enum.flat_map(&rule/1)
  end

  defp rule(rule) when is_list(rule), do: [codes(Enum.flat_map(rule, &primitive_content/1))]
  defp rule({:obj, _pairs}), do: []

  defp rule(rule) do
    [rule |> PackJson.content() |> String.split(",") |> codes()]
  end

  defp primitive_content(value) do
    case value do
      {:obj, _pairs} -> []
      list when is_list(list) -> []
      primitive -> [PackJson.content(primitive)]
    end
  end

  defp codes(codes), do: codes |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))

  @doc """
  `variant`'s maps and places, matched with `table` (the game's locations, name to ID; `nil`: no game to match with):
  `Randogeddon.Gateway.PackReader.Locations.layout/3`.
  """
  @spec layout(contents(), String.t(), %{optional(String.t()) => integer()} | nil) ::
          Locations.layout()
  defdelegate layout(contents, variant, table), to: Locations

  @doc "At most 40 notes, the rest counted in a last one."
  @spec cut([String.t()]) :: [String.t()]
  def cut(notes) do
    if length(notes) <= @max_notes,
      do: notes,
      else: Enum.take(notes, @max_notes) ++ ["… and #{length(notes) - @max_notes} more"]
  end
end
