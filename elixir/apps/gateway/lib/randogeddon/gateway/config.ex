defmodule Randogeddon.Gateway.Config do
  @moduledoc """
  The gateway's settings: every value of the Kotlin gateway's application.yaml, from the same environment variables
  with the same defaults (gateway/src/main/resources/application.yaml, read by `GatewayConfig.from` in Application.kt),
  checked as it checks them. A variable that is set counts, also when empty; else application.yaml's default.

  The secrets (`INTERNAL_TOKEN`, `DB_PASSWORD`, `MINECRAFT_TOKEN`) are never in `inspect`, so never in a log line or a
  crash report.
  """

  alias Randogeddon.Core.AddressRange
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.Parsing

  @own_user "Archipelago's processes run as the gateway's own user (no AP_RUN_AS): they could read its secrets"

  # application.yaml's defaults, by environment variable
  @defaults %{
    "PORT" => "38281",
    "BASE_DOMAIN" => "",
    "TRUSTED_PROXIES" => "",
    "INTERNAL_PORT" => "8001",
    "INTERNAL_TOKEN" => "",
    "AP_ROOT" => "/opt/archipelago",
    "PYTHON" => "python",
    "DATA_DIR" => "/data",
    "CUSTOM_WORLDS" => "/custom_worlds",
    "AP_RUN_AS" => "",
    "GENERATION_MINUTES" => "60",
    "GENERATIONS_AT_ONCE" => "0",
    "MINECRAFT_API" => "",
    "MINECRAFT_TOKEN" => "",
    "MINECRAFT_EULA" => "false",
    "POPTRACKER" => "",
    "POPTRACKERS_AT_ONCE" => "8",
    "POPTRACKER_IDLE_MINUTES" => "10",
    "POPTRACKER_FPS" => "4",
    "POPTRACKER_PORT" => "0",
    "DB_URL" => "jdbc:postgresql://localhost:5432/randogeddon",
    "DB_USER" => "randogeddon_gateway",
    "DB_PASSWORD" => ""
  }

  defmodule PopTracker do
    @moduledoc "The packs' own logic from PopTracker (PopTrackers.kt's `PopTrackerConfig`); its program empty: none."

    defstruct binary: "", at_once: 8, idle_millis: 600_000, fps: 4, port: 0

    @type t :: %__MODULE__{
            binary: String.t(),
            at_once: pos_integer(),
            idle_millis: pos_integer(),
            fps: 1..30,
            port: 0..65_535
          }
  end

  defmodule GameServer do
    @moduledoc """
    Where Archipelago is and how its processes run (Application.kt's `GameServerSettings`). `run_as` as `AP_RUN_AS` is
    set (`process_user/1` is the name it gives).
    """

    @derive {Inspect, except: [:minecraft_token]}
    @enforce_keys [:ap_root, :python, :data_dir, :custom_worlds, :run_as, :generation_minutes, :generations_at_once]
    defstruct [
      :ap_root,
      :python,
      :data_dir,
      :custom_worlds,
      :run_as,
      :generation_minutes,
      :generations_at_once,
      minecraft_api: "",
      minecraft_token: "",
      minecraft_eula: false,
      pop_tracker: %PopTracker{}
    ]

    @type t :: %__MODULE__{
            ap_root: Path.t(),
            python: String.t(),
            data_dir: Path.t(),
            custom_worlds: Path.t(),
            run_as: String.t(),
            generation_minutes: integer(),
            generations_at_once: pos_integer(),
            minecraft_api: String.t(),
            minecraft_token: String.t(),
            minecraft_eula: boolean(),
            pop_tracker: PopTracker.t()
          }
  end

  @derive {Inspect, except: [:internal_token]}
  @enforce_keys [:port, :base_domain, :database, :internal_port, :internal_token, :game_server]
  defstruct [
    :port,
    :base_domain,
    :database,
    :internal_port,
    :internal_token,
    :game_server,
    trusted_proxies: [],
    notes: []
  ]

  @typedoc "What the start logs about the settings: its level and its words."
  @type note :: {:info | :warning, String.t()}

  @type t :: %__MODULE__{
          port: integer(),
          base_domain: String.t(),
          database: DatabaseConfig.t(),
          internal_port: integer(),
          internal_token: String.t(),
          game_server: GameServer.t(),
          trusted_proxies: [AddressRange.t()],
          notes: [note()]
        }

  @doc "Every environment variable read, with application.yaml's default (for the test that none is forgotten)."
  @spec defaults() :: %{optional(String.t()) => String.t()}
  def defaults, do: @defaults

  @doc """
  The settings from `env` (the process's environment), as `GatewayConfig.from` reads application.yaml, with `cores`
  for how many generations run at once. Why the start stops else: a number that isn't one where Kotlin's `toInt()`
  stops, a trusted proxy that is no address, a `DB_URL` that can't be used.
  """
  @spec from_env(%{optional(String.t()) => String.t()}, pos_integer()) :: {:ok, t()} | {:error, String.t()}
  def from_env(env \\ System.get_env(), cores \\ System.schedulers_online()) do
    value = fn name -> Map.get(env, name, Map.fetch!(@defaults, name)) end
    internal_token = value.("INTERNAL_TOKEN")
    database = %DatabaseConfig{url: value.("DB_URL"), user: value.("DB_USER"), password: value.("DB_PASSWORD")}

    with {:ok, port} <- Parsing.strict_int(value.("PORT"), "PORT"),
         {:ok, internal_port} <- Parsing.strict_int(value.("INTERNAL_PORT"), "INTERNAL_PORT"),
         {:ok, generation_minutes} <- Parsing.strict_int(value.("GENERATION_MINUTES"), "GENERATION_MINUTES"),
         {:ok, trusted_proxies} <- AddressRange.trusted_proxies(value.("TRUSTED_PROXIES")),
         {:ok, _connect} <- DatabaseConfig.connect(database) do
      {minecraft_token, notes} = minecraft_token(value.("MINECRAFT_TOKEN"), internal_token)

      {:ok,
       %__MODULE__{
         port: port,
         base_domain: value.("BASE_DOMAIN") |> String.trim() |> String.trim("."),
         database: database,
         internal_port: internal_port,
         internal_token: internal_token,
         game_server: %GameServer{
           ap_root: value.("AP_ROOT"),
           python: value.("PYTHON"),
           data_dir: value.("DATA_DIR"),
           custom_worlds: value.("CUSTOM_WORLDS"),
           run_as: value.("AP_RUN_AS"),
           generation_minutes: generation_minutes,
           generations_at_once: generations_at_once(Parsing.int_or_nil(value.("GENERATIONS_AT_ONCE")) || 0, cores),
           minecraft_api: value.("MINECRAFT_API") |> String.trim() |> String.trim_trailing("/"),
           minecraft_token: minecraft_token,
           minecraft_eula: value.("MINECRAFT_EULA") |> String.trim() |> String.downcase() == "true",
           pop_tracker: pop_tracker(value)
         },
         trusted_proxies: trusted_proxies,
         notes: notes
       }}
    end
  end

  @doc """
  How many Generate.py run at once: as configured (at most 32), else one less than the cores, at least one
  (Archipelago.kt's `generationsAtOnce`).
  """
  @spec generations_at_once(integer(), pos_integer()) :: pos_integer()
  def generations_at_once(configured, _cores) when configured > 0, do: min(configured, 32)
  def generations_at_once(_configured, cores), do: max(cores - 1, 1)

  @doc "The user Archipelago's processes run as; `nil`: the gateway's own (ProcessUser.kt's `from`)."
  @spec process_user(GameServer.t()) :: String.t() | nil
  def process_user(%GameServer{run_as: run_as}) do
    case String.trim(run_as) do
      "" -> nil
      user -> user
    end
  end

  @doc "What the start logs about the settings, as Application.kt's `main` does, in its order."
  @spec start_notes(t(), %{optional(String.t()) => String.t()}) :: [note()]
  def start_notes(%__MODULE__{} = config, env \\ System.get_env()) do
    {:ok, connect} = DatabaseConfig.connect(config.database)

    Enum.concat([
      config.notes,
      admin_password_notes(env),
      process_user_notes(config.game_server),
      internal_token_notes(config.internal_token),
      database_url_notes(connect)
    ])
  end

  # `!admin` is gone (0.23.2.1): remote commands go through the admin panel's console alone (Application.kt)
  defp admin_password_notes(env) do
    if String.trim(Map.get(env, "AP_ADMIN_PASSWORD", "")) == "" do
      []
    else
      [{:warning, "AP_ADMIN_PASSWORD is ignored: `!admin` is gone, a game server's console is the admin panel's"}]
    end
  end

  # Archipelago's Python (APWorld code, third-party) as a user of its own, in the image (Application.kt)
  defp process_user_notes(game_server) do
    case process_user(game_server) do
      nil -> [{:warning, @own_user}]
      user -> [{:info, "Archipelago's processes run as #{user}, not as the gateway"}]
    end
  end

  defp internal_token_notes(token) do
    if String.trim(token) == "" do
      [{:warning, "No INTERNAL_TOKEN: the admin panel can't control the game servers"}]
    else
      []
    end
  end

  defp database_url_notes(connect) do
    ignored =
      if connect.ignored == [] do
        []
      else
        [{:warning, "DB_URL: left out (not taken here): #{Enum.join(connect.ignored, ", ")}"}]
      end

    if connect.ssl_mode == "prefer" do
      ignored ++ [{:warning, "DB_URL: sslmode=prefer connects without TLS here (no fall back); require: with TLS"}]
    else
      ignored
    end
  end

  # Never the internal token: that one controls the gateway, this one only the minecraft service (Application.kt). The
  # Kotlin gateway drops it without a word; here the start says so
  defp minecraft_token(token, internal_token) do
    token = String.trim(token)

    if token != "" and token == internal_token do
      {"", [{:warning, "MINECRAFT_TOKEN is ignored: it is INTERNAL_TOKEN (give the minecraft service its own)"}]}
    else
      {token, []}
    end
  end

  # Each kept to its range: at least one, at least a minute, 1 to 30 frames, a port (Application.kt)
  defp pop_tracker(value) do
    %PopTracker{
      binary: String.trim(value.("POPTRACKER")),
      at_once: optional(Parsing.int_or_nil(value.("POPTRACKERS_AT_ONCE")), 8, &max(&1, 1)),
      idle_millis: optional(Parsing.long_or_nil(value.("POPTRACKER_IDLE_MINUTES")), 10, &max(&1, 1)) * 60_000,
      fps: optional(Parsing.int_or_nil(value.("POPTRACKER_FPS")), 4, &(&1 |> max(1) |> min(30))),
      port: optional(Parsing.int_or_nil(value.("POPTRACKER_PORT")), 0, &(&1 |> max(0) |> min(65_535)))
    }
  end

  defp optional(nil, default, _coerce), do: default
  defp optional(number, _default, coerce), do: coerce.(number)
end
