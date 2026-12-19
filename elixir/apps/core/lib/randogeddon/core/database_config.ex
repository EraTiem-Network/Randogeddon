defmodule Randogeddon.Core.DatabaseConfig do
  @moduledoc """
  Where PostgreSQL is: `DB_URL`, `DB_USER`, `DB_PASSWORD` (Database.kt's `DatabaseConfig`). The password is never in
  `inspect` (and so never in a log or a crash report of a process holding it).

  `DB_URL` in the JDBC form the Kotlin programs take (`jdbc:postgresql://host:port/database?...`) or as a plain
  `postgresql://` URL. One host only (PostgreSQL's JDBC driver takes several, Postgrex here doesn't). Of its parameters
  `sslmode`, `ApplicationName` and `connectTimeout` are taken; any other is named in the start's log and left out. The
  login is always `DB_USER` and `DB_PASSWORD`: one in the URL is left out too.

  `sslmode` as Postgrex can do it: `disable` and `allow` without TLS; `prefer` without TLS as well (Postgrex can't fall
  back from TLS to none: the start warns); `require` with TLS, the server's certificate not checked (as libpq);
  `verify-ca` checked against the system's certificates, not its name; `verify-full` checked with its name.
  """

  alias Randogeddon.Core.Parsing

  @derive {Inspect, except: [:password]}
  @enforce_keys [:url, :user, :password]
  defstruct [:url, :user, :password]

  @type t :: %__MODULE__{url: String.t(), user: String.t(), password: String.t()}

  @ssl_modes ~w(disable allow prefer require verify-ca verify-full)
  # A connection's setup within this, unless DB_URL says otherwise (Database.kt: the driver's connectTimeout)
  @connect_timeout_seconds 10

  defmodule Connect do
    @moduledoc "`DB_URL` read, with `DB_USER` and `DB_PASSWORD`: what a connection is made with."

    @derive {Inspect, except: [:password]}
    @enforce_keys [:host, :port, :database, :user, :password]
    defstruct [
      :host,
      :port,
      :database,
      :user,
      :password,
      ssl_mode: nil,
      application_name: nil,
      connect_timeout: nil,
      ignored: []
    ]

    @type t :: %__MODULE__{
            host: String.t(),
            port: 1..65_535,
            database: String.t(),
            user: String.t(),
            password: String.t(),
            ssl_mode: String.t() | nil,
            application_name: String.t() | nil,
            connect_timeout: pos_integer() | nil,
            ignored: [String.t()]
          }
  end

  @doc "`DB_URL` read; why it can't be used else."
  @spec connect(t()) :: {:ok, Connect.t()} | {:error, String.t()}
  def connect(%__MODULE__{} = config) do
    url = config.url |> String.trim() |> String.replace_prefix("jdbc:", "")

    with {:ok, rest} <- without_scheme(url),
         {authority, path, query} = parts(rest),
         {login?, host_port} = without_login(authority),
         :ok <- one_host(host_port),
         {:ok, host, port} <- host_and_port(host_port),
         {:ok, database} <- database(path, config.user),
         {:ok, params} <- query_params(query),
         initial = %Connect{
           host: host,
           port: port,
           database: database,
           user: config.user,
           password: config.password,
           ignored: if(login?, do: ["(the URL's login)"], else: [])
         },
         {:ok, connect} <- take_params(params, initial) do
      {:ok, %{connect | ignored: Enum.reverse(connect.ignored)}}
    end
  end

  @doc """
  The options Postgrex connects with (`hostname`, `port`, `database`, `username`, `password`, `ssl`, `connect_timeout`
  and the `application_name` parameter). Never logged: the password is among them.
  """
  @spec postgrex_options(Connect.t()) :: keyword()
  def postgrex_options(%Connect{} = connect) do
    [
      hostname: connect.host,
      port: connect.port,
      database: connect.database,
      username: connect.user,
      password: connect.password,
      ssl: ssl(connect.ssl_mode),
      connect_timeout: (connect.connect_timeout || @connect_timeout_seconds) * 1000,
      parameters: if(connect.application_name, do: [application_name: connect.application_name], else: [])
    ]
  end

  defp without_scheme(url) do
    case Enum.find(["postgresql://", "postgres://"], &String.starts_with?(url, &1)) do
      nil -> {:error, "DB_URL: not a PostgreSQL URL (jdbc:postgresql://host:port/database)"}
      scheme -> {:ok, String.replace_prefix(url, scheme, "")}
    end
  end

  defp parts(rest) do
    [before_query | query] = String.split(rest, "?", parts: 2)
    [authority | path] = String.split(before_query, "/", parts: 2)
    {authority, Enum.join(path), Enum.join(query)}
  end

  defp without_login(authority) do
    case String.split(authority, "@") do
      [host_port] -> {false, host_port}
      parts -> {true, List.last(parts)}
    end
  end

  defp one_host(host_port) do
    if String.contains?(host_port, ","), do: {:error, "DB_URL: more than one host isn't supported"}, else: :ok
  end

  defp host_and_port("[" <> bracketed) do
    case String.split(bracketed, "]", parts: 2) do
      [host, ""] -> with_port(host, "")
      [host, ":" <> port] -> with_port(host, port)
      _ -> {:error, "DB_URL: the host isn't readable"}
    end
  end

  defp host_and_port(host_port) do
    case String.split(host_port, ":") do
      [host] -> with_port(host, "")
      [host, port] -> with_port(host, port)
      _ -> {:error, "DB_URL: the host isn't readable (an IPv6 address goes in brackets)"}
    end
  end

  defp with_port(host, port) do
    host = if host == "", do: "localhost", else: host

    case {port, Parsing.int_or_nil(port)} do
      {"", _} -> {:ok, host, 5432}
      {_, number} when is_integer(number) and number in 1..65_535 -> {:ok, host, number}
      _ -> {:error, "DB_URL: the port isn't a number"}
    end
  end

  # The database is the user's name when the URL names none, as PostgreSQL's
  # (a `%` not followed by two hex digits is refused here: this Elixir's `URI.decode/1` keeps it as it is)
  defp database(path, user) do
    cond do
      Regex.match?(~r/%(?![0-9A-Fa-f]{2})/, path) -> {:error, "DB_URL: the database's name isn't readable"}
      path == "" -> {:ok, user}
      true -> {:ok, URI.decode(path)}
    end
  end

  defp query_params(""), do: {:ok, []}

  defp query_params(query) do
    {:ok, query |> URI.query_decoder() |> Enum.to_list()}
  rescue
    ArgumentError -> {:error, "DB_URL: its parameters aren't readable"}
  end

  defp take_params(params, initial) do
    Enum.reduce_while(params, {:ok, initial}, fn {key, value}, {:ok, connect} ->
      case take_param(key, value, connect) do
        {:ok, connect} -> {:cont, {:ok, connect}}
        error -> {:halt, error}
      end
    end)
  end

  defp take_param("sslmode", value, connect) do
    if value in @ssl_modes do
      {:ok, %{connect | ssl_mode: value}}
    else
      {:error, "DB_URL: sslmode=#{value} is none of #{@ssl_modes |> Enum.sort() |> Enum.join(", ")}"}
    end
  end

  defp take_param(key, value, connect) when key in ["ApplicationName", "applicationName"],
    do: {:ok, %{connect | application_name: value}}

  # In seconds; 0 (the driver's "no limit") is the default here
  defp take_param("connectTimeout", value, connect) do
    case Parsing.int_or_nil(value) do
      0 -> {:ok, %{connect | connect_timeout: nil}}
      seconds when is_integer(seconds) and seconds > 0 -> {:ok, %{connect | connect_timeout: seconds}}
      _ -> {:error, "DB_URL: connectTimeout=#{value} is not a number of seconds"}
    end
  end

  # Only its name: a value can be a secret (a password in the URL)
  defp take_param(key, _value, connect), do: {:ok, %{connect | ignored: [key | connect.ignored]}}

  defp ssl(mode) when mode in [nil, "disable", "allow", "prefer"], do: false
  defp ssl("require"), do: [verify: :verify_none]

  defp ssl("verify-ca"),
    do: [verify: :verify_peer, cacerts: :public_key.cacerts_get(), server_name_indication: :disable]

  defp ssl("verify-full"), do: true
end
