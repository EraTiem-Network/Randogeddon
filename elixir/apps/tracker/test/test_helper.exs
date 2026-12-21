# The migrations' scripts are loaded again by every test that migrates a database (Ecto.Migrator compiles them each
# time): their modules being defined again is expected here
Code.put_compiler_option(:ignore_module_conflict, true)

# What needs a real PostgreSQL (the schema's migrations: tag database) is left out without TEST_DATABASE_URL, as the
# core's stores' tests are (Randogeddon.Core.TestDatabase: a login that may create databases and roles)
database = System.get_env("TEST_DATABASE_URL", "") |> String.trim() != ""
ExUnit.start(exclude: if(database, do: [], else: [database: true]))
