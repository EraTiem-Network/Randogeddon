defmodule Randogeddon.Tracker.Sessions.SessionRequests do
  @moduledoc """
  What the session admin's pages send: YAMLs to look at (`InspectRequest`), a new session (`CreateSessionRequest`), a
  slot's players (`SlotPlayersRequest`), and the requests of one value. Each is read from its decoded JSON object as
  `ApiJson` does: unknown keys ignored, the types strictly.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.GenerateRequest
  alias Randogeddon.Tracker.Sessions.Drafts
  alias Randogeddon.Tracker.Sessions.SessionOptions
  alias Randogeddon.Tracker.Sessions.SlotForm
  alias Randogeddon.Tracker.Sessions.WorldPlan

  @typedoc "The YAMLs, checked against the games of a release (`nil`: the newest); `locks`: the session uses locks."
  @type to_inspect :: %{yamls: [GenerateRequest.yaml()], ap_version: String.t() | nil, locks: boolean()}

  @typedoc """
  A new session; `seed`: an uploaded seed's token instead of YAMLs; `versions`: an older APWorld for a game, by its
  SHA-256.
  """
  @type create :: %{
          required(:id) => String.t(),
          required(:yamls) => [GenerateRequest.yaml()],
          required(:worlds) => [WorldPlan.t()],
          required(:options) => SessionOptions.t(),
          required(:ap_version) => String.t() | nil,
          required(:versions) => %{optional(String.t()) => String.t()},
          required(:seed) => String.t() | nil,
          optional(:draft) => draft()
        }

  @typedoc "What a session made of a draft takes from it besides: who manages it (ID and name)."
  @type draft :: %{managers: [{String.t(), String.t()}]}

  @typedoc "A draft to start: the session's ID, what its players see of each other's slots, how many each may add."
  @type draft_start :: %{id: String.t(), visibility: String.t(), slots_each: integer(), plays: boolean()}

  @typedoc "A draft's session to generate, the draft as it was at `revision`."
  @type draft_generation :: %{
          revision: integer(),
          worlds: [WorldPlan.t()],
          options: SessionOptions.t(),
          ap_version: String.t() | nil,
          versions: %{optional(String.t()) => String.t()}
        }

  @typedoc "Who plays a slot now, or every player of the session (`open`); `hosted`: `nil`, as it is."
  @type slot_players :: %{user_ids: [String.t()], open: boolean(), hosted: boolean() | nil}

  @type error :: {:error, String.t()}

  @doc "`InspectRequest`."
  @spec to_inspect(ApiJson.object()) :: {:ok, to_inspect()} | error()
  def to_inspect(object) do
    with {:ok, yamls} <- ApiJson.list(object, "yamls", :required, &yaml/1),
         {:ok, version} <- ApiJson.optional_string(object, "apVersion"),
         {:ok, locks} <- ApiJson.boolean(object, "locks", false) do
      {:ok, %{yamls: yamls, ap_version: version, locks: locks}}
    end
  end

  @doc "`CreateSessionRequest`."
  @spec create(ApiJson.object()) :: {:ok, create()} | error()
  def create(object) do
    with {:ok, id} <- ApiJson.string(object, "id", :required),
         {:ok, yamls} <- ApiJson.list(object, "yamls", :required, &yaml/1),
         {:ok, worlds} <- ApiJson.list(object, "worlds", :required, &WorldPlan.from_object/1),
         {:ok, options} <- SessionOptions.from_object(Map.get(object, "options", %{})),
         {:ok, version} <- ApiJson.optional_string(object, "apVersion"),
         {:ok, versions} <- ApiJson.string_map(object, "versions", %{}),
         {:ok, seed} <- ApiJson.optional_string(object, "seed") do
      {:ok,
       %{
         id: id,
         yamls: yamls,
         worlds: worlds,
         options: options,
         ap_version: version,
         versions: versions,
         seed: seed
       }}
    end
  end

  @doc "`StartDraftRequest`."
  @spec draft_start(ApiJson.object()) :: {:ok, draft_start()} | error()
  def draft_start(object) do
    with {:ok, id} <- ApiJson.string(object, "id", :required),
         {:ok, visibility} <- ApiJson.string(object, "visibility", :required),
         :ok <- one_of(visibility, Drafts.visibilities()),
         {:ok, slots_each} <- ApiJson.integer(object, "slotsEach", 1),
         {:ok, plays} <- ApiJson.boolean(object, "plays", true) do
      {:ok, %{id: id, visibility: visibility, slots_each: slots_each, plays: plays}}
    end
  end

  @doc "`DraftGenerationRequest`."
  @spec draft_generation(ApiJson.object()) :: {:ok, draft_generation()} | error()
  def draft_generation(object) do
    with {:ok, revision} <- ApiJson.integer(object, "revision", :required, 64),
         {:ok, worlds} <- ApiJson.list(object, "worlds", :required, &WorldPlan.from_object/1),
         {:ok, options} <- SessionOptions.from_object(Map.get(object, "options", %{})),
         {:ok, version} <- ApiJson.optional_string(object, "apVersion"),
         {:ok, versions} <- ApiJson.string_map(object, "versions", %{}) do
      {:ok, %{revision: revision, worlds: worlds, options: options, ap_version: version, versions: versions}}
    end
  end

  @doc "`DraftSlotRequest`: a YAML (`fileName` for its words) or a form; `owner`: another one's slot."
  @spec draft_slot(ApiJson.object()) :: {:ok, Drafts.new_slot()} | error()
  def draft_slot(object) do
    with {:ok, yaml} <- ApiJson.optional_string(object, "yaml"),
         {:ok, file_name} <- ApiJson.string(object, "fileName", "slot.yaml"),
         {:ok, owner} <- ApiJson.optional_string(object, "owner"),
         {:ok, form} <- form(object["form"]) do
      {:ok, %{yaml: yaml, file_name: file_name, owner: owner && String.downcase(owner), form: form}}
    end
  end

  defp form(nil), do: {:ok, nil}
  defp form(value), do: SlotForm.from_object(value)

  @doc "`DraftPersonChange`: what is missing stays."
  @spec draft_person(ApiJson.object()) :: {:ok, Drafts.changes()} | error()
  def draft_person(object) do
    with {:ok, role} <- ApiJson.optional_string(object, "role"),
         :ok <- one_of(role, [nil, "manager", "player"]),
         {:ok, plays} <- optional_boolean(object["plays"]),
         {:ok, ready} <- optional_boolean(object["ready"]),
         :ok <- one_of(object["confirmed"], [nil, true]) do
      {:ok, %{role: role, plays: plays, ready: ready, confirmed: object["confirmed"]}}
    end
  end

  defp one_of(value, values), do: if(value in values, do: :ok, else: {:error, "not one of its values"})
  defp optional_boolean(value) when is_boolean(value) or is_nil(value), do: {:ok, value}
  defp optional_boolean(_other), do: {:error, "not a boolean"}

  defp yaml(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, file_name} <- ApiJson.string(object, "fileName", :required),
         {:ok, content} <- ApiJson.string(object, "content", :required) do
      {:ok, %{file_name: file_name, content: content}}
    end
  end

  @doc "`SlotPlayersRequest`."
  @spec slot_players(ApiJson.object()) :: {:ok, slot_players()} | error()
  def slot_players(object) do
    with {:ok, user_ids} <- ApiJson.list(object, "userIds", [], &ApiJson.string_value/1),
         {:ok, open} <- ApiJson.boolean(object, "open", false),
         {:ok, hosted} <- hosted(object["hosted"]) do
      {:ok, %{user_ids: user_ids, open: open, hosted: hosted}}
    end
  end

  defp hosted(value) when is_boolean(value) or is_nil(value), do: {:ok, value}
  defp hosted(_other), do: {:error, "hosted: not a boolean"}

  @doc "A request of one switch, by its name: `KeepRequest` (`keep`), `KeepRunningRequest` (`keepRunning`), `direct`."
  @spec switch(ApiJson.object(), String.t()) :: {:ok, boolean()} | error()
  def switch(object, name), do: ApiJson.boolean(object, name, :required)
end
