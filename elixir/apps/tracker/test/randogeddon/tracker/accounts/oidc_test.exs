defmodule Randogeddon.Tracker.Accounts.OidcTest do
  # OidcTest.kt: ID tokens and back-channel logout tokens checked, the keys, PKCE, the discovery document
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Accounts.Oidc
  alias Randogeddon.Tracker.Accounts.Oidc.Logout
  alias Randogeddon.Tracker.Accounts.OidcError

  @issuer "https://auth.example.org/application/o/randogeddon/"
  @now ~U[2026-11-13 12:00:00Z]
  @logout_event ~s("events":{"http://schemas.openid.net/event/backchannel-logout":{}})

  setup_all do
    {:ok, key: rsa_key(), other: rsa_key()}
  end

  defp rsa_key, do: :public_key.generate_key({:rsa, 2048, 65_537})

  defp b64(bytes), do: Base.url_encode64(bytes, padding: false)

  defp jwks(keys) do
    entries =
      Enum.map(keys, fn {kid, private} ->
        # RSAPrivateKey: version, modulus, publicExponent, …
        n = private |> elem(2) |> :binary.encode_unsigned() |> b64()
        e = private |> elem(3) |> :binary.encode_unsigned() |> b64()
        ~s({"kty":"RSA","kid":"#{kid}","use":"sig","alg":"RS256","n":"#{n}","e":"#{e}"})
      end)

    ~s({"keys":[#{Enum.join(entries, ",")}]})
  end

  defp token(signer, claims, options \\ []) do
    alg = Keyword.get(options, :alg, "RS256")
    kid = Keyword.get(options, :kid, "k1")
    head = b64(~s({"alg":"#{alg}","kid":"#{kid}","typ":"JWT"}))
    body = b64(claims)
    signature = :public_key.sign("#{head}.#{body}", :sha256, signer)
    "#{head}.#{body}.#{b64(signature)}"
  end

  defp claims(options \\ []) do
    iss = Keyword.get(options, :iss, @issuer)
    aud = Keyword.get(options, :aud, ~s("randogeddon"))
    exp = Keyword.get(options, :exp, DateTime.to_unix(@now) + 300)
    nonce = Keyword.get(options, :nonce, "n-1")

    ~s({"iss":"#{iss}","aud":#{aud},"exp":#{exp},"nonce":"#{nonce}","sub":"abc123","email":"ada@example.org",) <>
      ~s("email_verified":true,"preferred_username":"ada","name":"Ada","groups":["randogeddon-administrators","infra"]})
  end

  defp verify(token, key),
    do: Oidc.verify_id_token(token, Oidc.rsa_keys(jwks([{"k1", key}])), @issuer, "randogeddon", "n-1", @now)

  test "a signed token for this client and login is read", %{key: key} do
    identity = verify(token(key, claims()), key)
    assert identity.subject == "abc123"
    assert identity.email == "ada@example.org"
    assert identity.email_verified
    assert identity.preferred_username == "ada"
    assert identity.groups == ["randogeddon-administrators", "infra"]
    # The audience may be a list
    assert verify(token(key, claims(aud: ~s(["other","randogeddon"]))), key).subject == "abc123"
  end

  test "a forged, foreign, expired or replayed token is refused", %{key: key, other: other} do
    now = DateTime.to_unix(@now)
    assert_raise OidcError, fn -> verify(token(other, claims()), key) end
    assert_raise OidcError, fn -> verify(token(key, claims(), kid: "unknown"), key) end
    assert_raise OidcError, fn -> verify(token(key, claims(), alg: "none"), key) end
    assert_raise OidcError, fn -> verify(token(key, claims(iss: "https://evil.example.org/")), key) end
    assert_raise OidcError, fn -> verify(token(key, claims(aud: ~s("someone-else"))), key) end
    assert_raise OidcError, fn -> verify(token(key, claims(exp: now - 120)), key) end
    assert_raise OidcError, fn -> verify(token(key, claims(nonce: "n-2")), key) end
    assert_raise OidcError, fn -> verify("not.a-token", key) end
    # A minute of clock skew is fine
    assert verify(token(key, claims(exp: now - 30)), key).subject == "abc123"
  end

  test "the keys come from the JWKS by their kid", %{key: key, other: other} do
    keys = Oidc.rsa_keys(jwks([{"k1", key}, {"k2", other}]))
    assert keys |> Map.keys() |> Enum.sort() == ["k1", "k2"]
    token = token(other, claims(), kid: "k2")
    assert Oidc.verify_id_token(token, keys, @issuer, "randogeddon", "n-1", @now).subject == "abc123"
  end

  test "the PKCE challenge is RFC 7636's" do
    assert Oidc.pkce_challenge("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk") ==
             "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
  end

  defp logout_claims(options \\ []) do
    iat = Keyword.get(options, :iat, DateTime.to_unix(@now) - 5)
    extra = Keyword.get(options, :extra, ~s(,"sub":"abc123","sid":"s-9"))
    ~s({"iss":"#{@issuer}","aud":"randogeddon","iat":#{iat},"jti":"j-1",#{@logout_event}#{extra}})
  end

  defp logout(token, key),
    do: Oidc.verify_logout_token(token, Oidc.rsa_keys(jwks([{"k1", key}])), @issuer, "randogeddon", @now)

  test "a back-channel logout token names the person and their session", %{key: key} do
    assert logout(token(key, logout_claims()), key) == %Logout{subject: "abc123", session_id: "s-9"}
    only_session = token(key, logout_claims(extra: ~s(,"sid":"s-9")))
    assert logout(only_session, key) == %Logout{subject: nil, session_id: "s-9"}
  end

  test "a logout token that isn't one, or not for this client, is refused", %{key: key, other: other} do
    now = DateTime.to_unix(@now)
    # An ID token (a nonce, no logout event) can't pass as one
    assert_raise OidcError, fn -> logout(token(key, claims()), key) end
    with_nonce = logout_claims(extra: ~s(,"sub":"abc123","nonce":"n-1"))
    assert_raise OidcError, fn -> logout(token(key, with_nonce), key) end
    # Neither person nor session
    assert_raise OidcError, fn -> logout(token(key, logout_claims(extra: "")), key) end
    # Too old, or from the future
    assert_raise OidcError, fn -> logout(token(key, logout_claims(iat: now - 3600)), key) end
    assert_raise OidcError, fn -> logout(token(key, logout_claims(iat: now + 3600)), key) end
    # Another key, another client
    assert_raise OidcError, fn -> logout(token(other, logout_claims()), key) end
    other_client = String.replace(logout_claims(), ~s("aud":"randogeddon"), ~s("aud":"other"))
    assert_raise OidcError, fn -> logout(token(key, other_client), key) end
  end

  test "the discovery document is the configured provider's, a trailing slash aside" do
    document = fn iss ->
      ~s({"issuer":"#{iss}","authorization_endpoint":"https://auth.example.org/authorize",) <>
        ~s("token_endpoint":"https://auth.example.org/token","jwks_uri":"https://auth.example.org/jwks"})
    end

    discovery = Oidc.discovery(document.(@issuer), @issuer)
    assert discovery.issuer == @issuer
    assert discovery.jwks == "https://auth.example.org/jwks"
    trimmed = String.trim_trailing(@issuer, "/")
    assert Oidc.discovery(document.(trimmed), @issuer).issuer == trimmed
    # Another issuer's document (its tokens would be checked against it), one without an endpoint, no JSON
    assert_raise OidcError, fn -> Oidc.discovery(document.("https://evil.example.org/"), @issuer) end
    assert_raise OidcError, fn -> Oidc.discovery(~s({"issuer":"#{@issuer}"}), @issuer) end
    assert_raise OidcError, fn -> Oidc.discovery("<html>", @issuer) end
  end

  test "the ID token's session is read", %{key: key} do
    with_session = String.replace(claims(), ~s("sub":), ~s("sid":"s-9","sub":))
    assert verify(token(key, with_session), key).session_id == "s-9"
    assert verify(token(key, claims()), key).session_id == nil
  end
end
