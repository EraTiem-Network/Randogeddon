defmodule Randogeddon.Tracker.Sessions.GameVersionsTest do
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.ApworldVersion
  alias Randogeddon.Core.Models.ArchipelagoInfo
  alias Randogeddon.Core.Models.ReleaseInfo
  alias Randogeddon.Tracker.Sessions.GameVersions

  defp kept(hash, fields),
    do: struct!(%ApworldVersion{file: "celeste.apworld", release: "0.6.8", hash: hash}, fields)

  test "a game's older versions, the newest first; only of its release and its games" do
    games = [%{game: "Celeste", apworld: "celeste.apworld"}, %{game: "Hollow Knight", apworld: nil}]
    release = %ReleaseInfo{version: "0.6.8", games: games}

    info = %ArchipelagoInfo{
      releases: [release],
      apworlds: [%{file: "celeste.apworld", release: "0.6.8", version: "1.10.1"}],
      versions: [
        kept("a", game: "Celeste", version: "1.2.0"),
        kept("b", game: "Celeste", version: "1.10.0"),
        kept("c", []),
        kept("d", game: "Celeste", release: "0.6.7"),
        kept("e", game: "Hollow Knight")
      ]
    }

    assert [%{game: "Celeste", newest: "1.10.1", older: older} = celeste] =
             GameVersions.of(info, release, ["Celeste", "Hollow Knight"])

    assert Enum.map(older, & &1.hash) == ["b", "a", "c"]
    assert GameVersions.of(info, release, ["Hollow Knight"]) == []
    assert GameVersions.offered?(%{}, [])
    assert GameVersions.offered?(%{"Celeste" => "c"}, [celeste])
    refute GameVersions.offered?(%{"Celeste" => "d"}, [celeste])
    refute GameVersions.offered?(%{"Hollow Knight" => "a"}, [celeste])
  end
end
