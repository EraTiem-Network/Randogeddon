defmodule Randogeddon.Gateway.SeedFiles do
  @moduledoc """
  A session's files by their names: its seed, MultiServer's saves and the copies serve.py keeps, the files of the seed a
  slot's player may download, and the seed's name in room.json. What is in a session's directory is read through
  `Randogeddon.Gateway.SharedFolder` (Archipelago's user writes there too): only regular files, never through a link.
  """

  require Logger

  alias Randogeddon.Core.Parsing
  alias Randogeddon.Gateway.SharedFolder

  # How many of a session's copies of a save serve.py couldn't read are kept: the newest
  @broken_saves_kept 3
  # Readable text could show the way through the seed (a spoiler, a log): never handed out
  @text ~w(txt log html htm md csv)
  # The most a spoiler log is read of (a level-3 run's output, spoiler.txt): one with the paths of a multiworld of 250
  # slots is some dozens of MB
  @max_spoiler_file 512 * 1024 * 1024
  # The most an answer file of Archipelago's scripts is read of (room.json)
  @max_answer_file 64 * 1024 * 1024

  @doc "How many copies of a save serve.py couldn't read are kept."
  @spec broken_saves_kept() :: pos_integer()
  def broken_saves_kept, do: @broken_saves_kept

  @doc "The most a spoiler log is read of (bytes)."
  @spec max_spoiler_file() :: pos_integer()
  def max_spoiler_file, do: @max_spoiler_file

  @doc "The most room.json and the scripts' other answers are read of (bytes)."
  @spec max_answer_file() :: pos_integer()
  def max_answer_file, do: @max_answer_file

  @doc "The seed's name, from its file name (`AP_<seed>.zip` or `AP_<seed>.archipelago`)."
  @spec seed_name_of(Path.t()) :: String.t()
  def seed_name_of(file) do
    file
    |> Path.basename()
    |> remove_prefix("AP_")
    |> remove_suffix(".zip")
    |> remove_suffix(".archipelago")
  end

  defp remove_prefix(text, prefix) do
    if String.starts_with?(text, prefix) do
      binary_part(text, byte_size(prefix), byte_size(text) - byte_size(prefix))
    else
      text
    end
  end

  defp remove_suffix(text, suffix) do
    if String.ends_with?(text, suffix), do: binary_part(text, 0, byte_size(text) - byte_size(suffix)), else: text
  end

  @doc "Whether `file` is a seed by its name: `*.archipelago`, or `AP_*.zip`."
  @spec seed?(Path.t()) :: boolean()
  def seed?(file) do
    name = Path.basename(file)
    String.ends_with?(name, ".archipelago") or (String.starts_with?(name, "AP_") and String.ends_with?(name, ".zip"))
  end

  @doc """
  The newest seed file in `dir` (should there be more), or `nil`. Only a regular file: a link there (Archipelago's
  user writes into a session's directory) is none.
  """
  @spec newest_seed(Path.t()) :: Path.t() | nil
  def newest_seed(dir) do
    if File.dir?(dir) do
      newest =
        dir
        |> SharedFolder.files()
        |> Enum.filter(fn {name, _attributes} -> seed?(name) end)
        |> Enum.max_by(fn {_name, attributes} -> div(attributes.mtime, 1_000_000) end, &>=/2, fn -> nil end)

      if newest, do: Path.join(dir, elem(newest, 0))
    end
  end

  @doc """
  Whether `name` is a file of MultiServer's save: the save (`<seed>.apsave`), the copy of its last readable one
  serve.py makes at each start (`.apsave.bak`), a save it couldn't read (`.apsave.broken-<time>`, a few), and a save
  cut off while it was written (`.apsave.tmp`, left by a kill), and one older than the database's, set aside
  (`.apsave.older`, `Randogeddon.Gateway.KeptFiles`). They go with their session.
  """
  @spec save_file?(String.t()) :: boolean()
  def save_file?(name) do
    String.ends_with?(name, [".apsave", ".apsave.bak", ".apsave.tmp", ".apsave.older"]) or broken_save?(name)
  end

  @doc "The name of MultiServer's save of `seed` (a path or a name)."
  @spec save_of(String.t()) :: String.t()
  def save_of(seed), do: Path.rootname(Path.basename(seed)) <> ".apsave"

  # A copy serve.py keeps of a save it couldn't read: the game server doesn't start over it
  defp broken_save?(name), do: String.match?(name, ~r/\A.+\.apsave\.broken-[^\/\\]+\z/)

  @doc "The copies of saves serve.py couldn't read in a session's directory `dir`, by name (only regular files)."
  @spec broken_saves(Path.t()) :: MapSet.t(String.t())
  def broken_saves(dir) do
    dir |> SharedFolder.files() |> Map.keys() |> Enum.filter(&broken_save?/1) |> MapSet.new()
  end

  @doc "Of the copies of saves serve.py can't read in `dir`, all but the newest `keep` deleted (not through a link)."
  @spec prune_broken_saves(Path.t(), non_neg_integer()) :: :ok
  def prune_broken_saves(dir, keep \\ @broken_saves_kept) do
    dir
    |> SharedFolder.files()
    |> Enum.filter(fn {name, _attributes} -> broken_save?(name) end)
    |> Enum.sort_by(fn {name, attributes} -> {attributes.mtime, name} end, :desc)
    |> Enum.drop(keep)
    |> Enum.each(fn {name, _attributes} -> delete(dir, name) end)
  end

  defp delete(dir, name) do
    case SharedFolder.delete(dir, name) do
      :ok -> :ok
      {:error, reason} -> Logger.warning("Could not delete #{name}: #{inspect(reason)}")
    end
  end

  @doc """
  The slot number `name` belongs to, if players may download it: a flat file name (no directory, no `..`) of a slot's
  output in the seed (`AP_<seed>_P<n>_<name>.<ext>`, or with `-`: Factorio's `AP-<seed>-P<n>-<name>_<version>.zip`),
  not the multidata, nothing named spoiler and no readable text.
  """
  @spec slot_of(String.t()) :: pos_integer() | nil
  def slot_of(name) do
    lower = String.downcase(name)
    extension = lower |> String.split(".") |> List.last()

    cond do
      String.contains?(name, ["/", "\\", ".."]) -> nil
      String.contains?(lower, "spoiler") or String.ends_with?(lower, ".archipelago") or extension in @text -> nil
      true -> slot_number(name)
    end
  end

  defp slot_number(name) do
    with [_name, digits] <- Regex.run(~r/\AAP[_-][A-Za-z0-9]+[_-]P(\d+)[_-].+\.[A-Za-z0-9]+\z/, name),
         number when is_integer(number) and number > 0 <- Parsing.int_or_nil(digits) do
      number
    else
      _ -> nil
    end
  end

  @doc """
  The seed's name in room.json (not its file name): what the tracker and the database know it by; `nil` where there is
  no such file (a regular one), it isn't JSON, or it names none. A number there is its text.
  """
  @spec read_seed_name(Path.t()) :: String.t() | nil
  def read_seed_name(room_json) do
    path = Path.expand(room_json)
    {dir, name} = {Path.dirname(path), Path.basename(path)}

    with %{type: :regular} <- SharedFolder.file(dir, name),
         {:ok, text} <- SharedFolder.read_text(dir, name, @max_answer_file),
         {:ok, %{"seed_name" => seed}} <- JSON.decode(text) do
      primitive_text(seed)
    else
      _ -> nil
    end
  end

  defp primitive_text(value) when is_binary(value), do: value
  defp primitive_text(value) when is_number(value) or is_boolean(value), do: to_string(value)
  defp primitive_text(_value), do: nil
end
