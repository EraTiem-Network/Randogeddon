defmodule Randogeddon.Tracker.Sessions.GenerationFailure do
  @moduledoc """
  What to tell the admin when Generate.py made no seed (SessionAdmin.kt's `failure`, `worldLocksRefusal`): that it was
  stopped for its time, World Locks' own refusal in plain words, else the games that may be the cause; then its
  output, as the refusal's detail.
  """

  alias Randogeddon.Core.Models.GenerateResult
  alias Randogeddon.Tracker.Accounts.Refusal

  # How far from the end of Generate.py's output World Locks' refusal is looked for (its traceback ends with it)
  @world_locks_lines 60

  # World Locks' `OptionError`s by a stable part of their texts: too few filler items in the other worlds to make room
  # for the world keys, and no world left open
  @lock_fillers ~r/filler.*world keys|world keys.*filler/i
  @all_locked [
    ~r/no world (would |will )?(stays?|starts?|is left|left|remains?) open/i,
    ~r/(every|all) (other )?worlds? (is|are|would be) locked/i,
    ~r/at least one world (has to|must|needs to) (stay|start|remain|be) open/i
  ]

  @doc "Why `result` has no seed."
  @spec refusal(GenerateResult.t()) :: Refusal.t()
  def refusal(%GenerateResult{} = result) do
    output = Enum.join(result.log, "\n")
    {problem, args} = problem(result, world_locks_refusal(result.log))
    Refusal.of(problem, args, output)
  end

  defp problem(%GenerateResult{stopped_after_minutes: minutes}, _locks) when minutes != nil,
    do: {:generation_too_long, [minutes: minutes]}

  defp problem(_result, locks) when locks != nil, do: {locks, []}
  defp problem(%GenerateResult{suspects: []}, _none), do: {:generation_failed, []}

  defp problem(%GenerateResult{suspects: suspects}, _none),
    do: {:generation_suspects, [suspects: Enum.map_join(suspects, "\n", &suspect/1)]}

  defp suspect(suspect) do
    file = Enum.reject([suspect.apworld, suspect.from && "Archipelago #{suspect.from}"], &is_nil/1)
    where = if file == [], do: "", else: " (#{Enum.join(file, ", ")})"
    "• #{suspect.game}#{where}: #{suspect.reason}"
  end

  @doc """
  World Locks refused the generation (an `OptionError` in Generate.py's last lines): too few fillers for the keys
  (`:generation_lock_fillers`) or no world open (`:generation_all_locked`); `nil`: neither.
  """
  @spec world_locks_refusal([String.t()]) :: :generation_lock_fillers | :generation_all_locked | nil
  def world_locks_refusal(log) do
    last = Enum.take(log, -@world_locks_lines)

    cond do
      Enum.any?(last, &(&1 =~ @lock_fillers)) -> :generation_lock_fillers
      Enum.any?(last, fn line -> Enum.any?(@all_locked, &(line =~ &1)) end) -> :generation_all_locked
      true -> nil
    end
  end
end
