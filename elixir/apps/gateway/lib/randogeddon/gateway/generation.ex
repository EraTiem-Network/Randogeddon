defmodule Randogeddon.Gateway.Generation do
  @moduledoc """
  What a generation is made of, without running it (Archipelago.kt's `generatorArguments`, `lockageddonYaml`,
  `hasLocks`, `generationProgress`, `killedHint` and the Generator's file names and log lines, Apworlds.kt's
  `suspects`): Generate.py's arguments for a request's settings, the Lockageddon slot's YAML, how far a line of its
  output says it is, and the games a failed one may blame.
  """

  alias Randogeddon.Core.Models.GenerateRequest
  alias Randogeddon.Core.Models.GenerateResult
  alias Randogeddon.Core.Models.GenerationProgress
  alias Randogeddon.Core.Parsing
  alias Randogeddon.Gateway.Generator.Apworlds

  # Generate.py's stages by what it logs at their start, with about how far along that is in all (filling takes
  # longest)
  @stages [
    {"Creating MultiWorld.", "CREATING", 5},
    {"Creating Items.", "ITEMS", 10},
    {"Calculating Access Rules.", "RULES", 15},
    {"Running Item Plando.", "PLANDO", 25},
    {"Running Pre Main Fill.", "PREFILL", 30},
    {"Filling the multiworld", "FILLING", 30},
    {"Balancing multiworld progression", "BALANCING", 52},
    {"Progression balancing skipped.", "BALANCING", 54},
    {"Running pre-output steps.", "PREOUTPUT", 56},
    {"Beginning output", "OUTPUT", 58},
    {"Calculating playthrough.", "PLAYTHROUGH", 66},
    {"Creating final archive", "ARCHIVE", 97},
    {"Done.", "DONE", 100}
  ]

  @killed " (killed: probably out of memory; fewer generations at once need less: GENERATIONS_AT_ONCE)"

  # Inline, not in module attributes: a compiled regex can't be kept in one on OTP 28. Digits as Java's \d: ASCII
  defp fill_step, do: ~r/Current fill step \(.+\) at ([0-9]+)\/([0-9]+) items placed/
  defp output_files, do: ~r/Generating output files \(([0-9]+)\/([0-9]+)\)/

  @doc """
  Generate.py's arguments for the request's settings: the plando modules its YAMLs may use (always said, in
  `PlandoModule`'s order: without it Generate.py takes its own default), and no progression balancing.
  """
  @spec arguments(GenerateRequest.t()) :: [String.t()]
  def arguments(%GenerateRequest{plando: plando, skip_balancing: skip}) do
    modules = Enum.filter(GenerateRequest.plando_modules(), &(&1 in plando))
    ["--plando", Enum.join(modules, ", ")] ++ if(skip, do: ["--skip_prog_balancing"], else: [])
  end

  @doc "Whether the request has locks at all: a locked slot or a SyncLock."
  @spec locks?(GenerateRequest.t()) :: boolean()
  def locks?(%GenerateRequest{locked: locked, sync_locks: sync_locks}), do: locked != [] or sync_locks != []

  @doc """
  The Lockageddon slot (`apworlds/lockageddon`): nobody plays it; it holds the keys, and a location for each. Names as
  JSON strings (valid YAML: quotes, backslashes and non-ASCII names stay as they are). Keys per slot as `"3"` or
  `"1-3"` (the APWorld's `parse_keys`), by the slots' names in order.
  """
  @spec lockageddon_yaml(GenerateRequest.t()) :: String.t()
  def lockageddon_yaml(%GenerateRequest{} = request) do
    lines =
      [
        "name: Lockageddon",
        "game: Lockageddon",
        "Lockageddon:",
        "  locked_worlds: #{names(request.locked)}",
        "  sync_locks: [#{Enum.map_join(request.sync_locks, ", ", &names/1)}]",
        "  keys_min: #{request.keys.min}",
        "  keys_max: #{request.keys.max}"
      ] ++
        keys_per_slot(request.keys_per_slot) ++
        [
          "  early_keys: #{request.early_keys}",
          # Archipelago's own options of every slot; the numbers and the two words are the form's choices
          "  progression_balancing: #{request.progression_balancing |> max(0) |> min(99)}",
          "  accessibility: #{if request.accessibility == "minimal", do: "minimal", else: "full"}"
        ]

    Enum.map_join(lines, "", &(&1 <> "\n"))
  end

  defp keys_per_slot(slots) when map_size(slots) == 0, do: ["  keys_per_slot: {}"]

  defp keys_per_slot(slots) do
    entries = for {slot, range} <- Enum.sort(slots), do: "    #{yaml_string(slot)}: #{yaml_string(range_text(range))}"
    ["  keys_per_slot:" | entries]
  end

  defp range_text(%{min: same, max: same}), do: Integer.to_string(same)
  defp range_text(%{min: min, max: max}), do: "#{min}-#{max}"

  defp names(list), do: "[" <> Enum.map_join(list, ", ", &yaml_string/1) <> "]"

  # A string as YAML flow text: a JSON string, as Kotlin's JsonPrimitive writes it
  defp yaml_string(text), do: JSON.encode!(text)

  @doc """
  The stage a line of Generate.py's output starts, if it starts one. The output files count themselves up, and so
  does the fill (30 to 50 %; it only logs every 1000 items). A player's YAML can put any text into a line: numbers too
  large, or more done than all, give no stage of their own.
  """
  @spec progress(String.t()) :: GenerationProgress.t() | nil
  def progress(line) do
    with nil <- counted(fill_step(), line, "FILLING", 30, 20),
         nil <- counted(output_files(), line, "OUTPUT", 58, 8) do
      Enum.find_value(@stages, &started(&1, line))
    end
  end

  defp started({marker, stage, percent}, line) do
    if String.contains?(line, marker), do: %GenerationProgress{stage: stage, percent: percent}
  end

  defp counted(regex, line, stage, base, span) do
    with [_match, done, all] <- Regex.run(regex, line),
         share when is_integer(share) <- share(done, all) do
      %GenerationProgress{stage: stage, percent: base + div(span * share, 100)}
    else
      _ -> nil
    end
  end

  # done of all in percent (0 to 100); nil: not numbers a line of Generate.py has (beyond a Long)
  defp share(done, all) do
    with x when is_integer(x) <- Parsing.long_or_nil(done),
         y when is_integer(y) <- Parsing.long_or_nil(all) do
      y = max(y, 1)
      trunc(min(x, y) * 100 / y)
    end
  end

  @doc "For exit code 137, killed from outside (on a server mostly for its memory): a hint; else nothing."
  @spec killed_hint(integer()) :: String.t()
  def killed_hint(137), do: @killed
  def killed_hint(_code), do: ""

  @doc """
  A YAML's file name for Generate.py's folder: without any path, only letters, digits, dots, dashes and underscores
  (at most 60), every file a `.yaml`, numbered by `index` so names can't collide.
  """
  @spec file_name(String.t(), non_neg_integer()) :: String.t()
  def file_name(given, index) do
    base =
      given
      |> String.split("/")
      |> List.last()
      |> String.split("\\")
      |> List.last()
      |> before_last_dot()
      |> then(&Regex.replace(~r/[^A-Za-z0-9._-]/u, &1, "_"))
      |> String.slice(0, 60)

    String.pad_leading(Integer.to_string(index), 3, "0") <> "-" <> if(base == "", do: "player", else: base) <> ".yaml"
  end

  defp before_last_dot(text) do
    case :binary.matches(text, ".") do
      [] -> text
      found -> binary_part(text, 0, found |> List.last() |> elem(0))
    end
  end

  @doc "`command` as a shell would take it, for the log."
  @spec shown([String.t()]) :: String.t()
  def shown(command) do
    Enum.map_join(command, " ", fn arg -> if arg == "" or String.match?(arg, ~r/\s/u), do: "'#{arg}'", else: arg end)
  end

  @doc "Where the last line that starts a traceback is (the error's start); `nil`: none does."
  @spec last_traceback([String.t()]) :: non_neg_integer() | nil
  def last_traceback(lines) do
    found =
      lines
      |> Enum.with_index()
      |> Enum.filter(fn {line, _index} -> String.starts_with?(line, "Traceback") end)
      |> List.last()

    if found, do: elem(found, 1)
  end

  @doc "The lines from the last that starts a traceback on (the error), or all of them where none does."
  @spec from_traceback([String.t()]) :: [String.t()]
  def from_traceback(lines) do
    case last_traceback(lines) do
      nil -> lines
      at -> Enum.drop(lines, at)
    end
  end

  @doc """
  The games of a failed generation (`games`, from its YAMLs) that may be its cause, the likeliest first: one the
  `release` has no APWorld for (where its games could be listed), one its error (`log` from its traceback on) names by
  its name, its APWorld's file or its module (`worlds/<module>`, `worlds.<module>`), one whose APWorld was copied from
  another release (`files`), untested here.
  """
  @spec suspects([String.t()], [String.t()], Apworlds.release(), [Apworlds.file()]) :: [GenerateResult.suspect()]
  def suspects(games, log, release, files) do
    error = log |> from_traceback() |> Enum.join("\n")
    known = Map.new(release.games, &{&1.game, &1})

    games
    |> Enum.uniq()
    |> Enum.flat_map(&suspect(&1, Map.get(known, &1), error, release, files))
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.map(&elem(&1, 1))
  end

  defp suspect(game, info, error, release, files) do
    file = copied(info, release, files)
    from = file && file.from

    cond do
      info == nil and release.error == nil ->
        [{0, %{game: game, reason: "Archipelago #{release.version} has no APWorld for it", apworld: nil, from: nil}}]

      named?(game, info, error) ->
        [{1, %{game: game, reason: "named in the error", apworld: apworld(info), from: from}}]

      from != nil ->
        reason = "its APWorld is from Archipelago #{from}, untested here"
        [{2, %{game: game, reason: reason, apworld: file.file, from: from}}]

      true ->
        []
    end
  end

  # The library's file of the game's APWorld for this release (nil: none, or the game has no APWorld file)
  defp copied(%{apworld: apworld}, release, files) when is_binary(apworld) do
    Enum.find(files, &(&1.file == apworld and &1.release == release.version))
  end

  defp copied(_info, _release, _files), do: nil

  defp apworld(nil), do: nil
  defp apworld(info), do: info.apworld

  defp named?(game, info, error) do
    cond do
      String.contains?(error, game) -> true
      info == nil -> false
      info.apworld != nil and String.contains?(error, info.apworld) -> true
      true -> module_named?(info.module, error)
    end
  end

  defp module_named?(nil, _error), do: false

  defp module_named?(module, error) do
    name = module |> String.replace_prefix("worlds.", "") |> String.split(".") |> hd()
    Regex.match?(Regex.compile!("worlds[./]" <> Regex.escape(name) <> "\\b"), error)
  end
end
