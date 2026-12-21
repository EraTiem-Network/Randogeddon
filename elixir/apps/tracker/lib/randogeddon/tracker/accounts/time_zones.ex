defmodule Randogeddon.Tracker.Accounts.TimeZones do
  @moduledoc """
  The accounts' time zones (an IANA name such as `Europe/Berlin`, the browser's): whether one is known, and a time's
  offset from UTC in it, for `LoginService.time_for/2` (Accounts.kt's `zoneOf`, Java's `ZoneId`).

  Elixir has no time zone database of its own, and the tracker takes no package for one: the zones are read from the
  system's compiled files (TZif, RFC 8536; Debian's `tzdata` in `/usr/share/zoneinfo`, another folder by the
  application setting `:tracker, :zoneinfo`), each once, then kept in `:persistent_term`. Past the file's last
  transition its footer's POSIX TZ rule counts (summer time in the years to come). Besides the names, a fixed offset is
  known as Java knows it: `Z`, `+02`, `+0200`, `+02:00`, `-05:30`. A zone that isn't there is unknown: UTC stands in
  for it.
  """

  @max_length 64

  @typedoc "A zone read: its transitions (UTC seconds, offset in seconds, ascending), the first offset, the rule after."
  @type zone :: %{transitions: [{integer(), integer()}], initial: integer(), rule: rule() | nil}

  @typedoc "A POSIX TZ rule: the standard offset, and the summer offset with its start and end (or none)."
  @type rule :: %{std: integer(), dst: {integer(), date_rule(), integer(), date_rule(), integer()} | nil}

  @typep date_rule :: {:month, 1..12, 1..5, 0..6} | {:julian, 1..365} | {:day, 0..365}

  @doc "The longest name taken."
  @spec max_length() :: pos_integer()
  def max_length, do: @max_length

  @doc "Whether `name` is a zone known here (by its name, or a fixed offset)."
  @spec known?(String.t()) :: boolean()
  def known?(name), do: zone(name) != nil

  @doc "The offset from UTC in seconds of `name` at `at`; `nil` if the zone isn't known."
  @spec offset(String.t(), DateTime.t()) :: integer() | nil
  def offset(name, %DateTime{} = at) do
    case zone(name) do
      nil -> nil
      zone -> offset_in(zone, DateTime.to_unix(at))
    end
  end

  @doc "The zone `name` as read (cached); `nil` if it isn't known."
  @spec zone(String.t() | nil) :: zone() | nil
  def zone(nil), do: nil

  def zone(name) when is_binary(name) do
    cond do
      fixed = fixed_offset(name) -> %{transitions: [], initial: fixed, rule: nil}
      String.length(name) > @max_length or not well_named?(name) -> nil
      true -> cached(name)
    end
  end

  defp well_named?(name) do
    String.match?(name, ~r/\A[A-Za-z][A-Za-z0-9_+\-]*(\/[A-Za-z0-9_+\-]+)*\z/) and not String.contains?(name, "..")
  end

  # Java's offset IDs: Z, ±h, ±hh, ±hhmm, ±hh:mm, ±hh:mm:ss
  defp fixed_offset("Z"), do: 0

  defp fixed_offset(name) do
    case Regex.run(~r/\A([+-])(\d{1,2})(?::?(\d{2}))?(?::(\d{2}))?\z/, name) do
      [_all, sign | parts] -> signed(sign, parts)
      nil -> nil
    end
  end

  defp signed(sign, parts) do
    [hours, minutes, seconds] =
      parts |> Enum.concat(["", ""]) |> Enum.take(3) |> Enum.map(&if(&1 == "", do: 0, else: String.to_integer(&1)))

    total = hours * 3600 + minutes * 60 + seconds

    cond do
      hours > 18 or minutes > 59 or seconds > 59 -> nil
      sign == "-" -> -total
      true -> total
    end
  end

  defp cached(name) do
    key = {__MODULE__, name}

    case :persistent_term.get(key, :none) do
      :none ->
        zone = read(name)
        :persistent_term.put(key, zone)
        zone

      zone ->
        zone
    end
  end

  defp read(name) do
    path = Path.join(Application.get_env(:tracker, :zoneinfo, "/usr/share/zoneinfo"), name)

    case File.read(path) do
      {:ok, bytes} -> parse(bytes)
      {:error, _reason} -> nil
    end
  end

  @doc "A TZif file's zone; `nil` if it isn't one."
  @spec parse(binary()) :: zone() | nil
  def parse(<<"TZif", version, _unused::binary-size(15), counts::binary-size(24), rest::binary>>) do
    <<isut::32, isstd::32, leap::32, time::32, type::32, char::32>> = counts
    v1_size = time * 5 + type * 6 + char + leap * 8 + isstd + isut

    if version == 0 do
      data(rest, {isut, isstd, leap, time, type, char}, 4, nil)
    else
      <<_v1::binary-size(^v1_size), "TZif", _v::8, _u::binary-size(15), counts2::binary-size(24), rest2::binary>> = rest
      <<isut2::32, isstd2::32, leap2::32, time2::32, type2::32, char2::32>> = counts2
      sizes = {isut2, isstd2, leap2, time2, type2, char2}
      v2_size = time2 * 9 + type2 * 6 + char2 + leap2 * 12 + isstd2 + isut2
      <<_data::binary-size(^v2_size), footer::binary>> = rest2
      data(rest2, sizes, 8, footer_rule(footer))
    end
  rescue
    _error in [MatchError, ArgumentError] -> nil
  end

  def parse(_bytes), do: nil

  defp data(bytes, {_isut, _isstd, _leap, time, type, _char}, width, rule) do
    bits = width * 8
    times_size = time * width
    infos_size = type * 6

    <<times::binary-size(^times_size), indexes::binary-size(^time), infos::binary-size(^infos_size), _rest::binary>> =
      bytes

    offsets = for <<offset::signed-32, _dst::8, _abbreviation::8 <- infos>>, do: offset
    starts = for <<start::signed-size(^bits) <- times>>, do: start
    kinds = for <<index::8 <- indexes>>, do: index
    transitions = Enum.zip_with(starts, kinds, fn start, index -> {start, Enum.at(offsets, index)} end)
    %{transitions: transitions, initial: List.first(offsets, 0), rule: rule}
  end

  defp footer_rule(<<"\n", text::binary>>) do
    case String.split(text, "\n", parts: 2) do
      [tz, _rest] when tz != "" -> posix_rule(tz)
      _ -> nil
    end
  end

  defp footer_rule(_footer), do: nil

  # The offset of a zone at `seconds` (UTC): before its first transition the first offset; past its last the footer's
  # rule (if it has one); else the last transition's
  defp offset_in(%{transitions: [], initial: initial, rule: nil}, _seconds), do: initial
  defp offset_in(%{transitions: [], rule: rule}, seconds), do: rule_offset(rule, seconds)

  defp offset_in(%{transitions: [{first, _offset} | _rest], initial: initial}, seconds) when seconds < first,
    do: initial

  defp offset_in(%{transitions: transitions, rule: rule}, seconds) do
    {last, _offset} = List.last(transitions)

    if seconds >= last and rule != nil do
      rule_offset(rule, seconds)
    else
      transitions |> Enum.take_while(fn {start, _offset} -> start <= seconds end) |> List.last() |> elem(1)
    end
  end

  @doc """
  A POSIX TZ rule (the footer of a TZif file: `CET-1CEST,M3.5.0,M10.5.0/3`, `<+03>-3`, `EST5EDT,M3.2.0,M11.1.0`);
  `nil` if it can't be read.
  """
  @spec posix_rule(String.t()) :: rule() | nil
  def posix_rule(text) do
    with {:ok, _std_name, rest} <- abbreviation(text),
         {:ok, std, rest} <- posix_offset(rest) do
      summer(rest, -std)
    else
      _ -> nil
    end
  end

  defp summer("", std), do: %{std: std, dst: nil}

  defp summer(text, std) do
    with {:ok, _dst_name, rest} <- abbreviation(text),
         {dst, rest} <- summer_offset(rest, std),
         [start_text, end_text] <- String.split(String.trim_leading(rest, ","), ",", parts: 2),
         {:ok, start_rule, start_time} <- date_time(start_text),
         {:ok, end_rule, end_time} <- date_time(end_text) do
      %{std: std, dst: {dst, start_rule, start_time, end_rule, end_time}}
    else
      _ -> nil
    end
  end

  # The summer offset: given (POSIX's sign), or an hour more than the standard one
  defp summer_offset("," <> _rules = rest, std), do: {std + 3600, rest}

  defp summer_offset(text, _std) do
    case posix_offset(text) do
      {:ok, dst, rest} -> {-dst, rest}
      :error -> :error
    end
  end

  defp abbreviation("<" <> text) do
    case String.split(text, ">", parts: 2) do
      [name, rest] -> {:ok, name, rest}
      _ -> :error
    end
  end

  defp abbreviation(text) do
    case Regex.run(~r/\A([A-Za-z]{3,})(.*)\z/s, text) do
      [_all, name, rest] -> {:ok, name, rest}
      nil -> :error
    end
  end

  # [+-]hh[:mm[:ss]] (hours up to 167, as RFC 8536 allows for the times of the rules); seconds
  defp posix_offset(text) do
    case Regex.run(~r/\A([+-]?)(\d{1,3})(?::(\d{1,2}))?(?::(\d{1,2}))?(.*)\z/s, text) do
      [_all, sign, hours | rest] ->
        {parts, [tail]} = Enum.split(rest, 2)
        [minutes, seconds] = Enum.map(parts, &if(&1 == "", do: 0, else: String.to_integer(&1)))
        total = String.to_integer(hours) * 3600 + minutes * 60 + seconds
        {:ok, if(sign == "-", do: -total, else: total), tail}

      nil ->
        :error
    end
  end

  # A rule's date and its time of day (local; 02:00 if none)
  defp date_time(text) do
    {date, time} =
      case String.split(text, "/", parts: 2) do
        [date, time] -> {date, time}
        [date] -> {date, "2"}
      end

    with {:ok, rule} <- date_rule(date),
         {:ok, seconds, ""} <- posix_offset(time) do
      {:ok, rule, seconds}
    else
      _ -> :error
    end
  end

  # Mm.w.d (a weekday of a month), Jn (a day of the year without February 29), n (counting it)
  defp date_rule("M" <> text), do: text |> numbers(~r/\A(\d{1,2})\.(\d)\.(\d)\z/) |> month_rule()
  defp date_rule("J" <> text), do: text |> numbers(~r/\A(\d{1,3})\z/) |> day_rule(:julian, 1..365)
  defp date_rule(text), do: text |> numbers(~r/\A(\d{1,3})\z/) |> day_rule(:day, 0..365)

  defp numbers(text, pattern) do
    case Regex.run(pattern, text) do
      [_all | numbers] -> Enum.map(numbers, &String.to_integer/1)
      nil -> nil
    end
  end

  defp month_rule([month, week, day]) when month in 1..12 and week in 1..5 and day in 0..6,
    do: {:ok, {:month, month, week, day}}

  defp month_rule(_numbers), do: :error

  defp day_rule([day], kind, range), do: if(day in range, do: {:ok, {kind, day}}, else: :error)
  defp day_rule(_numbers, _kind, _range), do: :error

  defp rule_offset(%{std: std, dst: nil}, _seconds), do: std

  defp rule_offset(%{std: std, dst: {dst, start_rule, start_time, end_rule, end_time}}, seconds) do
    {year, _month, _day} = seconds |> DateTime.from_unix!() |> DateTime.to_date() |> Date.to_erl()
    # Summer time starts at a local standard time and ends at a local summer time
    starts = day_seconds(year, start_rule) + start_time - std
    ends = day_seconds(year, end_rule) + end_time - dst

    summer =
      if starts < ends,
        do: seconds >= starts and seconds < ends,
        else: not (seconds >= ends and seconds < starts)

    if summer, do: dst, else: std
  end

  # The UTC seconds of a rule's day in `year`, at 00:00
  defp day_seconds(year, rule) do
    date = rule_date(year, rule)
    date |> DateTime.new!(~T[00:00:00]) |> DateTime.to_unix()
  end

  defp rule_date(year, {:month, month, week, weekday}) do
    first = Date.new!(year, month, 1)
    # Date.day_of_week: Monday 1 .. Sunday 7; the rule's: Sunday 0 .. Saturday 6
    first_weekday = rem(Date.day_of_week(first), 7)
    day = 1 + rem(weekday - first_weekday + 7, 7) + (week - 1) * 7
    last = Date.days_in_month(first)
    Date.new!(year, month, if(day > last, do: day - 7 * div(day - last + 6, 7), else: day))
  end

  # Jn: 1..365, February 29 never counted
  defp rule_date(year, {:julian, day}) do
    date = Date.add(Date.new!(year, 1, 1), day - 1)
    if Date.leap_year?(date) and day >= 60, do: Date.add(date, 1), else: date
  end

  # n: 0..365, February 29 counted
  defp rule_date(year, {:day, day}), do: Date.add(Date.new!(year, 1, 1), day)
end
