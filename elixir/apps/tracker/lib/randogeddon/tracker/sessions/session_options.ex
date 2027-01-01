defmodule Randogeddon.Tracker.Sessions.SessionOptions do
  @moduledoc """
  A session's options, set when it is created: its game server's (hints, points, who may release), its locks' (how many
  slots start open, the keys, the lock slot's own settings) and its generation's (the plando modules, the balancing,
  race mode). Kept with the session as JSON, every field of it written, its defaults too: the gateway reads its part of
  it.

  How hints are got is one of three: for points (`point_hints`), the players' own picks (`hint_picks`: how many each
  has open at a time, `Randogeddon.Tracker.Cheats.OwnHints`), or neither; with picks there are none for points.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.GenerateRequest

  @max_hint_picks 20
  @default_plando ~w(bosses connections texts)

  # Each field: its name here, in the JSON, what it is
  @fields [
    {:point_hints, "pointHints", :boolean},
    {:auto_hints, "autoHints", :boolean},
    {:hint_picks, "hintPicks", :integer},
    {:hint_cost, "hintCost", :integer},
    {:location_check_points, "locationCheckPoints", :integer},
    {:release_mode, "releaseMode", :string},
    {:collect_mode, "collectMode", :string},
    {:remaining_mode, "remainingMode", :string},
    {:countdown_mode, "countdownMode", :string},
    {:early_keys, "earlyKeys", :boolean},
    {:open_slots, "openSlots", :optional_integer},
    {:open_by_chance, "openByChance", :boolean},
    {:locks_progression_balancing, "locksProgressionBalancing", :integer},
    {:locks_accessibility, "locksAccessibility", :string},
    {:keys_min, "keysMin", :integer},
    {:keys_max, "keysMax", :integer},
    {:cheat_hints, "cheatHints", :boolean},
    {:plando, "plando", :plando},
    {:skip_balancing, "skipBalancing", :boolean},
    {:race, "race", :boolean}
  ]

  defstruct point_hints: true,
            auto_hints: true,
            hint_picks: 0,
            hint_cost: 10,
            location_check_points: 1,
            release_mode: "auto",
            collect_mode: "auto",
            remaining_mode: "goal",
            countdown_mode: "auto",
            early_keys: false,
            open_slots: nil,
            open_by_chance: false,
            locks_progression_balancing: 50,
            locks_accessibility: "full",
            keys_min: 1,
            keys_max: 1,
            cheat_hints: false,
            plando: @default_plando,
            skip_balancing: false,
            race: false

  @type t :: %__MODULE__{
          point_hints: boolean(),
          auto_hints: boolean(),
          hint_picks: non_neg_integer(),
          hint_cost: integer(),
          location_check_points: integer(),
          release_mode: String.t(),
          collect_mode: String.t(),
          remaining_mode: String.t(),
          countdown_mode: String.t(),
          early_keys: boolean(),
          open_slots: integer() | nil,
          open_by_chance: boolean(),
          locks_progression_balancing: integer(),
          locks_accessibility: String.t(),
          keys_min: integer(),
          keys_max: integer(),
          cheat_hints: boolean(),
          plando: [String.t()],
          skip_balancing: boolean(),
          race: boolean()
        }

  @doc "As an answer's (or the database's) object: every field, without `openSlots` where there is none."
  @spec to_object(t()) :: ApiJson.object()
  def to_object(%__MODULE__{} = options) do
    ApiJson.compact(Map.new(@fields, fn {field, key, _kind} -> {key, Map.fetch!(options, field)} end))
  end

  @doc "As `ApiJson` writes it (`to_object/1` as text): what the database keeps of a session."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = options), do: ApiJson.encode_object(to_object(options))

  @doc "As `ApiJson` reads it from an object: unknown keys ignored, what is missing its default, the types strictly."
  @spec from_object(term()) :: {:ok, t()} | {:error, String.t()}
  def from_object(object) when is_map(object) do
    read =
      Enum.reduce_while(@fields, {:ok, %__MODULE__{}}, fn {field, key, kind}, {:ok, options} ->
        case read(kind, object, key, Map.fetch!(options, field)) do
          {:ok, value} -> {:cont, {:ok, Map.replace!(options, field, value)}}
          {:error, why} -> {:halt, {:error, why}}
        end
      end)

    with {:ok, options} <- read, do: {:ok, with_hint_picks(options, options.hint_picks)}
  end

  def from_object(_other), do: {:error, "options: not an object"}

  @doc "With `count` own hints for each player at a time (kept within 0 and 20); with any, none for points."
  @spec with_hint_picks(t(), integer()) :: t()
  def with_hint_picks(%__MODULE__{} = options, count) do
    picks = count |> max(0) |> min(@max_hint_picks)
    %{options | hint_picks: picks, point_hints: options.point_hints and picks == 0}
  end

  defp read(:boolean, object, key, default), do: ApiJson.boolean(object, key, default)
  defp read(:integer, object, key, default), do: ApiJson.integer(object, key, default)
  defp read(:string, object, key, default), do: ApiJson.string(object, key, default)
  defp read(:optional_integer, object, key, _default), do: ApiJson.optional_integer(object, key)

  defp read(:plando, object, key, default) do
    with {:ok, modules} <- ApiJson.list(object, key, default, &plando_module/1), do: {:ok, Enum.uniq(modules)}
  end

  defp plando_module(value) do
    if value in GenerateRequest.plando_modules(), do: {:ok, value}, else: {:error, "not a plando module"}
  end

  @doc "The options a session was created with, from the database's JSON; the defaults without any, or for a wrong one."
  @spec kept(String.t() | nil) :: t()
  def kept(nil), do: %__MODULE__{}

  def kept(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, options} <- from_object(object) do
      options
    else
      {:error, _why} -> %__MODULE__{}
    end
  end
end
