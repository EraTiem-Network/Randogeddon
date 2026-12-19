defmodule Randogeddon.Gateway.Archipelago do
  @moduledoc """
  The Archipelago releases the gateway has: one directory each under `AP_ROOT` with a MultiServer.py (e.g.
  /opt/archipelago/0.6.8), as the Kotlin gateway's Archipelago.kt lists them. A session runs on the release it was
  generated with.
  """

  alias Randogeddon.Core.Parsing

  @doc """
  The releases under `root`, newest first; none when `root` is no directory. Equal versions keep the listing's order,
  as Kotlin's stable sort does. A directory that can't be read fails, as it does there.
  """
  @spec versions(Path.t()) :: [String.t()]
  def versions(root) do
    if File.dir?(root) do
      root
      |> File.ls!()
      |> Enum.filter(&File.exists?(Path.join([root, &1, "MultiServer.py"])))
      |> Enum.sort(&(compare_versions(&1, &2) != :lt))
    else
      []
    end
  end

  @doc "The newest release under `root`; `:error` when there is none (Archipelago.kt's `newest`)."
  @spec newest(Path.t()) :: {:ok, String.t()} | :error
  def newest(root) do
    case versions(root) do
      [newest | _] -> {:ok, newest}
      [] -> :error
    end
  end

  @doc """
  0.6.10 after 0.6.9: compares the numbers between `.` and `-`, not the text; a part that isn't one counts as 0, a
  missing one too (Archipelago.kt's `compareVersions`).
  """
  @spec compare_versions(String.t(), String.t()) :: :lt | :eq | :gt
  def compare_versions(a, b), do: compare_parts(numbers(a), numbers(b))

  defp numbers(version), do: version |> String.split([".", "-"]) |> Enum.map(&(Parsing.int_or_nil(&1) || 0))

  defp compare_parts([], []), do: :eq
  defp compare_parts([], right), do: compare_parts([0], right)
  defp compare_parts(left, []), do: compare_parts(left, [0])
  defp compare_parts([same | left], [same | right]), do: compare_parts(left, right)
  defp compare_parts([x | _], [y | _]) when x < y, do: :lt
  defp compare_parts(_left, _right), do: :gt
end
