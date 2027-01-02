defmodule Randogeddon.Tracker.Spoiler.Settings do
  @moduledoc """
  What the seed was made with, and everything worlds wrote of their own. From the spoiler log's part before its
  placements: the seed's own settings (the lines before the first slot), each slot's options (`Player <n>: <name>`, then
  a line an option; a line without a colon is a name without a value), and what worlds wrote besides: a heading of its
  own (a line ending in a colon after an empty one; an option without a value is padded behind its colon), then its
  lines as they are. Such headings after the playthrough too: what nothing reaches, and what worlds write at the log's
  end. Pure functions.
  """

  alias Randogeddon.Tracker.Spoiler.Lines
  alias Randogeddon.Tracker.Spoiler.Playthrough
  alias Randogeddon.Tracker.Spoiler.SeedSlots

  # The most lines of a section in an answer (SpoilerSection.MAX)
  @max_section 1000

  defstruct general: [], slots: [], sections: []

  @typedoc "An option's name and what it is set to (as text)."
  @type option :: {String.t(), String.t()}

  @typedoc "A slot of the seed with its options."
  @type slot :: %{number: non_neg_integer(), name: String.t(), game: String.t() | nil, options: [option()]}

  @typedoc "What a world wrote under a heading of its own; `more`: it has more lines than these."
  @type section :: %{title: String.t(), lines: [String.t()], more: boolean()}

  @type t :: %__MODULE__{general: [option()], slots: [slot()], sections: [section()]}

  # What is being read: the lists' newest first; `slot` and `section`: the open one
  @start %{general: [], slots: [], sections: [], slot: nil, section: nil, after_blank: false}

  @doc "The most lines of a section."
  @spec max_section() :: pos_integer()
  def max_section, do: @max_section

  @doc "The settings of the log."
  @spec read(Lines.t()) :: t()
  def read(%Lines{} = lines) do
    read = lines |> Lines.reduce_while(0, @start, &line/3) |> end_slot() |> end_section() |> after_playthrough(lines)

    %__MODULE__{
      general: Enum.reverse(read.general),
      slots: Enum.reverse(read.slots),
      sections: Enum.reverse(read.sections)
    }
  end

  defp line(raw, n, acc) do
    line = String.replace_prefix(raw, "\uFEFF", "")
    trimmed = String.trim_trailing(line)

    cond do
      trimmed in ["Locations:", "Playthrough:"] -> {:halt, acc}
      # The first line names Archipelago's version and the seed
      n == 0 -> {:cont, acc}
      true -> {:cont, %{take(line, trimmed, acc) | after_blank: trimmed == ""}}
    end
  end

  # The playthrough's and the paths' own lines are the views'
  defp after_playthrough(acc, lines) do
    case Lines.find(lines, 0, &(String.trim(&1) == "Playthrough:")) do
      nil -> acc
      start -> lines |> Lines.reduce_while(start + 1, %{acc | after_blank: false}, &last_line/3) |> end_section()
    end
  end

  defp last_line(line, _n, acc) do
    trimmed = String.trim_trailing(line)

    acc =
      cond do
        trimmed in ["Paths:", Playthrough.not_reduced()] -> end_section(acc)
        acc.after_blank and heading?(line) -> start_section(acc, line)
        acc.section != nil -> add_line(acc, trimmed)
        true -> acc
      end

    {:cont, %{acc | after_blank: trimmed == ""}}
  end

  defp take(line, trimmed, acc) do
    player = SeedSlots.player(trimmed)

    cond do
      acc.after_blank and player == nil and heading?(line) -> start_section(acc, line)
      acc.section != nil -> add_line(acc, trimmed)
      player != nil -> start_slot(acc, player)
      true -> add_option(acc, :binary.split(trimmed, ":"))
    end
  end

  defp heading?(line), do: String.ends_with?(line, ":") and String.trim_leading(line) == line

  defp start_section(acc, line) do
    acc = acc |> end_slot() |> end_section()
    %{acc | section: {binary_part(line, 0, byte_size(line) - 1), []}}
  end

  defp add_line(%{section: {title, lines}} = acc, line), do: %{acc | section: {title, [line | lines]}}

  defp start_slot(acc, {number, name}),
    do: %{end_slot(acc) | slot: %{number: number, name: name, game: nil, options: []}}

  # An option's line: its name, a colon, what it is set to (padded; nothing for an empty one)
  defp add_option(acc, [name, value]) when name != "", do: put_option(acc, {String.trim(name), String.trim(value)})
  defp add_option(acc, [""]), do: acc
  defp add_option(acc, no_option), do: put_option(acc, {no_option |> Enum.join(":") |> String.trim(), ""})

  defp put_option(%{slot: nil} = acc, option), do: %{acc | general: [option | acc.general]}
  defp put_option(%{slot: %{game: nil} = slot} = acc, {"Game", game}), do: %{acc | slot: %{slot | game: game}}
  defp put_option(%{slot: slot} = acc, option), do: %{acc | slot: %{slot | options: [option | slot.options]}}

  defp end_slot(%{slot: nil} = acc), do: acc

  defp end_slot(%{slot: slot} = acc),
    do: %{acc | slot: nil, slots: [%{slot | options: Enum.reverse(slot.options)} | acc.slots]}

  defp end_section(%{section: nil} = acc), do: acc

  defp end_section(%{section: {title, lines}} = acc) do
    kept = lines |> Enum.drop_while(&blank?/1) |> Enum.reverse() |> Enum.drop_while(&blank?/1)
    {shown, rest} = Enum.split(kept, @max_section)
    %{acc | section: nil, sections: [%{title: title, lines: shown, more: rest != []} | acc.sections]}
  end

  defp blank?(line), do: String.trim(line) == ""
end
