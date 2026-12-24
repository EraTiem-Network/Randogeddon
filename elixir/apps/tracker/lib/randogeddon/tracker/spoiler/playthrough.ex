defmodule Randogeddon.Tracker.Spoiler.Playthrough do
  @moduledoc """
  The spoiler log's playthrough, sphere by sphere (Spoilers.kt's `parseSpoiler`): the shortest way through the seed,
  what each step makes reachable and needs. Archipelago writes it as `Playthrough:`, then `<n>: {`, one
  `Location (Slot): Item (Slot)` a line, `}`. Without that section (the seed's own log, before its playthrough is
  worked out; an older format) only the text is there. `Paths:` after it starts the paths to every item (the log's
  third level). Pure functions.
  """

  alias Randogeddon.Tracker.Spoiler.Lines
  alias Randogeddon.Tracker.State.IdSet

  defmodule Sphere do
    @moduledoc "One sphere: its number, its steps, and which of them are checked already (empty: not known)."

    @enforce_keys [:number]
    defstruct [:number, entries: [], checked: []]

    @type t :: %__MODULE__{number: non_neg_integer(), entries: [String.t()], checked: [boolean()]}
  end

  @enforce_keys [:seed]
  defstruct [:seed, spheres: [], lines: 0, unreduced: false, paths_from: nil]

  @typedoc """
  The seed's playthrough; `lines`: how many the whole log has; `unreduced`: Archipelago couldn't reduce it to the
  required items; `paths_from`: the line its paths start at (`nil`: it has none).
  """
  @type t :: %__MODULE__{
          seed: String.t(),
          spheres: [Sphere.t()],
          lines: non_neg_integer(),
          unreduced: boolean(),
          paths_from: non_neg_integer() | nil
        }

  @not_reduced "Randogeddon: the playthrough is not reduced to the required items"

  @doc "The gateway's last line of a log whose playthrough Archipelago couldn't reduce to the required items."
  @spec not_reduced() :: String.t()
  def not_reduced, do: @not_reduced

  @doc "The playthrough of `seed`'s log."
  @spec read(String.t(), Lines.t()) :: t()
  def read(seed, %Lines{} = lines) do
    case Lines.find(lines, 0, &(String.trim(&1) == "Playthrough:")) do
      nil ->
        %__MODULE__{seed: seed, lines: lines.count}

      start ->
        %__MODULE__{
          seed: seed,
          spheres: spheres(lines, start + 1),
          lines: lines.count,
          unreduced: unreduced?(lines),
          # The third level's part, after the playthrough to the log's end
          paths_from: Lines.find(lines, start + 1, &(String.trim_trailing(&1) == "Paths:"))
        }
    end
  end

  # The gateway's spoiler_run.py says so in the log's last line when Archipelago couldn't reduce the playthrough
  defp unreduced?(lines) do
    lines |> Lines.slice(max(lines.count - 3, 0), 3) |> Enum.any?(&(String.trim(&1) == @not_reduced))
  end

  # The spheres read, the newest first, and the one being read (its number, its steps, the newest first)
  defp spheres(lines, from) do
    {read, _open} = Lines.reduce_while(lines, from, {[], nil}, fn line, _n, acc -> step(String.trim(line), acc) end)
    Enum.reverse(read)
  end

  defp step("", acc), do: {:cont, acc}

  # Between two spheres: the next one, or the next section ("Paths:", "Unreachable Items:")
  defp step(line, {read, nil} = acc) do
    case sphere_number(line) do
      nil -> {:halt, acc}
      number -> {:cont, {read, {number, []}}}
    end
  end

  defp step("}", {read, {number, entries}}),
    do: {:cont, {[%Sphere{number: number, entries: Enum.reverse(entries)} | read], nil}}

  defp step(line, {read, {number, entries}}), do: {:cont, {read, {number, [line | entries]}}}

  # `<n>: {`
  defp sphere_number(<<digit, _rest::binary>> = line) when digit in ?0..?9 do
    case Integer.parse(line) do
      {number, ": {"} -> number
      _other -> nil
    end
  end

  defp sphere_number(_line), do: nil

  @doc """
  The location and its world of a playthrough's step, `Location (Slot): Item (Slot)` (the slot is a name's last
  bracket, locations may have their own); `nil` for sphere 0's `Item (Slot)`.
  """
  @spec step_location(String.t()) :: {String.t(), String.t()} | nil
  def step_location(entry) do
    with split when split != nil <- last_index(entry, "): "),
         part = entry |> binary_part(0, split + 1) |> String.trim(),
         open when open != nil <- last_index(part, " (") do
      {binary_part(part, 0, open), binary_part(part, open + 2, byte_size(part) - open - 3)}
    end
  end

  defp last_index(text, part) do
    case text |> :binary.matches(part) |> List.last() do
      {at, _size} -> at
      nil -> nil
    end
  end

  @doc """
  `playthrough` with each step marked that is checked: its location is among its world's checked ones (`checked`, by
  the world's name). What the tracker doesn't know (yet: a new session's slots, before it has read them) isn't
  checked. Sphere 0 has no locations.
  """
  @spec mark_checked(t(), %{optional(String.t()) => IdSet.t()}) :: t()
  def mark_checked(%__MODULE__{} = playthrough, checked) do
    %{playthrough | spheres: Enum.map(playthrough.spheres, &marked(&1, checked))}
  end

  defp marked(sphere, checked), do: %{sphere | checked: Enum.map(sphere.entries, &checked?(&1, checked))}

  defp checked?(entry, checked) do
    case step_location(entry) do
      {location, world} -> checked |> Map.get(world, %{}) |> IdSet.member?(location)
      nil -> false
    end
  end
end
