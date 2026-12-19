defmodule Randogeddon.Core.Repo do
  @moduledoc """
  The database's connection pool (Database.kt's `RandogeddonDatabase`). Its connection (with the password) is given at
  the start by `put_connect_options/1`, not in the Repo's start arguments, which a crash report would print. No Ecto
  migrations: the tracker's Flyway migrations own the schema. Queries go through `Randogeddon.Core.Database`.
  """

  use Ecto.Repo, otp_app: :core, adapter: Ecto.Adapters.Postgres

  @key {__MODULE__, :connect}

  @doc "The options the Repo connects with from its next start (`Randogeddon.Core.Database.repo_options/2`)."
  @spec put_connect_options(keyword()) :: :ok
  def put_connect_options(options) when is_list(options), do: :persistent_term.put(@key, options)

  # The stored connection, under what a start names itself (a second pool of a test, with its own login)
  @impl Ecto.Repo
  @spec init(:supervisor | :runtime, keyword()) :: {:ok, keyword()}
  def init(_context, config), do: {:ok, Keyword.merge(:persistent_term.get(@key, []), config)}
end
