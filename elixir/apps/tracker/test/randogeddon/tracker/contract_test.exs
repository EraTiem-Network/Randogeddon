defmodule Randogeddon.Tracker.ContractTest do
  # The contract with shared's Kotlin models for the tracker's API: each file in contract/tracker/ (at the repository's
  # root) is a sample of one model as `ApiJson` encodes it. Here a request's sample is read as its route reads it
  # (`Randogeddon.Tracker.Web.Requests`), an answer's written from its value as its route writes it
  # (`Randogeddon.Tracker.Web.ViewJson`, `Refusals`; the session state's views by
  # `Randogeddon.Tracker.State.ViewJson`) and compared with the file; shared's TrackerContractTest.kt encodes its
  # sample objects, compares them with the same files and reads them back. A later step adds its models' samples to
  # both
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Core.Models.LogicProgress
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Accounts.Views.AccountBlock
  alias Randogeddon.Tracker.Accounts.Views.AccountView
  alias Randogeddon.Tracker.Accounts.Views.AdminUser
  alias Randogeddon.Tracker.Accounts.Views.BridgeKey
  alias Randogeddon.Tracker.Accounts.Views.BridgeKeyView
  alias Randogeddon.Tracker.Accounts.Views.InvitationInfo
  alias Randogeddon.Tracker.Accounts.Views.TotpSetup
  alias Randogeddon.Tracker.Sessions.SummaryJson
  alias Randogeddon.Tracker.Sessions.Views.SessionPeople
  alias Randogeddon.Tracker.Sessions.Views.SessionPerson
  alias Randogeddon.Tracker.Sessions.Views.ShareLinkView
  alias Randogeddon.Tracker.Sessions.Views.UserRef
  alias Randogeddon.Tracker.State.ViewJson, as: StateJson
  alias Randogeddon.Tracker.State.Views.ConnectionSession
  alias Randogeddon.Tracker.State.Views.FeedEvent
  alias Randogeddon.Tracker.State.Views.HintSettings
  alias Randogeddon.Tracker.State.Views.HintView
  alias Randogeddon.Tracker.State.Views.LockInfo
  alias Randogeddon.Tracker.State.Views.MapNeedView
  alias Randogeddon.Tracker.State.Views.MapRegionView
  alias Randogeddon.Tracker.State.Views.MapView
  alias Randogeddon.Tracker.State.Views.PersonSummary
  alias Randogeddon.Tracker.State.Views.PlayerDetail
  alias Randogeddon.Tracker.State.Views.PlayerSummary
  alias Randogeddon.Tracker.State.Views.ReceivedItemView
  alias Randogeddon.Tracker.State.Views.SentItemView
  alias Randogeddon.Tracker.State.Views.Summary
  alias Randogeddon.Tracker.State.Views.Totals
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
      "user_ref_invited.json" => ViewJson.user_ref(%UserRef{id: @cleo, email: "cleo@example.org"}),
      "summary.json" => StateJson.summary(summary()),
      "player_detail.json" => StateJson.player_detail(player_detail()),
      "archived_session.json" =>
        SummaryJson.archived(StateJson.summary(summary()), [StateJson.player_detail(player_detail())], "Ada")
    }
  end

  # The dashboard's summary: Ada's world online, Bob's locked (its key hinted in Ada's), an item and a cheat in the
  # feed, one hint
  defp summary do
    %Summary{
      title: "Friday Chaos",
      session_id: "brave-otter",
      connected: true,
      logic: %LogicProgress{status: :running, since: 1_766_217_600_000},
      seed_name: "12345678901234567890",
      server_version: "0.6.8",
      generator_version: "0.6.8",
      hint_cost: 10,
      hint_settings: %HintSettings{cost_percent: 10},
      started_at: 1_766_217_600_000,
      session_time_ms: 3_600_000,
      session_running_since: 1_766_221_200_000,
      created_at: 1_766_131_200_000,
      release_mode: "auto",
      version: 42,
      totals: %Totals{
        checked: 1,
        total: 4,
        percent: 25.0,
        players: 2,
        goals: 0,
        online: 1,
        locked: 1,
        lockable: 1,
        items_sent: 1,
        progression_sent: 1
      },
      people: [
        %PersonSummary{
          name: "Ada",
          slots: [1],
          checked: 1,
          total: 3,
          percent: 33.3,
          goals: 0,
          online: true,
          last_activity: 1_766_221_260_000,
          user_id: @ada
        }
      ],
      players: [ada_world(), bob_world()],
      events: summary_events(),
      hints: [
        %HintView{
          receiving_player: 2,
          finding_player: 1,
          location: 1001,
          item: 101,
          found: false,
          item_flags: 1,
          finder_name: "Ada-HK",
          receiver_name: "Bob-SM64",
          item_name: "Bob-SM64 Key",
          location_name: "Crossroads"
        }
      ]
    }
  end

  defp ada_world do
    %PlayerSummary{
      slot: 1,
      name: "Ada-HK",
      game: "Hollow Knight",
      checked: 1,
      total: 3,
      percent: 33.3,
      status: :online,
      online: true,
      connections: 1,
      last_activity: 1_766_221_260_000,
      items_received: 0,
      items_sent: 1,
      progression_received: 0,
      progression_checks: 1,
      progression_checked: 1,
      sent: 1,
      available: 2,
      available_pack: true,
      finishable: false,
      hint_points: 10,
      hint_cost: 1,
      person: "Ada",
      online_since: 1_766_221_200_000,
      first_check_at: 1_766_221_260_000,
      last_check_at: 1_766_221_260_000
    }
  end

  defp bob_world do
    lock = %LockInfo{
      key: "Bob-SM64 Key",
      unlocked: false,
      hinted_at: "Crossroads (in Ada-HK)",
      hint_location: "Crossroads",
      hint_slot: "Ada-HK"
    }

    %PlayerSummary{
      slot: 2,
      name: "Bob-SM64",
      game: "Super Mario 64",
      checked: 0,
      total: 1,
      percent: 0.0,
      status: :locked,
      online: false,
      items_received: 1,
      progression_received: 1,
      lock: lock
    }
  end

  defp summary_events do
    [
      %FeedEvent{
        id: 7,
        ts: 1_766_221_260_000,
        type: :item,
        sender: 1,
        receiver: 2,
        item: 100,
        location: 1000,
        flags: 1,
        sender_name: "Ada-HK",
        receiver_name: "Bob-SM64",
        item_name: "Power Star",
        location_name: "King's Pass"
      },
      %FeedEvent{
        id: 8,
        ts: 1_766_221_320_000,
        type: :cheat,
        cheat: true,
        message: "Ada gave Bob-SM64 a Power Star",
        cheat_action: :item,
        cheat_by: "Ada",
        cheat_role: "manager",
        cheat_slot: "Bob-SM64",
        cheat_value: "Power Star"
      }
    ]
  end

  # A slot's details: what it received (from a world, from the server), what is left, its two logics' counts (the
  # pack's chosen), its connections (one cut), what it sent, its map with a blocked region
  defp player_detail do
    %PlayerDetail{
      slot: 1,
      name: "Ada-HK",
      game: "Hollow Knight",
      items: [
        %ReceivedItemView{item: "Mothwing Cloak", from: "Bob-SM64", location: "Bob-omb Battlefield", flags: 1},
        %ReceivedItemView{item: "Geo", from: "Server", location: "", flags: 0}
      ],
      missing: ["Crossroads", "Greenpath"],
      checked: 1,
      total: 3,
      progression_received: 1,
      progression_checks: 1,
      progression_checked: 1,
      sent: 1,
      available: 2,
      available_locations: ["Crossroads", "Greenpath"],
      available_pack: true,
      pack_available_locations: ["Crossroads"],
      available_by: :pack,
      available_by_changeable: true,
      finishable: false,
      sessions: [
        %ConnectionSession{start: 1_766_221_200_000, stop: 1_766_224_800_000, cut: true},
        %ConnectionSession{start: 1_766_228_400_000}
      ],
      hint_points: 10,
      sent_items: [%SentItemView{item: "Power Star", to: "Bob-SM64", location: "King's Pass", flags: 1}],
      map: %MapView{
        regions: [
          %MapRegionView{name: "Menu"},
          %MapRegionView{name: "Crossroads", locations: ["Crossroads", "Greenpath"]}
        ],
        links: [[0, 1]],
        blocked: [1],
        needs: [%MapNeedView{region: 1, item: "Mothwing Cloak"}]
      }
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
