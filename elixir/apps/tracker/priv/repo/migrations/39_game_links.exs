defmodule Randogeddon.Tracker.Repo.Migrations.V39GameLinks do
  # The links Administrators add to a game's page (0.27.14), in their order. The gateway's role gets nothing here.
  use Randogeddon.Core.Migration

  def up do
    execute("""
    CREATE TABLE game_links (
      game     varchar(200) NOT NULL,
      position integer NOT NULL,
      title    varchar(80) NOT NULL,
      url      varchar(500) NOT NULL,
      PRIMARY KEY (game, position)
    )
    """)
  end
end
