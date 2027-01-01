defmodule Randogeddon.Tracker.Sessions.GameVersions do
  @moduledoc """
  The APWorld versions a new session can pick from: for each of its games whose APWorld was replaced and is still kept,
  the newest one (the default) and the older ones, the newest of them first.
  """

  alias Randogeddon.Core.Models.ArchipelagoInfo
  alias Randogeddon.Core.Models.ReleaseInfo

  @typedoc "A game's versions: their own numbers (`nil`: the APWorld names none), the older ones by their SHA-256."
  @type t :: %{
          game: String.t(),
          newest: String.t() | nil,
          older: [%{hash: String.t(), version: String.t() | nil}]
        }

  @doc "Those of `games` with older versions kept for `release`."
  @spec of(ArchipelagoInfo.t(), ReleaseInfo.t(), [String.t()]) :: [t()]
  def of(%ArchipelagoInfo{} = info, %ReleaseInfo{version: release, games: known}, games) do
    for %{game: game, apworld: file} when file != nil <- known,
        game in games,
        older = older(info.versions, release, game, file),
        older != [] do
      current = Enum.find(info.apworlds, &(&1.release == release and &1.file == file))
      %{game: game, newest: current && current.version, older: older}
    end
  end

  # One without a manifest is its file's game
  defp older(versions, release, game, file) do
    versions
    |> Enum.filter(&(&1.release == release and (&1.game == game or (&1.game == nil and &1.file == file))))
    |> Enum.sort_by(&{numbers(&1.version), &1.hash}, :desc)
    |> Enum.map(&%{hash: &1.hash, version: &1.version})
  end

  defp numbers(nil), do: []
  defp numbers(version), do: ~r/\d+/ |> Regex.scan(version) |> Enum.map(fn [n] -> String.to_integer(n) end)

  @doc "Whether each of `asked` (a game's SHA-256) is an older version `offered` for it."
  @spec offered?(%{optional(String.t()) => String.t()}, [t()]) :: boolean()
  def offered?(asked, offered) do
    Enum.all?(asked, fn {game, hash} ->
      Enum.any?(offered, &(&1.game == game and Enum.any?(&1.older, fn one -> one.hash == hash end)))
    end)
  end
end
