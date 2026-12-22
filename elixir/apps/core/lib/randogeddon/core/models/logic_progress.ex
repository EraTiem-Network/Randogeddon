defmodule Randogeddon.Core.Models.LogicProgress do
  @moduledoc """
  A session's logic (shared's GameServer.kt `LogicProgress` and `LogicStatus`, in the session listing): its `status`
  (`:starting` while it is built, `:running` while it answers, `:stopped` when it doesn't run: it starts with the game
  server, `:failed` after a failed build or its end: it stays so until it is built again), `since` when it got there
  (epoch milliseconds) and the `problem` of a failed one. Written as the enum's `@SerialName`s (`"starting"`, ...).
  Its sample: contract/gateway/logic_progress.json.
  """

  alias Randogeddon.Core.ApiJson

  @statuses %{starting: "starting", running: "running", stopped: "stopped", failed: "failed"}

  @enforce_keys [:status]
  defstruct [:status, since: nil, problem: nil]

  @typedoc "A logic's status (`LogicStatus`)."
  @type status :: :starting | :running | :stopped | :failed

  @type t :: %__MODULE__{status: status(), since: integer() | nil, problem: String.t() | nil}

  @doc "As `ApiJson` writes it: `nil` left out."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = progress), do: progress |> fields() |> ApiJson.encode_object()

  @doc "Its fields as an object, for the session listing that holds it."
  @spec fields(t()) :: ApiJson.object()
  def fields(%__MODULE__{} = progress) do
    ApiJson.compact(%{
      "status" => Map.fetch!(@statuses, progress.status),
      "since" => progress.since,
      "problem" => progress.problem
    })
  end

  @doc "As `ApiJson` reads it: only a status there is."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text), do: from_object(object)
  end

  @doc "From its JSON object, already read (one in the session listing that holds it)."
  @spec from_object(term()) :: {:ok, t()} | {:error, String.t()}
  def from_object(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, name} <- ApiJson.string(object, "status", :required),
         {:ok, status} <- status_of(name),
         {:ok, since} <- ApiJson.optional_integer(object, "since", 64),
         {:ok, problem} <- ApiJson.optional_string(object, "problem") do
      {:ok, %__MODULE__{status: status, since: since, problem: problem}}
    end
  end

  defp status_of(name) do
    case Enum.find(@statuses, fn {_status, serial} -> serial == name end) do
      {status, _serial} -> {:ok, status}
      nil -> {:error, "status: not a logic's status"}
    end
  end
end
