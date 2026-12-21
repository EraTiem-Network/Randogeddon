defmodule Randogeddon.Tracker.Accounts.Smtp do
  @moduledoc """
  Just enough SMTP for our mails (RFC 5321; Mail.kt's `SmtpClient`): EHLO, STARTTLS or TLS from the start, AUTH
  PLAIN, one recipient, a plain-text body in UTF-8 (base64, so no line or character is a problem). The server's
  certificate is checked against the settings' `host` (the system's CA certificates), so that has to be the name it
  was issued for; `address` can point elsewhere (where to connect).

  An error names the command (`MAIL FROM`, `RCPT TO`), never an address: it goes into the log.
  """

  alias Randogeddon.Tracker.Accounts.Mail
  alias Randogeddon.Tracker.Config.Mail, as: MailConfig

  defmodule Error do
    @moduledoc false
    defexception [:message]
  end

  @timeout_ms 30_000

  @doc """
  Sends `mail` from `from` through `config`'s server; `{:error, reason}` if it refused it or can't be reached.
  `timeout_ms`: for connecting and for each answer.
  """
  @spec send(MailConfig.t(), String.t(), Mail.t(), pos_integer()) :: :ok | {:error, String.t()}
  def send(%MailConfig{} = config, from, %Mail{} = mail, timeout_ms \\ @timeout_ms) do
    # The addresses are checked before; a line break or a bracket would end the command or the header here
    if Enum.any?([from, mail.to], &String.match?(&1, ~r/[\r\n<>]/)) do
      {:error, "An address with a line break or an angle bracket"}
    else
      transmit(config, from, mail, timeout_ms)
    end
  end

  defp transmit(config, from, mail, timeout_ms) do
    target = if String.trim(config.address) == "", do: config.host, else: config.address
    options = [:binary, active: false, packet: :line]

    case :gen_tcp.connect(String.to_charlist(target), config.port, options, timeout_ms) do
      {:ok, socket} ->
        connection = {:gen_tcp, socket, timeout_ms}

        try do
          connection = if config.security == :tls, do: tls(connection, config), else: connection
          conversation(connection, config, from, mail)
        rescue
          error in Error -> {:error, error.message}
        after
          :gen_tcp.close(socket)
        end

      {:error, reason} ->
        {:error, "#{target}:#{config.port}: #{:inet.format_error(reason)}"}
    end
  end

  defp conversation(connection, config, from, mail) do
    _greeting = reply(connection, [220])
    capabilities = ehlo(connection)
    {connection, capabilities} = starttls(connection, config, capabilities)
    :ok = login(connection, config, capabilities)
    # Not shown in the error (it goes into the log): the addresses
    _ = command(connection, "MAIL FROM:<#{from}>", [250], "MAIL FROM")
    _ = command(connection, "RCPT TO:<#{mail.to}>", [250, 251], "RCPT TO")
    _ = command(connection, "DATA", [354])
    :ok = write(connection, message(from, mail))
    _ = command(connection, ".", [250])

    :ok = quit(connection)
    close(connection)
  end

  # The mail went out with the "."; a server that answers QUIT badly doesn't change that
  defp quit(connection) do
    _ = command(connection, "QUIT", [221])
    :ok
  rescue
    Error -> :ok
  end

  defp starttls(connection, %MailConfig{security: :starttls} = config, capabilities) do
    if not Enum.any?(capabilities, &(String.upcase(&1) == "STARTTLS")) do
      raise Error, "#{config.host} doesn't offer STARTTLS"
    end

    _ = command(connection, "STARTTLS", [220])
    connection = tls(connection, config)
    {connection, ehlo(connection)}
  end

  defp starttls(connection, _config, capabilities), do: {connection, capabilities}

  defp login(connection, %MailConfig{user: user} = config, capabilities) do
    if String.trim(user) == "", do: :ok, else: authenticate(connection, config, capabilities)
  end

  defp authenticate(connection, config, capabilities) do
    offered = Enum.any?(capabilities, &(String.starts_with?(String.upcase(&1), "AUTH") and &1 =~ ~r/PLAIN/i))
    if not offered, do: raise(Error, "#{config.host} doesn't offer AUTH PLAIN")
    plain = Base.encode64("\0#{config.user}\0#{config.password}")
    _ = command(connection, "AUTH PLAIN #{plain}", [235], "AUTH PLAIN ***")
    :ok
  end

  # TLS over the connection, checking the certificate against the host's name
  defp tls({:gen_tcp, socket, timeout_ms}, config) do
    host = String.to_charlist(config.host)

    options = [
      verify: :verify_peer,
      cacerts: :public_key.cacerts_get(),
      server_name_indication: host,
      customize_hostname_check: [match_fun: :public_key.pkix_verify_hostname_match_fun(:https)],
      mode: :binary,
      active: false,
      packet: :line
    ]

    case :ssl.connect(socket, options, timeout_ms) do
      {:ok, secure} -> {:ssl, secure, timeout_ms}
      {:error, reason} -> raise Error, "TLS with #{config.host}: #{inspect(reason)}"
    end
  end

  defp tls(connection, _config), do: connection

  # EHLO; the server's capabilities (one per line of its answer, after the greeting line)
  defp ehlo(connection), do: connection |> command("EHLO randogeddon", [250]) |> Enum.drop(1)

  defp command(connection, line, expected, shown \\ nil) do
    write(connection, line <> "\r\n")
    reply(connection, expected)
  rescue
    error in Error -> reraise Error, [message: "#{shown || line}: #{error.message}"], __STACKTRACE__
  end

  defp write({:gen_tcp, socket, _timeout}, text), do: sent(:gen_tcp.send(socket, text))
  defp write({:ssl, socket, _timeout}, text), do: sent(:ssl.send(socket, text))

  defp sent(:ok), do: :ok
  defp sent({:error, reason}), do: raise(Error, "could not write to the mail server: #{inspect(reason)}")

  # One answer (several lines while they read `250-…`); its text lines
  defp reply(connection, expected) do
    lines = read_reply(connection, [])
    code = lines |> List.last() |> String.slice(0, 3) |> Integer.parse()

    case code do
      {number, ""} when is_integer(number) ->
        if number in expected, do: Enum.map(lines, &String.slice(&1, 4..-1//1)), else: refused(lines)

      _ ->
        refused(lines)
    end
  end

  @spec refused([String.t()]) :: no_return()
  defp refused(lines), do: raise(Error, "the mail server answered: #{Enum.join(lines, " ")}")

  defp read_reply(connection, lines) do
    line = read_line(connection)
    lines = lines ++ [line]
    if String.length(line) < 4 or String.at(line, 3) != "-", do: lines, else: read_reply(connection, lines)
  end

  defp read_line({module, socket, timeout_ms}) do
    case module.recv(socket, 0, timeout_ms) do
      {:ok, line} -> line |> String.trim_trailing("\n") |> String.trim_trailing("\r")
      {:error, :closed} -> raise Error, "the mail server closed the connection"
      {:error, reason} -> raise Error, "could not read from the mail server: #{inspect(reason)}"
    end
  end

  defp close({:ssl, socket, _timeout}) do
    _ = :ssl.close(socket)
    :ok
  end

  defp close(_connection), do: :ok

  @doc """
  The mail with its headers, ready for DATA (CRLF line ends; the base64 lines never start with a dot). `now`: its
  date.
  """
  @spec message(String.t(), Mail.t(), DateTime.t()) :: String.t()
  def message(from, %Mail{} = mail, now \\ DateTime.utc_now()) do
    domain =
      case String.split(from, "@", parts: 2) do
        [_local, domain] -> domain
        [_none] -> "randogeddon"
      end

    text = mail.text |> String.replace("\r\n", "\n") |> String.replace("\n", "\r\n")

    Enum.join(
      [
        "Date: #{rfc_1123(now)}",
        "From: Randogeddon <#{from}>",
        "To: <#{mail.to}>",
        "Subject: #{encoded_word(mail.subject)}",
        "Message-ID: <#{Ecto.UUID.generate()}@#{domain}>",
        "MIME-Version: 1.0",
        "Content-Type: text/plain; charset=UTF-8",
        "Content-Transfer-Encoding: base64",
        "",
        mime_base64(text),
        ""
      ],
      "\r\n"
    )
  end

  @doc "A header value as it is if plain ASCII, as an RFC 2047 encoded word otherwise."
  @spec encoded_word(String.t()) :: String.t()
  def encoded_word(text) do
    if String.match?(text, ~r/\A[\x20-\x7E]*\z/), do: text, else: "=?UTF-8?B?#{Base.encode64(text)}?="
  end

  # Java's RFC_1123_DATE_TIME in UTC: `Fri, 13 Nov 2026 10:00:00 GMT` (the day without a leading zero)
  defp rfc_1123(now) do
    utc = DateTime.shift_zone!(now, "Etc/UTC")
    Calendar.strftime(utc, "%a, ") <> "#{utc.day}" <> Calendar.strftime(utc, " %b %Y %H:%M:%S GMT")
  end

  # Java's MIME encoder: base64 in lines of 76 characters, CRLF between them
  defp mime_base64(text) do
    text
    |> Base.encode64()
    |> String.codepoints()
    |> Enum.chunk_every(76)
    |> Enum.map_join("\r\n", &Enum.join/1)
  end
end
