defmodule Randogeddon.Tracker.Accounts.Oidc do
  @moduledoc """
  OpenID Connect by hand (Oidc.kt), as the Kotlin tracker does it: the PKCE challenge, the provider's RSA keys from its
  JWKS, ID tokens and back-channel logout tokens checked (RS256 by the key's `kid`, with Erlang's `:public_key`), the
  discovery document read. Whatever fails raises `OidcError` with why (for the log; the person sees a plain "the
  login didn't work"). `OidcClient` fetches what these read.
  """

  alias Randogeddon.Tracker.Accounts.OidcError

  # Clocks of the provider and of this server may differ a little; how old a logout token may be
  @clock_skew_seconds 60
  @logout_max_age_seconds 5 * 60

  # The event a back-channel logout token carries (OpenID Connect Back-Channel Logout 1.0)
  @logout_event "http://schemas.openid.net/event/backchannel-logout"

  @type rsa_key :: {:RSAPublicKey, pos_integer(), pos_integer()}

  defmodule Identity do
    @moduledoc """
    What a login through the provider tells about the person (Oidc.kt's `OidcIdentity`): who they are there, and their
    groups; `session_id` the login's session at the provider (`sid`), for its back-channel logout.
    """

    @enforce_keys [:subject]
    defstruct [
      :subject,
      email: nil,
      email_verified: false,
      preferred_username: nil,
      name: nil,
      groups: [],
      session_id: nil
    ]

    @type t :: %__MODULE__{
            subject: String.t(),
            email: String.t() | nil,
            email_verified: boolean(),
            preferred_username: String.t() | nil,
            name: String.t() | nil,
            groups: [String.t()],
            session_id: String.t() | nil
          }
  end

  defmodule Logout do
    @moduledoc "A back-channel logout from the provider: its person and/or its session, at least one (`OidcLogout`)."

    defstruct [:subject, :session_id]

    @type t :: %__MODULE__{subject: String.t() | nil, session_id: String.t() | nil}
  end

  defmodule Discovery do
    @moduledoc "What the provider's discovery document says: its issuer and its endpoints (`OidcDiscovery`)."

    @enforce_keys [:issuer, :authorization, :token, :jwks]
    defstruct [:issuer, :authorization, :token, :jwks]

    @type t :: %__MODULE__{issuer: String.t(), authorization: String.t(), token: String.t(), jwks: String.t()}
  end

  @doc "PKCE (RFC 7636): the challenge of `verifier`, `S256`."
  @spec pkce_challenge(String.t()) :: String.t()
  def pkce_challenge(verifier), do: :sha256 |> :crypto.hash(verifier) |> Base.url_encode64(padding: false)

  @doc """
  The RSA keys of a JWKS document by their `kid` (`""` for a key without one; other key types are left out).
  `OidcError` if it isn't a JSON object.
  """
  @spec rsa_keys(String.t()) :: %{optional(String.t()) => rsa_key()}
  def rsa_keys(jwks) do
    keys =
      case JSON.decode(jwks) do
        {:ok, %{"keys" => keys}} when is_list(keys) -> keys
        {:ok, %{}} -> []
        _ -> raise OidcError, "The provider's keys aren't JSON"
      end

    for %{"kty" => "RSA", "n" => n, "e" => e} = key <- keys,
        {:ok, modulus} <- [decode(n)],
        {:ok, exponent} <- [decode(e)],
        into: %{} do
      {string(key, "kid") || "", {:RSAPublicKey, :binary.decode_unsigned(modulus), :binary.decode_unsigned(exponent)}}
    end
  end

  @doc """
  Checks an ID token (a JWT signed with RS256) and reads it: the signature with one of `keys` (by its `kid`), the
  issuer, this client in its audience, not expired (a minute of clock skew aside), and the `nonce` of this login.
  `OidcError` if anything fails.
  """
  @spec verify_id_token(String.t(), map(), String.t(), String.t(), String.t(), DateTime.t()) :: Identity.t()
  def verify_id_token(token, keys, issuer, client_id, nonce, %DateTime{} = now) do
    claims = verified_claims(token, keys, issuer, client_id)
    expires = long(claims, "exp") || raise(OidcError, "No expiry")
    if DateTime.to_unix(now) > expires + @clock_skew_seconds, do: raise(OidcError, "Expired")
    if string(claims, "nonce") != nonce, do: raise(OidcError, "Wrong nonce")
    subject = non_empty(string(claims, "sub")) || raise(OidcError, "No subject")

    %Identity{
      subject: subject,
      email: string(claims, "email"),
      email_verified: boolean(claims["email_verified"]),
      preferred_username: string(claims, "preferred_username"),
      name: string(claims, "name"),
      groups: groups(claims["groups"]),
      session_id: non_empty(string(claims, "sid"))
    }
  end

  @doc """
  Checks a back-channel logout token (OpenID Connect Back-Channel Logout 1.0, section 2.6): signed like an ID token,
  from the issuer, for this client, issued within the last minutes (not in the future), the logout event, no nonce (so
  an ID token can't pass as one), and a subject or a session. `OidcError` if anything fails.
  """
  @spec verify_logout_token(String.t(), map(), String.t(), String.t(), DateTime.t()) :: Logout.t()
  def verify_logout_token(token, keys, issuer, client_id, %DateTime{} = now) do
    claims = verified_claims(token, keys, issuer, client_id)
    :ok = logout_times!(claims, DateTime.to_unix(now))
    :ok = logout_event!(claims)
    logout = %Logout{subject: non_empty(string(claims, "sub")), session_id: non_empty(string(claims, "sid"))}
    if logout.subject == nil and logout.session_id == nil, do: raise(OidcError, "Neither subject nor session")
    logout
  end

  # Issued within the last minutes (not in the future), not expired
  defp logout_times!(claims, seconds) do
    issued = long(claims, "iat") || raise(OidcError, "No issue time")
    too_old = issued < seconds - @logout_max_age_seconds - @clock_skew_seconds
    if issued > seconds + @clock_skew_seconds or too_old, do: raise(OidcError, "Issued at the wrong time")
    expires = long(claims, "exp")
    if expires != nil and seconds > expires + @clock_skew_seconds, do: raise(OidcError, "Expired")
    :ok
  end

  # The logout event, and no nonce
  defp logout_event!(%{"events" => %{@logout_event => _event}} = claims) do
    if Map.has_key?(claims, "nonce"), do: raise(OidcError, "A nonce in a logout token")
    :ok
  end

  defp logout_event!(_claims), do: raise(OidcError, "Not a logout")

  @doc """
  The discovery `document` of the provider configured as `issuer`; `OidcError` if it isn't JSON, names no endpoint
  the login needs, or names another issuer (a trailing `/` aside): its tokens would be checked against that one.
  """
  @spec discovery(String.t(), String.t()) :: Discovery.t()
  def discovery(document, issuer) do
    json =
      case JSON.decode(document) do
        {:ok, %{} = json} -> json
        _ -> raise OidcError, "The provider's answer isn't JSON"
      end

    discovery = %Discovery{
      issuer: endpoint(json, "issuer"),
      authorization: endpoint(json, "authorization_endpoint"),
      token: endpoint(json, "token_endpoint"),
      jwks: endpoint(json, "jwks_uri")
    }

    if String.trim_trailing(discovery.issuer, "/") != String.trim_trailing(issuer, "/"),
      do: raise(OidcError, "The provider is #{discovery.issuer}, not #{issuer}")

    discovery
  end

  defp endpoint(json, key), do: string(json, key) || raise(OidcError, "The provider names no #{key}")

  @doc "The claims of a JWT without checking anything (its `jti` after it was checked); `nil` if unreadable."
  @spec unchecked_claims(String.t()) :: map() | nil
  def unchecked_claims(token) do
    with [_header, body | _rest] <- String.split(token, "."),
         {:ok, bytes} <- decode(body),
         {:ok, %{} = claims} <- JSON.decode(bytes) do
      claims
    else
      _ -> nil
    end
  end

  # The claims of a JWT signed with RS256 by one of `keys` (by its kid), from `issuer` and for `client_id`
  defp verified_claims(token, keys, issuer, client_id) do
    [head, body, signature] = parts!(token)
    key = header_key!(head, keys)
    if not signed?("#{head}.#{body}", signature!(signature), key), do: raise(OidcError, "Wrong signature")
    claims = json_part(body) || raise(OidcError, "Unreadable claims")
    :ok = for_client!(claims, issuer, client_id)
    claims
  end

  defp parts!(token) do
    case String.split(token, ".") do
      [_head, _body, _signature] = parts -> parts
      _ -> raise OidcError, "Not a JWT"
    end
  end

  # The key the header names, for RS256 only
  defp header_key!(head, keys) do
    header = json_part(head) || raise(OidcError, "Unreadable header")
    alg = string(header, "alg")
    if alg != "RS256", do: raise(OidcError, "Unsupported algorithm #{alg || "null"}")
    key_of(keys, string(header, "kid"))
  end

  defp signature!(signature) do
    case decode(signature) do
      {:ok, bytes} -> bytes
      :error -> raise OidcError, "Unreadable signature"
    end
  end

  # From the issuer, for this client
  defp for_client!(claims, issuer, client_id) do
    claimed = string(claims, "iss")
    if claimed != issuer, do: raise(OidcError, "Wrong issuer #{claimed || "null"}")
    if client_id not in audience(claims["aud"]), do: raise(OidcError, "Not for this client")
    :ok
  end

  # By its kid; a token without one takes the only key there is
  defp key_of(keys, kid) do
    case {Map.get(keys, kid || ""), kid, Map.values(keys)} do
      {nil, nil, [single]} -> single
      {nil, _kid, _values} -> raise OidcError, "Unknown key #{kid || "null"}"
      {key, _kid, _values} -> key
    end
  end

  defp signed?(data, signature, key) do
    :public_key.verify(data, :sha256, signature, key)
  rescue
    _error -> false
  end

  defp json_part(part) do
    with {:ok, bytes} <- decode(part),
         {:ok, %{} = json} <- JSON.decode(bytes) do
      json
    else
      _ -> nil
    end
  end

  defp audience(audience) when is_list(audience), do: audience |> Enum.map(&primitive/1) |> Enum.reject(&is_nil/1)
  defp audience(audience), do: [primitive(audience)] |> Enum.reject(&is_nil/1)

  defp groups(groups) when is_list(groups), do: groups |> Enum.map(&primitive/1) |> Enum.reject(&is_nil/1)
  defp groups(_groups), do: []

  # A JSON primitive's content as text (kotlinx's contentOrNull): a string as it is, a number or a boolean written
  defp primitive(value) when is_binary(value), do: value
  defp primitive(value) when is_integer(value) or is_float(value) or is_boolean(value), do: to_string(value)
  defp primitive(_value), do: nil

  defp string(json, key), do: primitive(Map.get(json, key))

  # A whole number (kotlinx's longOrNull: a number, or a text of one)
  defp long(json, key) do
    case Map.get(json, key) do
      value when is_integer(value) -> value
      value when is_binary(value) -> parse_long(value)
      _ -> nil
    end
  end

  defp parse_long(text) do
    case Integer.parse(text) do
      {number, ""} -> number
      _ -> nil
    end
  end

  defp boolean(true), do: true
  defp boolean("true"), do: true
  defp boolean(_value), do: false

  defp non_empty(""), do: nil
  defp non_empty(text), do: text

  # Base64url, with or without its padding
  defp decode(text) when is_binary(text), do: text |> String.trim_trailing("=") |> Base.url_decode64(padding: false)
  defp decode(_text), do: :error
end
