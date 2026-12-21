# The stores' tests need a real PostgreSQL: TEST_DATABASE_URL names it (a login that may create databases and roles,
# `postgresql://<superuser>:<password>@<host>:<port>/postgres`); without it they are left out (their tag: database)
exclude = if System.get_env("TEST_DATABASE_URL", "") |> String.trim() == "", do: [database: true], else: []
ExUnit.start(exclude: exclude)
