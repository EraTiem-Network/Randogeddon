defmodule Randogeddon.Core.Models.SessionServers do
  @moduledoc """
  Every session's game server for the tracker (shared's GameServer.kt `SessionServers`, `SessionServer` and
  `GameServerState`; `GET /internal/sessions`): each with its state, its port and its room password while it is
  started, its spoiler log while it is completed in the background, and its logic. A game server's state alone is
  `state_to_json/1` (`GET /internal/sessions/{id}/server`, and the answer to a start, stop or restart).

  The state is written from any map with its fields (the gateway's `GameServerState` struct): `status` as the enum's
  `@SerialName` (`"no_seed"`, `"starting"`, ...), `seed`, `since`, `lastExitCode` (each left out where `nil`) and
  `restarts`.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.LogicProgress
  alias Randogeddon.Core.Models.SpoilerProgress

  @statuses [:no_seed, :starting, :running, :stopped, :crashed, :failed, :idle]

  @typedoc "A game server's state, as the gateway keeps it (`GameServerState`)."
  @type state :: %{
          required(:status) => atom(),
          required(:seed) => String.t() | nil,
          required(:since) => integer() | nil,
          required(:last_exit_code) => integer() | nil,
          required(:restarts) => non_neg_integer(),
          optional(atom()) => term()
        }

  @typedoc "A session's game server in the listing (`SessionServer`)."
  @type server :: %{
          id: String.t(),
          state: state(),
          port: integer() | nil,
          spoiler: SpoilerProgress.t() | nil,
          logic: LogicProgress.t() | nil,
          room_password: String.t() | nil
        }

  @doc "The listing as `ApiJson` writes it: `{\"sessions\": [...]}`."
  @spec to_json([server()]) :: String.t()
  def to_json(servers) when is_list(servers) do
    ApiJson.encode_object(%{"sessions" => Enum.map(servers, &server_fields/1)})
  end

  @doc "A game server's state as `ApiJson` writes it."
  @spec state_to_json(state()) :: String.t()
  def state_to_json(state), do: state |> state_fields() |> ApiJson.encode_object()

  @doc "A game server's state's fields, for an object that holds it."
  @spec state_fields(state()) :: ApiJson.object()
  def state_fields(%{status: status} = state) when status in @statuses do
    ApiJson.compact(%{
      "status" => Atom.to_string(status),
      "seed" => state.seed,
      "since" => state.since,
      "lastExitCode" => state.last_exit_code,
      "restarts" => state.restarts
    })
  end

  defp server_fields(server) do
    ApiJson.compact(%{
      "id" => server.id,
      "state" => state_fields(server.state),
      "port" => server.port,
      "spoiler" => server.spoiler && SpoilerProgress.fields(server.spoiler),
      "logic" => server.logic && LogicProgress.fields(server.logic),
      "roomPassword" => server.room_password
    })
  end
end
