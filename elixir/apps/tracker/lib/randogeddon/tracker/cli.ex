defmodule Randogeddon.Tracker.Cli do
  @moduledoc """
  The host's commands, run in the tracker's container: `docker compose exec tracker randogeddon admins`. They use the
  same settings (the database, the gateway's data directory) as the running tracker, beside it, in a program of their
  own: the release's `bin/randogeddon` (rel/tracker/bin/randogeddon) starts it with `main/1`, or without a command the
  tracker itself. Passwords go to this terminal only, never to a log.

  A command's answer goes to stdout, why it couldn't be done to stderr; it ends with 0, 1 (not possible) or 2 (used
  wrongly).
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.DatabaseError
  alias Randogeddon.Core.DatabaseWait
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.Stores.LoginSessions
  alias Randogeddon.Core.Stores.Sessions
  alias Randogeddon.Core.Stores.SlotPasswords
  alias Randogeddon.Core.Stores.TwoFactor
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Tracker.Accounts.AccountRules
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.PasswordGenerator
  alias Randogeddon.Tracker.Accounts.PasswordHasher
  alias Randogeddon.Tracker.Accounts.SingleSignOn
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Logs
  alias Randogeddon.Tracker.Migrations
  alias Randogeddon.Tracker.State.Room
  alias Randogeddon.Tracker.Web.ProblemTexts

  @usage """
  Usage: randogeddon [command]
    (no command)              run the tracker
    logins --create <person>  a login for <person> right away (local use, the demo; people are invited otherwise)
    logins --reset <person>   a new password for <person>; their logins end
    admins                    who is an Administrator
    admins --create <person>  a new login for <person> as an Administrator (the first one; only with
                              ADMIN_PASSWORD_LOGIN=true, without single sign-on)
    admins --grant <person>   make <person> an Administrator (every session, the APWorlds, the users, the settings);
                              their logins end
    admins --revoke <person>  take it back
    admins --login <person>   a one-time login link (15 minutes) for the Administrator <person>, for when single sign-on
                              can't be reached; its login lasts a day
    admins --reset-2fa <person>  turn off <person>'s two-factor login (lost authenticator and recovery codes); their
                              logins end, an Administrator sets it up again at the next login
    sessions                  every session: its ID, seed and whether it is finished
    slots [--json] <session>  the slot passwords of a session's seed
  """

  # The commands' pool, and how long they wait for the database (it runs beside the tracker)
  @pool_size 2
  @database_wait 10_000

  @typedoc "What ends the program: 0 done, 1 not possible, 2 used wrongly."
  @type code :: 0 | 1 | 2

  @doc "Runs the command `args` with the environment's settings, then ends this program with its code."
  @spec main([String.t()]) :: no_return()
  def main(args) do
    # Only the command's answer: the log's lines (the schema, the connections) would bury it, or end up in its JSON
    Logs.setup(:none)
    :ok = :logger.set_primary_config(:level, :none)
    code = started(args, System.get_env())
    System.stop(code)
    Process.sleep(:infinity)
  end

  # Nothing of the tracker runs here but what the database needs
  defp started(args, env) do
    case command(args) do
      :help ->
        help()

      :usage ->
        usage()

      command ->
        {:ok, _apps} = Application.ensure_all_started([:ecto_sql, :postgrex])
        with_settings(env, &on_database(&1, command))
    end
  end

  defp with_settings(env, run) do
    case Config.from_env(env) do
      {:ok, config} -> run.(config)
      {:error, message} -> failed(message)
    end
  end

  # The schema brought up to date first, as the tracker's start does
  defp on_database(config, command) do
    {:ok, connect} = DatabaseConfig.connect(config.database)
    :ok = Repo.put_connect_options(Database.repo_options(connect, @pool_size))
    :ok = DatabaseWait.quiet()
    {:ok, pool} = Repo.start_link()

    code =
      with :ok <- Database.await_login(@database_wait),
           {:ok, _schema} <- Migrations.run(Migrations.connect_options(connect)) do
        guarded(command, config)
      else
        {:error, reason} -> failed(reason)
      end

    # Closed before the program ends: its end would end the pool first, and this process with it, said on stderr
    :ok = Supervisor.stop(pool)
    code
  end

  defp guarded(command, config) do
    run(command, config)
  rescue
    error in DatabaseError -> failed(error.message)
  end

  defp failed(message) do
    error("Failed: #{message}")
    1
  end

  @typedoc "A command as `command/1` reads it: what to do, and with whom."
  @type command :: atom() | {atom(), String.t()} | {:slots, String.t(), boolean()}

  @doc "The command `args` name; `:usage` for none of them."
  @spec command([String.t()]) :: command()
  def command(["logins", "--create", person]), do: {:create_login, person}
  def command(["logins", "--reset", person]), do: {:reset_login, person}
  def command(["admins"]), do: :admins
  def command(["admins", "--create", person]), do: {:create_admin, person}
  def command(["admins", "--grant", person]), do: {:grant, person}
  def command(["admins", "--revoke", person]), do: {:revoke, person}
  def command(["admins", "--login", person]), do: {:login_link, person}
  def command(["admins", "--reset-2fa", person]), do: {:reset_two_factor, person}
  def command(["sessions"]), do: :sessions
  def command(["slots", "--json", session]), do: {:slots, session, true}
  def command(["slots", session]), do: {:slots, session, false}
  def command([help | _rest]) when help in ["help", "--help", "-h"], do: :help
  def command(_args), do: :usage

  @doc "Does `command` on the database (the Repo runs); the code to end with."
  @spec run(command(), Config.t()) :: code()
  def run(:help, _config), do: help()
  def run(:usage, _config), do: usage()

  def run(:admins, config) do
    none = "No Administrators yet" <> if(password_administrators?(config), do: ": #{create_hint("<person>")}", else: "")

    case for(user <- Users.active(), user.administrator, do: user.name) do
      [] -> IO.puts(none)
      names -> IO.puts("Administrators: #{Enum.join(names, ", ")}")
    end

    0
  end

  def run(:sessions, _config) do
    case Sessions.all() do
      [] -> IO.puts("No sessions yet; every user can create one in the web app.")
      sessions -> list(sessions)
    end

    0
  end

  # With single sign-on, Administrators come from the provider's group alone, and the link is their way in while it is
  # away; without it only with the setting
  def run({:login_link, person}, %Config{oidc: oidc} = config) when oidc != nil do
    case Users.find_active_by_name(person) do
      %{administrator: false, name: name} -> refused("#{name} is no Administrator: players log in with their password.")
      _administrator_or_nobody -> administrator(:login_link, person, config)
    end
  end

  def run({action, person}, config) when action in [:create_admin, :grant, :login_link] do
    if password_administrators?(config), do: administrator(action, person, config), else: not_here(config)
  end

  def run({:create_login, person}, _config), do: create_login(person, false)

  def run({:reset_login, person}, _config) do
    known(person, "No login for '#{person}'. People are invited in the web app.", fn user ->
      password = PasswordGenerator.generate()
      :ok = Users.set_password(user.id, PasswordHasher.hash(password))
      print_login(user.name, password)
      IO.puts("#{user.name}'s previous logins have ended.")
    end)
  end

  def run({:revoke, person}, _config) do
    known(person, no_login_to_grant(person), fn user ->
      :ok = Users.set_admin(user.id, false)
      IO.puts("#{user.name} is no Administrator any more.")
    end)
  end

  # Their browser logins end, so none of them (made with the second factor or not) becomes one that may act as an
  # Administrator once it is set up again
  def run({:reset_two_factor, person}, _config) do
    known(person, "No login for '#{person}'.", fn user ->
      :ok = TwoFactor.disable(user.id)
      _ended = LoginSessions.delete_others(user.id, LoginService.browser_methods())
      again = if user.administrator, do: "they set it up again at their next login", else: "they can set it up again"
      IO.puts("#{user.name}'s two-factor login is off and their logins have ended; #{again}.")
    end)
  end

  def run({:slots, id, json}, config) do
    path = Path.join([config.data_dir, "sessions", id, "room.json"])

    case Room.read(path) do
      nil ->
        refused("No seed for #{id} yet (#{path} is missing; its game server writes it when it starts)")

      %Room{seed_name: nil} ->
        1

      %Room{seed_name: seed} = room ->
        names = Enum.map(Room.players(room), & &1.name)
        # A seed from before Phase 4 gets its bare session here (s-<seed>); the panel's sessions have theirs
        passwords = SlotPasswords.ensure(seed, names, &PasswordGenerator.generate/0, create: true)
        print_slots(id, seed, Enum.sort(passwords), json)
        0
    end
  end

  defp administrator(:create_admin, person, _config), do: create_login(person, true)

  # Their browser logins end: one made before (with a password only, say) doesn't act as an Administrator's
  defp administrator(:grant, person, _config) do
    known(person, no_login_to_grant(person), fn user ->
      :ok = Users.set_admin(user.id, true)
      _ended = LoginSessions.delete_others(user.id, LoginService.browser_methods())
      IO.puts("#{user.name} is an Administrator now; their logins have ended.")
    end)
  end

  defp administrator(:login_link, person, config) do
    known(person, "No login for '#{person}'.", fn user ->
      IO.puts("A login link for #{user.name} (once, for 15 minutes):")
      IO.puts(SingleSignOn.create_login_link(config.public_url, user))
    end)
  end

  # A login without an invitation: the first Administrator, or a player of the local demo
  defp create_login(person, admin) do
    refusal = AccountRules.name_problem(person)
    user = if refusal == nil, do: Users.find_active_by_name(person)

    cond do
      refusal != nil ->
        error("Name: #{ProblemTexts.text("en", refusal)}")
        2

      user != nil ->
        hint = if admin, do: " An Administrator: randogeddon admins --grant #{user.name}", else: ""
        refused("#{user.name} has a login already.#{hint}")

      true ->
        created(person, admin)
    end
  end

  defp created(person, admin) do
    password = PasswordGenerator.generate()
    user = Users.create(person, PasswordHasher.hash(password), DateTime.utc_now(), nil)
    :ok = if admin, do: Users.set_admin(user.id, true), else: :ok
    print_login(user.name, password)
    if admin, do: IO.puts("#{user.name} is an Administrator.")
    0
  end

  defp known(person, missing, act) do
    case Users.find_active_by_name(person) do
      nil ->
        refused(missing)

      user ->
        act.(user)
        0
    end
  end

  defp no_login_to_grant(person), do: "No login for '#{person}'. A new Administrator: #{create_hint(person)}"
  defp create_hint(person), do: "randogeddon admins --create #{person}"

  # Whether Administrators log in with their password here: no single sign-on, and ADMIN_PASSWORD_LOGIN=true
  defp password_administrators?(config), do: config.oidc == nil and config.admin_password_login

  # With single sign-on Administrators aren't made here. Without it and without ADMIN_PASSWORD_LOGIN there are none
  defp not_here(%Config{oidc: nil}) do
    refused(
      "Administrators come from single sign-on (OIDC_ISSUER), or from ADMIN_PASSWORD_LOGIN=true for local testing " <>
        "(never on a public server). --revoke still takes the flag here."
    )
  end

  defp not_here(%Config{oidc: oidc}) do
    refused(
      "Administrators come from #{oidc.name} alone: add the person to its group #{oidc.admin_group} " <>
        "(they log in through #{oidc.name}, with their second factor there). --revoke still takes the flag here."
    )
  end

  # ------------------------------------------------------------------------------------------------------ the output

  defp print_login(name, password) do
    width = max(8, String.length(name))
    IO.puts(String.pad_trailing("Username", width) <> "  Password")
    IO.puts(String.pad_trailing(name, width) <> "  " <> password)
    IO.puts("")
    IO.puts("These passwords are shown only now; hand them to the players. Stored are only their hashes.")
  end

  defp list(sessions) do
    width = sessions |> Enum.map(&String.length(&1.id)) |> Enum.max() |> max(7)
    IO.puts(String.pad_trailing("Session", width) <> String.pad_trailing("  Seed", 24) <> "  Finished")

    Enum.each(sessions, fn session ->
      finished = if session.finished_at, do: "#{NaiveDateTime.to_iso8601(session.finished_at)}Z", else: "no"
      seed = String.pad_trailing(session.seed_name, 22)
      IO.puts("#{String.pad_trailing(session.id, width)}  #{seed}  #{finished}")
    end)
  end

  defp print_slots(id, seed, passwords, true),
    do: IO.puts(JSON.encode!(%{"session" => id, "seed" => seed, "slots" => Map.new(passwords)}))

  defp print_slots(id, seed, passwords, false) do
    width = passwords |> Enum.map(fn {slot, _password} -> String.length(slot) end) |> Enum.max(fn -> 0 end) |> max(4)
    IO.puts("Session #{id}, seed #{seed}")
    IO.puts(String.pad_trailing("Slot", width) <> "  Password")
    Enum.each(passwords, fn {slot, password} -> IO.puts(String.pad_trailing(slot, width) <> "  " <> password) end)
  end

  defp help do
    IO.write(@usage)
    0
  end

  defp usage do
    IO.write(:stderr, @usage)
    2
  end

  defp refused(message) do
    error(message)
    1
  end

  defp error(message), do: IO.puts(:stderr, message)
end
