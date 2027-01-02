defmodule Randogeddon.Gateway.GameGuides do
  @moduledoc """
  The games' pages: of the newest release every game anyone plays (`index/2`), what one is, its options, YAML template
  and guides (`guide/3`), and its APWorld's file, for players to install the same (`apworld/3`). Written by the worlds
  themselves (`Randogeddon.Gateway.Apworlds.guides/2`); sample: contract/gateway/game_guide.json.
  """

  alias Randogeddon.Core.Models.ReleaseInfo
  alias Randogeddon.Gateway.Apworlds

  # How much of what a game is its entry in the index has
  @about 240

  @doc "The newest release of `versions` (newest first) with its games; why not."
  @spec index(GenServer.server(), [String.t()]) :: {:ok, map()} | {:error, String.t()}
  def index(apworlds, versions) do
    with {:ok, version, games, guides} <- newest(apworlds, versions) do
      entries = for {game, line} <- guides, entry = entry(Map.get(games, game), line), do: entry
      {:ok, %{"release" => version, "games" => Enum.sort_by(entries, &String.downcase(&1["game"]))}}
    end
  end

  @doc "All of `game` in the newest release; `nil`: it has no such game (or hides it)."
  @spec guide(GenServer.server(), [String.t()], String.t()) :: {:ok, map() | nil} | {:error, String.t()}
  def guide(apworlds, versions, game) do
    with {:ok, version, games, guides} <- newest(apworlds, versions) do
      with %{} = listed <- Map.get(games, game),
           line when is_binary(line) <- Map.get(guides, game),
           %{"hidden" => false} = guide <- JSON.decode!(line) do
        {:ok, guide |> Map.delete("hidden") |> Map.merge(listed_as(listed)) |> Map.put("release", version)}
      else
        _none -> {:ok, nil}
      end
    end
  end

  @doc "The file of `game`'s APWorld in the newest release; `nil`: the release brings the game itself, or has none."
  @spec apworld(GenServer.server(), [String.t()], String.t()) :: Path.t() | nil
  def apworld(apworlds, versions, game) do
    with [version | _older] <- versions,
         {:ok, %ReleaseInfo{games: games}} <- Apworlds.release(apworlds, version),
         %{source: source, apworld: file} when source != :bundled and is_binary(file) <-
           Enum.find(games, &(&1.game == game)) do
      Apworlds.file_of(apworlds, version, file)
    else
      _none -> nil
    end
  end

  defp newest(_apworlds, []), do: {:error, "No Archipelago release in the gateway"}

  defp newest(apworlds, [version | _older]) do
    with {:ok, release} <- Apworlds.release(apworlds, version),
         {:ok, guides} <- Apworlds.guides(apworlds, version) do
      {:ok, version, Map.new(release.games, &{&1.game, &1}), guides}
    end
  end

  defp entry(nil, _line), do: nil

  defp entry(listed, line) do
    case JSON.decode!(line) do
      %{"hidden" => false} = guide ->
        about = guide |> Map.get("about", "") |> String.replace(~r/\s+/u, " ") |> String.slice(0, @about)
        guide |> Map.take(["game", "version"]) |> Map.put("about", about) |> Map.merge(listed_as(listed))

      _hidden ->
        nil
    end
  end

  defp listed_as(%{source: source, apworld: file} = listed) do
    entry = %{"source" => ReleaseInfo.source_name(source), "apworld" => if(source != :bundled, do: file)}
    if listed.needs_file, do: Map.put(entry, "needsFile", listed.needs_file), else: entry
  end
end
