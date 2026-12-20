defmodule Randogeddon.Core.Models.MinecraftServers do
  @moduledoc """
  The answer of `GET /internal/sessions/{id}/minecraft` (shared's Minecraft.kt `MinecraftServers`): a session's hosted
  Minecraft Dig slots and their servers (none: it has no such slot); `hosting`: the servers can run here (the minecraft
  service is there and the operator accepted Mojang's EULA). Each server (`MinecraftServerView`): its `slot`, its
  `status` (`MinecraftStatus`, by its serial name: `:asleep` is `"asleep"`, ...) `since` (epoch ms), the Minecraft
  `players` on it now, `problem` (why it can't run), `direct` (Randogeddon runs its server, reached through the
  bridge's tunnel). Its sample: contract/gateway/minecraft_servers.json.
  """

  alias Randogeddon.Core.ApiJson

  @statuses %{asleep: "asleep", starting: "starting", running: "running", crashed: "crashed"}

  defstruct servers: [], hosting: false

  @typedoc "`MinecraftStatus`."
  @type status :: :asleep | :starting | :running | :crashed

  @typedoc "One server (`MinecraftServerView`)."
  @type view :: %{
          slot: String.t(),
          status: status(),
          since: integer() | nil,
          players: [String.t()],
          problem: String.t() | nil,
          direct: boolean()
        }

  @type t :: %__MODULE__{servers: [view()], hosting: boolean()}

  @doc "A server's view with shared's defaults (no time, no players, no problem, not direct) for what isn't given."
  @spec view(String.t(), status(), map() | keyword()) :: view()
  def view(slot, status, fields \\ []) do
    defaults = %{since: nil, players: [], problem: nil, direct: false}
    defaults |> Map.merge(Map.new(fields)) |> Map.merge(%{slot: slot, status: status})
  end

  @doc "As `ApiJson` writes it: `nil` left out, the defaults written."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = servers) do
    ApiJson.encode_object(%{"servers" => Enum.map(servers.servers, &view_fields/1), "hosting" => servers.hosting})
  end

  defp view_fields(view) do
    ApiJson.compact(%{
      "slot" => view.slot,
      "status" => Map.fetch!(@statuses, view.status),
      "since" => view.since,
      "players" => view.players,
      "problem" => view.problem,
      "direct" => view.direct
    })
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, servers} <- ApiJson.list(object, "servers", [], &view_of/1),
         {:ok, hosting} <- ApiJson.boolean(object, "hosting", false) do
      {:ok, %__MODULE__{servers: servers, hosting: hosting}}
    end
  end

  defp view_of(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, slot} <- ApiJson.string(object, "slot", :required),
         {:ok, name} <- ApiJson.string(object, "status", :required),
         {:ok, status} <- status_of(name),
         {:ok, since} <- ApiJson.optional_integer(object, "since", 64),
         {:ok, players} <- ApiJson.list(object, "players", [], &ApiJson.string_value/1),
         {:ok, problem} <- ApiJson.optional_string(object, "problem"),
         {:ok, direct} <- ApiJson.boolean(object, "direct", false) do
      {:ok, view(slot, status, since: since, players: players, problem: problem, direct: direct)}
    end
  end

  defp status_of(name) do
    case Enum.find(@statuses, fn {_status, serial} -> serial == name end) do
      {status, _serial} -> {:ok, status}
      nil -> {:error, "status: not a Minecraft server's status"}
    end
  end
end
