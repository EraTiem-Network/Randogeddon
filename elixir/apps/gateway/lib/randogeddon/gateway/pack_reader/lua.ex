defmodule Randogeddon.Gateway.PackReader.Lua do
  @moduledoc """
  What a pack's Lua says, found by searching it, never running it (PackReader.kt's Lua parts): the files it names in
  `Tracker:AddMaps("…")`, `AddLocations`, `AddLayouts` and `AddItems` (one string literal and nothing more: `"maps/" ..
  name` is no file this reader can tell), its table of Archipelago location IDs (`LOCATION_MAPPING = { [7001] =
  {"@Area/Location/Section"}, … }`, or `Locations.MAPPING` as Ship of Harkinian's pack names it) and the numbers it
  assigns to names (`BASE_ID = 7000`), for that table's keys. Comments are taken out first (`-- …` to the line's end,
  `--[[ … ]]`, `--[==[ … ]==]`), strings kept: a call or a table entry commented out isn't taken.

  Offsets are bytes here where Kotlin counted characters: the same places, every mark searched for being ASCII.
  """

  alias Randogeddon.Gateway.PackReader
  alias Randogeddon.Gateway.PackReader.Contents

  # A Lua number as the ID table's keys and the names' numbers are written: decimal, or hex with `0x`
  @lua_integer "0[xX][0-9A-Fa-f]+|\\d+"
  @lua_name "[A-Za-z_]\\w*"

  @typedoc """
  The names a pack's Lua assigns a number to: `numbers` those assigned one number (as often as it may be), `unclear`
  the others with why (in the order they were found). A name the Lua never assigns is in neither.
  """
  @type constants :: %{numbers: %{optional(String.t()) => integer()}, unclear: [{String.t(), String.t()}]}

  @typedoc """
  A pack's table of Archipelago location IDs: per ID the `@` strings of its entry (several where it names several
  sections), the lines of the table that aren't such an entry or name no section (`skipped`), and the names its keys
  use that have no number, with why.
  """
  @type id_table :: %{
          entries: [{integer(), [String.t()]}],
          skipped: non_neg_integer(),
          unresolved: [{String.t(), String.t()}]
        }

  defp call(:maps), do: ~r/Tracker\s*:\s*AddMaps\s*\(\s*(?:"([^"\n]*)"|'([^'\n]*)')\s*\)/
  defp call(:locations), do: ~r/Tracker\s*:\s*AddLocations\s*\(\s*(?:"([^"\n]*)"|'([^'\n]*)')\s*\)/
  defp call(:layouts), do: ~r/Tracker\s*:\s*AddLayouts\s*\(\s*(?:"([^"\n]*)"|'([^'\n]*)')\s*\)/
  defp call(:items), do: ~r/Tracker\s*:\s*AddItems\s*\(\s*(?:"([^"\n]*)"|'([^'\n]*)')\s*\)/

  # The ID table's start
  defp mapping_start, do: ~r/(?:\bLOCATION_MAPPING|\bLocations\s*\.\s*MAPPING)\s*=\s*\{/

  # An ID table's key: `[7001]`, `[NAME + 1]`, `[NAME - 1]`, `[1 + NAME]` or `[NAME]`
  defp mapping_key do
    Regex.compile!(
      "\\[\\s*(?:(#{@lua_integer})|(#{@lua_name})\\s*([+-])\\s*(#{@lua_integer})|(#{@lua_integer})\\s*\\+\\s*" <>
        "(#{@lua_name})|(#{@lua_name}))\\s*]\\s*=\\s*"
    )
  end

  # A name assigned at the start of a line (`local` before it or not), with what is assigned (to the line's end); a
  # line ends at `\r\n` too, as Java's `$` takes it
  defp assignment do
    Regex.compile!("(*ANYCRLF)(?m)^[ \\t]*(?:local[ \\t]+)?(#{@lua_name})[ \\t]*=(?!=)[ \\t]*(.*?)[ \\t;]*$")
  end

  defp lua_number, do: Regex.compile!("\\A(?:#{@lua_integer})\\z")

  @doc "A Lua string literal (either quote), its text in the first or the second group."
  @spec lua_string() :: Regex.t()
  def lua_string, do: ~r/"((?:[^"\\\n]|\\.)*)"|'((?:[^'\\\n]|\\.)*)'/

  defp lua_string_at, do: ~r/\A(?:"((?:[^"\\\n]|\\.)*)"|'((?:[^'\\\n]|\\.)*)')/

  @doc "The texts of the string literals in `lua` (comments taken out first, or not: as given)."
  @spec strings(String.t()) :: [String.t()]
  def strings(lua), do: strings(lua_string(), lua)

  defp strings(regex, lua), do: regex |> Regex.scan(lua, capture: :all_but_first) |> Enum.map(&group/1)

  # The first group's text, else the second's (an unmatched group is empty, or left out at the end)
  defp group([first | rest]) when first != "" or rest == [], do: first
  defp group([_first, second | _rest]), do: second

  @doc "`lua` without its comments, its strings kept."
  @spec without_comments(String.t()) :: String.t()
  def without_comments(lua), do: lua |> code([]) |> IO.iodata_to_binary()

  # Outside a string: up to the next quote or `--`
  defp code(lua, acc) do
    case :binary.match(lua, ["\"", "'", "--"]) do
      :nomatch ->
        [acc, lua]

      {at, 1} ->
        <<before::binary-size(^at), quote, rest::binary>> = lua
        quoted(rest, quote, [acc, before, quote])

      {at, 2} ->
        <<before::binary-size(^at), "--", rest::binary>> = lua
        code(after_comment(rest), [acc, before])
    end
  end

  # Inside a string: to its quote or the line's end; a backslash takes the next character with it
  defp quoted(lua, quote, acc) do
    case :binary.match(lua, [<<quote>>, "\n", "\\"]) do
      :nomatch ->
        [acc, lua]

      {at, 1} ->
        case lua do
          <<before::binary-size(^at), "\\", next, rest::binary>> -> quoted(rest, quote, [acc, before, "\\", next])
          <<before::binary-size(^at), "\\">> -> [acc, before, "\\"]
          <<before::binary-size(^at), mark, rest::binary>> -> code(rest, [acc, before, mark])
        end
    end
  end

  # After `--`: a block (`[[`, `[==[`) to its close (or the end), else the line to its end (the line break kept)
  defp after_comment(rest) do
    case Regex.run(~r/\A\[(=*)\[/, rest) do
      [opening, equals] ->
        close = "]" <> equals <> "]"
        from = byte_size(opening)
        body = binary_part(rest, from, byte_size(rest) - from)

        case :binary.match(body, close) do
          {at, length} -> binary_part(body, at + length, byte_size(body) - at - length)
          :nomatch -> ""
        end

      nil ->
        case :binary.match(rest, "\n") do
          {at, _} -> binary_part(rest, at, byte_size(rest) - at)
          :nomatch -> ""
        end
    end
  end

  @doc """
  The files the Lua files `luas` (path to text) name in the call of `kind` (`Tracker:AddMaps(\"…\")` for `:maps`), in
  the order of their paths and of the calls in each.
  """
  @spec declared_files(%{optional(String.t()) => String.t()}, :maps | :locations | :layouts | :items) :: [String.t()]
  def declared_files(luas, kind) do
    regex = call(kind)

    luas
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.flat_map(fn {_path, lua} -> regex |> Regex.scan(without_comments(lua), capture: :all_but_first) end)
    |> Enum.map(&group/1)
  end

  @doc "What `luas` (their texts, comments aside) assign to names, read as `t:constants/0`."
  @spec constants([String.t()]) :: constants()
  def constants(luas) do
    assignment = assignment()
    number = lua_number()

    {numbers, other} =
      luas
      |> Enum.flat_map(&Regex.scan(assignment, without_comments(&1), capture: :all_but_first))
      |> Enum.reduce({[], []}, &assigned(&1, &2, number))

    numbers = Enum.reverse(numbers)
    other = other |> Enum.reverse() |> Enum.uniq()
    names = numbers |> Enum.map(&elem(&1, 0)) |> Enum.uniq()
    by_name = Enum.group_by(numbers, &elem(&1, 0), &elem(&1, 1))
    unclear_other = Enum.map(other, &{&1, "assigned other than a number"})

    unclear_twice =
      for name <- names, name not in other, length(Enum.uniq(by_name[name])) > 1 do
        {name, "assigned #{length(Enum.uniq(by_name[name]))} different numbers"}
      end

    unclear = unclear_other ++ unclear_twice
    known = MapSet.new(unclear, &elem(&1, 0))
    single = for name <- names, not MapSet.member?(known, name), into: %{}, do: {name, hd(by_name[name])}
    %{numbers: single, unclear: unclear}
  end

  # `name = 1,` is a table's field, not a name of the Lua's own
  defp assigned([name, value], {numbers, other}, number_regex) do
    number = if Regex.match?(number_regex, value), do: integer(value)

    cond do
      String.ends_with?(value, ",") -> {numbers, other}
      number != nil -> {[{name, number} | numbers], other}
      true -> {numbers, [name | other]}
    end
  end

  defp assigned(_match, acc, _number_regex), do: acc

  @doc "Why `name` has no number."
  @spec why(constants(), String.t()) :: String.t()
  def why(constants, name) do
    case List.keyfind(constants.unclear, name, 0) do
      {_name, why} -> why
      nil -> "never assigned a number"
    end
  end

  defp integer(<<"0", x, hex::binary>>) when x in ~c"xX", do: parsed(Integer.parse(hex, 16))
  defp integer(text), do: parsed(Integer.parse(text))

  # Kotlin's toLongOrNull: within a Long
  defp parsed({number, ""}) when number <= 9_223_372_036_854_775_807, do: number
  defp parsed(_other), do: nil

  @doc """
  A pack's table of Archipelago location IDs in `lua`, its keys' names resolved with `constants`; `nil` where `lua`
  has none. Each entry's `@` strings at any depth of its braces (its other strings aren't taken).
  """
  @spec id_table(String.t(), constants()) :: id_table() | nil
  def id_table(lua, constants \\ %{numbers: %{}, unclear: []}) do
    code = without_comments(lua)

    case Regex.run(mapping_start(), code, return: :index) do
      nil ->
        nil

      [{start, length}] ->
        open = start + length - 1
        close = closing_brace(code, open) || byte_size(code)
        body = binary_part(code, open + 1, close - open - 1)
        table_of(body, constants)
    end
  end

  defp table_of(body, constants) do
    regexes = %{key: mapping_key(), string: lua_string(), at: lua_string_at()}
    read = entries(body, 0, constants, %{entries: [], skipped: 0, unresolved: [], covered: [], regexes: regexes})
    skipped = read.skipped + uncovered_lines(body, read.covered)
    %{entries: Enum.reverse(read.entries), skipped: skipped, unresolved: Enum.reverse(read.unresolved)}
  end

  defp entries(body, at, constants, read) do
    case Regex.run(read.regexes.key, body, offset: at, return: :index) do
      nil ->
        read

      [{key_start, key_length} | groups] ->
        from = key_start + key_length
        last = value_end(body, from, from - 1, read.regexes.at)
        value = binary_part(body, from, last + 1 - from)
        texts = Enum.map(groups, fn {group_at, group_length} -> group_text(body, group_at, group_length) end)
        {id, read} = key_id(texts, constants, read)
        strings = read.regexes.string |> strings(value) |> Enum.filter(&String.starts_with?(&1, "@"))

        read =
          if id == nil or strings == [],
            do: %{read | skipped: read.skipped + 1},
            else: %{read | entries: [{id, strings} | read.entries]}

        entries(body, last + 1, constants, %{read | covered: [{key_start, last} | read.covered]})
    end
  end

  defp group_text(_body, -1, _length), do: ""
  defp group_text(body, at, length), do: binary_part(body, at, length)

  # The value: a table (of strings, or of tables of strings), over as many lines as it takes; or one string
  defp value_end(body, from, key_last, string_at) do
    rest = binary_part(body, from, byte_size(body) - from)

    case rest do
      <<"{", _::binary>> ->
        closing_brace(body, from) || byte_size(body) - 1

      _ ->
        case Regex.run(string_at, rest, return: :index) do
          [{0, length} | _] -> from + length - 1
          _ -> key_last
        end
    end
  end

  # The key's ID: a number, or a name's number plus or minus one
  defp key_id(groups, constants, read) do
    case Enum.concat(groups, List.duplicate("", 7 - length(groups))) do
      [number, "", _, _, _, _, _] when number != "" ->
        {integer(number), read}

      ["", name, sign, number, _, _, _] when name != "" ->
        {base, read} = number_of(name, constants, read)
        {offset(base, sign, integer(number)), read}

      ["", "", _, _, number, name, _] when name != "" ->
        {base, read} = number_of(name, constants, read)
        {offset(base, "+", integer(number)), read}

      [_, _, _, _, _, _, name] ->
        number_of(name, constants, read)
    end
  end

  defp offset(nil, _sign, _number), do: nil
  defp offset(_base, _sign, nil), do: nil
  defp offset(base, "+", number), do: base + number
  defp offset(base, "-", number), do: base - number

  # A name's number; `nil` (and the name among the unresolved, once) where it has none
  defp number_of(name, constants, read) do
    case Map.fetch(constants.numbers, name) do
      {:ok, number} ->
        {number, read}

      :error ->
        if List.keymember?(read.unresolved, name, 0),
          do: {nil, read},
          else: {nil, %{read | unresolved: [{name, why(constants, name)} | read.unresolved]}}
    end
  end

  # A line with an `=` outside all the entries taken is one this reader doesn't take
  defp uncovered_lines(body, covered) do
    body
    |> String.split("\n")
    |> Enum.reduce({0, 0}, fn line, {offset, count} ->
      last = offset + byte_size(line) - 1
      outside = not Enum.any?(covered, fn {first, end_at} -> first <= last and offset <= end_at end)
      count = if String.contains?(line, "=") and outside, do: count + 1, else: count
      {offset + byte_size(line) + 1, count}
    end)
    |> elem(1)
  end

  @doc """
  The ID tables of `variant`'s Lua files (its folder's and the root's, by path), their keys' names resolved with what
  all of those files assign (`constants/1`).
  """
  @spec id_tables(Contents.t(), String.t()) :: [id_table()]
  def id_tables(contents, variant) do
    luas =
      contents.texts
      |> Enum.filter(fn {path, _text} ->
        PackReader.lua?(path) and not PackReader.elsewhere?(contents, path, variant)
      end)
      |> Enum.sort_by(&elem(&1, 0))
      |> Enum.map(&elem(&1, 1))

    start = mapping_start()

    if Enum.any?(luas, &Regex.match?(start, &1)) do
      constants = constants(luas)
      luas |> Enum.map(&id_table(&1, constants)) |> Enum.reject(&is_nil/1)
    else
      []
    end
  end

  @doc "The index of the `}` that closes the `{` at `open` in Lua `code` (braces in strings don't count); `nil`: none."
  @spec closing_brace(String.t(), non_neg_integer()) :: non_neg_integer() | nil
  def closing_brace(code, open), do: brace(code, open, 0, nil)

  defp brace(code, at, _depth, _quote) when at >= byte_size(code), do: nil

  defp brace(code, at, depth, nil) do
    case :binary.at(code, at) do
      c when c in ~c(\"') -> brace(code, at + 1, depth, c)
      ?{ -> brace(code, at + 1, depth + 1, nil)
      ?} when depth == 1 -> at
      ?} -> brace(code, at + 1, depth - 1, nil)
      _ -> brace(code, at + 1, depth, nil)
    end
  end

  defp brace(code, at, depth, quote) do
    case :binary.at(code, at) do
      ?\\ -> brace(code, at + 2, depth, quote)
      c when c == quote or c == ?\n -> brace(code, at + 1, depth, nil)
      _ -> brace(code, at + 1, depth, quote)
    end
  end
end
