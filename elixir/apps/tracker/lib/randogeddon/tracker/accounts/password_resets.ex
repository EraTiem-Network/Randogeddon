defmodule Randogeddon.Tracker.Accounts.PasswordResets do
  @moduledoc """
  A forgotten password, reset by a mail to the account's address (PasswordResets.kt). Nothing here tells whether an
  account exists: the first step (`hint/2`) answers every name or address with an address partly hidden (the
  account's, or one made up for it with the server's key, the same each time); the second (`ask/6`) takes the whole
  address, typed, and always answers the same, after the same time, whether a link went out or not. The link goes out
  only if the address is the account's, the account logs in with its password (not kept out, not an Administrator who
  logs in through the provider; an invitation has its own link), and it had fewer than 3 such mails in the last hour.
  It works 15 minutes and once (`view/3`, `reset/4`), a new one replaces it. The reset sets the password only
  (two-factor login stays), ends every login of the account and tells the address. Offered only with a mail server
  (`offered?/1`): without one the mail, with its link, would go to the log.

  The counts (the links each account got, the second steps from each network address, an hour each) are an Agent's,
  by its name (the context's `password_resets`).
  """

  use Agent

  require Logger

  alias Randogeddon.Core.Stores.PasswordResets, as: ResetStore
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.AccountProblemError
  alias Randogeddon.Tracker.Accounts.Context
  alias Randogeddon.Tracker.Accounts.Counts
  alias Randogeddon.Tracker.Accounts.EmailAddresses
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.Mails
  alias Randogeddon.Tracker.Accounts.PasswordHasher
  alias Randogeddon.Tracker.Accounts.PasswordRules
  alias Randogeddon.Tracker.Accounts.PendingLogins
  alias Randogeddon.Tracker.Accounts.Preferences
  alias Randogeddon.Tracker.Accounts.Text
  alias Randogeddon.Tracker.Accounts.Tokens
  alias Randogeddon.Tracker.Accounts.TwoFactor
  alias Randogeddon.Tracker.Accounts.Views.ResetView

  # How long a link works; links an account gets within an hour at most; second steps from one network address within
  # an hour at most, whatever account they name; how long the second step takes to answer, whatever it comes to
  @valid_minutes 15
  @mails_per_hour 3
  @address_tries 10
  @answer_after_ms 1000
  @hour_ms 60 * 60 * 1000

  # The longest name or address the first step takes (shared ForgotRequest.MAX_LENGTH)
  @max_input 254

  # What the made-up addresses are keyed for (TwoFactor.mac/3)
  @hint_purpose "password reset hints"

  # The dots that stand for what an address hides: always as many, whatever its length
  @hidden "•••"

  # First letters of addresses' local parts (every letter, the common ones more often), of mail domains (the big
  # providers' more often), and the last labels of mail domains, as often as people's addresses have them
  @local_firsts "abcdefghijklmnopqrstuvwxyzaabcdeffjjklmmnprsstt"
  @domain_firsts "gggggggwwwwoooopppptttmmiiyyhhabcdefklnrsu"
  @tops ~w(com com com com com de de de de net org me eu io at ch)

  @doc "Starts the counts; `name:` its name (default: this module's)."
  @spec start_link(keyword()) :: Agent.on_start()
  def start_link(options \\ []) do
    name = Keyword.get(options, :name, __MODULE__)
    Agent.start_link(fn -> %{accounts: Counts.new(@hour_ms), addresses: Counts.new(@hour_ms)} end, name: name)
  end

  @doc "How many minutes a link works."
  @spec valid_minutes() :: pos_integer()
  def valid_minutes, do: @valid_minutes

  @doc "How many links an account gets within an hour at most."
  @spec mails_per_hour() :: pos_integer()
  def mails_per_hour, do: @mails_per_hour

  @doc "How many second steps one network address makes within an hour at most."
  @spec address_tries() :: pos_integer()
  def address_tries, do: @address_tries

  @doc "Whether it is offered: a mail server is set (the login form shows the link then)."
  @spec offered?(Context.t()) :: boolean()
  def offered?(%Context{config: config}), do: String.trim(config.mail.host) != ""

  @doc """
  `address` partly hidden (`m•••@p•••.me`): the first character of the local part and of the domain, the dots after
  each, and the domain's last label; in lower case. `address` is a valid one.
  """
  @spec hidden_address(String.t()) :: String.t()
  def hidden_address(address) do
    clean = address |> String.trim() |> String.downcase()
    {local, domain} = split_last(clean, "@")
    {_rest, top} = split_last(domain, ".")
    "#{first_character(local)}#{@hidden}@#{first_character(domain)}#{@hidden}.#{top}"
  end

  defp split_last(text, separator) do
    case :binary.matches(text, separator) do
      [] ->
        {text, text}

      matches ->
        {at, size} = List.last(matches)
        {binary_part(text, 0, at), binary_part(text, at + size, byte_size(text) - at - size)}
    end
  end

  # The first character, a whole one (a code point, as Java's codePointAt)
  defp first_character(text) do
    case String.next_codepoint(text) do
      {char, _rest} -> char
      nil -> ""
    end
  end

  @doc """
  An address as `hidden_address/1` shows one, made up from `mac` (a keyed hash of what was typed, hex): the same for
  the same input, and in the shape a real one has. A name's own first letter is the local part's half the time, as it
  is in many people's addresses. `input`: the name or address it is made up for.
  """
  @spec made_up_address(String.t(), String.t()) :: String.t()
  def made_up_address(mac, input) do
    bytes = Base.decode16!(mac, case: :mixed)
    first = input |> String.trim() |> String.downcase() |> String.first()
    own = first != nil and first =~ ~r/\A[a-z]\z/ and byte(bytes, 3) < 128
    initial = if own, do: first, else: pick(bytes, 0, @local_firsts)
    top = Enum.at(@tops, rem(byte(bytes, 2), length(@tops)))
    "#{initial}#{@hidden}@#{pick(bytes, 1, @domain_firsts)}#{@hidden}.#{top}"
  end

  defp byte(bytes, at), do: :binary.at(bytes, at)
  defp pick(bytes, at, from), do: String.at(from, rem(byte(bytes, at), String.length(from)))

  @doc """
  Whether `typed` is `own` address, compared as the database compares addresses (without regard to case, the spaces
  around it left out), and in constant time: their hashes are compared.
  """
  @spec same_address?(String.t(), String.t()) :: boolean()
  def same_address?(own, typed), do: :crypto.hash_equals(digest(own), digest(typed))

  defp digest(address), do: :crypto.hash(:sha256, address |> EmailAddresses.normalize() |> String.downcase())

  @doc """
  The first step: the address of the account `account` names (a name, or an address) partly hidden. An address is
  shown as typed (an account's is that one); a name by its account's address, or for a name without an account (or
  without an address) one made up. `AccountProblemError` (400, `name_or_address`) for nothing or too much.
  """
  @spec hint(Context.t(), String.t()) :: String.t()
  def hint(%Context{} = context, account) do
    input = String.trim(account)
    size = Text.units(input)
    if size == 0 or size > @max_input, do: AccountProblemError.raise!(400, :name_or_address, max: @max_input)

    # Names have no `@`: this is an address, the account's if it has one, and no account needs to be looked up
    if String.contains?(input, "@") do
      address = EmailAddresses.normalize(input)
      if EmailAddresses.valid?(address), do: hidden_address(address), else: made_up(context, input)
    else
      case Users.find_login(input) do
        %User{email: email} when is_binary(email) -> hidden_address(email)
        _ -> made_up(context, input)
      end
    end
  end

  defp made_up(context, input) do
    made_up_address(TwoFactor.mac(context, @hint_purpose, input |> String.trim() |> String.downcase()), input)
  end

  @doc """
  The second step: `email`, typed for `account` (as `hint/2` took it), from the network address `client`. Counted per
  network address (10 an hour, `AccountProblemError` 429 `too_many_mails` past it); otherwise the work
  (`deliver/5`) runs on its own and this answers after a second, whatever it comes to. `language`: the request's,
  for the mail of an account that hasn't chosen one.
  """
  @spec ask(Context.t(), String.t(), String.t(), String.t(), String.t(), integer()) :: :ok
  def ask(%Context{} = context, account, email, client, language, now \\ System.system_time(:millisecond)) do
    allowed = Agent.get_and_update(context.password_resets, &count(&1, :addresses, client, @address_tries, now))
    if not allowed, do: AccountProblemError.raise!(429, :too_many_mails)

    {:ok, _pid} =
      Task.start(fn ->
        try do
          deliver(context, account, email, language)
        rescue
          error -> Logger.warning("Could not handle a password reset: #{Exception.message(error)}")
        end
      end)

    Process.sleep(@answer_after_ms)
  end

  @doc """
  What the second step does: the link to the account's address if `email` is it and the account may have one (see the
  module); whether it went out. Nothing of what was typed goes into the log, the account's name does.
  """
  @spec deliver(Context.t(), String.t(), String.t(), String.t(), DateTime.t()) :: boolean()
  def deliver(%Context{} = context, account, email, language, now \\ DateTime.utc_now()) do
    input = String.trim(account)
    size = Text.units(input)

    with true <- offered?(context) and size > 0 and size <= @max_input,
         %User{email: own} = user when is_binary(own) <- Users.find_login(input),
         true <- right_address?(user, email),
         true <- may_reset?(context, user),
         true <- counted?(context, user, now) do
      send_link(context, user, language, now)
    else
      _ -> false
    end
  end

  defp right_address?(user, email) do
    same = same_address?(user.email, email)
    if not same, do: Logger.info("A password reset for #{user.name} was asked for with another address")
    same
  end

  defp may_reset?(context, user) do
    case LoginService.password_login_problem(context, user) do
      nil ->
        true

      refusal ->
        Logger.info("No password reset for #{user.name}: it doesn't log in with a password (#{refusal.problem})")
        false
    end
  end

  # Counts a link of the account; false (not counted) if it had 3 within the hour already
  defp counted?(context, user, now) do
    millis = DateTime.to_unix(now, :millisecond)
    counted = Agent.get_and_update(context.password_resets, &count(&1, :accounts, user.id, @mails_per_hour, millis))
    if not counted, do: Logger.info("No password reset for #{user.name}: #{@mails_per_hour} links within the hour")
    counted
  end

  defp count(counts, kind, key, most, now) do
    {so_far, counted} = Counts.of(Map.fetch!(counts, kind), key, now)

    if so_far >= most,
      do: {false, Map.put(counts, kind, counted)},
      else: {true, Map.put(counts, kind, Counts.add(counted, key, now))}
  end

  defp send_link(context, user, language, now) do
    token = Tokens.new_token()
    expires = DateTime.add(now, @valid_minutes * 60, :second)
    :ok = ResetStore.create(Tokens.token_hash(token), user.id, expires, now)
    language = Preferences.language_or(user.language, language)
    link = "#{context.config.public_url}/#/reset/#{token}"
    until = LoginService.time_for(expires, user.time_zone)

    case context.mailer.(Mails.password_reset(user.email, user.name, link, @valid_minutes, until, language)) do
      :ok ->
        true

      {:error, reason} ->
        Logger.warning("Could not send the password reset link of #{user.name}: #{reason}")
        false
    end
  end

  @doc "What the link `token` shows: whose password it sets. `AccountProblemError` (404) if it doesn't work (any more)."
  @spec view(Context.t(), String.t(), DateTime.t()) :: ResetView.t()
  def view(%Context{} = context, token, now \\ DateTime.utc_now()) do
    %ResetView{name: linked!(context, token, now).name}
  end

  @doc """
  Sets `password` as the password of the link `token`'s account (the sign-up's rules: `AccountProblemError` 400, and the
  link still works). The link is used, every login of the account ends (its bridge keys too, and the ones begun with
  the old password that wait for their code), two-factor login stays, and a mail tells the account's address. It
  doesn't log in. `AccountProblemError` (404) for a link that doesn't work.
  """
  @spec reset(Context.t(), String.t(), String.t(), DateTime.t()) :: :ok
  def reset(%Context{} = context, token, password, now \\ DateTime.utc_now()) do
    user = linked!(context, token, now)

    case PasswordRules.problem(password, user.name, user.email) do
      nil -> :ok
      refusal -> AccountProblemError.raise!(400, refusal)
    end

    hash = PasswordHasher.hash(password)
    if ResetStore.use_link(Tokens.token_hash(token), hash, now) == nil, do: gone!()
    :ok = PendingLogins.forget(context.pending_logins, user.id)
    Logger.info("#{user.name} set a new password with a reset link: every login of the account ended")
    if user.email, do: tell_changed(context, user, now)
    :ok
  end

  defp tell_changed(context, user, now) do
    language = Preferences.language_or(user.language, Preferences.default_language())
    mail = Mails.password_changed(user.email, user.name, LoginService.time_for(now, user.time_zone), language)

    case context.mailer.(mail) do
      :ok -> :ok
      {:error, reason} -> Logger.warning("Could not tell #{user.name} about the new password: #{reason}")
    end
  end

  # The account of the link `token` while it works and the account may reset its password; 404 otherwise
  defp linked!(context, token, now) do
    with id when is_binary(id) <- ResetStore.find(Tokens.token_hash(token), now),
         %User{} = user <- Users.find_active(id),
         nil <- LoginService.password_login_problem(context, user) do
      user
    else
      _ -> gone!()
    end
  end

  @spec gone!() :: no_return()
  defp gone!, do: AccountProblemError.raise!(404, :link_gone)

  @doc "Removes the links that ran out (`AccountCleanup`'s schedule runs it every few hours)."
  @spec clean_up() :: :ok
  def clean_up do
    removed = ResetStore.delete_expired()
    if removed > 0, do: Logger.info("Removed #{removed} password reset links that ran out")
    :ok
  end
end
