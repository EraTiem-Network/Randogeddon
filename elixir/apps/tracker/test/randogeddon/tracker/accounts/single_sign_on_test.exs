defmodule Randogeddon.Tracker.Accounts.SingleSignOnTest do
  # SingleSignOnTest.kt: who gets in through the provider, a new account's name, Administrators' logins, the webhook
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.Oidc.Identity
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Accounts.SingleSignOn

  @group "randogeddon-administrators"

  defp ada(more \\ []),
    do: struct!(%User{id: "a1", name: "Ada", password_hash: "hash", administrator: true}, more)

  defp bob(more \\ []), do: struct!(%User{id: "b1", name: "Bob", password_hash: "hash"}, more)

  defp identity(options \\ []) do
    %Identity{
      subject: "sub-1",
      email: "ada@example.org",
      email_verified: Keyword.get(options, :email_verified, true),
      preferred_username: Keyword.get(options, :username, "ada"),
      name: "Ada Lovelace",
      groups: Keyword.get(options, :groups, [@group])
    }
  end

  test "members of the group get in with their account, the first time by their address, else a new one" do
    assert SingleSignOn.account(identity(), @group, ada(), bob()) == {:linked, ada()}
    assert SingleSignOn.account(identity(), @group, nil, bob()) == {:by_email, bob()}
    # An address the provider didn't verify links nothing
    assert SingleSignOn.account(identity(email_verified: false), @group, nil, bob()) == {:new, "ada"}
    assert SingleSignOn.account(identity(), @group, nil, nil) == {:new, "ada"}
  end

  test "others are refused, and an Administrator who left the group is one no more" do
    assert {:refused, _problem, demote} = SingleSignOn.account(identity(groups: ["infrastructure"]), @group, ada(), nil)
    assert demote == ada()
    assert {:refused, _problem, nil} = SingleSignOn.account(identity(groups: []), @group, nil, bob())
  end

  test "a new account's name fits the rules and is unique" do
    assert SingleSignOn.wanted_name(identity()) == "ada"
    assert SingleSignOn.wanted_name(identity(username: nil)) == "Ada_Lovelace"
    assert SingleSignOn.wanted_name(identity(username: "Zoë Mueller")) == "Zoe_Mueller"
    assert SingleSignOn.wanted_name(identity(username: "ada.l")) == "ada_l"
    assert SingleSignOn.wanted_name(identity(username: "x@")) == "Administrator"
    taken = MapSet.new(["ada", "ada_2"])
    assert SingleSignOn.unique_name("ada", &MapSet.member?(taken, &1)) == "ada_3"
    assert SingleSignOn.unique_name("Ada", fn _name -> false end) == "Ada"
  end

  test "with single sign-on only a login through it or by a CLI link acts as an Administrator" do
    use_sso = Refusal.of(:administrator_use_sso, provider: "Authentik")
    assert LoginService.sso_administrator_problem(ada(login_method: "oidc"), "Authentik") == nil
    assert LoginService.sso_administrator_problem(ada(login_method: "link"), "Authentik") == nil
    # Not a bridge key or a password (two-factor or not)
    assert LoginService.sso_administrator_problem(ada(login_method: "bridge"), "Authentik") == use_sso

    with_code = ada(login_method: "password", two_factor: true)
    assert LoginService.sso_administrator_problem(with_code, "Authentik") == use_sso

    # A link makes nobody an Administrator who isn't one
    for method <- ["oidc", "link"] do
      assert LoginService.sso_administrator_problem(bob(login_method: method), "Authentik") ==
               Refusal.of(:only_administrators)
    end
  end

  test "without single sign-on an Administrator's password login acts as one only with ADMIN_PASSWORD_LOGIN" do
    with_code = ada(two_factor: true, login_method: "password")
    only = Refusal.of(:only_administrators)
    # The setting on (local testing, the demo): with two-factor login
    assert LoginService.admin_login_problem(with_code, nil, true) == nil
    assert LoginService.admin_login_problem(ada(), nil, true) == Refusal.of(:needs_two_factor)
    assert LoginService.admin_login_problem(bob(), nil, true) == only
    # Off: no login at all, a CLI link neither
    for user <- [with_code, ada(), %{with_code | login_method: "link"}, bob()],
        do: assert(LoginService.admin_login_problem(user, nil, false) == only)

    # With single sign-on the setting doesn't count: only a login through the provider
    for setting <- [true, false] do
      assert LoginService.admin_login_problem(ada(login_method: "oidc"), "Authentik", setting) == nil

      assert LoginService.admin_login_problem(with_code, "Authentik", setting) ==
               Refusal.of(:administrator_use_sso, provider: "Authentik")
    end
  end

  test "the provider's webhook needs its bearer token, and none works without one" do
    assert SingleSignOn.bearer_matches?("s3cret", "Bearer s3cret")
    refute SingleSignOn.bearer_matches?("s3cret", "Bearer s3cre")
    refute SingleSignOn.bearer_matches?("s3cret", "s3cret")
    refute SingleSignOn.bearer_matches?("s3cret", nil)
    refute SingleSignOn.bearer_matches?("", "Bearer ")
  end
end
