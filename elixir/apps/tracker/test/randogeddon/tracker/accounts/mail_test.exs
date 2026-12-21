defmodule Randogeddon.Tracker.Accounts.MailTest do
  # MailTest.kt: the message, and the conversation with a fake SMTP server (on :gen_tcp, in a process of its own)
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Accounts.Mail
  alias Randogeddon.Tracker.Accounts.Smtp
  alias Randogeddon.Tracker.Config.Mail, as: MailConfig

  test "the message has its headers, a UTF-8 subject as an encoded word, and the text in base64" do
    mail = %Mail{to: "bob@example.org", subject: "Grüße", text: "Hi Bob,\n\n.a line starting with a dot\n"}
    message = Smtp.message("randogeddon@example.org", mail, ~U[2026-11-13 10:00:00Z])
    [head, body] = String.split(message, "\r\n\r\n", parts: 2)
    assert String.contains?(head, "Date: Fri, 13 Nov 2026 10:00:00 GMT")
    assert String.contains?(head, "From: Randogeddon <randogeddon@example.org>")
    assert String.contains?(head, "To: <bob@example.org>")
    assert String.contains?(head, "Subject: =?UTF-8?B?R3LDvMOfZQ==?=")
    assert head =~ ~r/Message-ID: <[0-9a-f-]+@example.org>/
    text = body |> String.replace(["\r", "\n"], "") |> String.trim() |> Base.decode64!()
    assert text == "Hi Bob,\r\n\r\n.a line starting with a dot\r\n"
    assert Smtp.encoded_word("Plain") == "Plain"
  end

  # A fake SMTP server on a free port: answers each command, sends this test the conversation (the mail's data as
  # `DATA> …` lines) when the client is done; an empty one if no client came within `wait_ms`
  defp fake_server(answers, wait_ms \\ 5_000) do
    {:ok, listen} = :gen_tcp.listen(0, [:binary, packet: :line, active: false, reuseaddr: true, ip: {127, 0, 0, 1}])
    {:ok, port} = :inet.port(listen)
    test = self()

    {:ok, _pid} =
      Task.start(fn ->
        case :gen_tcp.accept(listen, wait_ms) do
          {:ok, socket} ->
            say(socket, "220 fake ESMTP")
            send(test, {:conversation, port, serve(socket, answers, false, [])})

          {:error, _reason} ->
            send(test, {:conversation, port, []})
        end
      end)

    port
  end

  defp serve(socket, answers, data, lines) do
    case :gen_tcp.recv(socket, 0, 5_000) do
      {:ok, line} -> answer(socket, answers, data, lines, String.trim_trailing(line, "\r\n"))
      {:error, _closed} -> Enum.reverse(lines)
    end
  end

  defp answer(socket, answers, true, lines, ".") do
    say(socket, "250 queued")
    serve(socket, answers, false, lines)
  end

  defp answer(socket, answers, true, lines, line), do: serve(socket, answers, true, ["DATA> " <> line | lines])

  defp answer(socket, answers, false, lines, line) do
    verb = line |> String.split(" ", parts: 2) |> hd() |> String.upcase()
    say(socket, Map.get(answers, verb) || Map.get(answers, line) || "250 ok")
    if verb == "QUIT", do: Enum.reverse([line | lines]), else: serve(socket, answers, verb == "DATA", [line | lines])
  end

  defp say(socket, text), do: :ok = :gen_tcp.send(socket, text <> "\r\n")

  defp conversation(port) do
    assert_receive {:conversation, ^port, lines}, 10_000
    lines
  end

  defp config(port, security, more \\ []),
    do: struct!(MailConfig, [host: "localhost", port: port, security: security] ++ more)

  test "sends through a server without TLS, logging in with AUTH PLAIN" do
    answers = %{
      "EHLO" => "250-fake\r\n250-AUTH LOGIN PLAIN\r\n250 8BITMIME",
      "AUTH" => "235 ok",
      "DATA" => "354 go",
      "QUIT" => "221 bye"
    }

    port = fake_server(answers)
    config = config(port, :none, user: "randogeddon@example.org", password: "secret")
    mail = %Mail{to: "bob@example.org", subject: "Hi", text: "Hello"}
    assert Smtp.send(config, "randogeddon@example.org", mail, 5_000) == :ok
    lines = conversation(port)

    plain = Base.encode64("\0randogeddon@example.org\0secret")

    assert lines |> Enum.reject(&String.starts_with?(&1, "DATA>")) |> Enum.take(5) == [
             "EHLO randogeddon",
             "AUTH PLAIN #{plain}",
             "MAIL FROM:<randogeddon@example.org>",
             "RCPT TO:<bob@example.org>",
             "DATA"
           ]

    assert "DATA> Subject: Hi" in lines
    assert List.last(lines) == "QUIT"
  end

  test "a refused recipient fails the mail, and a server without STARTTLS is refused" do
    refused = fake_server(%{"RCPT" => "550 no such user"})
    mail = %Mail{to: "nobody@example.org", subject: "Hi", text: "Hello"}
    assert {:error, error} = Smtp.send(config(refused, :none), "a@example.org", mail, 5_000)
    assert String.contains?(error, "550 no such user"), error
    # The error goes into the log: it names the command, not the address
    assert String.contains?(error, "RCPT TO") and not String.contains?(error, "nobody@example.org"), error
    _ = conversation(refused)

    plain_only = fake_server(%{})
    other = %Mail{to: "b@example.org", subject: "Hi", text: "Hello"}
    assert {:error, no_tls} = Smtp.send(config(plain_only, :starttls), "a@example.org", other, 5_000)
    assert String.contains?(no_tls, "STARTTLS"), no_tls
  end

  test "an address with a line break or an angle bracket is never sent to the mail server" do
    port = fake_server(%{}, 1_000)
    config = config(port, :none)

    broken = [
      "bob@example.org\r\nRCPT TO:<eve@example.org>",
      "bob@example.org>x",
      "<bob@example.org",
      "bob\n@example.org"
    ]

    for to <- broken do
      mail = %Mail{to: to, subject: "Hi", text: "Hello"}
      assert {:error, _reason} = Smtp.send(config, "a@example.org", mail, 5_000), inspect(to)
    end

    mail = %Mail{to: "b@example.org", subject: "Hi", text: "Hello"}
    assert {:error, _reason} = Smtp.send(config, "a@example.org>", mail, 5_000)
    # Refused before connecting: the server never heard a word
    assert conversation(port) == []
  end
end
