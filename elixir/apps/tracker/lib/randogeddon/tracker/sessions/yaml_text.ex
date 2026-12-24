defmodule Randogeddon.Tracker.Sessions.YamlText do
  @moduledoc """
  Reads one YAML document, as far as a player YAML needs it (Kotlin reads them with the library kaml; Elixir has none
  of its own, and the gateway only writes YAML). `Randogeddon.Tracker.Sessions.PlayerYamls` asks it only for a slot's
  name and game; Archipelago's Generate.py reads the file itself afterwards.

  Read are block and flow collections, plain, quoted and block scalars, comments and tags. What it doesn't know is
  refused (`:error`), never guessed: a document read here in another way than Generate.py reads it could be another
  slot there than the panel shows. So are refused: anchors and aliases (kaml refuses them too), merge keys (`<<`, which
  could bring in a `game` unseen), keys that aren't a text, a key given twice, a tag before a key, a `?` in a flow
  collection's plain text (a key's mark there), characters some YAML readers take as a line's end (U+0085, U+2028,
  U+2029), control characters, and more than 64 levels.
  """

  @max_depth 64

  # What a plain scalar can't start with
  @indicators String.to_charlist(",[]{}#&*!|>'\"%@`\t")
  # What ends a plain scalar in a flow collection
  @flow String.to_charlist(",[]{}")
  @spaces [?\s, ?\t]

  @quoted_key ~r/\A("(?:[^"\\]++|\\.)*+"|'(?:[^']++|'')*+')[ \t]*:(?= |\z)/u
  @block_header ~r/\A([+-]?)([1-9]?)([+-]?)(?:[ \t]+(?:#.*)?)?\z/u
  @controls ~r/[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]/

  @escapes %{
    ?0 => 0x00,
    ?a => 0x07,
    ?b => 0x08,
    ?t => 0x09,
    ?\t => 0x09,
    ?n => 0x0A,
    ?v => 0x0B,
    ?f => 0x0C,
    ?r => 0x0D,
    ?e => 0x1B,
    ?\s => 0x20,
    ?" => 0x22,
    ?/ => 0x2F,
    ?\\ => 0x5C,
    ?N => 0x85,
    ?_ => 0xA0,
    ?L => 0x2028,
    ?P => 0x2029
  }

  @typedoc "A node: a text, nothing (`null`), a map with its keys' texts in their order, a list, one with a tag."
  @type yaml_node ::
          :null
          | {:scalar, String.t()}
          | {:map, [{String.t(), yaml_node()}]}
          | {:list, [yaml_node()]}
          | {:tagged, yaml_node()}

  # A line: its indentation and what follows it (empty for a blank one)
  @typep line :: {non_neg_integer(), String.t()}
  # Where a flow node is read: what is left of its line, and the lines after it
  @typep cursor :: {String.t(), [line()]}

  @doc "The document's root node; `:error` for a text that isn't one YAML document (or not one read here)."
  @spec read(String.t()) :: {:ok, yaml_node()} | :error
  def read(text) do
    if readable?(text), do: text |> lines() |> document(), else: :error
  catch
    :unreadable -> :error
  end

  defp readable?(text) do
    String.valid?(text) and not Regex.match?(@controls, text) and
      not String.contains?(text, ["\u0085", "\u2028", "\u2029"])
  end

  @spec unreadable() :: no_return()
  defp unreadable, do: throw(:unreadable)

  defp lines(text) do
    text
    |> String.trim_leading("\uFEFF")
    |> String.split(["\r\n", "\n", "\r"])
    |> Enum.map(&line(&1, 0))
  end

  defp line(text, column) do
    content = String.trim_leading(text, " ")
    indent = column + byte_size(text) - byte_size(content)
    if trim(content) == "", do: {indent, ""}, else: {indent, content}
  end

  defp trim(<<space, rest::binary>>) when space in @spaces, do: trim(rest)
  defp trim(text), do: text

  defp document(lines) do
    {node, rest} = lines |> skip() |> after_marker() |> block_node(-1, 0)

    case skip(rest) do
      [] -> {:ok, node}
      [{0, "..."} | rest] -> if skip(rest) == [], do: {:ok, node}, else: :error
      _more -> :error
    end
  end

  # A document's start (`---`), with a comment or its node after it
  defp after_marker([{0, "---"} | rest]), do: rest
  defp after_marker([{0, "--- " <> content} | rest]), do: [line(content, 4) | rest]
  defp after_marker(lines), do: lines

  # Without the blank lines and the comments before the next content
  defp skip([{_indent, ""} | rest]), do: skip(rest)
  defp skip([{_indent, "#" <> _comment} | rest]), do: skip(rest)
  defp skip(lines), do: lines

  # --------------------------------------------------------------------------------------------- block collections

  # The node that starts at the next content, if that is further in than `parent`; nothing (null) else
  @spec block_node([line()], integer(), non_neg_integer()) :: {yaml_node(), [line()]}
  defp block_node(_lines, _parent, depth) when depth > @max_depth, do: unreadable()

  defp block_node(lines, parent, depth) do
    case skip(lines) do
      [{indent, content} | rest] = lines when indent > parent ->
        cond do
          item?(content) -> sequence(lines, indent, depth, [])
          key_of(content) != nil -> mapping(lines, indent, depth, [])
          true -> value(content, rest, parent, depth)
        end

      lines ->
        {:null, lines}
    end
  end

  defp item?("-"), do: true
  defp item?("- " <> _item), do: true
  defp item?(_content), do: false

  defp sequence(lines, indent, depth, items) do
    lines = skip(lines)

    case lines do
      [{^indent, "-"} | rest] -> next_item([{indent + 1, ""} | rest], indent, depth, items)
      [{^indent, "- " <> item} | rest] -> next_item([line(item, indent + 2) | rest], indent, depth, items)
      _ended -> {{:list, Enum.reverse(items)}, lines}
    end
  end

  # What follows the dash is a node of its own, as far in as it stands
  defp next_item(lines, indent, depth, items) do
    {node, rest} = block_node(lines, indent, depth + 1)
    sequence(rest, indent, depth, [node | items])
  end

  defp mapping(lines, indent, depth, entries) do
    lines = skip(lines)

    with [{^indent, content} | rest] <- lines,
         {key, value} <- key_of(content) do
      {node, rest} = entry(trim(value), rest, indent, depth + 1)
      mapping(rest, indent, depth, [{key, node} | entries])
    else
      _ended -> {map(entries), lines}
    end
  end

  # A key's value: on its line, or below it (a list may stand as far in as the key)
  defp entry("", lines, indent, depth), do: entry_below(skip(lines), indent, depth)
  defp entry("#" <> _comment, lines, indent, depth), do: entry_below(skip(lines), indent, depth)
  defp entry(text, lines, indent, depth), do: value(text, lines, indent, depth)

  defp entry_below([{indent, "-"} | _rest] = lines, indent, depth), do: sequence(lines, indent, depth, [])
  defp entry_below([{indent, "- " <> _item} | _rest] = lines, indent, depth), do: sequence(lines, indent, depth, [])
  defp entry_below(lines, indent, depth), do: block_node(lines, indent, depth)

  # The entries (newest first) as a map: no key twice, none that merges another map
  defp map(entries) do
    keys = Enum.map(entries, &elem(&1, 0))
    if "<<" in keys or length(Enum.uniq(keys)) != length(keys), do: unreadable()
    {:map, Enum.reverse(entries)}
  end

  # The key a line starts with, and what follows its colon; `nil`: it starts with none
  defp key_of(<<mark, _rest::binary>> = content) when mark in [?", ?'] do
    case Regex.run(@quoted_key, content) do
      [all, quoted] ->
        {{:scalar, key}, {"", []}} = flow_node({quoted, []}, 0)
        {key, binary_part(content, byte_size(all), byte_size(content) - byte_size(all))}

      nil ->
        nil
    end
  end

  defp key_of(content), do: if(plain_start?(content), do: plain_key(content))

  defp plain_key(content) do
    case :binary.match(content, ": ") do
      {at, _length} ->
        key_at(content, at)

      :nomatch ->
        trimmed = trim_end(content)
        if String.ends_with?(trimmed, ":"), do: key_at(content, byte_size(trimmed) - 1)
    end
  end

  defp key_at(content, at) do
    key = binary_part(content, 0, at)
    value = binary_part(content, at + 1, byte_size(content) - at - 1)
    # The colon stands in a comment: no key's
    if String.contains?(key, [" #", "\t#"]), do: nil, else: {trim_end(key), value}
  end

  # ---------------------------------------------------------------------------------------- scalars, tags, flow nodes

  # A node that starts on its parent's line: no block collection
  @spec value(String.t(), [line()], integer(), non_neg_integer()) :: {yaml_node(), [line()]}
  defp value("!" <> tag, lines, parent, depth) do
    {node, lines} =
      case after_tag(tag) do
        "" -> block_node(lines, parent, depth + 1)
        text -> value(text, lines, parent, depth)
      end

    {{:tagged, node}, lines}
  end

  defp value(<<start, _rest::binary>> = text, lines, _parent, depth) when start in [?", ?', ?[, ?{] do
    {node, {rest, lines}} = flow_node({text, lines}, depth)
    if ended?(rest), do: {node, lines}, else: unreadable()
  end

  defp value(<<style, header::binary>>, lines, parent, _depth) when style in [?|, ?>],
    do: block_scalar(style, header, lines, parent)

  defp value(text, lines, parent, _depth) do
    if not plain_start?(text), do: unreadable()
    {first, more} = plain_line(text)
    {others, lines} = if more, do: continued(lines, parent, []), else: {[], lines}
    {scalar(fold(others, first, 0)), lines}
  end

  # What follows a tag on its line, without a comment
  defp after_tag(tag) do
    case Regex.run(~r/\A[^\s,\[\]{}]*(?:[ \t]+(.*))?\z/u, tag) do
      [_all, "#" <> _comment] -> ""
      [_all, text] -> text
      [_all] -> ""
      nil -> unreadable()
    end
  end

  # Nothing but a comment after a node
  defp ended?(""), do: true

  defp ended?(rest) do
    case trim(rest) do
      "" -> true
      "#" <> _comment -> rest != trim(rest)
      _text -> false
    end
  end

  defp plain_start?(<<start, _rest::binary>>) when start in @indicators, do: false
  defp plain_start?(<<start>>) when start in [?-, ??, ?:], do: false
  defp plain_start?(<<start, next, _rest::binary>>) when start in [?-, ??, ?:] and next in @spaces, do: false
  defp plain_start?(_text), do: true

  # A line of a plain scalar without its comment, and whether the next one may go on with it (none after a comment)
  defp plain_line(text) do
    {line, more} =
      case :binary.match(text, [" #", "\t#"]) do
        {at, _length} -> {binary_part(text, 0, at), false}
        :nomatch -> {text, true}
      end

    line = trim_end(line)
    # A key within a plain scalar: Generate.py's reader refuses it
    if String.contains?(line, [": ", ":\t"]) or String.ends_with?(line, ":"), do: unreadable()
    {line, more}
  end

  # The lines a plain scalar goes on with: those further in than its parent, blank ones between them as empty
  defp continued(lines, parent, taken) do
    {blank, others} = Enum.split_while(lines, fn {_indent, content} -> content == "" end)

    case others do
      [{_indent, "#" <> _comment} | _rest] -> {Enum.reverse(taken), others}
      [{indent, content} | rest] when indent > parent -> continue({content, length(blank)}, rest, parent, taken)
      _ended -> {Enum.reverse(taken), others}
    end
  end

  defp continue({content, blank}, rest, parent, taken) do
    {line, more} = plain_line(content)
    taken = [line | List.duplicate("", blank) ++ taken]
    if more, do: continued(rest, parent, taken), else: {Enum.reverse(taken), rest}
  end

  # The lines as one: a line break is a space, each blank line a line break
  defp fold([], text, _blank), do: text
  defp fold(["" | rest], text, blank), do: fold(rest, text, blank + 1)
  defp fold([line | rest], text, blank), do: fold(rest, text <> line_break(blank) <> line, 0)

  defp line_break(0), do: " "
  defp line_break(blank), do: String.duplicate("\n", blank)

  defp scalar(text) when text in ["", "~", "null"], do: :null
  defp scalar(text), do: {:scalar, text}

  # A literal (`|`) or folded (`>`) text: the lines further in than its parent
  defp block_scalar(style, header, lines, parent) do
    case Regex.run(@block_header, header, capture: :all_but_first) do
      [before, size, behind] -> block_text(style, "-" in [before, behind], block_indent(size, lines, parent), lines)
      nil -> unreadable()
    end
  end

  defp block_indent("", lines, parent) do
    case Enum.find(lines, fn {_indent, content} -> content != "" end) do
      {indent, _content} when indent > parent -> indent
      _none -> parent + 1
    end
  end

  defp block_indent(size, _lines, parent), do: max(parent, 0) + String.to_integer(size)

  # `strip`: without the line break at its end
  defp block_text(style, strip, indent, lines) do
    {body, rest} = Enum.split_while(lines, fn {column, content} -> content == "" or column >= indent end)

    texts =
      body
      |> Enum.map(&padded(&1, indent))
      |> Enum.reverse()
      |> Enum.drop_while(&(&1 == ""))
      |> Enum.reverse()

    # A line break at its end only if its last line has one
    last = if strip or texts == [] or (rest == [] and elem(List.last(body), 1) != ""), do: "", else: "\n"
    {{:scalar, join(style, texts) <> last}, rest}
  end

  defp padded({_column, ""}, _indent), do: ""
  defp padded({column, content}, indent), do: String.duplicate(" ", column - indent) <> content

  defp join(_style, []), do: ""

  defp join(?>, ["" | texts]), do: "\n" <> join(?>, texts)

  defp join(?>, [first | others] = texts) do
    # Lines further in keep their breaks: with one, every line does (such a text is no name and no game)
    if Enum.any?(texts, &String.starts_with?(&1, [" ", "\t"])), do: Enum.join(texts, "\n"), else: fold(others, first, 0)
  end

  defp join(_literal, texts), do: Enum.join(texts, "\n")

  defp trim_end(text), do: String.trim_trailing(text)

  # ------------------------------------------------------------------------------------------------- flow collections

  @spec flow_node(cursor(), non_neg_integer()) :: {yaml_node(), cursor()}
  defp flow_node(_cursor, depth) when depth > @max_depth, do: unreadable()

  defp flow_node(cursor, depth) do
    case token(cursor) do
      {"[" <> rest, lines} -> flow_sequence({rest, lines}, depth + 1, [])
      {"{" <> rest, lines} -> flow_mapping({rest, lines}, depth + 1, [])
      {"\"" <> rest, lines} -> double_quoted({rest, lines}, "")
      {"'" <> rest, lines} -> single_quoted({rest, lines}, "")
      {"!" <> rest, lines} -> flow_tagged({rest, lines}, depth + 1)
      cursor -> flow_plain(cursor)
    end
  end

  # The cursor at the next token, on this line or a later one
  defp token({text, lines}) do
    case {trim(text), lines} do
      {"", [{_indent, next} | lines]} -> token({next, lines})
      {"#" <> _comment, [{_indent, next} | lines]} -> token({next, lines})
      {"", []} -> unreadable()
      {"#" <> _comment, []} -> unreadable()
      cursor -> cursor
    end
  end

  defp flow_sequence(cursor, depth, items) do
    case token(cursor) do
      {"]" <> rest, lines} ->
        {{:list, Enum.reverse(items)}, {rest, lines}}

      cursor ->
        {node, cursor} = flow_node(cursor, depth)
        {node, cursor} = flow_pair(node, token(cursor), depth)
        cursor |> flow_next("]") |> flow_sequence(depth, [node | items])
    end
  end

  # `[a: 1]`: a map of one entry
  defp flow_pair(node, {":" <> rest, lines}, depth) do
    key = key_text(node)
    {value, cursor} = flow_value(token({rest, lines}), depth)
    {map([{key, value}]), cursor}
  end

  defp flow_pair(node, cursor, _depth), do: {node, cursor}

  defp flow_mapping(cursor, depth, entries) do
    case token(cursor) do
      {"}" <> rest, lines} ->
        {map(entries), {rest, lines}}

      cursor ->
        {node, cursor} = flow_node(cursor, depth)
        key = key_text(node)
        {value, cursor} = flow_entry(token(cursor), depth)
        cursor |> flow_next("}") |> flow_mapping(depth, [{key, value} | entries])
    end
  end

  defp flow_entry({":" <> rest, lines}, depth), do: flow_value(token({rest, lines}), depth)
  defp flow_entry(cursor, _depth), do: {:null, cursor}

  defp flow_value({<<next, _rest::binary>>, _lines} = cursor, _depth) when next in [?,, ?], ?}], do: {:null, cursor}
  defp flow_value(cursor, depth), do: flow_node(cursor, depth)

  defp key_text({:scalar, key}), do: key
  defp key_text(_other), do: unreadable()

  # Past the comma after an entry, or at the collection's end
  defp flow_next(cursor, close) do
    case token(cursor) do
      {"," <> rest, lines} -> {rest, lines}
      {text, _lines} = cursor -> if String.starts_with?(text, close), do: cursor, else: unreadable()
    end
  end

  defp flow_tagged({text, lines}, depth) do
    [_all, rest] = Regex.run(~r/\A[^\s,\[\]{}]*(.*)\z/su, text)
    {node, cursor} = flow_value(token({rest, lines}), depth)
    {{:tagged, node}, cursor}
  end

  defp flow_plain({text, _lines} = cursor) do
    if not plain_start?(text), do: unreadable()
    {words, cursor} = flow_words(cursor, [])
    # In a flow collection Generate.py's reader takes a `?` as a key's mark wherever it stands, and no text starts
    # with a colon: `{?game: x}` is a `game` there
    if String.starts_with?(text, ":") or Enum.any?(words, &String.contains?(&1, "?")), do: unreadable()
    {scalar(Enum.join(words, " ")), cursor}
  end

  # A plain scalar's lines, and the cursor after it
  defp flow_words({text, lines}, words) do
    size = plain_size(text, 0)
    words = [text |> binary_part(0, size) |> trim_end() | words]
    rest = binary_part(text, size, byte_size(text) - size)

    case {rest, lines} do
      {"", [{_indent, <<next, _rest::binary>> = content} | lines]} when next not in [?:, ?# | @flow] ->
        flow_words({content, lines}, words)

      _ended ->
        {Enum.reverse(words), {rest, lines}}
    end
  end

  defp plain_size("", size), do: size
  defp plain_size(":", size), do: size
  defp plain_size(<<char, _rest::binary>>, size) when char in @flow, do: size
  defp plain_size(<<?:, next, _rest::binary>>, size) when next in @spaces or next in @flow, do: size
  defp plain_size(<<space, ?#, _rest::binary>>, size) when space in @spaces, do: size
  defp plain_size(<<_char, rest::binary>>, size), do: plain_size(rest, size + 1)

  # -------------------------------------------------------------------------------------------------- quoted scalars

  defp single_quoted({"''" <> rest, lines}, text), do: single_quoted({rest, lines}, text <> "'")
  defp single_quoted({"'" <> rest, lines}, text), do: {{:scalar, text}, {rest, lines}}

  defp single_quoted({"", lines}, text) do
    {break, cursor} = next_line(lines, 0)
    single_quoted(cursor, trim_end(text) <> break)
  end

  defp single_quoted({<<char::utf8, rest::binary>>, lines}, text),
    do: single_quoted({rest, lines}, <<text::binary, char::utf8>>)

  defp double_quoted({"\"" <> rest, lines}, text), do: {{:scalar, text}, {rest, lines}}

  # A line's end after a backslash is no space
  defp double_quoted({"\\", lines}, text) do
    {_break, cursor} = next_line(lines, 0)
    double_quoted(cursor, text)
  end

  defp double_quoted({"\\" <> rest, lines}, text) do
    {char, rest} = escaped(rest)
    double_quoted({rest, lines}, text <> char)
  end

  defp double_quoted({"", lines}, text) do
    {break, cursor} = next_line(lines, 0)
    double_quoted(cursor, trim_end(text) <> break)
  end

  defp double_quoted({<<char::utf8, rest::binary>>, lines}, text),
    do: double_quoted({rest, lines}, <<text::binary, char::utf8>>)

  # The next line of a quoted text, and what its line break is in it
  defp next_line([], _blank), do: unreadable()
  defp next_line([{_indent, ""} | lines], blank), do: next_line(lines, blank + 1)
  defp next_line([{_indent, content} | lines], blank), do: {line_break(blank), {trim(content), lines}}

  defp escaped(<<?x, digits::binary-size(2), rest::binary>>), do: {code_point(digits), rest}
  defp escaped(<<?u, digits::binary-size(4), rest::binary>>), do: {code_point(digits), rest}
  defp escaped(<<?U, digits::binary-size(8), rest::binary>>), do: {code_point(digits), rest}

  defp escaped(<<char, rest::binary>>) do
    case Map.fetch(@escapes, char) do
      {:ok, point} -> {<<point::utf8>>, rest}
      :error -> unreadable()
    end
  end

  defp code_point(digits) do
    case Integer.parse(digits, 16) do
      {point, ""} when point in 0..0xD7FF or point in 0xE000..0x10FFFF -> <<point::utf8>>
      _other -> unreadable()
    end
  end
end
