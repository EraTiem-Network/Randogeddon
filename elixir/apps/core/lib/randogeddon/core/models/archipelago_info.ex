defmodule Randogeddon.Core.Models.ArchipelagoInfo do
  @moduledoc """
  `GET /internal/archipelago`: the gateway's releases, newest first, each with its games
  (`Randogeddon.Core.Models.ReleaseInfo`), and the APWorld library of each (`Randogeddon.Core.Models.ApworldFile`),
  with the replaced `versions` still kept (`Randogeddon.Core.Models.ApworldVersion`). Its sample:
  contract/gateway/archipelago_info.json.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.ApworldFile
  alias Randogeddon.Core.Models.ApworldVersion
  alias Randogeddon.Core.Models.ReleaseInfo

  defstruct releases: [], apworlds: [], versions: []

  @type t :: %__MODULE__{releases: [ReleaseInfo.t()], apworlds: [ApworldFile.t()], versions: [ApworldVersion.t()]}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = info) do
    ApiJson.encode_object(%{
      "releases" => Enum.map(info.releases, &ReleaseInfo.to_map/1),
      "apworlds" => Enum.map(info.apworlds, &ApworldFile.to_map/1),
      "versions" => Enum.map(info.versions, &ApworldVersion.to_map/1)
    })
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, releases} <- ApiJson.list(object, "releases", [], &ReleaseInfo.from_value/1),
         {:ok, apworlds} <- ApiJson.list(object, "apworlds", [], &ApworldFile.from_value/1),
         {:ok, versions} <- ApiJson.list(object, "versions", [], &ApworldVersion.from_value/1) do
      {:ok, %__MODULE__{releases: releases, apworlds: apworlds, versions: versions}}
    end
  end
end
