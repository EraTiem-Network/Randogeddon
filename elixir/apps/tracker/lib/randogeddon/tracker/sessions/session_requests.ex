defmodule Randogeddon.Tracker.Sessions.SessionRequests do
  @moduledoc """
  What the session admin's pages send: YAMLs to look at (`InspectRequest`), a new session (`CreateSessionRequest`), a
  slot's players (`SlotPlayersRequest`), and the requests of one value. Each is read from its decoded JSON object as
  `ApiJson` does: unknown keys ignored, the types strictly.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.GenerateRequest
  alias Randogeddon.Tracker.Sessions.SessionOptions
  alias Randogeddon.Tracker.Sessions.WorldPlan

  @typedoc "The YAMLs, checked against the games of a release (`nil`: the newest); `locks`: the session uses locks."
  @type to_inspect :: %{yamls: [GenerateRequest.yaml()], ap_version: String.t() | nil, locks: boolean()}

  @typedoc "A new session; `seed`: an uploaded seed's token instead of YAMLs; `versions`: an older APWorld for a game, by its SHA-256."
  @type create :: %{
          id: String.t(),
          yamls: [GenerateRequest.yaml()],
          worlds: [WorldPlan.t()],
          options: SessionOptions.t(),
          ap_version: String.t() | nil,
          versions: %{optional(String.t()) => String.t()},
          seed: String.t() | nil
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
