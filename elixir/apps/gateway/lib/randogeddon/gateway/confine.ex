defmodule Randogeddon.Gateway.Confine do
  @moduledoc """
  What one of Archipelago's processes may reach (`archipelago/confine.py` shuts it in before its first line of
  Archipelago's or an APWorld's code): the system and the release to read, its own folders, and only the network its
  work needs. All of them run as one user, so this is what keeps one session's files and processes from another's.

  It goes with Archipelago's own user (`Randogeddon.Gateway.ProcessUser`, the gateway's image): without one a process
  runs as it is (the tests).
  """

  require Logger

  alias Randogeddon.Gateway.SharedFolder

  @enforce_keys [:network]
  defstruct [:network, write: [], read: [], logs: []]

  @typedoc """
  `network`: `:none`; `{:serve, port}` (takes connections there, opens none); `{:connect, port}` (opens them there
  alone); `:web` (a world's web service and DNS: `worlds_network/1`); `:forks` (a zygote: whatever its forks may have,
  no connection out). `write`: what it reads and writes, its temporary files in the first. `read`: what it reads besides
  the system. `logs`: folders it writes log files in and can't read them.
  """
  @type t :: %__MODULE__{network: network(), write: [Path.t()], read: [Path.t()], logs: [Path.t()]}

  @type network ::
          :none | {:serve, :inet.port_number()} | {:connect, :inet.port_number()} | :web | :forks

  # Games whose own world asks a web service while it generates (shuffled maps of Final Fantasy Mystic Quest)
  @web_games ["Final Fantasy Mystic Quest"]
  # The most read of a YAML for its games
  @max_yaml 16 * 1024 * 1024

  @doc "A script's: its temporary folder `work`, the files in `read`, no network."
  @spec script(Path.t(), [Path.t()]) :: t()
  def script(work, read \\ []), do: %__MODULE__{network: :none, write: [work], read: read}

  @doc "With the release's `logs/` (`home`), where Archipelago writes a file at each run."
  @spec with_logs(t(), Path.t()) :: t()
  def with_logs(%__MODULE__{} = confine, home), do: %{confine | logs: [Path.join(home, "logs")]}

  @doc "What building the worlds of the players' `yamls` (their texts) needs: nothing, but for the games that ask the web."
  @spec worlds_network([String.t()]) :: :none | :web
  def worlds_network(yamls), do: if(Enum.any?(yamls, &String.contains?(&1, @web_games)), do: :web, else: :none)

  @doc "As `worlds_network/1`, by the YAMLs in the folder `players`."
  @spec network_of(Path.t()) :: :none | :web
  def network_of(players) do
    players
    |> SharedFolder.files()
    |> Map.keys()
    |> Enum.flat_map(fn name ->
      case SharedFolder.read_text(players, name, @max_yaml) do
        {:ok, text} -> [text]
        {:error, _reason} -> []
      end
    end)
    |> worlds_network()
  end

  @doc """
  A zygote's: its network alone (its forks' files are all their sessions', each shut in to its own as it starts). The
  logic's forks may ask the web, the game servers' take connections.
  """
  @spec zygote(:game_servers | :logic) :: t()
  def zygote(kind) do
    %__MODULE__{network: if(kind == :logic, do: :web, else: :forks), write: [System.tmp_dir!(), "/"]}
  end

  @doc "The variable that puts its temporary files in its own folder."
  @spec environment(t() | nil) :: %{optional(String.t()) => String.t()}
  def environment(%__MODULE__{write: [own | _]}), do: %{"TMPDIR" => Path.expand(own)}
  def environment(_none), do: %{}

  @doc "confine.py's spec."
  @spec spec(t()) :: %{String.t() => String.t() | [String.t()]}
  def spec(%__MODULE__{} = confine) do
    %{
      "network" => network(confine.network),
      "write" => Enum.map(confine.write, &Path.expand/1),
      "read" => Enum.map(confine.read, &Path.expand/1),
      "logs" => Enum.map(confine.logs, &Path.expand/1)
    }
  end

  defp network({kind, port}), do: "#{kind}:#{port}"
  defp network(kind), do: Atom.to_string(kind)

  @doc "`command` shut in (confine.py is one of Python's own packages in the image, and becomes the command)."
  @spec command(t() | nil, [String.t()]) :: [String.t()]
  def command(nil, command), do: command

  def command(%__MODULE__{} = confine, command),
    do: ["python", "-I", "-m", "confine", JSON.encode!(spec(confine)) | command]

  @doc "Says once, at the gateway's start, what this kernel holds of it."
  @spec log_kernel() :: :ok
  def log_kernel do
    {output, status} = System.cmd("python", ["-I", "-m", "confine"], stderr_to_stdout: true)

    case {status, Integer.parse(output)} do
      {0, {abi, _rest}} when abi >= 6 ->
        Logger.info("Archipelago's processes are shut in, each to its own session (Landlock ABI #{abi})")

      {0, {abi, _rest}} when abi > 0 ->
        Logger.warning(
          "Archipelago's processes are shut in, each to its own files, but this kernel (Landlock ABI #{abi}) doesn't " <>
            "keep them from #{if abi < 4, do: "other ports and "}signalling each other: Linux 6.12 does"
        )

      _none ->
        Logger.warning(
          "This kernel has no Landlock: one session's APWorlds can reach another session's files (only the network " <>
            "is closed to them)"
        )
    end
  end
end
