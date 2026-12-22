defmodule Randogeddon.Core.Stores.SessionRows do
  @moduledoc """
  What the sessions' stores share (SessionStores.kt's `sessionId`, `insertSession`, `invitedName`): a session's
  internal ID (a `uuid`, 16 bytes as Postgrex gives it) by its seed or by its public ID, a bare session made, the name
  an invited account has in a session, and the times as the tables keep them (UTC without a zone). Each inside the
  transaction it is called in.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.SessionTime

  @typedoc "A session's internal ID, as a `uuid` column gives it."
  @type key :: <<_::128>>

  @doc "The internal ID of `seed_name`'s session; `nil`: there is none."
  @spec key_of_seed(String.t()) :: key() | nil
  def key_of_seed(seed_name) do
    case Database.rows("SELECT id FROM sessions WHERE seed_name = $1", [seed_name]) do
      [[key]] -> key
      [] -> nil
    end
  end

  @doc "The internal ID of the session `public_id`; `nil`: there is none."
  @spec key_of_public(String.t()) :: key() | nil
  def key_of_public(public_id) do
    case Database.rows("SELECT id FROM sessions WHERE public_id = $1", [public_id]) do
      [[key]] -> key
      [] -> nil
    end
  end

  @doc "A new, bare session of `seed_name` as `public_id`, made at `now`; its internal ID."
  @spec insert(String.t(), NaiveDateTime.t(), String.t()) :: key()
  def insert(seed_name, %NaiveDateTime{} = now, public_id) do
    key = Ecto.UUID.bingenerate()

    _ =
      Database.rows(
        "INSERT INTO sessions (id, public_id, seed_name, created_at) VALUES ($1, $2, $3, $4)",
        [key, public_id, seed_name, now]
      )

    key
  end

  @doc """
  What an invited account is called in a session until its person signs up (then their own name): the name suggested
  for it, else `Invited-` and its ID's start; nothing of its address (SessionStores.kt's `invitedName`).
  """
  @spec invited_name(String.t(), String.t() | nil) :: String.t()
  def invited_name(id, suggested) do
    case suggested && String.trim(suggested) do
      name when is_binary(name) and name != "" -> name
      _none -> "Invited-" <> String.slice(id, 0, 4)
    end
  end

  @doc "`time` as the tables keep it: UTC without a zone, to the microsecond."
  @spec stored(DateTime.t() | NaiveDateTime.t()) :: NaiveDateTime.t()
  def stored(time), do: SessionTime.stored(time)

  @doc "A `timestamp` column's time (UTC without a zone) as a `DateTime` in UTC; `nil` stays."
  @spec utc(NaiveDateTime.t() | nil) :: DateTime.t() | nil
  def utc(nil), do: nil
  def utc(%NaiveDateTime{} = at), do: DateTime.from_naive!(at, "Etc/UTC")
end
