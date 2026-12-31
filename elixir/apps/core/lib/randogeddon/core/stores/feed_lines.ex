defmodule Randogeddon.Core.Stores.FeedLines do
  @moduledoc """
  A session's live feed, every line of it as it is shown (its JSON, with its names), with what the feed's filters look
  at. The tracker writes them as they come and answers the feed's older part from here; they go with the session.
  """

  alias Randogeddon.Core.Database

  # How many lines one statement writes
  @batch 500

  @insert "INSERT INTO feed_lines (session, id, type, progression, slots, words, line) " <>
            "SELECT $1, l.id, l.type, l.progression, l.slots::integer[], l.words, l.line " <>
            "FROM unnest($2::bigint[], $3::text[], $4::boolean[], $5::text[], $6::text[], $7::text[]) " <>
            "AS l (id, type, progression, slots, words, line) ON CONFLICT DO NOTHING"

  @found "FROM feed_lines WHERE session = $1 AND id <= $2 AND ($3::integer[] IS NULL OR slots && $3) " <>
           "AND ($4::text[] IS NULL OR type = ANY ($4)) AND (NOT $5::boolean OR progression) " <>
           "AND ($6::text = '' OR strpos(words, $6) > 0)"

  @typedoc "A line: its number, its event's type, the slots that take part, the texts a search looks at, its JSON."
  @type line :: %{
          id: integer(),
          type: String.t(),
          progression: boolean(),
          slots: [integer()],
          texts: [String.t()],
          json: String.t()
        }

  @typedoc "Which lines: of one of these slots, of these types (`nil`: any), progression only, with this text."
  @type filter :: %{
          slots: [integer()] | nil,
          types: [String.t()] | nil,
          progression: boolean(),
          query: String.t()
        }

  @doc "Adds `lines` to `session`'s, all or none; one whose number is there already stays as it is."
  @spec add(String.t(), Enumerable.t(line())) :: :ok
  def add(session, lines) do
    Database.transaction(fn ->
      lines |> Stream.chunk_every(@batch) |> Enum.each(&insert(session, &1))
    end)
  end

  defp insert(session, lines) do
    columns = [
      Enum.map(lines, & &1.id),
      Enum.map(lines, & &1.type),
      Enum.map(lines, & &1.progression),
      Enum.map(lines, &"{#{Enum.join(&1.slots, ",")}}"),
      Enum.map(lines, &folded(Enum.join(&1.texts, "\n"))),
      Enum.map(lines, & &1.json)
    ]

    _ = Database.rows(@insert, [session | columns])
    :ok
  end

  @doc "The number of `session`'s last line; `nil`: none is kept."
  @spec last(String.t()) :: integer() | nil
  def last(session) do
    Database.transaction(fn ->
      [[last]] = Database.rows("SELECT max(id) FROM feed_lines WHERE session = $1", [session])
      last
    end)
  end

  @doc "How many of `session`'s lines up to number `last` are `filter`'s."
  @spec count(String.t(), integer(), filter()) :: non_neg_integer()
  def count(session, last, filter) do
    Database.transaction(fn ->
      [[count]] = Database.rows("SELECT count(*) " <> @found, wanted(session, last, filter))
      count
    end)
  end

  @doc "Of those lines `limit` at most after the first `offset`, newest first: their JSON."
  @spec page(String.t(), integer(), filter(), non_neg_integer(), pos_integer()) :: [String.t()]
  def page(session, last, filter, offset, limit) do
    Database.transaction(fn ->
      ("SELECT line " <> @found <> " ORDER BY id DESC LIMIT $7 OFFSET $8")
      |> Database.rows(wanted(session, last, filter) ++ [limit, offset])
      |> List.flatten()
    end)
  end

  @doc "`session`'s lines of these `types` after number `after_id` (`nil`: from its first), oldest first: number, JSON."
  @spec after_line(String.t(), integer() | nil, [String.t()], pos_integer()) :: [{integer(), String.t()}]
  def after_line(session, after_id, types, limit) do
    statement =
      "SELECT id, line FROM feed_lines WHERE session = $1 AND ($2::bigint IS NULL OR id > $2) AND type = ANY ($3) " <>
        "ORDER BY id LIMIT $4"

    Database.transaction(fn ->
      statement |> Database.rows([session, after_id, types, limit]) |> Enum.map(&List.to_tuple/1)
    end)
  end

  defp wanted(session, last, filter),
    do: [session, last, filter.slots, filter.types, filter.progression, folded(filter.query)]

  # Any case
  defp folded(text), do: String.downcase(text)
end
