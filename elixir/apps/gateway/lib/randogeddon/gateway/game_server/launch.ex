defmodule Randogeddon.Gateway.GameServer.Launch do
  @moduledoc """
  One start of MultiServer (`serve/4` makes it): serve.py's arguments (`argv`, those after the script), the extra
  environment variables (`env`: the hint switches), the directory to run in (`cwd`: the release's; `nil`: the zygote's,
  or the gateway's own for a command), `first_lines`: console lines it gets right after the start, not shown in the log
  (what must not stand on the command line, which every process of the container can read), and `room_password`: this
  start's (the first of `first_lines`, which serve.py reads as it), what the relay, the gateway's listener and the
  tracker give in their `Connect`; `nil`: none. `release`: the Archipelago release it runs on (the gateway's
  `Randogeddon.Gateway.Launcher` sets it), which picks the zygote that forks it (`GameServer`'s spawner `{:zygote,
  zygote_of}`); `nil`: not said. `confine`: what it may reach (the seed's folder, its port).
  """

  defstruct argv: [], env: %{}, cwd: nil, first_lines: [], room_password: nil, release: nil, confine: nil

  alias Randogeddon.Gateway.Confine

  @type t :: %__MODULE__{
          argv: [String.t()],
          env: %{optional(String.t()) => String.t()},
          cwd: Path.t() | nil,
          first_lines: [String.t()],
          room_password: String.t() | nil,
          release: String.t() | nil,
          confine: Confine.t() | nil
        }

  @typedoc "A session's options for its game server (the part MultiServer is started with)."
  @type options :: %{
          optional(:point_hints) => boolean(),
          optional(:auto_hints) => boolean(),
          optional(:hint_cost) => non_neg_integer(),
          optional(:location_check_points) => non_neg_integer(),
          optional(:release_mode) => String.t(),
          optional(:collect_mode) => String.t(),
          optional(:remaining_mode) => String.t(),
          optional(:countdown_mode) => String.t()
        }

  # SessionOptions' defaults
  @defaults %{
    point_hints: true,
    auto_hints: true,
    hint_cost: 10,
    location_check_points: 1,
    release_mode: "auto",
    collect_mode: "auto",
    remaining_mode: "goal",
    countdown_mode: "auto"
  }

  @doc """
  serve.py (MultiServer plus the hint switches, `AP_POINT_HINTS` and `AP_AUTO_HINTS` in its environment) on `seed`
  and `port`, in the release's directory `home`, with the session's `options` (`SessionOptions`' defaults for what
  isn't given). Each start gets a room password of its own (`room_password/0`), as the first line of its console:
  only the gateway and the tracker know it, so a client that reaches MultiServer's port past the gateway gets nowhere.
  No server password: `!admin` is off, the admin panel's console is the only one. Archipelago's item cheat
  (`!getitem`) is off on every game server: the panel's cheats are the Session-Managers' and the support's.
  """
  @spec serve(Path.t(), pos_integer(), Path.t(), options()) :: t()
  def serve(seed, port, home, options \\ %{}) do
    o = Map.merge(@defaults, options)

    argv =
      [Path.expand(seed), "--host", "0.0.0.0", "--port", Integer.to_string(port)] ++
        ["--hint_cost", Integer.to_string(o.hint_cost)] ++
        ["--location_check_points", Integer.to_string(o.location_check_points)] ++
        ["--release_mode", o.release_mode, "--collect_mode", o.collect_mode] ++
        ["--remaining_mode", o.remaining_mode, "--countdown_mode", o.countdown_mode] ++
        ["--auto_shutdown", "0", "--logtime", "--disable_item_cheat"]

    env = %{"AP_POINT_HINTS" => to_string(o.point_hints), "AP_AUTO_HINTS" => to_string(o.auto_hints)}
    password = room_password()
    confine = Confine.with_logs(%Confine{network: {:serve, port}, write: [Path.dirname(seed)]}, home)
    launch = %__MODULE__{argv: argv, env: env, cwd: home, confine: confine}
    %{launch | first_lines: [password], room_password: password}
  end

  @doc "A new room password: 16 random bytes from a cryptographically secure source, as 32 hexadecimal digits."
  @spec room_password() :: String.t()
  def room_password, do: 16 |> :crypto.strong_rand_bytes() |> Base.encode16(case: :lower)
end
