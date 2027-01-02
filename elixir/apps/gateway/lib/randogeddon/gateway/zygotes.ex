defmodule Randogeddon.Gateway.Zygotes do
  @moduledoc """
  The gateway's zygotes (`Randogeddon.Gateway.Zygote`): two per Archipelago release, one forking its game servers
  (`:game_servers`) and one forking each session's logic (`:logic`, with `PYTHONHASHSEED` fixed as Generate.py has
  it). A supervisor of its own (one for one) with a registry: each zygote is named by its release and
  kind (`whereis/3`), so a game server's or a logic run's start finds the one of its release.

  A zygote has only the worlds Archipelago brings; each fork imports the APWorlds its session plays
  (`archipelago/own_worlds.py`), so a change of the library doesn't concern it.

  Options (`start_link/1`): `ap_root` (required, the releases are those under it at the start), `python`, `user`
  (Archipelago's; `nil`: the gateway's own), `name` (`Randogeddon.Gateway.Zygotes`; the registry is that name's
  `.Registry`).
  """

  use Supervisor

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
