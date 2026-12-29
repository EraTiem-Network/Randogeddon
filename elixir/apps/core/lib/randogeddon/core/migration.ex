defmodule Randogeddon.Core.Migration do
  @moduledoc """
  What each of the schema's migrations is (the tracker's priv/repo/migrations, run by
  `Randogeddon.Tracker.Migrations`): an Ecto migration whose `up/0` runs its SQL statements in their order, one
  `execute/1` each (Postgrex sends one statement at a time; the migrator runs them all in one transaction). Its
  `down/0` raises: there is no way back. In core, as the stores' tests of every app make their databases with them.
  """

  @doc false
  defmacro __using__(_options) do
    quote do
      use Ecto.Migration

      @doc false
      @spec down() :: no_return()
      def down do
        raise Ecto.MigrationError, message: "#{inspect(__MODULE__)} has no way back: restore a backup"
      end
    end
  end
end
