defmodule Randogeddon.Core.Stores.GameLinks do
  @moduledoc """
  The links Administrators add to a game's page, in their order. The tracker's alone.
  """

  alias Randogeddon.Core.Database

  @of "SELECT title, url FROM game_links WHERE game = $1 ORDER BY position"
  @add "INSERT INTO game_links (game, position, title, url) VALUES ($1, $2, $3, $4)"

  @type link :: %{title: String.t(), url: String.t()}

  @doc "The links of `game`."
  @spec of(String.t()) :: [link()]
  def of(game) do
    fn -> Database.rows(@of, [game]) end
    |> Database.transaction()
    |> Enum.map(fn [title, url] -> %{title: title, url: url} end)
  end

  @doc "Sets `game`'s links: `links` in place of the ones it had (two at once: one after the other)."
  @spec set(String.t(), [link()]) :: :ok
  def set(game, links) do
    Database.transaction(fn ->
      _ = Database.rows("SELECT pg_advisory_xact_lock(hashtext($1))", ["game_links " <> game])
      _ = Database.rows("DELETE FROM game_links WHERE game = $1", [game])

      links
      |> Enum.with_index()
      |> Enum.each(fn {link, position} -> Database.rows(@add, [game, position, link.title, link.url]) end)
    end)
  end
end
