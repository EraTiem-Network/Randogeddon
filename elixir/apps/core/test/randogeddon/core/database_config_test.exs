defmodule Randogeddon.Core.DatabaseConfigTest do
  # DB_URL in the JDBC form the Kotlin programs take, or a plain postgresql:// URL, as Postgrex's options
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig

  defp connect(url), do: DatabaseConfig.connect(%DatabaseConfig{url: url, user: "gw", password: "pw"})

  test "a JDBC URL" do
    {:ok, c} = connect("jdbc:postgresql://postgres:5433/randogeddon")
    assert {c.host, c.port, c.database, c.user, c.password} == {"postgres", 5433, "randogeddon", "gw", "pw"}
    assert {c.ssl_mode, c.application_name, c.connect_timeout, c.ignored} == {nil, nil, nil, []}
    # The port and the database are optional (the database: the user's name, as PostgreSQL's)
    {:ok, short} = connect("jdbc:postgresql://db.internal/")
    assert {short.host, short.port, short.database} == {"db.internal", 5432, "gw"}
    {:ok, bare} = connect("  jdbc:postgresql://db  ")
    assert {bare.host, bare.port, bare.database} == {"db", 5432, "gw"}
  end

  test "the URL's parameters: three taken, the others named and left out" do
    {:ok, c} =
      connect(
        "jdbc:postgresql://db:5432/rg?sslmode=require&ApplicationName=gateway&connectTimeout=5&user=other&password=x"
      )

    assert {c.ssl_mode, c.application_name, c.connect_timeout} == {"require", "gateway", 5}
    # The login is DB_USER and DB_PASSWORD's: one in the URL is left out (named, never its value)
    assert {c.user, c.password} == {"gw", "pw"}
    assert c.ignored == ["user", "password"]
    {:ok, zero} = connect("jdbc:postgresql://db/rg?connectTimeout=0&applicationName=gw")
    assert {zero.connect_timeout, zero.application_name} == {nil, "gw"}
  end

  test "a plain postgresql:// URL too" do
    {:ok, c} = connect("postgresql://someone:secret@[::1]:6543/rg%20test")
    assert {c.host, c.port, c.database, c.user, c.password} == {"::1", 6543, "rg test", "gw", "pw"}
    assert c.ignored == ["(the URL's login)"]
    assert {:ok, %{database: "rg"}} = connect("postgres://db/rg")
    assert {:ok, %{host: "localhost"}} = connect("postgresql:///rg")
  end

  test "a URL that doesn't work here stops the start" do
    for url <- [
          "jdbc:mysql://db/rg",
          "db:5432/rg",
          "jdbc:postgresql://db:port/rg",
          "jdbc:postgresql://db:70000/rg",
          "jdbc:postgresql://a:5432,b:5432/rg",
          "jdbc:postgresql://fd00::1/rg",
          "jdbc:postgresql://db/rg%zz",
          "jdbc:postgresql://db/rg?sslmode=sometimes",
          "jdbc:postgresql://db/rg?connectTimeout=soon",
          "jdbc:postgresql://db/rg?connectTimeout=-1"
        ] do
      assert {:error, "DB_URL: " <> _} = connect(url), url
    end
  end

  test "Postgrex's options, with the programs' time limits" do
    {:ok, c} = connect("jdbc:postgresql://db:5433/rg?ApplicationName=gateway&sslmode=verify-full")
    options = Database.repo_options(c, 3)
    assert options[:hostname] == "db"
    assert options[:port] == 5433
    assert options[:database] == "rg"
    assert options[:username] == "gw"
    assert options[:password] == "pw"
    assert options[:ssl] == true
    assert options[:connect_timeout] == 10_000
    assert options[:pool_size] == 3
    assert options[:log] == false

    assert options[:parameters] == [
             statement_timeout: "20s",
             lock_timeout: "5s",
             idle_in_transaction_session_timeout: "60s",
             TimeZone: "UTC",
             application_name: "gateway"
           ]

    for {mode, ssl} <- [{"disable", false}, {"allow", false}, {"prefer", false}, {"require", [verify: :verify_none]}] do
      {:ok, c} = connect("jdbc:postgresql://db/rg?sslmode=#{mode}&connectTimeout=3")
      assert DatabaseConfig.postgrex_options(c)[:ssl] == ssl, mode
      assert DatabaseConfig.postgrex_options(c)[:connect_timeout] == 3000
    end
  end

  test "the password is never in inspect" do
    config = %DatabaseConfig{url: "jdbc:postgresql://db/rg", user: "gw", password: "db-secret"}
    {:ok, c} = DatabaseConfig.connect(config)
    text = inspect(config) <> inspect(c)
    refute text =~ "db-secret"
    assert text =~ "gw"
  end
end
