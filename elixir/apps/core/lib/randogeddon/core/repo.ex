defmodule Randogeddon.Core.Repo do
  @moduledoc """
  The database's connection pool (Database.kt's `RandogeddonDatabase`). Its connection (with the password) is given at
  the start by `put_connect_options/1`, not in the Repo's start arguments, which a crash report would print. The
  schema's migrations are the tracker's (its `priv/repo/migrations`, run by `Randogeddon.Tracker.Migrations` on a pool
  of their own; until the switch the Kotlin tracker's Flyway migrations own live's schema). Queries go through
  `Randogeddon.Core.Database`.
  """

  use Ecto.Repo, otp_app: :core, adapter: Ecto.Adapters.Postgres

  @key {__MODULE__, :connect}

  @doc "The options the Repo connects with from its next start (`Randogeddon.Core.Database.repo_options/2`)."
  @spec put_connect_options(keyword()) :: :ok
  def put_connect_options(options) when is_list(options), do: :persistent_term.put(@key, options)

  # The stored connection over what Ecto gives: Ecto has put its own defaults (a pool of 10) in `config` already, so
  # they mustn't win. A second pool of a test, with its own login, gives its options as `connect:` instead
  @impl Ecto.Repo
  @spec init(:supervisor | :runtime, keyword()) :: {:ok, keyword()}
  def init(_context, config) do
    {given, config} = Keyword.pop(config, :connect)
    {:ok, Keyword.merge(config, given || :persistent_term.get(@key, []))}
  end
end
