defmodule Randogeddon.Tracker.Flyway do
  @moduledoc """
  The schema as the Kotlin tracker's Flyway made it, up to 0.26.24: its SQL files 1 to 31 (test/fixtures/flyway, never
  changed or added to), for the tests that hand such a database over to the tracker's own migrations. A database of a
  dump from before 0.26.25 is one.
  """

  alias Randogeddon.Core.TestDatabase

  @folder Path.expand("../fixtures/flyway", __DIR__)

  @doc "The files in the order Flyway ran them: by their number (`V<n>__<name>.sql`)."
  @spec files() :: [Path.t()]
  def files, do: @folder |> Path.join("V*.sql") |> Path.wildcard() |> Enum.sort_by(&version/1)

  @doc "A file's version, the number in its name."
  @spec version(Path.t()) :: pos_integer()
  def version(file) do
    {version, "__" <> _name} = file |> Path.basename() |> String.trim_leading("V") |> Integer.parse()
    version
  end

  @doc "`files` (all of them) run on the database `name` as Flyway ran them, each in one transaction of its own."
  @spec apply_files(String.t(), [Path.t()]) :: :ok
  def apply_files(name, files \\ files()) do
    Enum.each(files, fn file -> :ok = TestDatabase.run_script(name, File.read!(file)) end)
  end
end
