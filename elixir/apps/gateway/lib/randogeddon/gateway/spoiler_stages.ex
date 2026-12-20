defmodule Randogeddon.Gateway.SpoilerStages do
  @moduledoc """
  The spoiler logs that are completed after their seeds (SpoilerStages.kt): a seed is generated with a spoiler without
  playthrough (level 1) so its session starts at once; the gateway then generates it again with the same seed number
  and inputs, only its spoiler (`--spoiler_only`), at level 2 (the playthrough) and 3 (the paths). Each session's
  `generation/stages.json` says how far it is (`State`); its YAMLs lie next to it.

  The session's directory is Archipelago's user's to write too: the file is read and written there through
  `Randogeddon.Gateway.SharedFolder`, without following a link, and only as a regular file. Kotlin kept each state as
  last read and read the file again only when it changed (its identity, time and size); here it is read at each look
  (a few KB of JSON): the same answers, one parse more.
  """

  require Logger

  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SharedFolder

  defmodule State do
    @moduledoc """
    How far a session's spoiler log is (SpoilerStages.kt's `State`): `seed` the seed number, `release` its Archipelago,
    `level`, `apworlds` the APWorlds of its games by their SHA-256, `stopped` why it stays at its level (`nil`: it
    goes on), `arguments` Generate.py's arguments for the seed's settings (its later levels' too). Written as `ApiJson`
    writes it, so the Kotlin gateway reads the same file.
    """

    alias Randogeddon.Core.ApiJson

    @enforce_keys [:seed, :release]
    defstruct [:seed, :release, level: 1, apworlds: %{}, stopped: nil, arguments: []]

    @type t :: %__MODULE__{
            seed: integer(),
            release: String.t(),
            level: integer(),
            apworlds: %{optional(String.t()) => String.t()},
            stopped: String.t() | nil,
            arguments: [String.t()]
          }

    @doc "As `ApiJson` writes it."
    @spec to_json(t()) :: String.t()
    def to_json(%__MODULE__{} = state) do
      ApiJson.encode_object(%{
        "seed" => state.seed,
        "release" => state.release,
        "level" => state.level,
        "apworlds" => state.apworlds,
        "stopped" => state.stopped,
        "arguments" => state.arguments
      })
    end

    @doc "As `ApiJson` reads it."
    @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
    def from_json(text) do
      with {:ok, object} <- ApiJson.decode_object(text),
           {:ok, seed} <- ApiJson.integer(object, "seed", :required, 64),
           {:ok, release} <- ApiJson.string(object, "release", :required),
           {:ok, level} <- ApiJson.integer(object, "level", 1),
           {:ok, apworlds} <- ApiJson.string_map(object, "apworlds", %{}),
           {:ok, stopped} <- ApiJson.optional_string(object, "stopped"),
           {:ok, arguments} <- ApiJson.list(object, "arguments", [], &ApiJson.string_value/1) do
        {:ok,
         %__MODULE__{
           seed: seed,
           release: release,
           level: level,
           apworlds: apworlds,
           stopped: stopped,
           arguments: arguments
         }}
      end
    end
  end

  @stages_file "stages.json"
  # In its session's folder of what the seed was generated from (SessionDirs.generation_dir/2)
  @path "generation/stages.json"
  # The most a state is read of: a few KB (the seed's number, its APWorlds' checksums, its arguments)
  @max_state 4 * 1024 * 1024
  # Generate.py for the later levels, with a playthrough that falls back instead of failing (archipelago/)
  @spoiler_run "spoiler_run.py"
  # Level 3: with the paths, the spoiler log is complete
  @complete 3

  @doc "The state's file name in the session's `generation/` folder."
  @spec file_name() :: String.t()
  def file_name, do: @stages_file

  @doc "The script for the later levels, where the release's directory has it (else Generate.py)."
  @spec spoiler_run() :: String.t()
  def spoiler_run, do: @spoiler_run

  @doc "The level of a complete spoiler log."
  @spec complete() :: 3
  def complete, do: @complete

  @doc """
  Session `id`'s state; `nil`: it has none (generated before 0.19.3: its spoiler log is complete; a race), or one that
  can't be read (said in the log).
  """
  @spec read(SessionDirs.t(), String.t()) :: State.t() | nil
  def read(dirs, id) do
    dir = SessionDirs.dir(dirs, id)

    # None, or not a regular file (a link put there): not read
    case SharedFolder.file(dir, @path) do
      %{type: :regular} -> read_state(dir, id)
      _none -> nil
    end
  end

  defp read_state(dir, id) do
    with {:ok, text} <- SharedFolder.read_text(dir, @path, @max_state),
         {:ok, state} <- State.from_json(text) do
      state
    else
      {:error, why} ->
        Logger.warning("#{id}'s #{@stages_file}: #{inspect(why)}")
        nil
    end
  end

  @doc "Session `id`'s state written anew (its `generation/` folder made where it isn't)."
  @spec save(SessionDirs.t(), String.t(), State.t()) :: :ok | {:error, SharedFolder.reason()}
  def save(dirs, id, %State{} = state) do
    dir = SessionDirs.dir(dirs, id)

    with :ok <- SharedFolder.folder(dir, "generation") do
      SharedFolder.write(dir, @path, State.to_json(state))
    end
  end

  @doc """
  The next spoiler log to complete (`running`: not those): one without its playthrough first, then one without its
  paths, by session ID within a level. The kept states are looked at first, a seed only for the ones that are to be
  completed.
  """
  @spec next(SessionDirs.t(), [String.t()]) :: {String.t(), State.t()} | nil
  def next(dirs, running \\ []) do
    dirs
    |> SessionDirs.ids()
    |> Enum.reject(&(&1 in running))
    |> Enum.flat_map(fn id ->
      case read(dirs, id) do
        %State{level: level, stopped: nil} = state when level < @complete -> [{id, state}]
        _ -> []
      end
    end)
    |> Enum.sort_by(fn {id, state} -> {state.level, id} end)
    |> Enum.find(fn {id, _state} -> SessionDirs.seed(dirs, id) != nil end)
  end

  # A line starting a part of a spoiler log (`Locations:`, `Playthrough:`, `Paths:`): no indent, a colon at its end
  defp part, do: ~r/\A\S.*:\s*\z/

  @doc """
  Where the spoiler log puts every item (its `Locations:` part, sorted): the same for every level of the same seed, so
  a later level's log belongs to the seed when they are equal.
  """
  @spec placements_of(String.t()) :: [String.t()]
  def placements_of(spoiler) do
    lines = spoiler |> String.split(["\r\n", "\n", "\r"]) |> Enum.map(&String.trim_trailing(&1, "\r"))

    case Enum.find_index(lines, &(String.trim(&1) == "Locations:")) do
      nil ->
        []

      start ->
        lines
        |> Enum.drop(start + 1)
        |> Enum.take_while(&(not Regex.match?(part(), &1)))
        |> Enum.reject(&(String.trim(&1) == ""))
        |> Enum.sort()
    end
  end
end
