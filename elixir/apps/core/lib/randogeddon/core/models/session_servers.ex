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

  @doc """
  The listing as `ApiJson` reads it (the tracker's `GameServerClient.sessions`): each server as `server()`, its state
  as `state()`; `sessions` missing is none.
  """
  @spec from_json(String.t()) :: {:ok, [server()]} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text), do: ApiJson.list(object, "sessions", [], &server_from/1)
  end

  @doc "A game server's state alone, as `ApiJson` reads it (`GET /internal/sessions/{id}/server`, a start's answer)."
  @spec state_from_json(String.t()) :: {:ok, state()} | {:error, String.t()}
  def state_from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text), do: state_from(object)
  end

  defp server_from(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, id} <- ApiJson.string(object, "id", :required),
         {:ok, state} <- object |> Map.get("state") |> state_from(),
         {:ok, port} <- ApiJson.optional_integer(object, "port"),
         {:ok, spoiler} <- optional(object, "spoiler", &SpoilerProgress.from_object/1),
         {:ok, logic} <- optional(object, "logic", &LogicProgress.from_object/1),
         {:ok, room_password} <- ApiJson.optional_string(object, "roomPassword") do
      {:ok, %{id: id, state: state, port: port, spoiler: spoiler, logic: logic, room_password: room_password}}
    end
  end

  defp state_from(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, name} <- ApiJson.string(object, "status", :required),
         {:ok, status} <- status_of(name),
         {:ok, seed} <- ApiJson.optional_string(object, "seed"),
         {:ok, since} <- ApiJson.optional_integer(object, "since", 64),
         {:ok, code} <- ApiJson.optional_integer(object, "lastExitCode"),
         {:ok, restarts} <- ApiJson.integer(object, "restarts", 0) do
      {:ok, %{status: status, seed: seed, since: since, last_exit_code: code, restarts: restarts}}
    end
  end

  defp status_of(name) do
    case Enum.find(@statuses, &(Atom.to_string(&1) == name)) do
      nil -> {:error, "status: not a game server's status"}
      status -> {:ok, status}
    end
  end

  defp optional(object, key, read) do
    case Map.get(object, key) do
      nil -> {:ok, nil}
      value -> read.(value)
    end
  end
end
