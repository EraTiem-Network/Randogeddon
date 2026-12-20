defmodule Randogeddon.Core.Models.BlockedCheck do
  @moduledoc """
  A check of the chain of what blocks a check (shared's BlockedCheck.kt `BlockedCheck`), as the logic answers it and
  the gateway passes it on: `location` (its ID) of `slot` and how it stands (`state`: `CHECKED`, `REACHABLE`,
  `BLOCKED`, `UNKNOWN`). Where it is blocked: `by` (`ANY`, `ALL`, `UNCLEAR`, `NEVER`) and the items it waits for
  (`needs`, `Randogeddon.Core.Models.BlockedItem`; `more`: how many further ones aren't named), `enough`; where it is
  unknown: `note` (`DEPTH`, `LOOP`, `NO_LOGIC`, `TIME`). `ref`: its number in the answer (`nil`: not worked out);
  `again`: it stands here as that only, the one with the same `ref` has the rest. The enums by their names, as
  kotlinx.serialization writes an enum without `@SerialName`. Its sample: contract/gateway/logic_blocked_check.json.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.BlockedItem

  @states ~w(CHECKED REACHABLE BLOCKED UNKNOWN)
  @bys ~w(ANY ALL UNCLEAR NEVER)
  @notes ~w(DEPTH LOOP NO_LOGIC TIME)

  @enforce_keys [:slot, :location, :state]
  defstruct [:slot, :location, :state, by: nil, needs: [], more: 0, enough: true, note: nil, ref: nil, again: false]

  @type t :: %__MODULE__{
          slot: integer(),
          location: integer(),
          state: String.t(),
          by: String.t() | nil,
          needs: [BlockedItem.t()],
          more: integer(),
          enough: boolean(),
          note: String.t() | nil,
          ref: integer() | nil,
          again: boolean()
        }

  @doc "As `ApiJson` writes it: `nil` left out, the defaults written."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = check), do: check |> fields() |> ApiJson.encode_object()

  @doc "Its fields as an object (the items it waits for and their checks too)."
  @spec fields(t()) :: ApiJson.object()
  def fields(%__MODULE__{} = check) do
    ApiJson.compact(%{
      "slot" => check.slot,
      "location" => check.location,
      "state" => check.state,
      "by" => check.by,
      "needs" => Enum.map(check.needs, &BlockedItem.fields/1),
      "more" => check.more,
      "enough" => check.enough,
      "note" => check.note,
      "ref" => check.ref,
      "again" => check.again
    })
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text), do: from_value(object)
  end

  @doc "Read from a decoded value (the logic's answer, a list's item): `{:error, why}` for one that isn't a check."
  @spec from_value(term()) :: {:ok, t()} | {:error, String.t()}
  def from_value(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, slot} <- ApiJson.integer(object, "slot", :required),
         {:ok, location} <- ApiJson.integer(object, "location", :required, 64),
         {:ok, state} <- enum(object, "state", @states, :required),
         {:ok, by} <- enum(object, "by", @bys, nil),
         {:ok, needs} <- ApiJson.list(object, "needs", [], &BlockedItem.from_value/1),
         {:ok, more} <- ApiJson.integer(object, "more", 0),
         {:ok, enough} <- ApiJson.boolean(object, "enough", true),
         {:ok, note} <- enum(object, "note", @notes, nil),
         {:ok, ref} <- ApiJson.optional_integer(object, "ref"),
         {:ok, again} <- ApiJson.boolean(object, "again", false) do
      check = %__MODULE__{slot: slot, location: location, state: state, by: by, needs: needs, more: more}
      {:ok, %{check | enough: enough, note: note, ref: ref, again: again}}
    end
  end

  # An enum by its name; `:required` or nullable (`nil`: missing or `null`)
  defp enum(object, key, names, :required) do
    with {:ok, name} <- ApiJson.string(object, key, :required), do: known(name, key, names)
  end

  defp enum(object, key, names, nil) do
    case ApiJson.optional_string(object, key) do
      {:ok, nil} -> {:ok, nil}
      {:ok, name} -> known(name, key, names)
      error -> error
    end
  end

  defp known(name, key, names), do: if(name in names, do: {:ok, name}, else: {:error, "#{key}: not one of its values"})
end
