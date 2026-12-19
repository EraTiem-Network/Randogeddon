# The Elixir server

Randogeddon's server rewritten in Elixir (Phase 26): first the gateway, beside the Kotlin gateway in `../gateway/`
until a later version switches the image; the tracker joins later as a second app. So far the gateway's foundation:
its settings, the database and its stores, the cached settings, the internal API's frame with `GET /internal/version`
and `GET /internal/versions`, the JSON models checked against the contract samples in `../contract/gateway/`. Not in
any image or compose file yet. See `.docs/DEVELOPMENT.md`, "The Elixir server (elixir/)".

Elixir 1.20 on Erlang/OTP 29; Bandit and Plug, Ecto SQL with Postgrex, Elixir's own `JSON`. A Mix umbrella:

- `apps/core`: what the tracker will share: parsing as Kotlin parses, addresses, the database (Repo, stores), the
  JSON rules and models, the settings' cache
- `apps/gateway`: the gateway (its settings, its start, the internal API); the release `gateway`

```sh
mix deps.get
mix compile --warnings-as-errors && mix format --check-formatted && mix credo --strict && mix dialyzer && mix test
# The stores' tests against a PostgreSQL (a login that may create databases and roles); left out without it
TEST_DATABASE_URL=postgresql://postgres:<password>@localhost:5432/postgres mix test
# The gateway itself, with the Kotlin gateway's environment variables (gateway/src/main/resources/application.yaml)
mix run --no-halt
```
