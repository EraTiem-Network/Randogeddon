defmodule Randogeddon.Gateway.Zygotes do
  @moduledoc """
  The gateway's zygotes (`Randogeddon.Gateway.Zygote`): two per Archipelago release, one forking its game servers
  (`:game_servers`) and one forking each session's logic (`:logic`, with `PYTHONHASHSEED` fixed as Generate.py has
  it), started once the APWorld library brought every release's `custom_worlds/` up to date (they import the worlds
  once, from there). A supervisor of its own (one for one) with a registry: each zygote is named by its release and
  kind (`whereis/3`), so a game server's or a logic run's start finds the one of its release.

  A zygote holds the worlds as they were when it started: after a release's APWorld library changed, both of its
  zygotes are started again (`restart/2`, the library's `after_change`). The game servers a zygote forked run on
  through that (each holds its own connection to the gateway); only new ones are forked with the new worlds.

  Options (`start_link/1`): `ap_root` (required, the releases are those under it at the start), `python`, `user`
  (Archipelago's; `nil`: the gateway's own), `name` (`Randogeddon.Gateway.Zygotes`; the registry is that name's
  `.Registry`).
  """

  use Supervisor

  require Logger

  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.ProcessUser
  alias Randogeddon.Gateway.Zygote

  @kinds [:game_servers, :logic]

  @type option ::
          {:ap_root, Path.t()}
          | {:python, String.t()}
          | {:user, ProcessUser.t() | nil}
          | {:name, atom()}

  @doc "A zygote of each kind for every release under `ap_root`."
  @spec start_link([option()]) :: Supervisor.on_start()
  def start_link(opts) do
    name = Keyword.get(opts, :name, __MODULE__)
    Supervisor.start_link(__MODULE__, Keyword.put(opts, :name, name), name: name)
  end

  @doc "The registry the zygotes of the supervisor `name` are named in."
  @spec registry(atom()) :: atom()
  def registry(name), do: Module.concat(name, Registry)

  @doc "The zygote of `release` and `kind` under the supervisor `name`; `nil` where none runs."
  @spec whereis(atom(), String.t() | nil, Zygote.kind()) :: GenServer.server() | nil
  def whereis(_name, nil, _kind), do: nil

  def whereis(name, release, kind) do
    case Registry.lookup(registry(name), {release, kind}) do
      [{_pid, _value}] -> via(name, release, kind)
      [] -> nil
    end
  end

  @doc """
  Starts `release`'s zygotes again (its APWorld library changed); nothing for a release that has none. A zygote that
  doesn't start again is started by the supervisor later, as after a crash.
  """
  @spec restart(atom(), String.t()) :: :ok
  def restart(name, release) do
    Enum.each(@kinds, &restart_kind(name, release, &1))
  end

  defp restart_kind(name, release, kind) do
    id = {Zygote, release, kind}

    case Supervisor.terminate_child(name, id) do
      :ok -> restarted(Supervisor.restart_child(name, id), release, kind)
      {:error, :not_found} -> :ok
    end
  end

  defp restarted({:error, reason}, release, kind) do
    Logger.warning("The #{kind} zygote of Archipelago #{release} didn't start again: #{inspect(reason)}")
  end

  defp restarted(_started, release, kind) do
    Logger.info("The #{kind} zygote of Archipelago #{release} started again: its APWorlds changed")
  end

  @impl Supervisor
  @spec init([option()]) :: {:ok, {Supervisor.sup_flags(), [Supervisor.child_spec()]}}
  def init(opts) do
    name = Keyword.fetch!(opts, :name)
    ap_root = Keyword.fetch!(opts, :ap_root)
    python = Keyword.get(opts, :python, "python")
    user = Keyword.get(opts, :user)

    zygotes =
      for release <- Archipelago.versions(ap_root), kind <- @kinds do
        home = Path.join(ap_root, release)

        options = [
          python: Archipelago.python(home, python),
          home: home,
          kind: kind,
          user: user,
          version: release,
          name: via(name, release, kind)
        ]

        Zygote.child_spec(options)
      end

    Supervisor.init([{Registry, keys: :unique, name: registry(name)} | zygotes], strategy: :one_for_one)
  end

  defp via(name, release, kind), do: {:via, Registry, {registry(name), {release, kind}}}
end
