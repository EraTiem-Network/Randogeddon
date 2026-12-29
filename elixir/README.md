# The Elixir server

Randogeddon's gateway (`apps/gateway`) and tracker (`apps/tracker`), each a release and an image of its own, and what
they share (`apps/core`): a Mix umbrella. More, with PostgreSQL's tests: [development](../.docs/DEVELOPMENT.md), "The
Elixir server (elixir/)".

```sh
mix deps.get
mix compile --warnings-as-errors && mix format --check-formatted && mix credo --strict && mix dialyzer && mix test
```
