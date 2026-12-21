defmodule Randogeddon.Tracker.Migration do
  @moduledoc """
  What each of the tracker's migrations is (priv/repo/migrations, run by `Randogeddon.Tracker.Migrations`): an Ecto
  migration whose `up/0` runs the statements of its Flyway file (database/src/main/resources/db/migration), in their
  order, one `execute/1` each (Postgrex sends one statement at a time; the migrator runs them all in one transaction,
  as Flyway ran a file), the file's comments beside them. Its `down/0` raises: there is no way back, as Flyway had
  none either.
  """

  @doc false
  defmacro __using__(_options) do
    quote do
      use Ecto.Migration

      @doc false
      @spec down() :: no_return()
      def down do
        raise Ecto.MigrationError,
          message: "#{inspect(__MODULE__)} has no way back (as its Flyway migration had none): restore a backup"
      end
    end
  end
end
