defmodule Randogeddon.Gateway.SessionFile do
  @moduledoc """
  A session's file to hand out as it is: on its own, or the entry `entry` of a seed zip (SeedFiles.kt's `SessionFile`).
  Read in pieces (`copy_to/2`), so a large one is never whole in memory. Its directory is Archipelago's user's to write
  too: a file on its own, and a seed zip, are read only as regular files, never through a link
  (`Randogeddon.Gateway.SharedFolder`, `Randogeddon.Gateway.SeedZip`). A file on its own is read up to
  `Randogeddon.Gateway.SeedFiles.max_spoiler_file/0`.
  """

  alias Randogeddon.Gateway.SeedFiles
  alias Randogeddon.Gateway.SeedZip
  alias Randogeddon.Gateway.SharedFolder

  @enforce_keys [:file]
  defstruct [:file, :entry]

  @type t :: %__MODULE__{file: Path.t(), entry: String.t() | nil}

  @doc "The file `file`, or the entry `entry` of the zip `file`."
  @spec new(Path.t(), String.t() | nil) :: t()
  def new(file, entry \\ nil), do: %__MODULE__{file: file, entry: entry}

  @doc "Read in pieces into `acc` by `fun` (`fun.(piece, acc)`)."
  @spec reduce(t(), acc, (binary(), acc -> acc)) :: {:ok, acc} | {:error, SharedFolder.reason()} when acc: term()
  def reduce(%__MODULE__{file: file, entry: nil}, acc, fun) do
    SharedFolder.reduce(Path.dirname(file), Path.basename(file), SeedFiles.max_spoiler_file(), acc, fun)
  end

  def reduce(%__MODULE__{file: file, entry: entry}, acc, fun) do
    SeedZip.reduce_entry(Path.dirname(file), Path.basename(file), entry, acc, fun)
  end

  @doc "Handed to `fun` in pieces as it is read."
  @spec copy_to(t(), (binary() -> any())) :: :ok | {:error, SharedFolder.reason()}
  def copy_to(%__MODULE__{} = file, fun) when is_function(fun, 1) do
    copy = fn data, acc ->
      _ = fun.(data)
      acc
    end

    case reduce(file, nil, copy) do
      {:ok, _acc} -> :ok
      {:error, _reason} = error -> error
    end
  end

  @doc "All of it as text (for what has to compare all of it): what isn't UTF-8 becomes U+FFFD."
  @spec text(t()) :: {:ok, String.t()} | {:error, SharedFolder.reason()}
  def text(%__MODULE__{} = file) do
    with {:ok, data} <- reduce(file, [], fn data, acc -> [acc, data] end) do
      {:ok, data |> IO.iodata_to_binary() |> String.replace_invalid()}
    end
  end
end
