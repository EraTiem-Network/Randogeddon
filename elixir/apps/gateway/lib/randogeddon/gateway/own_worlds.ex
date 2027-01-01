defmodule Randogeddon.Gateway.OwnWorlds do
  @moduledoc """
  The APWorlds of a run that needs kept versions (`Randogeddon.Gateway.Apworlds.Versions`): a folder in its temporary
  one, named to its script by a variable (`archipelago/own_worlds.py`).
  """

  alias Randogeddon.Gateway.Apworlds.Versions

  @variable "RANDOGEDDON_WORLDS"

  @doc """
  The variables of a run of `release` with the kept `versions`, its folder made in `work`; none where it runs with the
  release's own. While the release is held.
  """
  @spec environment(module(), String.t(), [Path.t()], Path.t()) :: %{optional(String.t()) => String.t()}
  def environment(_apworlds, _release, [], _work), do: %{}

  def environment(apworlds, release, versions, work) do
    folder = Path.expand(Path.join(work, "worlds"))
    :ok = apworlds.lay_out(release, versions, folder)
    %{@variable => folder}
  end

  @doc "What a run's log says of them, after its line; empty for none."
  @spec said([Path.t()]) :: String.t()
  def said([]), do: ""

  def said(versions),
    do: ", with an older #{versions |> Enum.map(&Versions.file_of/1) |> Enum.sort() |> Enum.join(", ")}"
end
