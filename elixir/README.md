# The Elixir server

Randogeddon's gateway and tracker: a Mix umbrella, each app a release and an image of its own. What is where, the
helper in C, the zygote, the migrations, the contract samples: `.docs/DEVELOPMENT.md`, "The Elixir server (elixir/)".

- `apps/core`: what both share: the database (Repo, stores), the API's JSON rules and models, the settings' cache
- `apps/gateway`: the game host; the release `gateway`
- `apps/tracker`: logins, the API, the live data, the web app's files, the host's commands; the release `tracker`

```sh
mix deps.get
mix compile --warnings-as-errors && mix format --check-formatted && mix credo --strict && mix dialyzer && mix test
# With the parts that need a PostgreSQL (a login that may create databases and roles); left out without it
TEST_DATABASE_URL=postgresql://postgres:<password>@localhost:5432/postgres mix test
```
