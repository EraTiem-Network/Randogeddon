defmodule Randogeddon.Core.Stores.CheatLog do
  @moduledoc """
  Every cheat from the admin panel, per session, with the admin's name at the time (SessionStores.kt's
  `CheatLogStore`). The tracker's alone.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.SessionRows

  defmodule CheatEntry do
    @moduledoc """
    One cheat of an admin (SessionStores.kt's `CheatEntry`): when (`at`, UTC), by whom (`admin`, and in which part:
    `by_role`, `administrator`, `manager` or `support`), what (`action`), for which slot(s) and the item or location
    (`value`), if the action has one. A cheat for several items or locations (since 0.24.18): `count` how many it took
    in all (copies counted; 1 for any other cheat), `values` each of them as it is shown (empty for any other),
    `value` the first few of those in one line.
    """

    @enforce_keys [:at, :admin, :action, :slot_name, :value]
    defstruct [:at, :admin, :action, :slot_name, :value, by_role: "administrator", count: 1, values: []]

    @type t :: %__MODULE__{
            at: DateTime.t(),
            admin: String.t(),
            action: String.t(),
            slot_name: String.t(),
            value: String.t() | nil,
            by_role: String.t(),
            count: integer(),
            values: [String.t()]
          }
  end

  @insert "INSERT INTO cheat_log (session_id, at, admin, by_role, action, slot_name, value, pick_count, " <>
            "pick_values) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)"
  @of "SELECT c.at, c.admin, c.action, c.slot_name, c.value, c.by_role, c.pick_count, c.pick_values " <>
        "FROM cheat_log c JOIN sessions s ON s.id = c.session_id WHERE s.seed_name = $1 ORDER BY c.at DESC LIMIT $2"

  @doc """
  Keeps `entry` for `seed_name`'s session; nothing for a seed that is no session (any more). A cheat for several
  keeps its count and its values (one a line, without control characters); any other neither (`NULL`, read as 1 and
  none). The slot's names and the value are cut to their columns (255 characters).
  """
  @spec add(String.t(), CheatEntry.t()) :: :ok
  def add(seed_name, %CheatEntry{} = entry) do
    several = entry.values != [] or entry.count != 1

    Database.transaction(fn ->
      case SessionRows.key_of_seed(seed_name) do
        nil -> :ok
        key -> insert(key, entry, several)
      end
    end)
  end

  defp insert(key, entry, several) do
    params = [
      key,
      SessionRows.stored(entry.at),
      entry.admin,
      entry.by_role,
      entry.action,
      String.slice(entry.slot_name, 0, 255),
      entry.value && String.slice(entry.value, 0, 255),
      if(several, do: entry.count),
      if(several, do: Enum.map_join(entry.values, "\n", &without_controls/1))
    ]

    _ = Database.rows(@insert, params)
    :ok
  end

  # Java's `Char.isISOControl`: U+0000 to U+001F and U+007F to U+009F
  defp without_controls(value), do: String.replace(value, ~r/[\x{0}-\x{1F}\x{7F}-\x{9F}]/u, "")

  @doc "`seed_name`'s cheats, the newest first, `limit` at most."
  @spec of(String.t(), pos_integer()) :: [CheatEntry.t()]
  def of(seed_name, limit \\ 50) do
    Database.transaction(fn -> @of |> Database.rows([seed_name, limit]) |> Enum.map(&entry/1) end)
  end

  defp entry([at, admin, action, slot_name, value, by_role, count, values]) do
    %CheatEntry{
      at: SessionRows.utc(at),
      admin: admin,
      action: action,
      slot_name: slot_name,
      value: value,
      by_role: by_role,
      count: count || 1,
      values: if(values in [nil, ""], do: [], else: String.split(values, "\n"))
    }
  end
end
