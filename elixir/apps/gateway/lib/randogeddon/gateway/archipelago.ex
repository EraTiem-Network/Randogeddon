defmodule Randogeddon.Gateway.Archipelago do
  @moduledoc """
  The Archipelago releases the gateway has: one directory each under `AP_ROOT` with a MultiServer.py (e.g.
  /opt/archipelago/0.6.8). A session runs on the release it was generated with.
  """

  alias Randogeddon.Core.Parsing
  alias Randogeddon.Gateway.ConnectionLimits

  @doc """
  The releases under `root`, newest first; none when `root` is no directory. Equal versions keep the listing's order. A
  directory that can't be read fails.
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

  @doc "The newest release under `root`; `:error` when there is none."
  @spec newest(Path.t()) :: {:ok, String.t()} | :error
  def newest(root) do
    case versions(root) do
      [newest | _] -> {:ok, newest}
      [] -> :error
    end
  end

  @doc """
  The directory of release `version` under `root`, only for one of `versions/1` (its name becomes a path: `..` or
  `0.6.8/../0.6.8` is none); else why not (`not_installed/2`).
  """
  @spec home(Path.t(), String.t()) :: {:ok, Path.t()} | {:error, String.t()}
  def home(root, version) do
    installed = versions(root)
    if version in installed, do: {:ok, Path.join(root, version)}, else: {:error, not_installed(version, installed)}
  end

  @doc """
  The Python of the release in `home`: its own (`.venv`, with its packages), or `python`, which has the packages of the
  image's main release.
  """
  @spec python(Path.t(), String.t()) :: String.t()
  def python(home, python) do
    own = Path.expand(Path.join(home, ".venv/bin/python"))
    if File.exists?(own), do: own, else: python
  end

  @doc "Why release `version` can't be used, the gateway having `installed`."
  @spec not_installed(String.t(), [String.t()]) :: String.t()
  def not_installed(version, installed) do
    has = if installed == [], do: "none", else: Enum.join(installed, ", ")
    "Archipelago #{ConnectionLimits.printable(version)} is not installed in this gateway (it has #{has})"
  end

  @doc """
  0.6.10 after 0.6.9: compares the numbers between `.` and `-`, not the text; a part that isn't one counts as 0, a
  missing one too.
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
