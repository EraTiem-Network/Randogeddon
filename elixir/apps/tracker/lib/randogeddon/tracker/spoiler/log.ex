defmodule Randogeddon.Tracker.Spoiler.Log do
  @moduledoc """
  A session's spoiler log as it was read (Spoilers.kt's `SpoilerLog`): its lines, which any process may hold and hand on
  for next to nothing (`Randogeddon.Tracker.Spoiler.Lines`), and what is worked out of them, a part at a time
  (`work_out/2`): its playthrough, the seed's slots and settings, its placements and paths.
  `Randogeddon.Tracker.Spoiler.Logs` keeps the logs and works each part out once. Pure functions.
  """

  alias Randogeddon.Tracker.Spoiler.Lines
  alias Randogeddon.Tracker.Spoiler.Paths
  alias Randogeddon.Tracker.Spoiler.Placements
  alias Randogeddon.Tracker.Spoiler.Playthrough
  alias Randogeddon.Tracker.Spoiler.SeedSlots
  alias Randogeddon.Tracker.Spoiler.Settings

  # The most lines one answer has, the most finds (SpoilerLines.MAX, SpoilerFindings.MAX)
  @max_lines 400
  @max_finds 500

  @enforce_keys [:stamp, :seed, :level, :lines]
  defstruct [:stamp, :seed, :level, :lines]

  @typedoc """
  A log: its seed's name, its lines, the level it was complete to when it was read, and a `stamp` of its own that tells
  it from the same session's log read again.
  """
  @type t :: %__MODULE__{stamp: reference(), seed: String.t(), level: integer(), lines: Lines.t()}

  @typedoc """
  What is worked out of it; `:placements`: told apart by the seed's own slots, `{:placements, names}` by others (each
  name once, sorted, so the same names are the same part).
  """
  @type part :: :playthrough | :slots | :settings | :paths | :placements | {:placements, [String.t()]}

  @type worked_out :: Playthrough.t() | [SeedSlots.slot()] | Settings.t() | Paths.t() | Placements.t()

  @doc "The log of `seed` with the text `text`, complete to `level` (3: complete)."
  @spec new(String.t(), binary(), integer()) :: t()
  def new(seed, text, level \\ 3), do: %__MODULE__{stamp: make_ref(), seed: seed, level: level, lines: Lines.new(text)}

  @doc "The most lines of a page."
  @spec max_lines() :: pos_integer()
  def max_lines, do: @max_lines

  @doc "The most lines a search names."
  @spec max_finds() :: pos_integer()
  def max_finds, do: @max_finds

  @doc "Its `part`, read from its lines."
  @spec work_out(t(), part()) :: worked_out()
  def work_out(%__MODULE__{lines: lines} = log, :playthrough), do: Playthrough.read(log.seed, lines)
  def work_out(%__MODULE__{lines: lines}, :slots), do: SeedSlots.read(lines)
  def work_out(%__MODULE__{lines: lines}, :settings), do: Settings.read(lines)
  def work_out(%__MODULE__{lines: lines}, :placements), do: Placements.read(lines, names(lines))
  def work_out(%__MODULE__{lines: lines}, {:placements, names}), do: Placements.read(lines, names)

  def work_out(%__MODULE__{lines: lines} = log, :paths) do
    case Playthrough.read(log.seed, lines).paths_from do
      nil -> %Paths{}
      from -> Paths.read(lines, from, names(lines))
    end
  end

  defp names(lines), do: lines |> SeedSlots.read() |> Enum.map(& &1.name)

  @doc "Up to `count` lines from line `from` (from 0): the first one's number, how many there are in all, the lines."
  @spec page(t(), integer(), integer()) :: %{from: non_neg_integer(), total: pos_integer(), lines: [String.t()]}
  def page(%__MODULE__{lines: lines}, from, count) do
    from = from |> max(0) |> min(lines.count)
    %{from: from, total: lines.count, lines: Lines.slice(lines, from, count |> max(1) |> min(@max_lines))}
  end

  @doc "The numbers of the lines that contain `query`, any case: the first #{@max_finds}; `more`: there are more."
  @spec search(t(), String.t()) :: %{lines: [non_neg_integer()], more: boolean()}
  def search(%__MODULE__{lines: lines}, query) do
    matcher = Lines.matcher(query)

    {found, _count, more} =
      Lines.reduce_while(lines, 0, {[], 0, false}, fn line, n, acc ->
        if Lines.matches?(matcher, line), do: find(n, acc), else: {:cont, acc}
      end)

    %{lines: Enum.reverse(found), more: more}
  end

  defp find(_n, {found, @max_finds, _more}), do: {:halt, {found, @max_finds, true}}
  defp find(n, {found, count, _more}), do: {:cont, {[n | found], count + 1, false}}
end
