defmodule Randogeddon.Gateway.PackFolder do
  @moduledoc """
  The tracker packs' folders under `dir` (`trackerpacks/<id>/`) and the `pack.json` in each
  (`Randogeddon.Core.Models.PreparedPack`).
  """

  alias Randogeddon.Core.Models.PreparedPack
  alias Randogeddon.Gateway.SharedFolder

  # The largest `pack.json` read (the places of a big pack's maps with their checks: some MB)
  @max_prepared 64 * 1024 * 1024

  @doc "The largest `pack.json` read."
  @spec max_json() :: pos_integer()
  def max_json, do: @max_prepared

  @doc "A pack's folder name: what `Randogeddon.Gateway.TrackerPacks.pack_id/1` makes, nothing a path could do more with."
  @spec id?(String.t()) :: boolean()
  def id?(id), do: Regex.match?(~r/\A[A-Za-z0-9][A-Za-z0-9._-]{0,119}\z/, id)

  @doc "The packs' folders (no links), by name."
  @spec ids(Path.t()) :: [String.t()]
  def ids(dir) do
    entries =
      case SharedFolder.list(dir, "") do
        {:ok, entries} -> entries
        {:error, _reason} -> %{}
      end

    entries
    |> Enum.filter(fn {id, attributes} -> attributes.type == :directory and id?(id) end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.sort()
  end

  @doc "Every prepared pack, by name (and ID); a folder without a `pack.json` that reads is left out."
  @spec all(Path.t()) :: [PreparedPack.t()]
  def all(dir) do
    dir
    |> ids()
    |> Enum.map(&read(dir, &1))
    |> Enum.reject(&is_nil/1)
    |> Enum.sort_by(&{String.downcase(&1.name), &1.id})
  end

  @doc "Pack `id`'s `pack.json`; `nil`: there is none (or it doesn't read)."
  @spec read(Path.t(), String.t()) :: PreparedPack.t() | nil
  def read(dir, id) do
    with {:ok, text} <- SharedFolder.read_text(dir, "#{id}/pack.json", @max_prepared),
         {:ok, pack} <- PreparedPack.from_json(text) do
      pack
    else
      _ -> nil
    end
  end

  @doc "`pack` as its `pack.json`; raises where it can't be written."
  @spec write(Path.t(), PreparedPack.t()) :: :ok
  def write(dir, pack) do
    case SharedFolder.write(dir, "#{pack.id}/pack.json", PreparedPack.to_json(pack)) do
      :ok -> :ok
      {:error, reason} -> raise "#{pack.id}/pack.json: #{inspect(reason)}"
    end
  end

  @doc "`pack` without what is made from its zip, to be prepared (its `reader` 0): what of it is kept in the database."
  @spec setting(PreparedPack.t()) :: PreparedPack.t()
  def setting(pack) do
    names = [:id, :name, :game_name, :uid, :version, :game, :variant, :in_use, :size, :uploaded_at]
    struct!(PreparedPack, Map.take(pack, names))
  end
end
