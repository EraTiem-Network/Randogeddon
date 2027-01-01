defmodule Randogeddon.Tracker.ContractTest do
  # The contract of the tracker's API: each file in contract/tracker/ (at the repository's
  # root) is a sample of one model as it is on the wire. Here a request's sample is read as its route reads it
  # (`Randogeddon.Tracker.Web.Requests`, the session admin's by `Randogeddon.Tracker.Sessions.SessionRequests`), an
  # answer's written from its value as its route writes it (`Randogeddon.Tracker.Web.ViewJson`, `AdminJson`,
  # `CheatJson`, `SpoilerJson`, `RangeRoutes`, `ConnectionRoutes`, `BlockedRoutes`, `GameIconRoutes`, `Refusals`; the
  # session state's views by `Randogeddon.Tracker.State.ViewJson`, the packs' by
  # `Randogeddon.Tracker.Sessions.PackViews`) and compared with the file. The web app's tests hold their
  # made-up server to the same files (web/src/lib/shared/contract.test.ts)
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Core.Models.GameIcon
  alias Randogeddon.Core.Models.GameIconIndex
  alias Randogeddon.Core.Models.GameIconRemoval
  alias Randogeddon.Core.Models.GameIconResult
  alias Randogeddon.Core.Models.GameIconUpload
  alias Randogeddon.Core.Models.GenerationProgress
  alias Randogeddon.Core.Models.LogicProgress
  alias Randogeddon.Core.Models.PackItems
  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Core.Models.PreparedPack
  alias Randogeddon.Core.Models.SpoilerProgress
  alias Randogeddon.Core.Stores.SessionDrafts
  alias Randogeddon.Core.Stores.SessionDrafts.Person
  alias Randogeddon.Core.Stores.SessionDrafts.Slot
  alias Randogeddon.Core.Stores.SessionSetup.Setup
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Accounts.Views.AccountBlock
  alias Randogeddon.Tracker.Accounts.Views.AccountView
  alias Randogeddon.Tracker.Accounts.Views.AdminUser
  alias Randogeddon.Tracker.Accounts.Views.BridgeKey
  alias Randogeddon.Tracker.Accounts.Views.BridgeKeyView
  alias Randogeddon.Tracker.Accounts.Views.InvitationInfo
  alias Randogeddon.Tracker.Accounts.Views.TotpSetup
  alias Randogeddon.Tracker.Cheats.CheatPick
  alias Randogeddon.Tracker.Cheats.CheatRequest
  alias Randogeddon.Tracker.Sessions.PackViews
  alias Randogeddon.Tracker.Sessions.Ranges
  alias Randogeddon.Tracker.Sessions.Replay
  alias Randogeddon.Tracker.Sessions.SessionOptions
  alias Randogeddon.Tracker.Sessions.SessionRequests
  alias Randogeddon.Tracker.Sessions.SlotForm
  alias Randogeddon.Tracker.Sessions.SummaryJson
  alias Randogeddon.Tracker.Sessions.Views.SessionPeople
  alias Randogeddon.Tracker.Sessions.Views.SessionPerson
  alias Randogeddon.Tracker.Sessions.Views.ShareLinkView
  alias Randogeddon.Tracker.Sessions.Views.UserRef
  alias Randogeddon.Tracker.Sessions.WorldPlan
  alias Randogeddon.Tracker.Spoiler.Paths.PathEntry
  alias Randogeddon.Tracker.Spoiler.Placements.Placement
  alias Randogeddon.Tracker.Spoiler.Playthrough
  alias Randogeddon.Tracker.Spoiler.Playthrough.Sphere
  alias Randogeddon.Tracker.Spoiler.Settings
  alias Randogeddon.Tracker.State.ViewJson, as: StateJson
  alias Randogeddon.Tracker.State.Views.BlockedItemNames
  alias Randogeddon.Tracker.State.Views.BlockedItemStep
  alias Randogeddon.Tracker.State.Views.BlockedNeed
  alias Randogeddon.Tracker.State.Views.BlockedStep
  alias Randogeddon.Tracker.State.Views.CheatNames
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
  alias Randogeddon.Tracker.Web.AdminJson
  alias Randogeddon.Tracker.Web.AdminRoutes
  alias Randogeddon.Tracker.Web.BlockedRoutes
  alias Randogeddon.Tracker.Web.BridgeInfo
  alias Randogeddon.Tracker.Web.BridgeRoutes
  alias Randogeddon.Tracker.Web.CheatJson
  alias Randogeddon.Tracker.Web.ConnectionRoutes
  alias Randogeddon.Tracker.Web.DraftRoutes
  alias Randogeddon.Tracker.Web.GameIconRoutes
  alias Randogeddon.Tracker.Web.MeRoute
  alias Randogeddon.Tracker.Web.RangeRoutes
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Requests
  alias Randogeddon.Tracker.Web.SpoilerJson
  alias Randogeddon.Tracker.Web.ViewJson

  @contract Path.expand("../../../../../../contract/tracker", __DIR__)

  @pending "pAbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9"
  @password "a long and quiet harbour at dawn"
  @key "rgb_AbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9"
  @signup %{
    token: "iAbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9",
    name: "Newbie",
    password: @password,
    auto_delete: "1y",
    sessions: ["brave-otter"]
  }

  @ada "0b3c7f8e-5a1d-4c2b-9e6f-1a2b3c4d5e6f"
  @bob "7d1e2f3a-4b5c-4d6e-8f70-8192a3b4c5d6"
  @cleo "3c4d5e6f-7a8b-4c9d-8e0f-1a2b3c4d5e6f"
  @share_token "sAbCdEfGhIjKlMnOpQrStUvWxYz012345678_-9"
  @share_link %ShareLinkView{on: true, created_by: "Ada", created_at: 1_766_217_600_000}

  @invitation %InvitationInfo{
    valid: true,
    email: "newbie@example.org",
    suggested_name: "Newbie",
    sessions: [%{id: "brave-otter", by: "Ada"}]
  }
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

  # The session admin's: a YAML uploaded, what applies to everyone, a creation while it runs, a finished session listed
  @yaml %{file_name: "ada-hk.yaml", content: "name: Ada-HK\ngame: Hollow Knight\n"}
  @bob_yaml "name: Bob-SM64\ngame: Super Mario 64\n"
  @settings %{sessions_per_user: 2, game_servers: 8, idle_minutes: 30, minecraft_idle_minutes: 5, watch_streams: 20}
  @creation %{
    id: "brave-otter",
    state: :running,
    progress: %GenerationProgress{stage: "FILLING", percent: 38, cpu: 97},
    created: nil,
    error: nil,
    creator: "Ada",
    started_at: 1_766_217_600_000
  }

  # An avatar's hash
  @avatar "4f1c2a9b8d7e6f50a1b2c3d4e5f60718"

  @finished_entry %{
    avatars: %{},
    id: "calm-fox",
    seed_name: "98765432109876543210",
    spoiler_ready: true,
    title: "Friday Chaos",
    status: :paused,
    created_at: 1_766_131_200_000,
    finished_at: 1_766_304_000_000,
    finished_by: "Ada",
    players: ["Bob"],
    my_slots: [],
    my_role: nil,
    slots: 1,
    percent: 50.0,
    checked: 2,
    total: 4,
    goals: 0,
    online: 0,
    reopen_until: 1_767_513_600_000,
    keep: false,
    deletes_at: 1_774_080_000_000,
    server: nil
  }

  # A slot's checks as its tracker pack names them; a game's icon
  @checks ["Crossroads", "Greenpath"]
  @icon %GameIcon{
    game: "Hollow Knight",
    file: "0123456789abcdef0123456789abcdef.png",
    type: "image/png",
    width: 16,
    height: 16,
    size: 512,
    hash: "0123456789abcdef0123456789abcdef",
    uploaded_at: 1_766_217_600_000
  }
  @celeste %{@icon | game: "Celeste", width: 128, height: 96, size: 5120}

  defp sample(name), do: @contract |> Path.join(name) |> File.read!() |> JSON.decode!()

  # What each request's sample reads as
  defp requests do
    %{
      "login_request.json" => {&Requests.login/1, %{username: "Ada", password: @password}},
      "code_request.json" => {&Requests.code/1, %{code: "123456", pending: @pending}},
      "avatar_request.json" => {&Requests.avatar/1, %{base64: "UklGRg=="}},
      "signup_request.json" => {&Requests.signup/1, @signup},
      "add_person_request.json" =>
        {&Requests.add_person/1, %{role: "watcher", user_id: nil, email: "cleo@example.org", suggested_name: "Cleo"}},
      "role_request.json" => {&Requests.role/1, %{role: "support"}},
      "watcher_request.json" => {&Requests.watcher/1, %{user_id: @bob, email: nil, suggested_name: nil}},
      "inspect_request.json" => {&SessionRequests.to_inspect/1, %{yamls: [@yaml], ap_version: "0.6.8", locks: true}},
      "create_session_request.json" => {&SessionRequests.create/1, new_session()},
      "create_session_request_seed.json" => {&SessionRequests.create/1, new_session_of_a_seed()},
      "draft_start_request.json" =>
        {&SessionRequests.draft_start/1, %{id: "brave-otter", visibility: "ready", slots_each: 2, plays: false}},
      "draft_slot_request.json" =>
        {&SessionRequests.draft_slot/1, %{yaml: nil, file_name: "slot.yaml", owner: @bob, form: slot_form()}},
      "draft_slot_request_yaml.json" =>
        {&SessionRequests.draft_slot/1, %{yaml: @bob_yaml, file_name: "bob-sm64.yaml", owner: nil, form: nil}},
      "draft_person_request.json" =>
        {&SessionRequests.draft_person/1, %{role: "manager", plays: nil, ready: true, confirmed: nil}},
      "draft_person_request_confirmed.json" =>
        {&SessionRequests.draft_person/1, %{role: nil, plays: nil, ready: nil, confirmed: true}},
      "own_hint_request.json" => {&Requests.own_hint/1, %{slot: "Ada-HK", item: "Mantis Claw"}},
      "hint_picks_request.json" => {&Requests.hint_picks/1, %{count: 3}},
      "draft_generation_request.json" => {&SessionRequests.draft_generation/1, draft_generation()},
      "slot_players_request.json" => {&SessionRequests.slot_players/1, %{user_ids: [@bob], open: false, hosted: true}},
      "keep_request.json" => {&SessionRequests.switch(&1, "keep"), true},
      "keep_running_request.json" => {&SessionRequests.switch(&1, "keepRunning"), true},
      "minecraft_direct_request.json" => {&SessionRequests.switch(&1, "direct"), false},
      "app_settings.json" => {&AdminRoutes.settings/1, @settings},
      "cheat_request.json" => {&CheatRequest.from_object/1, hint_asked()},
      "cheat_request_picks.json" => {&CheatRequest.from_object/1, cheat_for_several()},
      "available_by_choice.json" => {&Requests.available_by/1, %{by: "OURS"}},
      "game_icon_upload.json" =>
        {&GameIconUpload.from_json(JSON.encode!(&1)), %GameIconUpload{game: "Celeste", base64: "iVBORw0KGgo="}},
      "game_icon_removal.json" => {&GameIconRemoval.from_json(JSON.encode!(&1)), %GameIconRemoval{game: "Celeste"}}
    }
  end

  defp slot_form do
    options = %{"goal" => "the_storm", "flowers" => 12, "friendly_bees" => false}
    %SlotForm{name: "Ada-HK", game: "Hollow Knight", options: options}
  end

  defp draft_generation do
    %{
      revision: 7,
      worlds: [%WorldPlan{name: "Ada-HK", user_ids: [@ada], random: true}],
      options: %SessionOptions{auto_hints: false, point_hints: false, hint_picks: 3},
      ap_version: "0.6.8",
      versions: %{"Super Mario 64" => String.duplicate("5f", 32)}
    }
  end

  # As Ada, its manager, sees it: her slot a form, Bob's a YAML of his own, Cleo invited; `state` is a hash of the rest
  defp draft_view do
    person = %Person{id: @ada, name: "Ada", role: "manager", plays: true, ready: true, avatar: @avatar}
    bob = %{person | id: @bob, name: "Bob", role: "player", ready: false, avatar: nil}
    cleo = %{bob | id: @cleo, name: "Invited-3c4d", invited: true, confirmed: false, added_by: "Ada"}
    form = JSON.encode!(SlotForm.to_object(slot_form()))
    slot = %Slot{id: "11111111-2222-4333-8444-555555555555", owner: @ada, name: "Ada-HK", game: "Hollow Knight"}
    other = %{slot | id: "22222222-3333-4444-8555-666666666666", owner: @bob, name: "Bob-SM64", game: "Super Mario 64"}

    draft = %SessionDrafts{
      id: "brave-otter",
      visibility: "games",
      slots_each: 2,
      revision: 7,
      settings: ~s({"open": "1", "worlds": {"Ada-HK": {"locked": true}}}),
      people: [person, bob, cleo],
      declined: ["Dan"],
      slots: [%{slot | form: form}, %{other | yaml: @bob_yaml}]
    }

    view = DraftRoutes.view(draft, %{ada() | id: @ada}, false)
    assert view["state"] =~ ~r/^[\w-]{43}$/
    %{view | "state" => String.duplicate("S", 43)}
  end

  # Ada's world left to chance, Bob's in a SyncLock with keys of its own
  defp new_session do
    %{
      id: "brave-otter",
      yamls: [@yaml],
      worlds: [
        %WorldPlan{name: "Ada-HK", user_ids: [@ada], random: true},
        %WorldPlan{name: "Bob-SM64", user_ids: [@bob], locked: true, sync_lock: 1, keys: %{min: 1, max: 3}}
      ],
      options: %SessionOptions{
        auto_hints: false,
        hint_cost: 5,
        early_keys: true,
        open_slots: 1,
        locks_accessibility: "minimal",
        keys_max: 2,
        plando: ["bosses", "items"]
      },
      ap_version: "0.6.8",
      versions: %{"Super Mario 64" => String.duplicate("5f", 32)},
      seed: nil
    }
  end

  defp new_session_of_a_seed do
    %{
      id: "brave-otter",
      yamls: [],
      worlds: [%WorldPlan{name: "Ada-Dig", hosted: true, direct: true, open: true}],
      options: %SessionOptions{},
      ap_version: nil,
      versions: %{},
      seed: "0123456789abcdef0123456789abcdef"
    }
  end

  # What each answer's sample is written from
  defp answers do
    %{
      "login_step.json" => ViewJson.login_step(:code, @pending),
      "login_options.json" => ViewJson.login_options("Authentik", true),
      "login_options_plain.json" => ViewJson.login_options(nil, false),
      "avatar.json" => ViewJson.avatar(@avatar),
      "account_view.json" => ViewJson.account_view(account_view()),
      "totp_setup.json" => ViewJson.totp_setup(totp_setup()),
      "recovery_code_list.json" => ViewJson.recovery_codes(["abcd-efgh", "ijkm-npqr"]),
      "invitation_info.json" => ViewJson.invitation_info(@invitation),
      "invitation_info_refused.json" => ViewJson.invitation_info(@used_invitation),
      "api_error_refusal.json" => error_json(Refusal.of(:name_taken, name: "Ada"), "en"),
      "api_error_refusal_de.json" => error_json(Refusal.of(:too_many_attempts), "de"),
      "me.json" => ViewJson.me(MeRoute.fields(ada(), ["brave-otter"], true, @avatar)),
      "bridge_key.json" => ViewJson.bridge_key(%BridgeKey{key: @key, expires_at: 1_782_864_000_000}),
      "bridge_key_view.json" => ViewJson.bridge_key_view(@key_view),
      "bridge_downloads.json" => BridgeRoutes.downloads_json(downloads()),
      "bridge_info.json" => bridge_info(),
      "admin_user.json" => ViewJson.admin_user(admin_user()),
      "session_people.json" => ViewJson.session_people(session_people()),
      "session_person.json" => ViewJson.session_person(%SessionPerson{id: @cleo, name: "Cleo", role: "support"}),
      "share_link_view.json" => ViewJson.share_link_view(@share_link),
      "share_link_view_new.json" => ViewJson.share_link_view(%{@share_link | token: @share_token}),
      "share_link_view_off.json" => ViewJson.share_link_view(%ShareLinkView{}),
      "user_ref.json" => ViewJson.user_ref(%UserRef{id: @bob, name: "Bob"}),
      "user_ref_invited.json" => ViewJson.user_ref(%UserRef{id: @cleo, email: "cleo@example.org"}),
      "draft_entry.json" =>
        DraftRoutes.listed(%{id: "brave-otter", manager: true, confirmed: true, ready: false, players: 3, done: 1}),
      "own_hints.json" =>
        CheatJson.own_hints(%{
          max: 2,
          open: [%{slot: "Ada-HK", item: "Mantis Claw", finder: "Bob-SM64"}],
          slots: [%{name: "Ada-HK", locked: false}, %{name: "Ada-Dig", locked: true}]
        }),
      "own_hint_items.json" => CheatJson.own_items(%{known: true, locked: false, items: ["Geo", "Mantis Claw"]}),
      "draft_view.json" => draft_view(),
      "summary.json" => SummaryJson.with_accounts(StateJson.summary(summary()), setup()),
      "player_detail.json" => StateJson.player_detail(player_detail()),
      "archived_session.json" =>
        SummaryJson.archived(StateJson.summary(summary()), [StateJson.player_detail(player_detail())], "Ada"),
      "inspect_result.json" => AdminJson.inspected(inspected()),
      "session_entry.json" => AdminJson.entry(running_entry()),
      "session_entry_finished.json" => AdminJson.entry(@finished_entry),
      "admin_overview.json" => AdminJson.overview(overview()),
      "new_session_view.json" => AdminJson.new_session(new_session_view()),
      "admin_session_view.json" => AdminJson.session_view(session_view()),
      "creation.json" => AdminJson.creation(@creation),
      "creation_done.json" => AdminJson.creation(creation_done()),
      "creation_failed.json" => AdminJson.creation(creation_failed()),
      "versions.json" => AdminJson.versions("0.26.20", "0.26.20", ["0.6.8", "0.6.2"]),
      "app_settings.json" => AdminJson.settings(@settings),
      "logic_view.json" => AdminJson.logic(failed_logic()),
      "spoiler_run_view.json" => AdminJson.spoiler_run(%SpoilerProgress{level: 2, running: 3, cpu: 97}),
      "spoiler_run_view_complete.json" => AdminJson.spoiler_run(nil),
      "cheat_view.json" => CheatJson.view(cheat_view()),
      "cheat_names.json" => CheatJson.names(cheat_names()),
      "cheat_names_unknown.json" => CheatJson.names(unknown_names()),
      "spoiler.json" => spoiler(),
      "spoiler_settings.json" => SpoilerJson.settings(spoiler_settings()),
      "spoiler_placements.json" => spoiler_placements(),
      "spoiler_paths.json" => spoiler_paths(),
      "spoiler_lines.json" => spoiler_lines(),
      "spoiler_findings.json" => SpoilerJson.findings(%{lines: [302, 1200], more: true}),
      "replay.json" => Replay.of(replayed(), Map.put(StateJson.summary(summary()), "finishedAt", 1_766_221_920_000)),
      "event_range.json" => RangeRoutes.page("events", 450, 200, newest_events()),
      "check_range.json" => RangeRoutes.page("checks", 297, 290, ["Crossroads", "Greenpath"]),
      "sent_item_range.json" => RangeRoutes.page("items", 1, 0, Ranges.sent_items(slot_detail(), "")),
      "received_item_range.json" => RangeRoutes.page("items", 2, 0, Ranges.received_items(slot_detail(), "")),
      "connection.json" => ConnectionRoutes.connection("brave-otter.tracker.example:443", my_slots()),
      "slot_files.json" => ConnectionRoutes.slot_files(slot_files()),
      "blocked_step.json" => StateJson.blocked_step(blocked_step()),
      "blocked_item_step.json" => StateJson.blocked_item_step(blocked_item_step()),
      "blocked_item_names.json" => StateJson.blocked_item_names(%BlockedItemNames{items: ["Geo", "Mothwing Cloak"]}),
      "blocked_working.json" => BlockedRoutes.working(75),
      "slot_pack_map.json" => slot_pack_map(),
      "pack_logic.json" => PackViews.logic(pop_tracker(), pack(), %{names: @checks, items: true, last: nil}),
      "pack_logic_stopped.json" => PackViews.with_last_items(PackViews.status(:server_not_running), last(), pack()),
      "game_icon_refs.json" => GameIconRoutes.refs([@icon]),
      "game_icon_admin_list.json" => GameIconRoutes.admin_list([@icon], ["Super Mario 64"]),
      "game_icon_index.json" => JSON.decode!(GameIconIndex.to_json(%GameIconIndex{icons: [@celeste]})),
      "game_icon_result.json" =>
        JSON.decode!(
          GameIconResult.to_json(%GameIconResult{icons: [@celeste], error: "It is no PNG, JPEG, GIF or WebP image"})
        )
    }
  end

  # Ada's Greenpath waits for her cloak: one copy at a check of Bob's not followed further, one at a check followed on
  # elsewhere in the answer; without the checks' names
  defp blocked_step do
    ada = %BlockedStep{slot: 1, slot_name: "Ada-HK", game: "Hollow Knight", state: "REACHABLE", ref: 3, again: true}
    bob = %BlockedStep{slot: 2, slot_name: "Bob-SM64", game: "Super Mario 64", state: "UNKNOWN", note: "DEPTH", ref: 2}
    cloak = %BlockedNeed{item: "Mothwing Cloak", flags: 1, player_name: "Ada-HK", at: [bob, ada], copies: 3}
    asked = %{ada | location: "Greenpath", state: "BLOCKED", by: "ANY", needs: [cloak]}
    %{asked | more: 1, enough: false, ref: 1, again: false}
  end

  # Where Ada's cloak lies, with the checks' names: one of the seed's two copies is found
  defp blocked_item_step do
    star = %BlockedStep{slot: 2, slot_name: "Bob-SM64", game: "Super Mario 64", location: "Star 1", state: "REACHABLE"}
    cloak = %BlockedNeed{item: "Mothwing Cloak", flags: 1, player_name: "Ada-HK", at: [star], copies: 1}
    %BlockedItemStep{slot: 1, slot_name: "Ada-HK", game: "Hollow Knight", need: cloak, placed: 2}
  end

  # The pack's map for a slot with two checks, one on it; its second map has no image, its grid one item and a blank
  defp slot_pack_map do
    path = "api/sessions/brave-otter/player/1/pack"
    PackViews.slot_pack_map(pack(), @checks, &"#{path}/items/#{&1}", &"#{path}/maps/#{&1}")
  end

  defp pack do
    well = %{name: "Old Well", area: "Overworld", x: 10, y: 20, size: 20, checks: ["Crossroads", "Elsewhere"]}
    cave = %{name: "Cave", image: nil, type: nil, hash: nil, width: nil, height: nil, size: 16, border: 0, places: []}
    image = %{image: "maps/0-0123456789abcdef.png", type: "image/png", hash: "0123456789abcdef", width: 64, height: 48}
    overworld = cave |> Map.merge(image) |> Map.merge(%{name: "Overworld", size: 20, border: 2, places: [well]})
    sprite = %{sheet: 0, x: 0, y: 0, width: 32, height: 32, full_width: 64, full_height: 64}
    sheet = %{file: "items/0-fedcba9876543210.png", type: "image/png", hash: "fedcba9876543210", width: 32, height: 32}

    items = %PackItems{
      compact: PackItems.new_node(:grid, rows: [[0, -1]]),
      items: [PackItems.new_item("cloak", name: "Mothwing Cloak", type: "toggle")],
      sheets: [sheet],
      sprites: %{"images/cloak.png" => sprite}
    }

    %PreparedPack{
      id: "hallownest-1.2.0",
      name: "Hallownest Map Pack",
      version: "1.2.0",
      maps: [overworld, cave],
      tabs: [%{title: "Below", maps: ["Cave"]}],
      check_sections: %{"Crossroads" => "@Old Well/Bucket", "Greenpath" => "@Oak/Chest"},
      items: items
    }
  end

  # The slot's last known items, and what its PopTracker says while it runs
  defp last do
    cloak = PopTrackerReport.item_state(icon: "images/cloak.png", type: "toggle", active: true)
    items = %{"cloak" => cloak}
    %PopTrackerReport{status: :running, pack: "hallownest-1.2.0", items: items, items_at: 1_766_221_200_000}
  end

  defp pop_tracker do
    sections = %{
      "@Old Well/Bucket" => %{level: 6, available: 1, visible: true},
      "@Oak/Chest" => %{level: 5, available: 1, visible: false}
    }

    %{last() | sections: sections, tabs: ["Below"], reported_at: 1_766_221_260_000}
  end

  # The summary's events, then Ada's goal
  defp replayed do
    goal = %{"type" => "goal", "ts" => 1_766_221_900_000, "slot" => 1}
    StateJson.summary(summary())["events"] ++ [goal]
  end

  defp newest_events, do: summary() |> StateJson.summary() |> Map.fetch!("events") |> Ranges.feed(nil, "all", "")
  defp slot_detail, do: StateJson.player_detail(player_detail())

  # Ada's own slot, one still locked, a hosted one whose Minecraft server runs here
  defp my_slots do
    own = %{name: "Ada-HK", game: "Hollow Knight", password: "slot-password-of-ada"}
    own = Map.merge(own, %{hosted: false, locked: false, tunnel: ""})
    locked = %{own | name: "Bob-SM64", game: "Super Mario 64", password: "", locked: true}
    dig = %{own | name: "Dig", game: "Minecraft Dig", password: "", hosted: true, tunnel: "tunnel-key-of-dig"}
    [own, locked, dig]
  end

  # One of a slot nobody knows the name of too
  defp slot_files do
    patch = %{name: "AP_7213_P2_Bob-SM64.apsm64ex", slot: 2, size: 48_213}
    ghost = %{name: "AP_7213_P9_Ghost.apbp", slot: 9, size: 0, slot_name: nil, game: nil}
    [Map.merge(patch, %{slot_name: "Bob-SM64", game: "Super Mario 64"}), ghost]
  end

  # Two cheats, one for two locations and one without a value; two locked slots, one whose key's place isn't known
  defp cheat_view do
    places = ["Ada-HK · Crossroads", "Bob-SM64 · Star 1"]

    %{
      slots: ["Ada-HK", "Bob-SM64"],
      done: false,
      cheat_hints: true,
      available: true,
      log: [
        %{
          ts: 1_766_221_320_000,
          admin: "Ada (Session-Manager)",
          action: "location",
          slot: "Ada-HK, Bob-SM64",
          value: Enum.join(places, ", "),
          count: 2,
          values: places
        },
        %{
          ts: 1_766_221_260_000,
          admin: "Cleo",
          action: "release",
          slot: "Bob-SM64",
          value: nil,
          count: 1,
          values: []
        }
      ],
      locked: [
        %{slot: "Bob-SM64", key: "Lockageddon Key 1", key_location: "Crossroads", key_world: "Ada-HK"},
        %{slot: "Dig", key: "Lockageddon Key 2", key_location: nil, key_world: nil}
      ]
    }
  end

  defp cheat_names do
    %CheatNames{
      items: ["Geo", "Mothwing Cloak"],
      locations: ["Crossroads", "Greenpath"],
      incoming: [%{location: "Star 1", world: "Bob-SM64", item: "Mothwing Cloak"}],
      placements_known: true,
      hint_locations: ["Greenpath"],
      hint_items: ["Geo", "Mothwing Cloak"],
      slot_hint_items: ["Geo"],
      item_copies: %{"Geo" => 12, "Mothwing Cloak" => 1},
      available_locations: ["Crossroads"]
    }
  end

  # A hint for a slot named by its number (Bobby is its alias), with its location, the copy needed next
  defp hint_asked do
    asked = %CheatRequest{action: :hint, slot: "Bobby", value: "Power Star", number: 2}
    %{asked | pick: :next, detail: :location}
  end

  # Several locations at once: one of the request's slot, one checked to it, one of a slot named by its number
  defp cheat_for_several do
    picks = [
      %CheatPick{value: "Crossroads"},
      %CheatPick{value: "Star 1", from: "Bob-SM64"},
      %CheatPick{value: "Star 2", count: 3, slot: "Bobby", number: 2}
    ]

    %CheatRequest{action: :location, slot: "Ada-HK", picks: picks}
  end

  defp spoiler do
    spheres = [
      %Sphere{number: 0, entries: ["Lantern (Ada-HK)"], checked: [false]},
      %Sphere{number: 1, entries: ["King's Pass (Ada-HK): Power Star (Bob-SM64)"], checked: [true]}
    ]

    seed = "12345678901234567890"
    playthrough = %Playthrough{seed: seed, spheres: spheres, lines: 4321, unreduced: true, paths_from: 4000}
    SpoilerJson.playthrough(playthrough, ["Ada-HK", "Bob-SM64"], 728)
  end

  defp spoiler_settings do
    lines = ["Sly_1 (Ada-HK): Geo (Ada-HK) costing 3 Geo"]

    %Settings{
      general: [{"Filling Algorithm", "balanced"}],
      slots: [
        %{number: 1, name: "Ada-HK", game: "Hollow Knight", options: [{"Death Link", "No"}]},
        %{number: 2, name: "Bob-SM64", game: nil, options: []}
      ],
      sections: [%{title: "Shop Prices", lines: lines, more: true}]
    }
  end

  defp spoiler_placements do
    star = %Placement{location: "King's Pass", finder: "Ada-HK", item: "Power Star", receiver: "Bob-SM64"}
    cloak = %Placement{location: "Star 1", finder: "Bob-SM64", item: "Mothwing Cloak", receiver: "Ada-HK"}
    key = %Placement{location: "Star 2", finder: "Bob-SM64", item: "World Key 1", receiver: "World Locks"}
    known = %{star => {true, []}, cloak => {false, []}, key => {false, ["Ada-HK"]}}
    SpoilerJson.placements({728, 200, [star, cloak, key]}, &Map.fetch!(known, &1))
  end

  defp spoiler_paths do
    path = %PathEntry{location: "Star 1", slot: "Bob-SM64", regions: ["Menu", "Bob-omb Battlefield"]}
    SpoilerJson.paths({1, 0, [path]})
  end

  defp spoiler_lines do
    lines = ["Locations:", "", "King's Pass (Ada-HK): Power Star (Bob-SM64)"]
    SpoilerJson.lines(%{from: 300, total: 4321, lines: lines})
  end

  # Before the logic has counted anything, without the spoiler log's placements
  defp unknown_names do
    places = ["Crossroads"]
    unknown = :logic_starting
    items = ["Geo"]
    %CheatNames{locations: places, hint_locations: places, items: items, hint_items: items, available_unknown: unknown}
  end

  defp failed_logic,
    do: %LogicProgress{status: :failed, since: 1_766_217_600_000, problem: "KeyError: 'Mothwing Cloak'"}

  # Two slots found, a game the release lacks, a file that is no player YAML
  defp inspected do
    %{
      worlds: [
        %{file_name: "ada-hk.yaml", name: "Ada-HK", game: "Hollow Knight"},
        %{file_name: "bob.yaml", name: "Bob-SM64", game: "Super Mario 64"}
      ],
      problems: [
        Refusal.of(:yaml_not_player, file: "notes.yaml"),
        Refusal.of(:no_apworld, game: "Super Mario 64", version: "0.6.8")
      ],
      invalid: ["notes.yaml"],
      versions: [
        %{
          game: "Hollow Knight",
          newest: "1.2.0",
          older: [
            %{hash: String.duplicate("5f", 32), version: "1.1.0"},
            %{hash: String.duplicate("a0", 32), version: nil}
          ]
        }
      ]
    }
  end

  # A running session as its Session-Manager Ada, who plays it too, has it listed
  defp running_entry do
    Map.merge(@finished_entry, %{
      avatars: %{"Ada" => @avatar},
      id: "brave-otter",
      seed_name: "12345678901234567890",
      spoiler_ready: false,
      status: :live,
      finished_at: nil,
      finished_by: nil,
      players: ["Ada", "Bob"],
      my_slots: ["Ada-HK"],
      my_role: "manager",
      slots: 2,
      percent: 25.0,
      checked: 1,
      online: 1,
      reopen_until: nil,
      deletes_at: nil,
      server: %{
        status: :running,
        seed: "AP_12345678901234567890.archipelago",
        since: 1_766_217_600_000,
        last_exit_code: nil,
        restarts: 0
      }
    })
  end

  # An Administrator's: no limit of their own, an invited account by its address
  defp overview do
    %{
      sessions: [@finished_entry],
      ap_versions: ["0.6.8"],
      users: ["Ada", "Bob"],
      people: [%UserRef{id: @bob, name: "Bob"}, %UserRef{id: @cleo, email: "cleo@example.org"}],
      capacity: 8,
      suggested_id: "brave-otter",
      taken: ["calm-fox"],
      in_use: 1,
      left: nil
    }
  end

  defp new_session_view do
    %{
      ap_versions: ["0.6.8"],
      suggested_id: "brave-otter",
      people: [%UserRef{id: @bob, name: "Bob"}],
      left: 1,
      capacity: 8,
      running: 2,
      taken: ["calm-fox"]
    }
  end

  # Every slot is done: it finishes soon; one slot is hosted here, open to all
  defp session_view do
    session = %{
      id: "brave-otter",
      seed_name: "12345678901234567890",
      ap_version: "0.6.8",
      created_at: 1_766_131_200_000,
      options: %SessionOptions{},
      worlds: [
        %WorldPlan{name: "Ada-HK", users: ["Ada"], user_ids: [@ada]},
        %WorldPlan{name: "Dig", hosted: true, direct: true, open: true}
      ],
      finishes_at: 1_766_221_320_000,
      finished_at: nil,
      reopen_until: nil,
      keep: false,
      keep_running: true,
      deletes_at: nil,
      percent: 25.0,
      checked: 1,
      total: 4
    }

    people = [%UserRef{id: @bob, name: "Bob"}]
    %{session: session, ap_versions: ["0.6.8"], users: ["Ada", "Bob"], people: people}
  end

  defp creation_done do
    created = %{id: "brave-otter", seed_name: "12345678901234567890", locked: ["Bob-SM64"]}
    %{@creation | state: :done, progress: nil, created: created}
  end

  defp creation_failed do
    output = "Traceback (most recent call last):\nOptionError: no world would start open"
    %{@creation | state: :failed, progress: nil, error: Refusal.of(:generation_all_locked, [], output)}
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
      progression_sent: 1,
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
      last_online_at: 1_766_217_600_000,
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
        %SessionPerson{id: @ada, name: "Ada", role: "manager", slots: ["Ada-HK"], avatar: @avatar},
        %SessionPerson{id: @cleo, name: "Cleo", role: "watcher", deleted: true},
        %SessionPerson{id: @bob, name: "Bob", role: "player", slots: ["Bob-SM64", "Couch-Coop"]}
      ],
      you: @ada
    }
  end

  defp error_json(refusal, language), do: refusal |> Refusals.worded(language) |> ApiError.to_json() |> JSON.decode!()

  # The accounts of the summary's people
  defp setup do
    %Setup{
      seed_name: "seed",
      ap_version: nil,
      options: nil,
      created_at: ~N[2025-12-20 08:00:00],
      worlds: %{},
      members: %{@ada => "Ada"},
      avatars: %{@ada => @avatar}
    }
  end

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
      font_scope: "headings",
      avatar: @avatar,
      avatar_upload: "on"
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

  # The palettes with the colours of the sample alone
  defp bridge_info do
    user = %User{id: @ada, name: "Ada", password_hash: "", theme: "nes", theme_mode: "dark", language: "de"}
    offered = BridgeRoutes.downloads_json(%{downloads() | downloads: Enum.take(downloads().downloads, 1)})
    info = BridgeInfo.json(user, offered)
    default = BridgeInfo.json(%{user | theme: nil}, offered)
    colors = ["background", "shadow"]
    %{info | "light" => Map.take(default["light"], colors), "dark" => Map.take(default["dark"], colors)}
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
      language: "en",
      avatar: @avatar,
      avatar_block: %{since: 1_766_304_000_000, by: "Ada"}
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
    # A default when missing; an enum only by its codes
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
    # A role only by its code; one is needed
    assert {:error, _role} = Requests.role(%{"role" => "MANAGER"})
    assert {:error, _missing_role} = Requests.add_person(%{"userId" => "x"})
    assert {:ok, %{user_id: nil, email: nil}} = Requests.watcher(%{})
    # A slot's logic by its name, one of the two; one is needed
    assert {:ok, %{by: "PACK"}} = Requests.available_by(%{"by" => "PACK"})
    assert {:error, _logic} = Requests.available_by(%{"by" => "THEIRS"})
    assert {:error, _none} = Requests.available_by(%{})
  end

  test "the session admin's requests too" do
    assert SessionRequests.to_inspect(%{"yamls" => []}) == {:ok, %{yamls: [], ap_version: nil, locks: false}}
    assert {:error, _missing} = SessionRequests.to_inspect(%{})
    assert {:error, _content} = SessionRequests.to_inspect(%{"yamls" => [%{"fileName" => "a.yaml"}]})

    form = %{"id" => "brave-otter", "yamls" => [], "worlds" => [%{"name" => "Ada-HK", "keys" => %{"min" => 2}}]}
    assert {:ok, %{options: %SessionOptions{}, worlds: [plan]}} = SessionRequests.create(form)
    # The most keys are the least ones without a number of their own
    assert plan == %WorldPlan{name: "Ada-HK", keys: %{min: 2, max: 2}}
    assert {:error, _options} = SessionRequests.create(Map.put(form, "options", nil))
    assert {:error, _module} = SessionRequests.create(Map.put(form, "options", %{"plando" => ["everything"]}))
    assert {:error, _no_id} = SessionRequests.create(Map.delete(form, "id"))

    assert SessionRequests.slot_players(%{}) == {:ok, %{user_ids: [], open: false, hosted: nil}}
    assert {:error, _hosted} = SessionRequests.slot_players(%{"hosted" => "yes"})
    assert {:error, _keep} = SessionRequests.switch(%{}, "keep")
    # The settings' defaults where one is missing
    defaults = %{@settings | sessions_per_user: 1}
    assert AdminRoutes.settings(%{}) == {:ok, defaults}
  end

  test "a cheat asked for: its defaults, its enums by their serial names only" do
    geo = %{"action" => "item", "slot" => "Ada-HK", "value" => "Geo"}
    assert {:ok, %CheatRequest{pick: :random, detail: :slot, number: nil, picks: []}} = CheatRequest.from_object(geo)
    assert {:ok, %{value: nil}} = CheatRequest.from_object(%{geo | "value" => nil})
    assert {:error, _no_slot} = CheatRequest.from_object(%{"action" => "item"})

    for wrong <- [
          %{"action" => "ITEM"},
          %{"value" => 5},
          %{"pick" => "first"},
          %{"detail" => "LOCATION"},
          %{"number" => "2"},
          %{"picks" => [%{"count" => 2}]},
          %{"picks" => [%{"value" => "Geo", "count" => "2"}]}
        ] do
      assert {:error, _why} = CheatRequest.from_object(Map.merge(geo, wrong)), inspect(wrong)
    end
  end
end
