defmodule Randogeddon.Gateway.ProcessTemp do
  @moduledoc """
  The temporary directories of Archipelago's processes (Archipelago.kt's `processTempDir` and `clearProcessTemp`):
  the players' YAMLs and Generate.py's output, a script's answer file. Each is new, under the gateway's own parent
  (`default_parent/0`: `randogeddon` in the system's temporary directory, as `java.io.tmpdir` there), Archipelago's
  user's to read and write (`ProcessUser.share/2`), what is made in it too; the parent it only passes through. The
  parent must be the gateway's own directory, not a link: the system's temporary directory is everybody's to write
  into. A directory is removed by its caller after its process (`remove/1`), without following a link that user put
  there (`SharedFolder.delete_tree/1`).

  Options (`option/0`): `parent` (`default_parent/0`, also where it is `nil`), `user` (Archipelago's; default the
  application's `:process_user`: `nil`, the gateway's own, makes no change of group).
  """

  require Logger

  alias Randogeddon.Gateway.ProcessUser
  alias Randogeddon.Gateway.SharedFolder

  @type option :: {:parent, Path.t() | nil} | {:user, ProcessUser.t() | nil}

  @doc "Where the processes' temporary directories are made."
  @spec default_parent() :: Path.t()
  def default_parent, do: Path.join(System.tmp_dir!(), "randogeddon")

  @doc """
  A new temporary directory named `prefix` and a random part; `{:error, why}` where the parent isn't the gateway's own
  directory (or can't be made).
  """
  @spec make(String.t(), [option()]) :: {:ok, Path.t()} | {:error, String.t()}
  def make(prefix, opts \\ []) do
    parent = Path.expand(Keyword.get(opts, :parent) || default_parent())
    user = Keyword.get_lazy(opts, :user, fn -> Application.get_env(:gateway, :process_user) end)

    with :ok <- mkdir_p(parent),
         _ = user && ProcessUser.pass_through(user, parent),
         {:ok, dir} <- new_dir(parent, prefix, 5),
         :ok <- own(parent, dir) do
      _ = File.chmod(dir, 0o700)
      if user && not ProcessUser.share(user, dir), do: Logger.warning("#{dir} can't be given to Archipelago's user")
      {:ok, dir}
    end
  end

  defp mkdir_p(parent) do
    case File.mkdir_p(parent) do
      :ok -> :ok
      {:error, reason} -> {:error, "#{parent} can't be made: #{:file.format_error(reason)}"}
    end
  end

  defp new_dir(_parent, _prefix, 0), do: {:error, "no new temporary directory could be made"}

  defp new_dir(parent, prefix, tries) do
    dir = Path.join(parent, prefix <> Base.encode16(:crypto.strong_rand_bytes(8), case: :lower))

    case File.mkdir(dir) do
      :ok -> {:ok, dir}
      {:error, :eexist} -> new_dir(parent, prefix, tries - 1)
      {:error, reason} -> {:error, "#{dir} can't be made: #{:file.format_error(reason)}"}
    end
  end

  # Its parent belongs to whoever made this one (the gateway), and is no link
  defp own(parent, dir) do
    with {:ok, %File.Stat{type: :directory, uid: uid}} <- File.lstat(parent),
         {:ok, %File.Stat{uid: ^uid}} <- File.lstat(dir) do
      :ok
    else
      _ ->
        _ = File.rmdir(dir)
        {:error, "#{parent} isn't the gateway's own directory"}
    end
  end

  @doc "Removes a temporary directory and what is in it, not following a link; a failure is logged."
  @spec remove(Path.t()) :: :ok
  def remove(dir) do
    case SharedFolder.delete_tree(dir) do
      :ok -> :ok
      {:error, reason} -> Logger.warning("Could not remove #{dir}: #{inspect(reason)}")
    end
  end

  @doc "What a gateway before this one left in the processes' temporary directories (a killed one removes nothing)."
  @spec clear(Path.t()) :: :ok
  def clear(parent \\ default_parent()) do
    case SharedFolder.delete_tree(parent) do
      :ok -> :ok
      {:error, reason} -> Logger.warning("Could not empty #{parent}: #{inspect(reason)}")
    end
  end
end
