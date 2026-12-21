defmodule Randogeddon.Tracker.ContractTest do
  # The contract with shared's Kotlin models for the tracker's API: each file in contract/tracker/ (at the repository's
  # root) is a sample of one model as `ApiJson` encodes it. Here a request's sample is read as its route reads it
  # (`Randogeddon.Tracker.Web.Requests`), an answer's written from its value as its route writes it
  # (`Randogeddon.Tracker.Web.ViewJson`, `Refusals`) and compared with the file; shared's TrackerContractTest.kt
  # encodes its sample objects, compares them with the same files and reads them back. A later step adds its models'
  # samples to both
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Accounts.Views.AccountBlock
  alias Randogeddon.Tracker.Accounts.Views.AccountView
  alias Randogeddon.Tracker.Accounts.Views.AdminUser
  alias Randogeddon.Tracker.Accounts.Views.BridgeKey
  alias Randogeddon.Tracker.Accounts.Views.BridgeKeyView
  alias Randogeddon.Tracker.Accounts.Views.InvitationInfo
  alias Randogeddon.Tracker.Accounts.Views.TotpSetup
  alias Randogeddon.Tracker.Sessions.Views.SessionPeople
  alias Randogeddon.Tracker.Sessions.Views.SessionPerson
  alias Randogeddon.Tracker.Sessions.Views.ShareLinkView
  alias Randogeddon.Tracker.Sessions.Views.UserRef
  alias Randogeddon.Tracker.Web.BridgeRoutes
  alias Randogeddon.Tracker.Web.MeRoute
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Requests
  alias Randogeddon.Tracker.Web.ViewJson

  @contract Path.expand("../../../../../../contract/tracker", __DIR__)

  @pending "pAbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9"
  @password "a long and quiet harbour at dawn"
  @key "rgb_AbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9"
  @signup %{token: "iAbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9", name: "Newbie", password: @password, auto_delete: "1y"}

  @ada "0b3c7f8e-5a1d-4c2b-9e6f-1a2b3c4d5e6f"
  @bob "7d1e2f3a-4b5c-4d6e-8f70-8192a3b4c5d6"
  @cleo "3c4d5e6f-7a8b-4c9d-8e0f-1a2b3c4d5e6f"
  @share_token "sAbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9"
  @share_link %ShareLinkView{on: true, created_by: "Ada", created_at: 1_766_217_600_000}

  @invitation %InvitationInfo{valid: true, email: "newbie@example.org", suggested_name: "Newbie"}
  @used_invitation %InvitationInfo{
    valid: false,
    problem: "This link was used already: log in with the name you chose",
    code: :invitation_used
  }
  @key_view %BridgeKeyView{
    id: "1a2b3c4d",
    created_at: 1_766_217_600_000,
    expires_at: 1_782_864_000_000,
    last_used_at: 1_766_304_000_000
  }

  defp sample(name), do: @contract |> Path.join(name) |> File.read!() |> JSON.decode!()

  # What each request's sample reads as
  defp requests do
    %{
      "login_request.json" => {&Requests.login/1, %{username: "Ada", password: @password}},
      "code_request.json" => {&Requests.code/1, %{code: "123456", pending: @pending}},
      "signup_request.json" => {&Requests.signup/1, @signup},
      "add_person_request.json" =>
        {&Requests.add_person/1, %{role: "watcher", user_id: nil, email: "cleo@example.org", suggested_name: "Cleo"}},
      "role_request.json" => {&Requests.role/1, %{role: "support"}},
      "watcher_request.json" => {&Requests.watcher/1, %{user_id: @bob, email: nil, suggested_name: nil}}
    }
  end

  # What each answer's sample is written from
  defp answers do
    %{
      "login_step.json" => ViewJson.login_step(:code, @pending),
      "login_options.json" => ViewJson.login_options("Authentik", true),
      "login_options_plain.json" => ViewJson.login_options(nil, false),
      "account_view.json" => ViewJson.account_view(account_view()),
      "totp_setup.json" => ViewJson.totp_setup(totp_setup()),
      "recovery_code_list.json" => ViewJson.recovery_codes(["abcd-efgh", "ijkm-npqr"]),
      "invitation_info.json" => ViewJson.invitation_info(@invitation),
      "invitation_info_refused.json" => ViewJson.invitation_info(@used_invitation),
      "api_error_refusal.json" => error_json(Refusal.of(:name_taken, name: "Ada"), "en"),
      "api_error_refusal_de.json" => error_json(Refusal.of(:too_many_attempts), "de"),
      "me.json" => ViewJson.me(MeRoute.fields(ada(), ["brave-otter"], true)),
      "bridge_key.json" => ViewJson.bridge_key(%BridgeKey{key: @key, expires_at: 1_782_864_000_000}),
      "bridge_key_view.json" => ViewJson.bridge_key_view(@key_view),
      "bridge_downloads.json" => BridgeRoutes.downloads_json(downloads()),
      "admin_user.json" => ViewJson.admin_user(admin_user()),
      "session_people.json" => ViewJson.session_people(session_people()),
      "session_person.json" => ViewJson.session_person(%SessionPerson{id: @cleo, name: "Cleo", role: "support"}),
      "share_link_view.json" => ViewJson.share_link_view(@share_link),
      "share_link_view_new.json" => ViewJson.share_link_view(%{@share_link | token: @share_token}),
      "share_link_view_off.json" => ViewJson.share_link_view(%ShareLinkView{}),
      "user_ref.json" => ViewJson.user_ref(%UserRef{id: @bob, name: "Bob"}),
      "user_ref_invited.json" => ViewJson.user_ref(%UserRef{id: @cleo, email: "cleo@example.org"})
    }
  end

  # A session's people as its Session-Manager Ada sees them: the roles in their order, each by name
  defp session_people do
    %SessionPeople{
      people: [
        %SessionPerson{id: @ada, name: "Ada", role: "manager", slots: ["Ada-HK"]},
        %SessionPerson{id: @cleo, name: "Cleo", role: "watcher", deleted: true},
        %SessionPerson{id: @bob, name: "Bob", role: "player", slots: ["Bob-SM64", "Couch-Coop"]}
      ],
      you: @ada
    }
  end

  defp error_json(refusal, language), do: refusal |> Refusals.worded(language) |> ApiError.to_json() |> JSON.decode!()

  defp account_view do
    %AccountView{
      id: "0b3c7f8e-5a1d-4c2b-9e6f-1a2b3c4d5e6f",
      name: "Ada",
      email: "ada@example.org",
      pending_email: "ada@example.net",
      auto_delete: "6m",
      deletes_at: 1_782_864_000_000,
      administrator: true,
      two_factor: true,
      recovery_codes_left: 8,
      language: "de",
      theme: "ocean",
      theme_mode: "dark",
      font: "forest",
      font_scope: "headings"
    }
  end

  defp totp_setup do
    %TotpSetup{
      secret: "JBSWY3DPEHPK3PXP",
      uri: "otpauth://totp/Randogeddon:Ada?secret=JBSWY3DPEHPK3PXP&issuer=Randogeddon&digits=6&period=30",
      svg: ~s(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 9 9"><path d="M4,4h1v1h-1z"/></svg>),
      rows: ["1"]
    }
  end

  defp ada do
    %User{
      id: "0b3c7f8e-5a1d-4c2b-9e6f-1a2b3c4d5e6f",
      name: "Ada",
      password_hash: "hash",
      administrator: true,
      language: "de",
      theme: "ocean",
      theme_mode: "dark",
      font: "original",
      font_scope: "all",
      time_zone: "Europe/Berlin"
    }
  end

  defp downloads do
    %{
      version: "0.26.16",
      downloads: [
        %{os: "linux", arch: "amd64", file: "randogeddon-bridge-0.26.16-linux-amd64", bytes: 9_437_184},
        %{os: "windows", arch: "amd64", file: "randogeddon-bridge-0.26.16-windows-amd64.exe", bytes: 9_961_472}
      ],
      signed: true
    }
  end

  defp admin_user do
    %AdminUser{
      id: "7d1e2f3a-4b5c-4d6e-8f70-8192a3b4c5d6",
      name: "Bob",
      email: "bob@example.org",
      state: "active",
      sessions: ["brave-otter"],
      created_at: 1_766_217_600_000,
      block: %AccountBlock{
        since: 1_766_304_000_000,
        until: 1_766_390_400_000,
        reason: "Spoilers in the chat",
        by: "Ada"
      },
      session_limit: 2,
      sessions_running: 1,
      auto_delete: "1y",
      deletes_at: 1_797_753_600_000,
      password: true,
      two_factor: true,
      language: "en"
    }
  end

  test "every sample has its model and every model its sample" do
    files = @contract |> Path.join("*.json") |> Path.wildcard() |> Enum.map(&Path.basename/1) |> MapSet.new()
    assert files == MapSet.new(Map.keys(requests()) ++ Map.keys(answers()))
  end

  test "a request's sample reads as its route reads it" do
    for {name, {read, expected}} <- requests() do
      assert read.(sample(name)) == {:ok, expected}, name
    end
  end

  test "an answer is written as its sample" do
    for {name, written} <- answers() do
      assert JSON.decode!(JSON.encode!(written)) == sample(name), name
    end
  end

  test "requests are read as ApiJson reads them: unknown keys ignored, defaults taken, types and enums strictly" do
    assert Requests.login(%{"username" => "Ada", "password" => "x", "later" => [1]}) ==
             {:ok, %{username: "Ada", password: "x"}}

    assert {:error, _missing} = Requests.login(%{"username" => "Ada"})
    assert {:error, _null} = Requests.login(%{"username" => "Ada", "password" => nil})
    assert {:error, _number} = Requests.login(%{"username" => "Ada", "password" => 1})
    # A default when missing; an enum only by its names
    assert {:ok, %{auto_delete: "never"}} = Requests.signup(%{"token" => "t", "name" => "n", "password" => "p"})
    by_kotlin_name = %{"token" => "t", "name" => "n", "password" => "p", "autoDelete" => "YEAR_1"}
    assert {:error, _name} = Requests.signup(by_kotlin_name)
    assert {:ok, %{pending: nil}} = Requests.code(%{"code" => "1", "pending" => nil})
    assert {:ok, %{language: nil}} = Requests.language(%{})
    assert {:error, _language} = Requests.language(%{"language" => "fr"})
    assert {:ok, %{font: nil, scope: "auto"}} = Requests.font(%{})
    assert {:error, _required} = Requests.auto_delete(%{})
    assert {:ok, %{limit: nil}} = Requests.session_limit(%{"limit" => nil})
    assert {:error, _too_large} = Requests.session_limit(%{"limit" => 2_147_483_648})
    assert {:ok, %{time_out: "1h", reason: nil}} = Requests.account_action(%{"timeOut" => "1h"})
    assert {:error, _time_out} = Requests.account_action(%{"timeOut" => "1y"})
    # A role by its code, never by its Kotlin name; one is needed
    assert {:error, _role} = Requests.role(%{"role" => "MANAGER"})
    assert {:error, _missing_role} = Requests.add_person(%{"userId" => "x"})
    assert {:ok, %{user_id: nil, email: nil}} = Requests.watcher(%{})
  end
end
