# Randogeddon: Done

The finished phases as they were planned and done, with what was decided on the way, moved here from `TODO.md` unchanged when Phase 22 began. What each version brought: `CHANGELOG.md`.

## Phase 1: Basic Tracker (done)

*One session, run by hand: generate, deploy, watch.*

- [x] Archipelago 0.6.8 server in Docker (MultiServer), seed generation and deployment scripts, Traefik routes
- [x] Kotlin tracker (Ktor) following the room over the AP protocol, one Tracker connection per slot
- [x] Compose Multiplatform web dashboard (Kotlin/Wasm), installable as a PWA on Android and iOS
- [x] People and their worlds (`session.yaml`), play time, connection log, person and world views
- [x] World Locks APWorld: worlds locked until their key is found, seeds stay completable
- [x] Hint switches (point hints, automatic hints), hint points per world, hint filters
- [x] Demo session with simulated players
- [x] Renamed to Randogeddon; dashboard at `randogeddon.eratiem.net`, the session's game server at
  `<session-id>.randogeddon.eratiem.net:443` (`BASE_DOMAIN` in `.env`)

## Phase 2: User Login (done)

*Nobody sees anything of the session without logging in.*

- [x] Generate a login (username + random password) for every person of the session
    - People come from `session.yaml`; the username defaults to the person's name.
    - Passwords are stored only as hashes (Argon2id); the plain password is shown once.
    - The logins are printed once when they are generated (`randogeddon logins` in the tracker container); the host
      hands them to the players. Phase 5 replaces this with invitations.
- [x] Login page; the dashboard is only accessible when logged in
    - Session cookie (HTTP-only, Secure, SameSite=Strict) with an expiry (30 days), logout.
    - Rate limiting (5 per minute per address) and a short delay on failed logins.
    - A plain HTML form in `index.html`, not part of the Compose canvas, so password managers can save and fill it.
- [x] No data before login
    - `/api/*` and `/api/stream` answer 401 without a valid session (403 for a user who isn't in the session).
    - The web app bundle and the login page contain no session data (no seed, names or worlds).
    - The service worker never caches API responses; logging out clears what the app has in memory.
- [x] PostgreSQL, from this phase on (new `postgres` service in compose)
    - Users are identified by a UUID from the start; the name is the display name, unique among active accounts.
    - Schema with Flyway migrations, access through Exposed (module `:database`; Exposed 1.6.1, Flyway 13.12.1,
      PostgreSQL JDBC 42.7.14).
    - Connection settings and password in `.env`.
- [x] ~~Generated room password for every session~~ Superseded by the slot passwords: a client's `Connect` carries
  only one password, so there is no room password any more and a session never runs open.
    - Logged-in players see the server address, their slot names and their passwords on the dashboard, so the login
      also guards access to the game.
- [x] Password per slot
    - Every slot (world) gets its own generated password; a player can only connect as their own worlds.
    - Checked by the **gateway** (`:gateway`, Kotlin) in front of MultiServer against the password field of the
      client's `Connect` packet, the same field every client (modded games included) already sends the room password
      in, so no client needs changes. MultiServer itself is reachable only inside the compose network.
    - The tracker connects to MultiServer internally and needs no password.
    - The gateway follows the Archipelago network protocol, not MultiServer's code: check it when the protocol
      changes (an Archipelago update with a new or changed `Connect`).
- [x] Tracker and gateway as native executables (GraalVM, Linux x86_64, `-march=x86-64-v3` for the i7-8700)

## Phase 3: Admin Panel (done)

*The host runs the session from the browser instead of the shell.*

- [x] Users can be marked as admins; only admins see and reach the panel (checked on the server, not only hidden)
    - `randogeddon admins --grant <person>`; `/api/admin/*` answers 403 for everyone else.
- [x] Create a session: upload the player YAMLs, set players, locks and hint options, generate the seed
    - Every slot gets one or more players (several: they play it together); new names get a login, shown once.
      Since Phase 5 the players are accounts, new people are invited by e-mail.
    - The gateway generates the seed; the game server starts on it.
    - Words: a player is a person (a user with a login), a slot is one YAML, the game only its title.
- [x] Random locks: a number of slots, picked at random, start open; all others start locked
- [x] APWorlds: the gateway reports each release's games; admins upload APWorlds into a library per release, remove
  them, and try ones made for another release
    - A YAML whose game the release lacks is flagged before generating; a failed generation names the games that may
      be the cause (named in the error, or with an untested APWorld).
- [x] Every option in the admin panel explains itself (an info tip on hover or tap)
- [x] Control the session: start, stop and restart the server, see its log, run server commands
    - Stop and restart ask once more; the log is live; the console keeps a command history.
- [x] Delete a session: stop the server, remove the seed, save and slot passwords
    - The logins stay: they belong to people, who will play again (see Phase 5).
- [x] Only one session at a time (creating a second one is refused until the first is deleted)
- [x] Optimal path: the spoiler playthrough rendered as a route (sphere by sphere)
    - Hidden by default (it is a full spoiler). Admins can reveal it at any time; all players of the session see it
      once the session is finished.
- [x] Finish a session
    - Automatically 2 minutes after every slot has reached its goal or was released, with a countdown on the
      dashboard that admins can cancel; an admin can also finish it by hand earlier (e.g. someone dropped out), and
      reopen it within 14 days if it was a mistake (not once it was completed, 100 %).
    - Past sessions are deleted automatically after `SESSION_RETENTION_DAYS` (90 by default); an admin can disable
      that per session.
    - A finished session no longer blocks a new one: it becomes a past session, viewable from a list.
    - Finishing stops the game server, makes the session read-only history, reveals the optimal path to its players
      and starts the auto-deletion timer of its users (Phase 5).
    - Finished sessions are kept until an admin deletes them; their players and the admins can see them. Automatic
      deletion can come with the auto-deletion of users (Phase 5).
- [x] Cheats: give items (`/send`), checks (`/send_location`), release and collect, from the panel
    - Every cheat is logged with who did it, and shown in the live feed as a cheat.
- [x] Cheat hints, if enabled for the session: admins give free hints (`/hint`, `/hint_location`)
- Two-factor login moved to Phase 5 (proper user management).
- [x] The **gateway** runs the game servers itself (not the tracker: so a tracker restart or update never drops
  the players; the gateway already sits in front of MultiServer)
    - The gateway image gets Archipelago (pinned release, world requirements, `serve.py`, World Locks).
    - It starts the MultiServer process with the session's options, and stops and restarts it on request (one session
      for now; one process per session comes with Phase 4).
    - It reads the server log and sends console commands through the process's stdin.
    - The tracker controls it over an internal API (own port, never published, shared token).
    - The separate `archipelago` container is removed; seed generation uses the gateway image (`ap-generate`),
      `scripts/generate.sh` stays as a CLI tool. Generating from the panel comes with "Create a session".
- [x] A session keeps the Archipelago version it was generated with
    - The gateway runs and generates only the releases it has; one release in the image for now, a second one is
      added next to it when an update comes.
    - Saved with the session, together with the APWorlds it used (custom worlds, World Locks).
    - The tracker image carries several Archipelago releases side by side; a session always runs on its own, so an
      update never breaks a running session. Releases no session uses any more can be dropped.

## Phase 4: Multiple Sessions (done)

*Several groups play at the same time on the same server.*

- [x] More than one session at the same time, each with its own MultiServer, seed, save and tracker state
    - As many run at once as the gateway has ports for (`AP_PORTS`); a finished session doesn't take one.
- [x] The dashboard lists the sessions a user is part of; the session is chosen after login
    - The only running one opens by itself; the top card switches between them. Each view has a link (`#/<id>`,
      `#/admin/<id>`, …).
- [x] Users of a new session: pick from the users of the existing sessions, or add new ones (login generated as in
  Phase 2)
- [x] Admins see and control all sessions
- [x] Each session's server is reachable from outside
    - One host name per session, `<session-id>.randogeddon.eratiem.net`, on 443 (TLS). Traefik routes the WebSocket
      to the gateway, which relays it by the host name to that session's MultiServer.
    - One Traefik router for `*.randogeddon.eratiem.net` with a wildcard certificate (DNS challenge through ClouDNS's
      API; the HTTP challenge has no wildcard certificates). A new session needs no change in Traefik or DNS.
    - DNS: one wildcard record `*.randogeddon.eratiem.net` pointing to the server.
    - Not paths (`randogeddon.eratiem.net/<session-id>`): Launcher-based clients would accept them, but many modded
      game clients only take host:port.
    - The gateway (Phase 2) already sees each connection's host name, so it can route to the session's MultiServer
      itself instead of one Traefik router per session.
    - The session ID: the admin picks it when creating the session, prefilled with a free readable suggestion
      (`friday-chaos`); a DNS label that starts with a letter, 3 to 40 characters.
    - The gateway routes by the host name (the first label), or by the path without a domain
      (`ws://localhost:38281/<session-id>`, local use and the demo).

## Phase 5: Proper User Management (done)

*Accounts belong to people, not to a session.*

- [x] When creating a session: select existing users, or add new ones by e-mail address
- [x] New users get an invitation mail with a link to choose their username and password
    - The link is single-use and works for 7 days; sending it again (or to another address) replaces it.
    - No open sign-up: an account can only be created with the link from an invitation mail, for the address the
      admin entered.
    - Mail via SMTP on `mail.example.net`, sender `randogeddon@example.net`, credentials in `.env`. The certificate
      is checked against `MAIL_HOST`; `MAIL_ADDRESS` connects to an internal address instead (the VM behind the same
      host as the mail server).
    - People log in with their name or their e-mail address.
- [x] As long as the user hasn't signed up, an admin can change the e-mail address; the old invitation stops working
- [x] Automatic account deletion, chosen when signing up
    - Delete after a time span (2 or 4 weeks, 3 or 6 months, 1 year) or never.
    - The time counts from the end of the user's last session (when it was finished, Phase 3).
    - The user is told 14 days before the deletion happens (and at least 2 days before); a running session postpones it.
    - Deleting removes only the account (login, e-mail address, settings). Sessions stay viewable: they keep the user's
      UUID and the name the user had in that session, saved with the session.
- [x] Display names are unique among active accounts
    - Checked without regard to case ("Alice" and "alice" can't both exist), at sign-up and when renaming; a deleted
      account frees its name.
    - The UI shows only the name; the UUID appears only when hovering over it (e.g. to tell a deleted user's name in
      an old session from a new account with the same name).
- [x] Two-factor login (TOTP, any authenticator app), first for admins, since they can cheat and delete sessions
    - Set up with a QR code on first admin login, with one-time recovery codes; optional for everyone else.
    - The secrets are encrypted (`TOTP_KEY`); `randogeddon admins --reset-2fa` for a lost device.
- [x] User settings page: change username, password, e-mail address and the auto-deletion setting
    - Changing the e-mail address needs a confirmation mail to the new address.
    - Renaming doesn't change the names saved in old sessions.

## Phase 6: Roles: Administrators, Session-Managers, Support and Watchers (done)

*Sessions belong to whoever creates them; people who don't play can follow a session, or help in it.*

- [x] Administrators: the admins of before (`users.is_admin`), account-wide
    - They reach everything: every session, the APWorlds, the users, the settings. Two-factor login stays required for
      them only.
    - Players and Session-Managers can't give them a part in a session (they see every session anyway).
- [x] Every user can create sessions, and is the Session-Manager of the ones they create
    - How many running sessions one user may manage at once is the Administrators' setting (default 1, 0 to 20; 0:
      only Administrators create sessions). The game servers' number still applies to everyone.
    - A Session-Manager manages their session: state, finish, reopen, keep, delete, the game server, console and log,
      the cheats, the spoiler log while it runs, and its people.
    - Co-managers: Session-Managers (and Administrators) make others Session-Managers of the session. A session keeps
      at least one, unless an Administrator takes the last one away. Sessions from before have none until an
      Administrator adds one.
    - Every cheat is logged with the role it was done as ("Bob (Session-Manager) gave …").
- [x] Support: helps the players of a session, given per session by its Session-Managers
    - Sees the spoiler log while the session runs; gives free hints (also without the session's cheat hints), gives
      items and checks locations. No release or collect, game server or console.
    - Every action is logged with their name and shown in the live feed ("Erin (support) gave …").
- [x] Watchers: an account that follows a session without a slot
    - Sees the session's dashboard, live feed and hints like its players do, and finds the session under their
      sessions later. No slot password, not in the people or progress.
    - The spoiler log only once the session is finished, as for players.
    - Added by the session's Session-Managers and by its players: by name, or an invitation for an address that has
      no account. Players take away watchers, not support or Session-Managers.
- [x] Share links: anyone with the link follows the session without a login, read-only (e.g. for a stream)
    - Made and turned off by the session's players and Session-Managers; a new link replaces the old one. Shown once,
      stored only as SHA-256; rate-limited.
    - The players' summary only: no passwords, no spoiler, no accounts, no connection.
- [x] Who sees which accounts: only Administrators see the user list with e-mail addresses (*Users*). Everyone else
      picks people by name and invites by e-mail only an address that has no account.
- [x] Nobody gets a second part in a session (one role besides playing; a Session-Manager may also play)
- [x] The panel (*Manage*) is everyone's: the sessions they manage with their people (who watches, supports or
      co-manages, added or removed while it runs); *General* is the Administrators'

## Phase 7: Patch File Downloads (done)

*Players of ROM-based games get their patch files from the dashboard, not from whoever has the server.*

- [x] Each player downloads the files of their own slots
    - From the dashboard, under the slot in *Your connection* (e.g. `AP_<seed>_P3_Alice-SM.apsm`); slots without a
      file show nothing.
    - The files come from the session's seed (`data/sessions/<id>/AP_<seed>.zip`), read by the gateway and handed
      out by the tracker; the ROM itself is never part of it.
    - A file belongs to a slot by `P<n>` in its name (`AP_<seed>_P<n>_…`, or with `-` as Factorio's mod); the
      spoiler log's `Player <n>: <name>` lines name the slot.
- [x] Which files: everything Archipelago writes for the slot that doesn't help cheating
    - ROM patches, mods (Factorio's zip), other per-slot output.
    - Never the multidata, anything named spoiler, or readable text that could show the way (`.txt`, `.log`,
      `.html`, `.md`, `.csv`).
- [x] Who may download what
    - Players: their own slots (a slot played together: each of its players).
    - Session-Managers and Administrators: every slot of the session (e.g. for someone who can't log in), in the
      panel's *Players*; on the dashboard they see only their own, like everyone.
    - Support, watchers and share links: none. Every download is logged.
- [x] A short how-to with the download: patching with the Archipelago Launcher (*Open Patch*, the player's own ROM)
- [x] How long: as long as the session exists, finished ones too (until it is deleted, by hand or after
      `SESSION_RETENTION_DAYS`)

## Phase 8: The Live Server (done)

*Updating the live server is one command, from images in our own registry; it holds only what runs.*

- [x] Two new VMs for the build infrastructure (the host's services), Docker Compose with pinned
      tags (every stack updates the same way: bump the tag, pull, `up -d`), behind the host's Traefik
    - **1020 `registry`** (`<internal-ip>`): **Artifact Keeper** at `pkg.example.org`: the tracker and gateway images
      (Docker/OCI) and the Maven repositories for the Gradle dependencies, in place of the Nexus; its data on its own
      disk. (Zot and Reposilite were tried first: no real single sign-on for Reposilite, so one registry for both.)
    - **1010 `auth`** (`<internal-ip>`): **Authentik** at `auth.example.org`, apart from the registry.
    - Their compose files in the repo (`infra/`), secrets only in their `.env`.
- [x] Maven in Artifact Keeper: the Nexus's proxies (Maven Central, Gradle plugins, Google, JitPack, PaperMC,
      Sonatype, …), one virtual `public` mirroring them all, and hosted repositories of our own; reading needs a token
      too (`infra/registry/provision.py`)
- [x] Authentik: one login for the infrastructure instead of one per service
    - Artifact Keeper by OIDC (the group `infrastructure` are its admins); machines use service accounts' tokens
      (`<service-account>` reads Maven, `<service-account>` pushes, `<service-account>` on the live VM pulls).
- [x] Randogeddon's Administrators log in through Authentik
    - An Authentik group (`randogeddon-administrators`) decides who is one; the account is linked by its verified
      e-mail address on the first login. Authentik's MFA replaces the app's two-factor login for them.
    - No password login for Administrators; if Authentik is away, `randogeddon admins --login` prints a one-time
      link. Players keep the normal login.
- [x] Images through the registry: built locally (WSL) as now, pushed to Artifact Keeper
      (`pkg.example.org/eratiem-network/randogeddon/{tracker,gateway}`): a release as its version and `latest`, any
      other commit as the commit and `edge`; plain `linux/amd64` images. The live VM pulls them (a read-only token)
      instead of tarballs.
- [x] The live server holds only what runs
    - `/srv/randogeddon`: `docker-compose.yml`, `docker-compose.proxy.yml`, `.env`, `data/`, `custom_worlds/`; the
      volumes `postgres-data` and `tracker-state`; no source code.
    - Randogeddon starts from scratch there (only a test account existed); `.env` stays.
    - The compose files work there without the build parts (`build:`, the Gradle secret).
- [x] One update command (`scripts/deploy.sh`, run from WSL)
    - Builds and pushes the images, copies the compose files over SSH, dumps the database to `/srv/backups/`, pulls
      and restarts, checks `/healthz`, the dashboard and the migrations.
    - `--rollback`: back to the previous image tag (code only; a migration that ran needs the dump).
- [x] Backups on the VMs: each update's dump and a daily one, kept 14 days; a restore tested once
    - Randogeddon's (`randogeddon-backup.timer`), Authentik's and Artifact Keeper's (`infra/stack-dump.sh` and their
      timers), on top of the Proxmox backup: a point before each update, and the database alone without the rest of
      the VM. Restored once into a scratch database on the live VM: every table as live.
    - Old images go too: `scripts/deploy.sh` keeps the running and the previous ones on the server, in WSL only
      what it just pushed.
- [x] README runbook: what is on the server, updating, rolling back, restoring, the `.env` keys
- [x] Versions: `0.<phase>.<step>`, every release tagged in git (`v…`) and in the registry; the changelog by version
- [x] Administrators' accounts follow Authentik: no two-factor login of the app's own for them, deleted when
      Authentik deletes the person (its webhook)
- [x] `.docs/INFRA.md`: the machines, what they keep, updating each stack, the tokens and where they live

## Phase 9: Multi-Language (done)

*Everyone reads the app in their language.*

- [x] Every text of the web app comes from one place per language instead of the code
    - Typed Kotlin in `:shared` (`i18n/*Texts.kt`, both languages side by side): a missing text doesn't compile, a
      test finds a dropped value or a language that borrows another's words.
    - English stays the default; the first other language is German ("du"). Decided in Phase 13: English and German
      are it for now; another one can be added later (its texts per group, the compiler and `TextsTest` find what's
      missing).
- [x] A language applies to every page: dashboard, person and world views, the panel, settings, login
    - Dates, times and numbers are formatted for the language (`14.11.2026, 08:17`, `1.234,5`).
    - Names from Archipelago (games, items, locations, slots) and its option values stay as they are.
    - Messages from the server are codes with their values (`Problem`): the web app words them, and the server words
      them in the request's language too (the `ap-language` cookie, else `Accept-Language`) for the login page.
      Feed lines it builds come in their parts. The mails go out in the recipient's language.
- [x] The language is a user setting, stored with the account (*Your account*; automatic follows the browser)
    - Before login: the language last used in this browser, else the browser's; the login page has a switch.

## Phase 10: More Themes (done)

*Everyone picks how the dashboard looks for them.*

- [x] Several themes, each with a light and a dark variant
    - The colours of before are the default theme (Randogeddon); a theme is a pair of palettes (`:shared`'s
      `Themes.kt`), each with its own item and status colours.
    - Ocean, Forest, Ember, High contrast, and inspired by Nintendo's consoles (colours only): N64, GameCube, Wii,
      Wii U, Switch, Switch 2.
    - `ThemesTest`: every palette at least as readable as the default, its item and status colours apart.
- [x] A theme applies to every page: dashboard, person and world views, the panel, settings, login, the share link
- [x] Theme and mode are a user setting, stored with the account (*Your account*, *Appearance*)
    - Mode: light, dark, or automatic (follows the device's light/dark setting and switches with it); the top card's
      button cycles it.
    - Active for that user on every device they log in with; other users are not affected.
    - Before login: the theme last used in this browser (the login page takes its colours), else the default theme in
      automatic mode.

## Phase 11: The Administrators' Account Page (done)

*Administrators who log in through Authentik manage their account there, not in Randogeddon.*

- [x] With single sign-on, *Your account* for an Administrator has no panels for the name, the password, the e-mail
      address, two-factor login and the account's deletion: Authentik holds those
    - The server refuses those changes for them too (not only hidden in the web app): the account routes and the
      two-factor routes (set up, turn on and off, new recovery codes).
    - A two-factor login an Administrator set up before (0.8.3 let them turn it off) is removed when they log in
      through Authentik; it isn't asked anyway.
    - Without single sign-on (no `OIDC_ISSUER`) nothing changes: Administrators keep those panels.
- [x] Instead, the first panel: *Your Authentik account*, a link to Authentik's user settings
      (`auth.example.org/if/user/`), where they change their name, password, e-mail address and two-factor login
    - The name and e-mail address follow right away: Authentik's `model_updated` event for the user, sent by a
      notification rule like the deletion's (`infra/auth/setup.py`, the same webhook token), names the subject and
      the new values. The next login through Authentik catches up on anything missed, the Administrator status
      included.
- [x] The other settings stay: language and appearance

## Phase 12: Randogeddon Bridge (done)

*Games that can't do TLS connect to `localhost`; the bridge takes them to their session securely.*

- [x] A small app on the player's PC (Go, one binary per OS: Windows, Linux, macOS Intel and ARM; no CGO, all built
      in the Docker build), its GUI a page in the default browser served by the app on localhost, styled like
      Randogeddon; English and German
    - Top left "Randogeddon" with a link out to the website; top right the user (icon, name) and logout.
    - A table: a heading row, then one row per open connection: session, slot, address (`localhost:<port>`, copy),
      state, close; below them session and slot as dropdowns and *Open*.
    - Several connections at once, each on a random free local port (`127.0.0.1` only).
- [x] Login with a long key from the dashboard (*Your connection*: *Make a key*, shown once to copy), so Authentik
      Administrators can use it too and the app never sees a password; kept in the user's config directory until
      logout
    - A key is a login of its own kind (`bridge`, 30 days) that reaches only what the app needs (who, the sessions,
      a session's connection); no settings, no panel.
- [x] The relay works on the WebSocket level: the game connects to `ws://localhost:<port>`, the bridge to
      `wss://<id>.randogeddon.eratiem.net` (Traefik and the gateway route by host name), every message both ways
    - It fills the chosen slot's name and password into the game's `Connect`: nothing to type in the game.
    - States: waiting for the game, connected, error (the server's words); a new game connection tries again.
- [x] Download from the dashboard (*Your connection*, per OS), with how to start an unsigned app (SmartScreen,
      Gatekeeper)
- [x] Each tagged release publishes the bridge's builds to Artifact Keeper (`pkg.example.org`, a generic repository,
      with their SHA-256 sums); from 1.0.0 on also as a GitHub release (with the version's changelog)
- [x] No plain, unencrypted port for game clients: `wss://` stays the only way in

## Phase 13: Polish and Bug Fixes (done)

*Everything tested by hand, and what comes up fixed.*

- [x] Every page, role and flow tested in a browser (and on a phone): logins (password, two-factor, Authentik, CLI
      link), invitations and sign-up, sessions from creation to deletion, cheats and support, watchers and share links,
      downloads, the mails, the bridge
    - English and German side by side are checked in Phase 16 (Phase 14's themes and fonts changed the pages once more)
- [x] A security scan with Fable 5.2: the server's routes and their checks (logins, roles, keys, share links), the
      gateway, the bridge, the infrastructure (Traefik, Authentik, Artifact Keeper, the VMs); what it finds is fixed
      or noted with why not
    - Scanned on 2026-11-16 at 0.13.14: 2 High, 9 Medium and 17 Low findings, all fixed or noted with why not
      (0.13.15 to 0.13.17); the findings are kept outside this repository
- [x] A second security scan with Fable 5.2, where the first was thin: the code since then, the page's own script,
      what stays open after a right ends, the limits' ways around, logs and disks, the versions on the servers,
      Authentik's own settings, the host's mail and firewall, the repository
    - Scanned on 2026-11-16 at 0.13.17: 1 Medium and 12 Low findings, all fixed or noted with why not (0.13.18,
      0.13.19); the findings are kept outside this repository
- [x] What comes up is collected here and fixed, phase by phase as needed
    - [x] Bug: an APWorld upload takes only one of the picked files instead of all (*APWorlds*, *Upload APWorld…*)
    - [x] Bug: choosing a theme doesn't explain itself enough (*Your account*, *Appearance*): the dropdown names the
          themes, but doesn't show what each looks like before it is picked
    - [x] Polish: switching the theme (or the mode) fades from the old colours to the new ones instead of jumping
    - [x] Polish: the mode button on the top card shows the mode it is in: a sun (light), a moon (dark), and for
          *Automatic* an icon of its own (e.g. the half-filled circle with an *A*), with the mode as its tooltip; today
          it is the same half-filled circle in every mode (`Icon.THEME`)
    - [x] Polish: an uploaded APWorld's file name is tidied: lower case, `-` instead of spaces, every other symbol
          removed
        - Archipelago imports an APWorld by its file name, which must be the world folder inside it: the file is
          named after that folder (`pokemon_emerald/` → `pokemon_emerald.apworld`, whatever it was called), which
          is lower case with `_` as a rule; a folder Python can't import (e.g. with a `-`) is refused
    - [x] Bug: an upload that would replace something says so and asks first (*Replace* / *Skip*): a file of the
          same name in the release's library, or another uploaded APWorld of the same game (by its manifest)
        - A game the release brings itself can't be replaced (Archipelago 0.6.8 loads its own world first and skips
          the APWorld): refused, with why
    - [x] Bug: while files are uploading, the release's list of uploaded APWorlds doesn't change; each file should
          show up as soon as it is added
    - [x] Polish: *Users* (Administrators) as pills (avatar, name; *invited* and *Administrator* marked on them)
          instead of one row each, in a box that scrolls once there are enough accounts
        - A click on a pill opens a floating panel with everything a row shows today: the address, the sessions,
          until when an invitation works, when the account deletes itself, and an invited one's *Send again* /
          *Other address*
    - [x] Polish: the panel shows the new-session form only after *New session* was clicked (or at
          `#/manage/new`); with no session running it no longer opens by itself (`Admin.kt`, the page falls back to
          `NEW_PAGE`), but says that none is running, next to the *New session* button
    - [x] Polish: *Your connection* wider, in two columns, so it isn't as tall (now 420 dp next to the tiles,
          `Dashboard.kt` `CONNECTION_WIDTH`, which get less room)
        - Left: the server, the slot (the dropdown), its name and password. Right: the slot's files, then the bridge.
          On a narrow screen one column, as now.
        - The slot's files get a small heading of their own (*Patch files*), always shown for a player: the
          picked slot's files to download, or that this slot has none (its game needs no patch).
    - [x] Polish: the bridge under *Your connection*
        - *Create key* instead of *Make a key* (German *Schlüssel erstellen*); the button and the key it makes come
          above the downloads
        - The downloads under a small heading of their own (e.g. *Downloads*, with the version), one row per system
          in this order, the architectures as buttons:
          `Windows  x86_64  ARM64` / `macOS  Intel  Apple Silicon` / `Linux  x86_64  ARM64`
        - One ⓘ only, next to *Randogeddon Bridge*: what it is and how it is set up, then how to start the unsigned
          app (now the downloads' own ⓘ, which goes)
        - Windows ARM64 is new: a sixth build (`windows/arm64`, `kotlin.Dockerfile`'s bridge stage); the downloads
          route and `publish-bridge.sh` take it as it is
    - [x] Polish: removing APWorlds by selecting them, instead of a × on each pill (on a long pill the × was
          squeezed away, and on a phone the question didn't fit its line)
        - Each release's library gets a *Remove…* button next to *Upload APWorld…*: it switches the uploaded pills
          to selectable (a click marks one; hand-placed ones can't be picked), with *Remove (n)* and *Cancel* below
          them, on their own line
        - *Remove (n)* asks once more, naming the files, then removes them, with a line for each, as the uploads do
    - [x] Polish: uploading and removing APWorlds faster. Each file makes the release list its games again
          (`list_games.py`, every world loaded: about 5 s), twice for one that is refused.
        - Archipelago's Python files compiled in the image (`python -m compileall` in `kotlin.Dockerfile`'s
          archipelago stage): the gateway can't write `__pycache__` there, so every listing compiled all 1,827 files
          again. Measured: 5 s → 2.2 s per listing; generating and starting game servers gain the same way.
        - Several files in one request, uploads and removals alike: one listing for all of them (and once more if
          one is refused and taken out again), instead of one per file
    - [x] Bug: after a click inside a user's floating panel (*Users*), it can't be closed any more (neither × nor a
          click outside)
    - [x] Polish: the floating panel becomes a user information panel, everything about the account in one place
        - Its fields, each with its label: name, e-mail address, ID (to copy), state (active, invited), group
          (Administrator or not), made on, the invitation (until when its link works), auto-deletion and when the
          account deletes itself; *n/a* for what an account doesn't have (an invited one's name, a deletion that
          isn't planned)
        - The sessions it plays in as pills again, a click opens that session
        - Possibly more from the server (new fields of `AdminUser`): how they log in (password, Authentik), whether
          two-factor login is on, the last login. To be decided when it is fixed.
        - An invited one's *Send again* / *Other address* stay in it
    - [x] Bug: selecting a finished session breaks the view: the session shows no content, and after it the panel
          and *Your account* are empty too (until a reload)
        - The cause: any session's dashboard on a wide screen crashed since 0.13.2 (the tiles' row measured *Your
          connection*, which decided its columns by its own width), and Compose draws nothing after a crash
    - [x] Polish: the state on the top card (the game server's: connected, stopped) only for a session that isn't
          finished; a finished one has no game server
    - [x] Bug: zooming is broken again: sometimes it zooms in, but it doesn't zoom out any more
        - The app doesn't block the browser's zoom (Ctrl and the wheel, Ctrl +/−/0 reach it). On a phone, the login
          form's 12.5 px fields made it zoom in by itself, and over the app's canvas a pinch can't zoom back out:
          16 px now. On a computer, the page noticed a zoom by a media query on the exact pixel density, which can
          miss one like 1.3636…: by the window's size now
    - [x] Polish: *APWorlds*, *Remove…*: a *Select all* button next to *Remove (n)* / *Cancel* (all uploaded files of
          that release; again: none)
    - [x] Polish: the bridge's line in *Your connection*: `Bridge ⓘ` on the left, *Create key* on the right, without
          the line of text between them
        - Its ⓘ in parts, each with a small heading (the tip takes headed parts already, `InfoTip`'s `options`):
          what it is, what it does, how to use it (download, create a key, paste it, open a relay, the address into
          the game), then starting it per system: Windows, macOS, Linux, each its own part
        - A new key shows like the slot's password: hidden (dots) with *Show* / *Hide* and *Copy*, plus a button
          that closes the key's line (it is shown only this once, as now)
        - The bridge gets a heading of its own (*Randogeddon Bridge*) and can be collapsed: it folds away to the left,
          *Your connection* becomes one column again (as narrow as before 0.13.2), and the tiles beside it get the
          room; a button on the heading (or on the panel's edge while folded) opens it again; remembered in the
          browser
    - [x] Polish: the patch files go back under the slot and its password (left column, they belong to the slot); the
          right column is the bridge's alone
    - [x] Bug: a Session-Manager can remove themselves as Session-Manager (*People*): refused, in the panel (no
          *Remove* on their own entry) and by the server; another Session-Manager or an Administrator can
    - [x] Bug: an APWorld that imports `tkinter` doesn't load (e.g. `minecraft_dig.apworld`, for its client window):
          `ImportError: libtk8.6.so: cannot open shared object file`
        - The image's Python (`python:3.12-slim`) has `tkinter`, but not the Tk library it needs: `libtk8.6` into the
          archipelago stage (`kotlin.Dockerfile`). Importing it needs no screen; only opening a window would, which a
          world doesn't do while loading.
        - Checked what else: every bundled world of 0.6.8 loads in the image, and `kivy` (Archipelago's client
          toolkit) imports; Tk was the only library missing. A missing one shows in the panel with Python's error.
    - [x] Polish: the live feed's place (*Right* / *Left* / *Below*) is only offered where it can be beside the players;
          on a narrow screen (a phone) it is always below, so the dropdown goes there (the choice stays for wider
          screens)
    - [x] Feature: hosted slots, for games that run as a server of their own (the players join that server with their
          games, not Archipelago)
        - In the panel's slot player field, *Hosted* can be entered as the slot's player: then the slot's players are
          removed and its field to add more goes (no one plays it from Archipelago's side)
        - *Hosted* is reserved: no account can be named so (sign-up, renaming, invitations; `UserNames`)
        - *Your connection*: the session's players can pick a hosted slot too, but see only its patch files (no
          name, no password); its Session-Managers see its whole connection (server, slot, password, files), to set
          the game's server up
        - The dashboard and the panel show the hosted slots on a card of their own, *Hosted* (its time and checks are
          the slots' own, as for any slot); locks and hints treat it like any other slot
    - [x] Polish: without a login (logged out, or the login ended), the settings kept in the browser go back to the
          defaults (theme and mode, language, the live feed's place and visibility, the bridge folded or not); a login
          sets the account's again (theme, mode and language are stored with it; the rest starts from the default)
    - [x] Bug: *Your account* shows the user's ID (UUID) only in the name panel, which Administrators with single sign-on
          (Authentik) don't get: they see it too, e.g. in the *Your Authentik account* panel (`Settings.kt`, `acc.id`)
    - [x] Polish: the panel's *General* (Administrators) gets a last panel after *Settings*: the running versions of
          the tracker and the gateway (and the gateway's Archipelago releases), so a deploy can be checked there
    - [x] Polish: *Hosted* is a checkbox on the right of a slot's row in the new-session form (next to *starts
          locked*), instead of typing *Hosted* into the player field; ticking it asks once more, then removes the
          slot's players and its player field (unticking brings the field back)
    - [x] Bug: loading the YAMLs prefills a slot's player; a slot starts without players, they are added by hand
    - [x] Bug: ending (finishing) a session cancels its invitations that aren't accepted yet (accounts invited for it
          that haven't signed up: their links stop working and the invited accounts go, unless another running
          session has them; who invited them isn't recorded, so an Administrator's invitation counts the same)
    - [x] Polish: adding a player to a slot is a searchable dropdown (type to filter the accounts, pick one; an e-mail
          address offers the invitation as before), instead of the text field with suggestion buttons below it
    - [x] Polish: the new-session form adds no slots for YAMLs whose game the release has no APWorld for; they are
          summed up in one message (the files and their games), and someone who isn't an Administrator is told to ask
          one to upload the APWorld
        - While the form is open, an APWorld uploaded meanwhile (by anyone, in another view or another browser) takes
          effect by itself: the release's games are looked at again and the waiting YAMLs become slots, without
          uploading them anew
    - [x] Polish: *Generate and start* is only active once every slot has at least one player or is hosted; until
          then the form names the slots still without one. The server refuses such a session too (a new problem,
          e.g. `SLOT_WITHOUT_PLAYER`).
    - [x] Polish: *Generate and start* shows how far the generation is, as a bar with the stage's name (e.g. *Filling
          the items… 60 %*), instead of only a text while it runs
        - Archipelago's `Generate.py` reports no percentage, but logs its fixed stages (creating the worlds, the
          access rules, `generate_early` / `create_items` / `set_rules` / `generate_basic`, filling the items, the
          spoiler, writing the output files, the zip): each gets a share of the bar
        - The gateway keeps the latest stage per session while `Generate.py` runs and answers it on a small status
          route; the panel asks about every second while it generates
        - Filling the items takes most of the time and has no progress of its own: the bar waits there, the stage's
          name says why
    - [x] Bug: generating with a locked A Link Between Worlds slot fails ("No more spots to place 1 items"): ALBW
          places its dungeon keys in `pre_fill`, inside its own world, with a state of its own items, and World Locks had
          locked the world before: World Locks 1.1.0 locks the worlds in `stage_pre_fill`, after every world's
          `pre_fill`
    - [x] Polish: no menu of Compose's own on a right click (it had only *Copy*)
    - [x] Polish: diagrams in the Markdown files are Mermaid (```` ```mermaid ```` blocks, which GitHub draws), not
          drawn with box characters: the README's overview of Traefik, the gateway, the tracker and Postgres first;
          new diagrams in `.md` files only so
    - [x] Polish: the generation's bar asks more often (about every 300 ms instead of every second) and has more steps
        - The fill counts itself: Fill.py logs `Current fill step (<step>) at <n>/<total> items placed.` (steps *Early
          Items*, *Priority*, *Progression*, *Accessibility Corrections*): the bar moves within *Filling the items*
          by that count. Only every 1000 items, though, so a session of a few hundred items still waits there.
        - *Balancing multiworld progression for N Players.* is its own stage after the fill (or *Progression
          balancing skipped.*)
        - The bar spans the form's whole width, left to right (now at most 480 dp)
    - [x] Bug: *Your account* doesn't show the selected session's state on the top card: it shows the session (its
          progress, its game server's state) as the panel does; without one, that none is chosen, as everywhere else
    - [x] Polish: Randogeddon Bridge follows a theme (or mode, language) changed on the dashboard by itself, without
          logging in again: it asks for its info (`/bridge/info`) again regularly, e.g. with its key check every minute
          or when its page gets the focus back
    - [x] Polish: a locked slot can't be connected until its key is found
        - *Your connection* and the bridge show it as locked (no password, no relay) until it is unlocked
        - Hosted slots too: a locked hosted slot's game server can't connect either (its Session-Managers see its
          connection as locked until then; its players see its patch files as before)
        - The gateway refuses a game client's `Connect` for a locked slot (`ConnectCheck`), so the lock no longer rests
          on the honour system alone; it needs to know when a slot is unlocked (the tracker sees the key arrive and
          tells it, or the gateway reads it from the game server's save)
        - Built strictly: nobody's game client connects a locked slot, Session-Managers' and support's neither (the
          tracker's own connections go to the game server directly, not through the gateway, so the dashboard keeps
          seeing it)
    - [x] Polish: the panel's *Players* and *People* said the same twice: one *People*
        - Everyone of the session as a pill with their part (no slots on the pill); a click opens their panel: their
          slots (game, how far, how it stands), how far they are in the session, played, last active
        - In the panel: another part for them (a player becomes Session-Manager or support besides their slots), or
          taking theirs (a playing one only plays then)
        - The last Session-Manager stays, for Administrators too: someone else becomes Session-Manager first (the
          panel says so; `KEEP_MANAGER` on the server)
        - What was left of *Players* is *Patch files* (every slot's files from the seed), after *People*
    - [x] Polish: Randogeddon Bridge for hosted slots: offered to the session's Session-Managers and Administrators
          (they have the password), still not to its players, never a locked one
    - [x] Polish: Randogeddon Bridge on the command line, for the computer a hosted game runs on: `login` (the key from
          standard input), `slots`, `relay -session -slot [-port]`, `logout`
    - [x] Polish: Randogeddon Bridge quits once its page or the browser is closed (unless back within 10 seconds)
    - [x] Polish: a login through Authentik ends with the Authentik session (its back-channel logout); an open
          dashboard notices within 30 seconds
    - [x] Polish: the cheat *Check a location* from the slot or to it (another world's location holding its item)
    - [x] Polish: the spoiler log's playthrough marks the steps already checked, reads *Item @ Check*, and has a
          search that filters its rows
    - [x] Bug: the page scrolls, but shows no scroll bar (drawn on a canvas): one on everything that scrolls
    - [x] Bug: a login ended at Authentik showed "not logged in" in a field instead of the login form
    - [x] Bug: the playthrough's *Fold all* / *Unfold all* didn't follow the list (the filtered spheres, folding by hand)
- [x] Open points from earlier phases looked at again: the only one was which languages follow (English and German
      stay, see Phase 9)

## Phase 14: More Themes (done)

*More themes to pick from, grouped, and clear that the console-inspired ones are only inspired.*

- [x] SteamOS as a theme too (asked for later), in a group of its own, named in the trademark notice (Valve)
- [x] Console-inspired themes, each light and dark: NES, SNES, PlayStation (PS1), PS2, PS3, PS4, PS5, Xbox, Xbox 360,
      Xbox Series X|S
- [x] More of Randogeddon's own themes (not inspired by anything): Midnight, Sakura, Terminal, Sepia
- [x] The themes grouped under *Your account*, *Appearance*: Randogeddon's own, Nintendo, PlayStation, Xbox (the theme
      cards under a small heading per group)
- [x] A trademark notice under the theme cards (and in the README): the console themes are only inspired by those
      consoles' colours; the names are their owners' trademarks, and Randogeddon isn't affiliated with or endorsed by
      Nintendo, Sony or Microsoft
- [x] A theme can bring its own font (e.g. a pixel font for NES/SNES); under *Appearance* a font choice beside the
      mode: *The theme's* (the default), *Randogeddon's original*, or the font of another theme; stored with the
      account like the theme and the mode
    - Fonts bundled with the app (free licences only, e.g. SIL OFL), loaded only when used; every font must still
      be readable at the dashboard's small sizes (a pixel font maybe only for headings)
    - Done in the web app (0.14.3): 25 fonts, one per theme but the default; display fonts in the headings, or
      everywhere if chosen. The login page follows nothing
    - [x] The bridge's page follows the font too (as it follows the theme): the bridge fetches the font's files
          from the dashboard and serves them on its own page (0.14.4)
- [x] Each new theme passes `ThemesTest` (readable like the default, item and status colours apart): all 26 themes
      do, light and dark; it also asks now that the accent is readable on the panel
- [x] Where the font shows is a choice for every font (asked for later): as the font is made, all text, or the
      headings only
- [x] A font change is animated (asked for later): the page's letters take the new font one by one, in no order
- The check of every page in English and German side by side is Phase 16 now

## Phase 15: More Polish (done)

*What the Administrators still miss for the accounts.*

- [x] An Administrator can time an account out (for a while), suspend it (until taken back) or delete it, under
      *Users*; never their own
    - Decided: time-outs of 1 hour, 1 day, 7 days or 30 days; the login form and a mail tell them, with a reason
      if one is given; never an Administrator's account (they are managed where they log in); their sessions go
      on, and a session whose Session-Manager is kept out tells its people to turn to an Administrator
- [x] *Sessions per user* moves from the settings into the user panel: the Administrator sets it per user. It counts
      the sessions that user created (not the ones they were made Session-Manager of)
    - Decided: a default (the setting so far, in the users' card) plus an account's own number in its panel

## Phase 16: English and German Side by Side (done)

*Every page reads right in both languages, with the themes and fonts there are now.*

- [x] Every page checked in English and German side by side (moved here from Phase 13, then from Phase 14: the new
      themes and fonts changed the pages once more), and what comes up fixed
    - [x] The texts read in both languages, about 150 changed; the font's animation only after a change by hand
          (0.16.1)
    - [x] The pages looked through (0.16.3): *No session* with a bubble to the panel's button, *Managed via
          Authentik*, choice buttons for language, mode and font mode, *SSO (Authentik)*, the self-created sessions'
          limit with arrows, more time-out steps, the title goes to the main page
    - [x] The font mode's first choice is *Font's default* (0.16.14)
- [x] A fresh install starts without errors: the gateway waits for its login and the tables (0.16.2)
- [x] The address from Authentik is taken over, and whether Authentik calls it verified is kept and shown (0.16.3,
      V22)
- [x] Support (asked for later)
    - [x] Support sees its sessions in the panel (0.16.4)
    - [x] Support helps in the panel only, and adds watchers and makes the share link there (0.16.5)
    - [x] The panel's *Support* section no longer flickers (0.16.5)
- [x] The panel is the *Management panel* (German *Verwaltung*) (0.16.5)
- [x] The spoiler log stays usable (asked for later, 0.16.4): steps checked from the checked locations, drawn
      icons, an × to empty a search, the full log 300 lines at a time, its search on the server (one per user at a
      time, half a second apart)
- [x] Names with rules (asked for later)
    - [x] User names only `[A-Za-z0-9_]`, names that pass for Randogeddon or its staff reserved (0.16.5)
    - [x] Unwanted words in user names and session IDs (0.16.5), from three newer lists, about 9,600 words of 17
          languages, ordinary words taken out against frequency lists (0.16.9)
    - [x] A session ID checked as it is typed (0.16.6)
- [x] A new session while it generates (asked for later)
    - [x] Only the ID, the stage and the bar show; a failed generation brings the form back (0.16.6)
    - [x] Four steps above the bar and more states (0.16.7)
    - [x] The ID shown is the one that was sent, not a new suggestion (0.16.12)
- [x] A locked slot's patch files aren't shown or handed out until its key (asked for later, 0.16.7)
- [x] Hints (asked for later)
    - [x] An item hint names one copy that is neither checked nor hinted; a hinted location isn't offered (0.16.8)
    - [x] An ⓘ explains the hints' states (0.16.8)
    - [x] A switch for which copy: *Random copy* or *Next in playthrough* (0.16.14)
- [x] APWorld uploads (asked for later)
    - [x] Each upload a pill that fills yellow, then green or red; *Clear*, and gone by itself 10 seconds after an
          upload without trouble (0.16.10)
    - [x] Why one was refused is in its pill's tip only (0.16.11); no *Uploading …* line (0.16.12)
- [x] Zoom (asked for later)
    - [x] A browser zoom no longer reloads the page and loses what is going on: Compose Multiplatform
          1.13.0-beta02 draws at the new density (0.16.13)
    - [x] Ctrl and the mouse wheel zoom the page instead of scrolling it (0.16.14)
    - [ ] Compose Multiplatform 1.13.0 once it is stable (the beta until then)
- [x] `RelayTest` waits for what it checks instead of a fixed moment (0.16.4)

## Phase 17: A Repository That Can Be Shown (done)

*What is critical leaves the repository and its history, into a new one.*

- [x] Critical docs, data and information (the servers' setup and addresses in `.docs/INFRA.md` and `infra/`, what
      the security scans found, anything else that tells too much) are removed from this repository and from its git
      history, and moved to a new repository: `infra` (the servers' network and setup, not on GitHub)
    - Decided: critical are the server docs and scripts, internal details (addresses, VM IDs, SSH hops, host paths,
      service accounts), the scans' findings, and every address but `randogeddon.eratiem.net` (with its subdomains)
      and the licence's contact; the history is rewritten, not squashed, and every commit and tag signed again
    - [x] Out of the tree (0.17.1): `.docs/INFRA.md`, `.docs/MAIL_MIGRATION.md`, `infra/` (Randogeddon's own backup
          units are in `scripts/` now), the README's server specifics, the scans' findings (a summary line each
          stays); the other addresses are placeholders (`example.org`, `<internal-ip>`, …). The registry and the
          Maven mirror are each machine's settings, not the repository's
    - [x] Out of the history: every commit cleaned the same way (672), every commit and tag (85) signed again;
          authors, dates and messages kept otherwise. The GitHub repository was made anew with it (no old commit
          stays reachable there): its pull requests start again at #1, the pre-releases were made again with their
          notes cleaned. The old history and the old pull requests are kept outside the repository

## Phase 18: Code Optimization (done)

*The code made leaner and faster where it pays, without changing what it does.*

- [x] The code looked through for what can be simpler, shared or dropped (repeated code, unused code, files that
      grew too big), and for what is slow or heavy (the web app's size and start, the native images, the database's
      queries, the work per update)
- [x] Restructured where it helps the optimization: modules, packages and files cut along what belongs together
      (e.g. a big file split by its parts, shared code moved to where both sides use it), so the code is easier to
      change and builds faster; not for its own sake
    - Decided: all four areas (page load, server resources, images and build, code structure), measured first;
      the code structure over every code file (repeated code merged where it makes it simpler, split, moved or
      merged where that helps), each step with its numbers before and after
- [x] The baseline and the audit (0.18.1): `scripts/measure.sh`, its numbers and the findings in
      `.docs/MEASUREMENTS.md`, with a verdict for every code file
- [x] Page load: the web files compressed once when built (Brotli and gzip), not per request (0.18.2): 3.4 MB
      instead of 4.5 MB with Brotli, the tracker's work per page load 10 ms instead of 207 ms
- [x] Server resources (0.18.3): one look per session for all its streams instead of each polling every 750 ms (the
      tracker at 0.8 % instead of 5.7 % CPU with 60 viewers); the options decoded once, the share link's summary
      serialized once; the panel's overview from the last reading (2.9 ms instead of 10.7 ms). The tracker's memory
      and the gateway's looked into: nothing kept, the 363 MiB were a running session
- [x] Images and build (0.18.4): the gateway image 725 MB instead of 1.2 GB (Archipelago built in a stage of its own,
      without its compilers); Gradle's build cache in the image build, so a change to the tracker builds in 149 s
      instead of 416 s. The tracker image stays (its 46 MB of bridge builds are downloads)
- [x] Code structure, by module: the web app in packages by area, its big files split, the request-and-decode
      helper used everywhere (53 places), the doubled components and the page frame shared; `Api.kt`,
      `Accounts.kt`, `Stores.kt`, `SessionState.kt`, `LoginRoutes.kt` split; `GeneralTexts.kt` renamed; the compiler's
      warnings fixed, `SingleSignOn.createLink` removed
    - [x] `shared` (0.18.5): `Api.kt` split by area (summary, connection, game server, sessions, spoiler log,
          cheats, APWorlds), `Accounts.kt` into the account, the login, the users' administration and a session's
          people; `GeneralTexts.kt` into `ApworldTexts.kt` and `UserAdminTexts.kt`, the session tips out of
          `SessionAdminTexts.kt`
    - [x] `database` (0.18.6): `Stores.kt` into the accounts' stores, the sessions' stores and the settings' store
    - [x] `server` (0.18.7): `SessionState.kt`'s model to `state/Model.kt` and its JSON accessors to `util/Json.kt`, the
          guards out of `LoginRoutes.kt` (`LoginGuards.kt`), the streams out of `PastRoutes.kt` (`Streams.kt`);
          `SingleSignOn.createLink` removed, the server's compiler warnings fixed
    - [x] the web app, its files (0.18.8): 26 files of one package as 45 in `app`, `ui`, `api`, `dashboard`, `manage`
          and `account`; `AdminSession.kt`, `Dashboard.kt`, `Components.kt`, `Settings.kt`, `Admin.kt` and `Watch.kt`
          split by part
    - [x] the web app, what repeats (0.18.11): one request helper for the 53 places that decode an answer themselves,
          the doubled components merged, the page frame and the clock shared, the interop opt-in for the module; the
          browser's own menu on a right click instead of the app's (asked for later)
    - [x] the audit's leftovers (0.18.14): `PersonDialog.kt` and `PlayerDialog.kt` with one dialog frame, the pills
          and panels of people of `AdminUsers.kt` and `People.kt` shared, the lines `server/` and `gateway/`
          `build.gradle.kts` repeat in one place, the two old `BasicTextField`s (the web app's last two warnings)
          moved to the state-based one
- [x] A game server that keeps crashing stops trying (asked for later, 0.18.9): it was started again every 30 s
      without end and kept its place (counted as in use); after 5 crashes in a row, each within a minute of its start,
      it stays down (*gave up*) with its last exit code, and *Start* tries again
- [x] No port pool (asked for later, 0.18.9): game clients come through the gateway's relay only, so each game server
      takes a free port of the gateway's container; how many run at once is a setting (*Game servers at once*, default
      8, empty: no limit), asked by the tracker and kept by the gateway too
- [x] Game servers that sleep (asked for later, 0.18.10): one without players for a while stops (a setting, default
      30 minutes; hosted slots don't count; Administrators can keep a session running), and starts again when a player
      connects, if there is room; at the gateway's start every session sleeps
- [x] A generation in the background, and cancelling it (asked for later, 0.18.12): creating a session waits for its
      whole generation in the page's request (up to `GENERATION_MINUTES`), so closing the page loses what comes after
      it (the session's setup, its start); the tracker runs it as a job of its own instead, the panel shows one that
      runs (after a reload too) and its end, and *Cancel* ends Generate.py on the gateway and frees the ID again
- [x] The generation's log under its bar (asked for later, 0.18.12): Generate.py's whole output, newest on top, a page
      at a time with a search; a failed one's to download, with the command that ran; the game server's log a page at a
      time with a search too
- [x] Tips that keep themselves open (asked for later, 0.18.12): one that came up under the pointer closed and opened
      again and again; a tip stays while the pointer is on it or its anchor. The APWorld pills' errors as wide as the
      window allows
- [x] The section as *Archipelago* (asked for later, 0.18.18): the supported versions as pills, the supported games
      one level higher with the custom games' chips among them, the upload, the removal and the search on their row
- [x] An APWorld's version in the library (asked for later, 0.18.16): each file as its game and its version (from its
      `archipelago.json`), its file name and size, and the oldest release it needs, in its tip
- [x] Tips that can be copied (asked for later, 0.18.15): a tip's text can be selected (and copied with Ctrl+C), and a
      long message (an APWorld's error on its pill) has a *Copy* button
- [x] An invited player's address seen only by Administrators (asked for later, 0.18.15): in a session an invited
      player was called by the part of their address before the `@` until they signed up, on the dashboard and in the
      panel; now the name suggested for them, or `Invited-` and their account's ID's start. A session's view in the
      panel listed every account with the invited ones' addresses to its Session-Managers too; now only to
      Administrators
- [x] Game servers only while they are needed (asked for later; noted here first, wrongly, as "the gateway on
      demand"): that is 0.18.10's sleep and start on connect. Generating doesn't use a game server (the gateway runs
      `Generate.py` itself), and the gateway with every session asleep needs some 35 MB. How it fits together, with two
      diagrams, in the README (0.18.13: *Sessions and their game servers*)
- Generation stays on one core (asked about): Archipelago's fill is single-threaded Python and has no option for more

## Phase 19: Generating, Keeping, Showing (done)

*A seed that the Launcher generates generates here too (asked for after 0.18.13: a session that the Launcher
generates didn't generate on the server, and an APWorld that loaded before was refused); then a session's state kept
in the database, and how the dashboard shows it. Renamed from "Generating Like the Launcher" with 0.19.15.*

- [x] Find out why first (closed with 0.19.7): the failed generation's log (its download, with the command, since 0.18.12) and the refused
      APWorld's message. What differs from a Launcher: no packages installed while it runs (and no compilers since
      0.18.4), an empty `host.yaml` (Archipelago's defaults, as an untouched Launcher's, but nothing that asks for a
      file: a ROM, EnemizerCLI), every uploaded APWorld loaded at once (also tools such as the Universal Tracker),
      release 0.6.8, and Linux instead of Windows: file names are case-sensitive here, so an APWorld that imports
      `.Items` for its `items.py` (or builds paths with `\`) works in the Launcher only
    - Found for Skyward Sword HD (after 0.19.4, from its log): the APWorld wants the extracted ROM on the generating
      machine; without it, it generates with fallbacks, and its fallback item pool has one *Progressive Loftwing*
      where the logic needs two for *Spiral Charge*, so four locations can't be reached (`FillError` with
      `accessibility: full`). A bug of the APWorld (one line: `"Progressive Loftwing": 2` in its fallback
      `POOL_ITEM_COUNTS`); until it is fixed, `start_inventory: {Progressive Loftwing: 2}` in the YAML generates here.
      Reproduced with the gateway's image, both ways tried
    - The refused APWorld: not a fault here. Its version had been changed by hand (a `-patched` at its end)
    - Found on the way (0.19.7): a playthrough Archipelago can't reduce left a session without its later spoiler
      levels; they run through `archipelago/spoiler_run.py` now, which falls back to the unreduced spheres
- [x] An APWorld's Python packages installed on its upload: not built, not needed (closed with 0.19.7; no refused
      APWorld wanted a package, and the Launcher installs none for a zipped APWorld either). As it was planned
      (decided: not while it runs): an Administrator's upload
      names the packages it wants, and after a confirmation the gateway installs them as ready-made wheels only
      (`--only-binary=:all:`, no build code run) into a folder of its own per release under `data/`, which
      `Generate.py` and MultiServer find; removing the APWorld removes what only it needed. Checked (0.19.1): Archipelago
      0.6.8 reads a `requirements.txt` only from a world folder under `worlds/`, never from a zipped APWorld, so the
      Launcher installs nothing for one either (such APWorlds bring their packages inside); needed only if a refused
      APWorld turns out to want a package
- [x] Back to the generation's bar (asked for, 0.19.1): *Generate and start* is at the form's end; the form shrinks
      to the bar, which left the page far below it. The page goes back up to it
- [x] It isn't stuck (asked for, 0.19.2): under the generation's bar how long it runs (each second) and what it does
      (*working* with Generate.py's share of a core, *waiting for its turn*, *no response* after a minute without
      CPU); the playthrough, not the fill, is named the longest part, and the bar's shares fit that
- [x] The spoiler log in stages, for every generation (decided, 0.19.3): the seed with a spoiler without playthrough
      (level 1) first, so the session starts; then in the background `--spoiler_only` with the same `--seed` and
      inputs at level 2 (the playthrough: the spoiler page, the hints and the cheats wait for it) and level 3 (the
      paths: the full log). Tried (0.19.2, the demo's 1,934 locations): the same seed name and every placement the
      same at all three levels. Each later spoiler replaces the earlier one only when its placements match the
      seed's (an APWorld with an unseeded random source would differ); race mode can't (it reseeds at random). The
      inputs kept with the session (its YAMLs, the seed number, the APWorlds it was generated with), so a restart of
      the gateway goes on. A pill with a working symbol on the session's top panel for everyone while it completes;
      its state and the run's log in the Management panel for Session-Managers, Administrators and Support
- [x] Generations at once (decided, 0.19.4): as many as the gateway has cores less one (the server has 4: three;
      `GENERATIONS_AT_ONCE`). A new session waits only for a level-2 run; a level-3 run is paused for it (`SIGSTOP`,
      `SIGCONT` once there is room again; ended and started over if pausing doesn't hold). The runs share the
      release's `custom_worlds/` as it is while they run (not a set of its own each: Archipelago reads it from its own
      directory); a change of the library waits for them. Memory: each needs its own (a big one gigabytes; a paused one
      keeps its), a killed one says "probably out of memory"
- [x] No *Spoiler log* button and no *Cheats* section before the spoiler log has its playthrough (asked for, 0.19.4)
- [x] Generator settings per session (decided: chosen settings, no raw `host.yaml`; 0.19.5): in the new session's
      form the plando modules the YAMLs may use, no progression balancing, and race mode, passed as `Generate.py`'s
      arguments (`--plando` with the known names only, `--skip_prog_balancing`, `--race --spoiler 0`); file and
      program paths never come from the form. A seed's settings are kept for its spoiler log's later levels; a race
      has no spoiler log and no later levels. The spoiler level isn't one of them (decided: every generation goes
      through all three, see above)
- ROMs for the worlds that need them: undecided, thought about later. No ROM is uploaded to the server (said after
      0.19.4; the earlier plan to keep them encrypted in the database is dropped)
- [x] A session from a seed generated elsewhere (asked for later; 0.19.8, Administrators only, its files for the
      players kept as they are: both decided): instead of the YAMLs, the `AP_<seed>.zip` that
      Archipelago's Launcher (or `Generate.py`) made, uploaded in the new session's form. Checked before anything of it
      runs, since a zip and the `.archipelago` in it come from outside: its size and file names (no paths out of it),
      only the files a seed has, the multidata read without running it (it is a pickle: only Archipelago's own
      classes allowed, as MultiServer does), its release against the gateway's, its games against the release's
      APWorlds; then its slots for the players and locks as with YAMLs (locks need the World Locks slot generated
      in, so a seed from elsewhere has none)
- [x] What the tracker misses while it isn't connected (asked for; 0.19.9, as proposed: the gateway listens and
      writes into the database, the tracker reads it there). As it was: it hears of joins, releases, goals and chat only
      from the messages that come while its connection to the game server is up. Seen: a slot released early wasn't
      in the live feed, and the player whose connection wakes a sleeping session isn't shown as online (the game
      server is up and takes the player in about two seconds before the tracker is back). Proposed, to be decided:
      the gateway, which starts every game server and is there whenever one runs, keeps the connection that listens
      and writes what happens into the database; the tracker and the dashboard read it from there (so nothing is lost
      over a tracker restart or a wake-up either). Smaller, and only narrowing the gap: the gateway tells the tracker
      the moment a game server is up and lets no player in before the tracker is connected
- [x] A session's state in the database (0.19.10, from the planning of the state panels): a snapshot of what its
      dashboard shows, kept when the tracker's connection ends (the dashboard isn't empty while the game server
      sleeps), the history replayed from the events instead of a file, finished sessions' archives in the database
- [x] The dashboard's states and tiles (0.19.11, planned with the user): a slot's states in a new order (released
      before or by hand after its goal > complete > goal > locked > online > idle > not started; the automatic
      release at the goal counts as complete; "playing" becomes "online"), the times beside them (since complete,
      released, goal; the last check), the Overview's tiles (Finished with its parts, Slots with online, Items, Links,
      the Session's age) and "x of y checks done" in the top card
- [x] The slot / player panels themselves (asked for; the cards stay, reworked step by step, each step its own PR so
      it can be taken back): 0.19.12 checks and progression as two bars; 0.19.13 progression checks as the second
      bar, received and sent as pills, the person header as pills; 0.19.14 nothing cut off, icons on the bars; 0.19.15
      received and sent without totals (the players aren't to learn how much is missing), slots and done in one pill,
      icons and pills in the Overview; 0.19.16 the Overview's pills as icons with a one-word tooltip, the game
      server's uptime said as such; then 0.19.17 to 0.19.19 as items of their own (below). Closed with the phase; the
      panels as floating windows are Phase 21
- [x] Available checks per slot and person (asked for after 0.19.15; 0.19.17): a pill with how many of a slot's
      locations can be checked now, by its world's logic with the items it has (as a Universal Tracker shows them),
      summed on the person card. The logic exists only in a generated multiworld (the seed's `.archipelago` has the
      placements, not the rules): a logic process generates the seed again from its kept inputs (as the spoiler levels
      do), but only up to the fill (the worlds, their rules, events and locked items; where the items lie comes from
      the seed), then answers. Measured on the server (10 slots, 2,868 locations, one core): 2.6 s and 195 MB up to the
      fill against 15.7 s for the whole generation; counting every slot 0.27 s. Decided with the user:
    - It runs while the session is played and stays twice as long as the game server's sleep setting; then it ends
      (no CRIU: tried, it works, but needs rights close to root; rebuilding is fast enough)
    - Its state in the top panel like the game server's (starting, running, stopped), with a note that the available
      checks aren't known again until it runs completely
    - The last counts kept in the database and shown while it doesn't run (as the last known ones)
    - A button to build it again (Session-Manager and up), and its log (pages, search; Administrators only)
    - The user's condition for more rights (a container of its own) doesn't apply: it needs none
    - Not for: seeds uploaded from elsewhere (no YAMLs), race mode, sessions generated before 0.19.3; a slot whose
      locations or events differ from the seed's gets no pill
- [x] Deaths and traps on the slots too (asked for after 0.19.17; 0.19.18, with icons on the players' pills): as the Overview's *Links* tile counts them for the
      session, each slot and person its own, by what it sent (the deaths it shared by DeathLink, the traps it sent by
      TrapLink), not by what it received
- [x] Cheatable locks (asked for after 0.19.18; 0.19.19): two cheats for a locked slot in the *Cheats* section.
      *Check its key's location*: the location that holds its key is checked as if its player found it (the key goes to
      the World Locks slot, the slot opens, the check counts for the world it is in); with the spoiler log's
      placements. *Unlock*: its key is given to the World Locks slot (`/send`), no location checked. Logged and in the
      live feed like every cheat, for whoever may cheat (Session-Managers, Administrators, support)

## Phase 20: Hosted Minecraft Dig (done)

Decided on 2026-11-19: Randogeddon hosts the Minecraft server a *Minecraft Dig* slot needs, and its players reach it
through Randogeddon Bridge only.

- Known (the mod's README and its versions file, APWorld 0.0.11): Minecraft 1.19.4, Forge 1.19.4-45.3.15, Java 17,
  the mod `aprandomizer-MC1.19.4-0.0.11.jar` (on the server only, never in the players' clients); one server per
  patch file (`.apmcdig`, into the server's `APData`), and several players can join the same slot's server; in the
  game a player connects it to Archipelago with `/connect <address> <port> <password>` and begins with `/start`;
  the players need Minecraft Java 1.19.4
- [x] Find out first: whether the mod connects to the session's MultiServer by itself when both run on the server
      (the `archipelago.json` the APWorld's client extracts for an auto-connect), so no player types `/connect` or
      sees a password; how much memory a server needs, and how much the live machine has to spare
    - Found (0.20.1, from the mod jar 0.0.11 and the APWorld's client on its `apworld_dig` branch): the mod connects
      by itself. When the server starts, it reads `APData/archipelago.json` ("Found server address in
      archipelago.json") and connects there with the slot name from the patch (`player_name`), trying again up to 5
      times when the connection drops; nobody types `/connect`. It sends no password then: only `/connect` takes
      one. Randogeddon's slot passwords are the gateway's (MultiServer itself has none), so the hosted server reaches
      the session's game server inside the compose network, on a way the gateway opens for that slot's container
      only (to decide in the container's step)
    - The server's files, as the APWorld's client writes them: the patch (a zip with `data.json`) as
      `APData/<name>.apmc`, and `APData/archipelago.json` (here: written by Randogeddon with the session's internal
      address). One world per seed: a world used for another seed is refused, so each slot gets a fresh one. Started
      as the client does: `java -Xmx<heap> @<forge's unix_args.txt> -nogui`, `eula.txt` set once (the setting);
      ready at the "Done (" line of `logs/latest.log`
    - Who may join: the mod has no whitelist of its own; Minecraft's own (`whitelist.json`, `white-list=true`) and
      `online-mode=true` (Mojang's account check) apply as on any server
    - Memory: neither the mod nor its client recommends a heap. Measured (0.20.1, WSL; Forge 1.19.4-45.3.15, Java 17,
      the mod 0.0.11, a generated seed's Minecraft Dig slot set up as the client does): the server is ready 12 s after
      its start (its world made), and holds 1.4 to 1.5 GB a while after, nobody on it, with `-Xmx` 3 G, 2 G or
      1.5 G alike. Players exploring load more of the world: `-Xmx2G` and a container limit of about 2.5 GB per
      server. The live machine: 8 GB, about 6.9 GB available next to the tracker, the gateway and the database, so
      one or two at a time (a setting, as the game servers at once)
    - Tried with it: the mod read the slot's patch ("Loaded APMC data with client_version: 16") and the address from
      `APData/archipelago.json` ("Found initial server address from archipelago.json") and tried to connect there
- [x] A container per Minecraft Dig slot, started by the gateway (not inside the gateway: a Java server with a
      third-party mod, with memory of its own), from an image that has Java, Forge and the mod; the slot's `.apmcdig`
      from the seed goes into it. The operator accepts Mojang's EULA once (a setting), or nothing is hosted
    - Decided with the user (after 0.20.1): a limit of 3 GB per container, `-Xmx2G` (the JVM needs room beyond its
      heap; a world full of dropped items needs more than the measured 1.5 GB). Its world kept on disk while it
      sleeps; a fresh one for each seed. No `archipelago.json` (the mod would connect without a password first)
    - Done (0.20.2): one container, the `minecraft` service, runs the servers as its processes instead of a container
      each (the gateway would need Docker's socket for that, which is root on the machine): the gateway's image with
      Java 17, Forge 1.19.4-45.3.15 and the mod (both checked by their SHA-256), `minecraft_host.py` as its program,
      as user 1000 without capabilities. The gateway tells it what to run (its API on 8002, the internal token): the
      slot's `data.json` from the seed's `.apmcdig` as `APData/<slot>.apmc`, `eula.txt`, `server.properties`
      (`online-mode=true`), a fresh world when the seed changes; at most `MINECRAFT_SERVERS` at once (1 by default);
      a server above `MINECRAFT_LIMIT_MB` (3072) is ended. Its world is in `data/minecraft/<key>`
    - Tried with it (WSL, the demo's group b with a Minecraft Dig slot): started through the gateway, ready and
      connected to the session's game server with its password, items received, 1.46 GB, stopped and saved
- [x] Started when needed, also for a hosted slot: it sleeps without players like a game server and starts when a
      bridge opens its tunnel; the bridge's page says "starting" meanwhile (a Forge server takes a minute or more)
    - Done (0.20.3): as decided below. Tried with a client speaking 1.19.4's protocol through the gateway (WSL, the
      demo): the server list's look answered while asleep (its pong too), a join held with a login plugin request
      every 10 s and started after 15 s, then the server's own encryption request. Whether a real Minecraft client
      keeps waiting that long is to be seen with one (the protocol says it does: any packet keeps it)
    - Decided with the user (after 0.20.1): it starts when a player joins, not when a client only looks at it. The
      gateway reads only the first packet of a Minecraft connection: a server list ping (a client in its menu) it
      answers itself ("asleep, join to wake it", "starting…") and starts nothing; a join (handshake and login start)
      starts the container, and the gateway holds the connection (the client says "Logging in…"), keeping it from
      timing out with a login plugin request every ~10 s whose answers it drops (to be tried with a real 1.19.4
      client), until the server is ready ("Done (" in its log). Then it sends the held packets on and only passes
      bytes from there: Mojang's account check and the encryption are the server's, end to end. A start that fails
      or takes too long ends the join with a message the client shows
    - [x] It sleeps when no player has been on it for as long as the game servers wait (the same setting) (0.20.2)
    - [x] It connects to Archipelago when its first player joins, not at its start: the gateway types
      `/connect <address> <port> "<password>"` into its console (the password in double quotes), through the gateway
      like any client (so the session's game server wakes for it); its connection ends when it sleeps (0.20.2: to
      a relay of the `minecraft` service on 127.0.0.1, which adds the session's path, as `/connect` takes no path)
- [x] The tunnel: the bridge opens a port on 127.0.0.1 for the slot, and passes the Minecraft connection on in a
      `wss://` connection to `<session-id>-dig.<domain>` (Traefik, 443), which the gateway passes on to the slot's
      container. Logged in with the player's key as for a relay, so only the slot's players reach the server; no
      Minecraft port is open to the internet. A relay of its own kind (binary, uncompressed, its own limits)
    - Done (0.20.3): on the session's own address instead of a host of its own, `…/minecraft/<slot>` (Traefik's
      router for the sessions needs nothing new), with the slot's password in `X-Randogeddon-Slot-Password` as the
      bridge has it for a relay (from the player's key), checked in constant time; a locked slot is refused. Each
      Minecraft connection its own WebSocket, binary messages; before the server takes over, a packet may have 4 KB
- [x] Who may join: Mojang's account check stays on; a whitelist from the session's players if the mod allows it (the
      server sees every connection coming from the gateway, so limits and bans by address mean nothing)
    - Decided with the user (0.20.4): no whitelist. Only the slot's players reach the server at all (the bridge
      with their key and the slot's password; no Minecraft port is public), and their Minecraft names aren't the
      slot names a whitelist could come from
- [x] Hosted here only when an Administrator says so (asked for on 2026-11-21, moved from Phase 21)
    - Done (0.20.5): a hosted Minecraft Dig slot's server is run here only with its switch (`session_hosted_slots.direct`,
      V26): on by Administrators only, when creating the session or in the panel; off by Session-Managers too (its
      server stops). The tunnel logs in with a key made from the slot's password, which the tracker gives the
      session's players and its Session-Managers (the players never get the password); the gateway checks it
      without anything stored
- [x] The management panel: the Minecraft server's state and log beside the game server's, start and stop by hand
    - Done (0.20.4): its own section, *Minecraft*, after *Logic* (a session without a Minecraft Dig slot doesn't
      show it): each slot's server, its state and who is on it, *Start* and *Stop* for Session-Managers and
      Administrators, its log for Administrators
    - Mojang's EULA: accepted by the operator, not in the panel (decided with the user): `MINECRAFT_EULA=true` in
      `.env` accepts it for every hosted server, false by default; the Administrators' setting of 0.20.2 is gone

## Phase 21: Floating Panels – Slot & Player (done)

*Asked for when Phase 19 closed: the slot and player panels as floating panels. What they float over, how they
open, move and close, and what they show is to come from the user.*

- [x] Floating panels for a slot and for a player
    - Done as the user meant it (0.21.8): the slot's and the player's panels as they are, lighter (their lists a page at
      a time, a slot's available checks first)
- [x] The players' panels use the empty space: not stretched to the row's width, laid out flexibly (as many side by
      side as fit), and sortable in some way (asked for on 2026-11-21)
    - Done (0.21.6): as many columns as fit (at least 330 dp each), each card into the shortest one so far, so they
      fill the space without rows' gaps; the columns don't widen for few cards; *Sort*'s order reads left to right
- [x] The hosted Minecraft servers in an image of their own (asked for on 2026-11-21, done in 0.21.6): Java 17, Forge
      with the mod and `minecraft_host.py` on Python's standard library, nothing of Archipelago; the gateway's image
      without Java and Forge
- [x] The site grows with the window: on 1440p or 2160p screens most of it is empty at the sides now (asked for on
      2026-11-21)
    - Done (0.21.5): no fixed width any more (1,400 dp before): the page takes the window less 2 % at each side; the
      feed grows with it (a quarter, 440 to 640 dp); the tiles and the players' cards fill as many columns as fit
      (2560 px: five cards side by side, 3840 px: six), the Management panel is as wide
- [x] Creating a session (asked for on 2026-11-21):
    - [x] A hosted game can still be given to certain players
    - [x] For every slot, a checkbox: open to all of the session's players
    - Done (0.21.2), decided with the user: *Open to all* means every player of the session (everyone named for any
      of its slots); a slot that isn't hosted is then played by each of them (its password, files, the bridge), on a
      card of its own, *Everyone*; a hosted one is theirs to join as before (its files, the tunnel; never its
      password). A hosted slot starts open; unticked, it goes to the players named for it. `session_open_slots`
      (V27), every slot hosted before copied in as open
    - [x] A hosted Minecraft Dig slot: an option, for Administrators only, to host its server directly (through the
      bridge's tunnel) (moved to Phase 20: 0.20.5)
- [x] A running session's slots edited (asked for on 2026-11-21):
    - [x] Who may use a slot changed; its hosted mode not (for now)
    - [x] Asked for on 2026-11-21, done in 0.21.7: one slot at a time (*Edit slot:* and a drop-down as the heading),
      its row as before with *Hosted* at the right; switched on asked once more, off twice (a directly hosted
      Minecraft server stops)
- [x] A hosted Minecraft server stops with its session's finish (or pause), and its idle time survives a gateway
      restart (asked for on 2026-11-21, done in 0.21.7)
- [x] The lock cheats reworked (asked for on 2026-11-21, done in 0.21.7): *Unlock* checks the key's location in the
      world that holds it (the lock says the server unlocked it); the other one hints that location
- [x] The slot's and the player's panels lighter, their lists a page at a time; *Your connection*'s fields as
      text fields that can't be changed, the server copied four ways, the bridge's *Create key* on its own row and
      its fold an icon (asked for on 2026-11-21, done in 0.21.8)
    - [x] A hosted Minecraft Dig slot's direct hosting switched on by Administrators only; switched off by
      Session-Managers too (moved to Phase 20: 0.20.5, in the panel's *Minecraft* section)
    - [x] Late invites, then
    - Done (0.21.3), decided with the user: the panel's *Slots* (Session-Managers, Administrators): each slot's
      players changed, *Open to all* switched, someone new invited by e-mail there. Whoever loses a slot loses its
      connection: a new password, which the gateway reads at once while it closes the slot's connections (the
      players connect again with the new one); a directly hosted Minecraft server connects again by itself. Not for
      a hosted slot whose server runs elsewhere (its players never had the password)
- [x] The Management panel's logs in tabs, one log panel instead of several (the game server's, the logic's, each
      Minecraft server's, …); nobody sees a tab of a log they may not read (asked for on 2026-11-21)
    - Done (0.21.1): *Logs* at the panel's bottom, a tab per log: the game server's (always, first), the spoiler log's
      run, the logic's and each directly hosted Minecraft server's (Administrators). A section hands its log over only
      while its viewer may read it, so no other tab exists; on the support page the spoiler log's run keeps its own
- [x] The README shorter and more compact (asked for on 2026-11-21; it has grown with every phase)
    - Done (0.21.3): down to the essential points (1,168 lines to 137, as the user asked): what it is, a session,
      the roles, the server, the bridge, development, each with a link to its details. The details as they were in
      `.docs/FEATURES.md`, `.docs/OPERATIONS.md` and `.docs/DEVELOPMENT.md`
- [x] Icons: *sent* gets the icon *released* has now; *released* a new one that fits better (unchained, an open door,
      …) (asked for on 2026-11-21)
    - [x] And a new icon for the available checks (asked for on 2026-11-21)
    - Done (0.21.4), picked by the user from candidates: *sent* the arrow up out of an open box, *released* a broken
      chain, the available checks a signpost

## Phase 22: Maps (done)

*Asked for on 2026-11-21: maps of the slots' games with markers for their checks. Done with 0.22.1 to 0.22.4; the
games' real map images moved to Later.*

- [x] Maps with check markers for the slots (0.22.4)
    - Decided with the user: generated for every game, no game images (maybe later), in the slot panel's *Map* tab:
      its regions from the logic, a location's place by its region, the ones without a useful region grouped by
      their names; checked, open and available, the name on hover, filters by state. Started with Luigi's
      Mansion and Pikmin
- [x] The README notes every tool and piece of software Randogeddon uses (asked for on 2026-11-21): *Built with*
- [x] `.docs/` down to the essentials, shorter, and restructured where that helps (asked for on 2026-11-21)
    - The finished phases moved unchanged into `DONE.md`; the rest rewritten as compact references (from about
      2,500 lines to 530); `MEASUREMENTS.md` only the latest numbers
- [x] *Your connection*: copy, show and hide as icons; the bridge's fold arrow left to collapse, right to expand
      (0.22.1)
- [x] Creating a session: its ID's field takes only what a subdomain allows, capitals as small letters (0.22.1)
- [x] After its generation, the panel goes to the new session's page, not back to *New session* (0.22.1)
- [x] *State and Control* on a phone: the actions wrap, the dashboard's and spoiler log's buttons below, nothing cut
      off (0.22.2)
- [x] The session ID's field: a space becomes `-` as it's typed, nothing before the first letter, a `-` at the end left
      off the ID (0.22.2)
- [x] *Your connection*: the server and the patch files' names on one line, cut in the middle, the whole on hover
      (0.22.2)
- [x] Randogeddon Bridge's page: the address copied the same ways as the server on the dashboard (0.22.2)
- [x] The Overview's *Slots* tile counts locked slots as not started (0.22.3)
- [x] A slot's panel in tabs: *Checks* (available, remaining), *Map*, *Transported items* (sent, received),
      *Connections* (0.22.3; the map 0.22.4)

## Phase 23: Full Code Review & Security Check (done)

*Asked for on 2026-11-21, started on 2026-11-22, closed on 2026-11-28 with 0.23.11. What was left of it is in
[TODO.md](TODO.md) under Phase 24.*

- [x] The map and the available checks failed on live for a session with a game whose regions aren't named with
      text (reported by the user on 2026-11-22: "the map does not work"): fixed, and a map that fails no longer
      takes the available checks with it (0.22.4.1)
- [x] `scripts/deploy.sh --switch`: the server switched to a version's images as published, nothing built (asked
      for on 2026-11-22, after 0.22.4 went live by a rebuild of what was in the registry already) (0.22.4.1)
- [x] 0.23.1: the tracker (logins, roles, the API, its limits, share links, bridge keys, mails, the CLI, the session
      state). Scanned: no high finding, 11 medium, 41 low (52 in all, some found by both scanners)
    - Decided by the user (2026-11-22), each a change of behaviour:
        - Whoever loses their last slot in a session loses the open-to-all slots' passwords too (renewed); timing
          out, suspending or deleting an account renews the passwords of the slots only they played
        - Forwarded headers are believed only from configured proxies (a new setting, `TRUSTED_PROXIES`; unset: as
          before)
        - No e-mail addresses in the tracker's log: accounts by ID or name
        - Support can no longer restart a stopped spoiler-log run (Session-Managers and Administrators can); the
          panel never offered it to support, only the route did
        - A Session-Manager's invitation whose mail fails leaves no half-made account: the retry works
        - The new-session routes (overview, ID check, YAML inspection) paced per user
        - Administrators only through Authentik ("never allow password logins"): an Administrator by password exists
          only with an opt-in setting, which the demo and local testing set; without Authentik and without it,
          nobody is an Administrator and `admins --create` refuses. Where it's on: granting the flag or resetting
          two-factor ends the account's other logins
    - The findings (F: the review's, O: the security scan's), all fixed and tested unless said below:
        - Security, medium:
            - [x] F1/O2: the 96 MB seed upload is read before the Administrator check (any login can exhaust memory)
            - [x] F2/O4: the mail limit counts by name: a rename resets it
            - [x] F3/O5: e-mail addresses can be probed for accounts without limit (invite, address change)
            - [x] F4/O3: a share link's streams aren't counted (no cap as logged-in ones have)
            - [x] O1: a login that never passed a second factor can become an Administrator's (see the decision above)
            - [x] F7: an open slot keeps its password when a player leaves the session; a kept-out account's too
        - Correctness, medium:
            - [x] F5: one malformed session event stops a session's tracker for good
            - [x] F6: a failed database read wipes a session's setup, finish state and time until the next read
        - Security, low:
            - [x] F8/O9: three Administrator-only checks ask the account, not the login (logic and Minecraft logs,
                  direct hosting)
            - [x] F9: a session stream keeps the Administrator flag from when it opened
            - [x] F10/O10: the gateway's error text (its internal address) reaches players and watchers
            - [x] F17: the provider's webhook resets two-factor of accounts no longer Administrators
            - [x] F18: OIDC hardening (the discovery's issuer compared, key reloads paced, visibility of the keys)
            - [x] F19: two-factor codes on the account routes aren't counted per account
            - [x] F20/O7: the current password can be guessed without limit on the password change
            - [x] O8: wrong passwords counted by what was typed (name and address count apart)
            - [x] F21/O12: a console line can carry line breaks (forged log lines, extra commands)
            - [x] F22/O6: `X-Forwarded-For` is believed from any peer (see the decision above)
            - [x] F23/O12: e-mail addresses in the log (see the decision above)
            - [x] F24/O11: the address pattern lets `<`, `>` and control characters through; a provider's address is
                  stored unchecked
            - [x] O13: support can restart the spoiler run (see the decision above)
            - [x] O14: the new-session routes are costly and unpaced (see the decision above)
        - Correctness, low:
            - [x] F11: two error wrappers miss each other's exceptions (500 instead of 404 on some routes)
            - [x] F12: two guards may answer the same call
            - [x] F13: another user's failed create removes a running creation's stage
            - [x] F14: two creates of the same ID at once can both pass the check
            - [x] F15: a sign-up that loses the name race burns its invitation
            - [x] F16: a Session-Manager's failed invitation blocks the retry (see the decision above)
            - [x] F25: smaller ones (a leaked socket on a failed TLS handshake, `@Volatile` on the tracker's last
                  error, the refresh skipped when a disconnect fails, no keepalive on the manage stream, the CLI
                  printing a refusal object, one account's failure ending the cleanup's pass, two managers removing
                  each other at once)
        - Optimisation:
            - [x] F26: an HTTP client per session that is never closed
            - [x] F27: seven database queries per session every 10 s, finished ones too; `room.json` read again and
                  again
            - [x] F28: the summary's hot path (`lockSlots`, the progression checks, `total`, `people()`)
            - [x] F29: the spoiler log parsed again per request
            - [x] F30: smaller ones (every account's activity loaded for one, Argon2 on the request thread, the
                  bridge's directory listed per request, the limits' map)
        - Duplication:
            - [x] F31: hex encoding and `SecureRandom` in several places
            - [x] F32: the session lookup, nine times
            - [x] F33: `GameServerClient`'s answer handling, sixteen times
            - [x] F34: route helpers (the user ID, `?since=`, the attachment header, the webhook's token check)
            - [x] F35: session predicates (still locked slots, "manages", the pick list of users)
            - [x] F36: inside single files (the cheats' carrying out, the feed's append, the OIDC key retry, the
                  login-check loop)
            - [x] F37: four hand-made expiring maps: one `ExpiringMap` (0.23.2.9)
            - [x] F38: misplaced KDoc
    - Not as the finding said, or only in part:
        - F6: the by-name match stays for seeds from before Phase 4 (a setup without options and members), since
          every session has a setup row; a session made in the panel is matched by its members only
        - F22: only the client address follows `TRUSTED_PROXIES` (see TODO, left from 0.23.1)
        - F27: finished sessions aren't skipped in the refresh: batched, they cost nothing more, and their roles
          stay current
        - F30: Argon2 stays where it is in the CLI (it has no request thread)
        - O1: as the user decided (the opt-in setting), not a second factor per login
- [x] The top panel's status pills say what they are: `<icon> Game server: <state>`, `<icon> Logic: <state>` (asked
      for on 2026-11-22) (0.23.1)
- [x] The check maps are cut off to the right: scrollable (reported by the user on 2026-11-22): a bar along the
      map's bottom, and the map dragged with the mouse (0.23.1.1)
- [x] The share links' streams per address set by Administrators like the other settings (asked for on
      2026-11-22) (0.23.1.1)
- [x] `GET /api/me` says `administrator` by whether this login may act as one, not by the account's flag (left from
      0.23.1; decided by the user on 2026-11-22: "WebApp and BE are ours") (0.23.1.1)
- [x] The map's lines (asked for on 2026-11-22): they don't cross boxes or each other, run straight with tight
      turns, and a box with several targets sends one line that branches off to them (0.23.1.1)
    - Done as a tree from the start; a box's other connections have no line and are marked on hover
- [x] 0.23.1 checked end to end (2026-11-22): its published images started and logged the demo's admin in before it
      went live; the demo ran on it with 0.23.1.1 (both sessions created and played, every slot's map, no errors)
    - Found by it: the demo's three logins met the login limit, which counts by address since 0.23.1 (by host
      name before: in Docker a container's own name); the demo's admin keeps its login now (0.23.1.1)
- [x] 0.23.2: the gateway and its tunnel, the findings fixed without the user (0.23.2; nine more wait for the
      user's decision, see TODO):
        - Security:
            - [x] G1 (high): MultiServer's output kept at any line length; any packet passed on before a `Connect`
            - [x] G2 (high, the size part) / S7: chat lines and link events kept whole (1 MiB each) in memory, the
                  log and the database
            - [x] G3/S3 (high): before its `Connect` a frame may hold tens of thousands of `GetDataPackage`
                  packets, each answered with megabytes; the wake waits outside the limit
            - [x] G13: taking someone off a slot can miss their connection
            - [x] G14/S10: the slot's password compared with `!=`
            - [x] G15: the slot locks fail open at the first read
            - [x] G16: a release's name becomes a path without being an installed release
            - [x] G17: parts of a seed zip and of an APWorld read whole into memory
            - [x] G25: names and console lines logged as they came
            - [x] S12: every anonymous `Connect` costs a file read (and a database query without passwords)
        - Correctness:
            - [x] G4: ending a logic while it is built blocks a build place and the APWorld library for 30 minutes
            - [x] G5: a killed game server, or one whose process can't start, leaves its state behind
            - [x] G6: deleting a session deletes the Minecraft worlds of other sessions whose ID starts the same
            - [x] G7: after one late answer of the logic, every later answer belongs to the question before
            - [x] G12: the game servers' `stop` events get lost when the gateway stops or kills one
            - [x] G19: sleep and wake look at the state before they take the lock
            - [x] G20: the tunnel's and the minecraft service's errors aren't caught where they are expected
            - [x] G21: a deleted session leaves its generation running and its logs to the next of the same ID
            - [x] G22: two generations for one session at once; a cancelled one that still waits
            - [x] G23: a cut-off seed upload answers 500
            - [x] G24 (the rest): a process without a time limit, what a kill leaves
            - [x] G26: the game servers end one after the other when the gateway stops
            - [x] G27: a client's own fault logged as "MultiServer not reachable"
        - Optimisation and duplication:
            - [x] G28: the relay decodes and encodes every frame twice
            - [x] G29: six places start a Python process, each its own way
            - [x] G30: the whole APWorld library copied at every first generation
            - [x] G31: an uploaded APWorld unpacked up to four times
            - [x] G32, G33: `stages.json` and `room.json` read again and again
            - [x] G34, G35: small things twice, smaller needless work
    - How: three fixers at once, each in its own files (the public side, the processes, the files and the internal
      API), then one that connected what they left for each other's files
    - Chosen by the fixers: 32 packets before a `Connect`; 2,000 characters a log line, 1,000 a kept text; a
      spoiler log of 64 MB and an APWorld of 1 GB unpacked at most
- [x] 0.23.2.1: the gateway's findings that waited for the user, built as decided on 2026-11-22 (asked one by one):
    - [x] S1/G8 (high): Archipelago's Python as a user of its own in the gateway's image, so APWorld code can't
          read the gateway's secrets
    - [x] S2/G10 (high): the minecraft service gets a token of its own (`MINECRAFT_TOKEN`) that only its own
          routes accept, and only `data/minecraft/` mounted
    - [x] G9/S6: a room password per game server that only the gateway and the tracker know (the user chose it
          over listening on localhost only)
    - [x] G11/S4/S5: at most 32 connections that haven't joined yet per address (an IPv6 network as one); a
          sleeping game server is woken only by a `Connect` with a slot's right password
    - [x] G18/S8: the gateway's database role may insert only the kinds of events it writes itself (a migration)
    - [x] S11: `!admin` removed: no server password is passed to a game server any more (`AP_ADMIN_PASSWORD`
          goes); remote commands only through the panel's console
    - [x] G24: `init: true` for the gateway's and the minecraft service's containers
    - [x] Game servers and generations marked for the kernel, so that one of them is ended when the gateway's
          container runs out of memory, not the gateway with every session
    - Decided to stay as they are (the user, 2026-11-22):
        - G2 (the rate part): no cap on how many chat lines and link events are kept (the size cut is enough)
        - S9: refusals keep Archipelago's answers (`InvalidSlot`, `InvalidPassword`): clients show them to players
    - Checked end to end in the demo (2026-11-22), with 0.23.2: the processes' users, capabilities and out-of-memory
      scores; the gateway's environment closed to Archipelago's user; the simulated players through the new rules
      before a `Connect`; the tracker with the room password; a direct connection to a game server refused; a
      sleeping session answering from what was kept and waking only for a right password (2 s)
    - Found by the image's build: a test took a killed process that nobody collected (a zombie, where no init runs)
      for a running one; it passed outside the image
- [x] The map sized up by a button: over the whole window, then to full screen (asked for on 2026-11-22)
      (0.23.2.2)
- [x] The live feed pinned (asked for on 2026-11-22): a pin on the feed keeps it on every view (Management panel,
      spoiler log, account), there as a floating window that can be moved and folded (the user's choice) (0.23.2.3)
- [x] Every copy says that it copied (asked for on 2026-11-22: users were confused without): the dashboard's copy
      buttons and menus, the panel's, the bridge's page (0.23.2.3)
- [x] The spoiler page and the hints without waiting for the playthrough (asked for on 2026-11-22, the user's
      frame): with level 1 the page shows the whole log (Archipelago's level 1 has no spheres). Once level 2
      finished: a tab for the playthrough as it was (tab 1 everything, tab 2 the playthrough, opened first); level
      3: another tab for the paths. The hint's *next* is offered only with a playthrough, otherwise only by chance;
      hints and cheats don't wait for level 2 any more. Levels 2 and 3 run in the background as before (0.23.2.4)
- [x] Lighter builds (asked for on 2026-11-22: the demo's builds were stopped for low memory, the IDE can't be
      closed while a session runs; the user chose): native-image's heap capped (6 GB), the demo's builds quick,
      and a demo on published images with only the web app built (`DEMO_IMAGES`) (0.23.2.5)
- [x] The map marks what is blocked (asked for on 2026-11-22): a region the slot's logic can't reach now (and the
      line into it) is shown as blocked, e.g. an area without checks that opens with an item still to come. Not
      by whom. For sure: from the logic run's own state (the regions it reaches with the items received), with the
      available checks (0.23.2.6)
- [x] The map more compact (asked for on 2026-11-22: "currently it's crazy spread out") (0.23.2.6)
- [x] The sent and received pills count all items (asked for on 2026-11-22: they showed progression only and
      didn't match the slot's lists) (0.23.2.6)
- [x] The pinned live feed moves on the dashboard too (asked for on 2026-11-22: "I cannot move it around in
      dashboard"): pinned, it is the floating window on every view; where it was moved to is remembered (0.23.2.7)
- [x] The spoiler page's full log and paths as views like the playthrough's (asked for on 2026-11-22) instead of
      plain text; the text keeps a tab of its own (0.23.2.8)
- [x] What the reviews of the tracker and the gateway and the steps of 2026-11-22 left (0.23.2.9; the user on
      2026-11-23: "let's continue fixing/checking every point in TODO"):
    - [x] The map's tree prefers the open ways (the user's choice): an open region hangs under an open box
    - [x] A copy says *Copied* only when the browser took it
    - [x] A Minecraft Dig patch is read as a stream with a limit, not whole
    - [x] Whether a Minecraft server's session is finished: asked once per session every 30 s, not every 3 s
          per server
    - [x] The tracker's tests against a database: a harness (`:server:integrationTest`) and ten tests for the
          mail limit's probes, the failed invitation, the provider's sync, the logins ended when an
          Administrator's rights change, a creation's reserved ID
    - [x] Seen in the demo: the hover text of a blocked box, the map in its small panel, the *received* and
          *sent* pills against the slot's lists (39 and 55, as listed), the pinned feed moved on the dashboard
          and in its place after a reload, the spoiler page's views and their search, a copy on `localhost`
          with the clipboard allowed
    - Decided by the user on 2026-11-23: the pinned feed stays the top panel's session's (also while the
      Management panel shows another); one user per session for Archipelago's processes: later (see TODO)
    - As decided on 2026-11-22: `v0.23.2` keeps its tag and pre-release without images (0.23.2.1 has everything
      in it)
    - Dropped by the user on 2026-11-22: a slot's lists and map with the checks in other worlds that hold its
      items; saying who blocks a region (the map only says that it is blocked)
- [x] 0.23.3: Randogeddon Bridge reviewed (0.23.3) (the key, the relays, the tunnel, its page, the downloads' signing). Scanned on
      2026-11-23: no high, 7 medium, 24 low (31 in all, some found by both; B: the review's, S: the security
      scan's)
    - Decided by the user on 2026-11-23: the key is tied to its server, and nothing goes out over plain http or
      ws but to localhost (B2, S3, B7, S6); sessions with only open-to-all or hosted slots are offered too (B3);
      the bridge stays while a game is connected and says so on its page (B10); the signing key's fingerprint in
      the web app and the docs (B12, S2: the cheap variant); `/bridge/info` carries the name, old bridges may
      break (B17); a session's title with its ID as a detail (B21); a release refuses unsigned builds (B11, S8)
    - [x] B1, S1 (medium): closing a relay, logging out or an ended key doesn't end the games connected through it
    - [x] B2, S3 (medium): the saved key is sent to whatever `-server` names, also over plain http; that
          server's 401 then wipes it
    - [x] B3 (medium): a player whose slots are only open-to-all or hosted ones isn't offered the session
    - [x] B4 (medium): any 401 counts as "the key is gone": an outage wipes the key and closes every relay
    - [x] B5 (medium): a refused tunnel shows "Connected", loses the gateway's reason, never fetches a renewed key
    - [x] S2, B12 (medium): the download check is circular (builds, checksums, signature and key from one place)
    - [x] B6: answers that arrive late are applied to a login they don't belong to
    - [x] B7, S6: a slot's password or the tunnel key goes wherever the connection answer says, also over ws
    - [x] B8, S4, S5: the page's token is a cookie for all of 127.0.0.1 and on the browser opener's command line
    - [x] B9: a second start empties the running bridge's log; the lock file stays after a failure
    - [x] B10: the bridge quits ten seconds after its tab is gone, also when the browser only discarded it
    - [x] B11, S8: a release can go out with unsigned builds; publishing never checks the signature
    - [x] B13: `check` throws the account's look away whenever `/bridge/info` fails once
    - [x] B14: `BridgeKeys.make` counts, then inserts: two requests at once pass the limit of ten
    - [x] B15: every refusal with `InvalidPassword` or `InvalidSlot` starts a dashboard call of its own
    - [x] B16: the relay parses every frame from the server in full to find two packet names
    - [x] B17: an idle bridge costs the tracker two requests and six database statements every 15 s
    - [x] B18: after one side ends, the close code for the other races with the context's cancel
    - [x] B19: the same things written twice in the bridge
    - [x] B20: what a build's file is called is decided in three places
    - [x] B21: smaller ones (the title that is the ID, bodies without a limit, the font cache, the log filled by
          refused origins, Ctrl+C waiting for a hanging check, two starts in the same instant)
    - [x] S7: redirects can carry the tunnel key or the bearer key along
    - [x] S9: no cap on a relay's or tunnel's connections, refetches without a bound
    - [x] S10: the Go build image pinned by tag, not digest; no vulnerability scan of the Go dependencies
    - Fixed by three Opus fixers (the bridge; the tracker, database, shared code and web app; the scripts and the
      build stage), each finding with its test where one could be written; the Go image's digest by the main
      session. Not as the finding said, or only in part: S5 (the code on the command line: once, five minutes);
      B3 needed nothing in the tracker; B16 without a benchmark; S10's scan in `audit.sh`, not in the image build
    - Tried: `gofmt`, `go vet`, `go test -race` in the bridge's build image; the tracker's tests and its tests
      on PostgreSQL (the key limit with twenty requests at once); the publish check with an unsigned build, a
      signed one, a key ID without its key, an `http://` registry, a wrong version
- [x] 0.23.4: the database reviewed (0.23.4). Scanned on 2026-11-23: no high, 9 medium, 26
      low (35 in all, some found by both; D: the review's, S: the security scan's). Live was checked for D1 / S1:
      both its programs have roles of their own, neither is a superuser
    - Decided by the user on 2026-11-23: roles of their own by default, a password derived where none is set
      (D1, S1, D24); the gateway's event inserts tightened by a migration (S2, D13); a connection limit on its
      role and timeouts on both programs' connections (S3, D5); a restart replays events from the snapshot's
      position, old events pruned (D4); foreign keys from events and snapshots to their session (D10, S10, D15);
      unique indexes for invitations and pending addresses (D11); the old recovery codes deleted (S6); login
      links pruned, a deleted account's name and preferences cleared (D20); UTC pinned in code, no change of the
      columns (D21); dumps written to a temporary name, the restore stopping at an error, no encryption (S7, S8,
      D22); a network of its own for the database (S9, D23)
    - [x] D1, S1, D24 (medium): without its own role's password the gateway is the database's superuser; the
          default role names differ between the service that makes a role and the one that logs in
    - [x] D2 (medium): `SessionSetupStore.create` takes over an existing session that has the same seed
    - [x] D3 (medium): `GatewayRole.ensure` on the tracker's own role takes the tracker's rights away
    - [x] D4 (medium): nothing prunes `session_events`, and every tracker start replays all of it
    - [x] D5, S3 (medium): no time limits in the pool; the gateway's role without a connection limit, able to
          hold locks the tracker waits on
    - [x] D6 (medium): every tracker start re-creates the policy and re-grants everything (a lock the gateway's
          inserts queue behind)
    - [x] S2, D13 (medium): the gateway's inserts into `session_events` are bounded only by their kind
    - [x] D7: events can be passed over for good (read by ID, IDs given before the commit)
    - [x] D8: `saveLive` can write a live snapshot over the archive
    - [x] D9: the session time's count reads, then writes
    - [x] D10, S10, D15: deleting a session is four transactions; leftovers show in the next session of that ID;
          three stores make a session row on their own
    - [x] D11: one invitation and one pending address per user is kept by code only
    - [x] D12: `EmailChangeStore.take` selects, then deletes (noted by the tracker's scan)
    - [x] D14: a gateway role no longer used keeps its login and its rights
    - [x] D16: check-then-insert where the database could decide
    - [x] D17, S4: the gateway role's password travels as SQL text at every start
    - [x] D18: the gateway can meet a schema older than its code
    - [x] D19: reads fetch password hashes and TOTP secrets they don't use, every 10 seconds
    - [x] D20: used login links and deleted accounts' rows are never removed
    - [x] D21: the times are `timestamp` without a zone, written in the JVM's zone
    - [x] D22, S8: a dump that failed looks like one that worked; the restore doesn't notice errors
    - [x] D23, S9: the database listens to every container of the project; the superuser may log in over the
          network
    - [x] D25: what the tests don't cover
    - [x] S5: SQL with its values in the tracker's log
    - [x] S6: recovery codes from before the keyed hash can be cracked from a dump
    - [x] S7: the dumps lie beside the key that unlocks their secrets (decided: no encryption)
    - The gateway's default password is derived from `INTERNAL_TOKEN`, not from `POSTGRES_PASSWORD` as first
      decided (the fixer's reason: a suffix can be taken off, so the gateway would hold the superuser's password;
      the user on 2026-11-23: keep it)
    - Fixed by two Opus fixers (the code of the database, the tracker and the gateway with the migration V29;
      the compose files and the dumps), the web app's part of the time zone by the main session. Not as the
      finding said, or only in part: S6 deletes the recovery codes of every account with two-factor login from
      before 2026-11-17 (the table can't tell the old form); D19 in part; D4 prunes with the session, not by age
    - Tried: all unit tests; 54 tests of the database module and 15 of the tracker on PostgreSQL (V29 on data in
      the old shape; the gateway's role and what it is refused; writers at once; a restore without rights); the
      demo on its database from before (schema 28, all the superuser's): both roles made, the tables given to
      the tracker's, V29 run, the gateway with ten connections at most, the minecraft service without a way to
      the database, the superuser refused over the network, a time zone kept by the native tracker; a dump
      taken as the script does and restored into a scratch database with the documented command
- [x] Dates and times in the user's time zone (asked for on 2026-11-23, with D21): the web app's views already
      show them in the browser's zone; the mails said UTC. Decided by the user: a time zone per account (the
      browser's, stored at login), used in the mails; an address without an account and the command line keep UTC (0.23.4)
- [x] 0.23.5: the web app reviewed (0.23.5). Scanned on 2026-11-23: 1 high, 15 medium, 28 low (44 in all, some found by both; W: the
      review's, S: the security scan's)
    - Decided by the user on 2026-11-23: the tracker checks a request's origin and the login cookie gets the
      `__Host-` prefix, everyone logged out once (S1); a running session's spoiler log asks before it shows,
      by a direct link and in the support's panel too (S3); the spoiler page opens on its first tab; a logout
      that didn't go through says so and stays (W3, S4); unsafe characters removed from chat lines and names so
      nobody can fake messages (W6, S7); complete by counts, the panel's session info with them (W4); with one
      session, straight to it and no session switch (W21); labels, Enter to submit, Tab consistent with a
      clearly visible focus, a text selection staying in its panel (W30); file pickers with a limit and a
      message, each kind of file remembering its folder (W11, S10); a sphere's steps a page at a time (W13); a
      person's panel on the share-link page (W25)
    - [x] W1 (high): after a tracker restart an open dashboard stays on its old state until reloaded
    - [x] W2 (medium): after a login that ended, logging in again leaves the dashboard empty
    - [x] W3, S4 (medium): logging out shows the login form even when the server never heard of it
    - [x] W4 (medium): "complete" is decided from a rounded percentage
    - [x] W5 (medium): a creation the tracker no longer knows keeps the form in "generating" for ever
    - [x] W6, S7 (medium): a chat line reaches the feed as it was sent (any length, line breaks, bidi controls)
    - [x] W7 (medium): the slot and person panels load every slot's whole detail again on every summary push
    - [x] W8 (medium): the map redraws everything, and lays out every label again, on each pointer move
    - [x] W9 (medium): the panel's sections poll every 3 s for ever
    - [x] W10 (medium): overlapping YAML checks: a late answer overwrites a newer one
    - [x] W11, S10 (medium): the file picker reads whatever is picked into memory and fails silently
    - [x] W12, S9 (medium): the service worker stores every GET it sees and never removes anything; under a path
          prefix it would keep API answers
    - [x] W13 (medium): the playthrough filters every step on each recomposition; "Unfold all" composes all
    - [x] S1 (medium): only the cookie's SameSite protects against forged cross-site requests
    - [x] S2 (medium): no npm lock file is committed; every image build resolves webpack's dependencies afresh
    - [x] S3 (medium): a direct link shows a running session's spoiler log without the panel's confirmation
    - [x] W14, S6: IDs and tokens from the URL's hash go into request paths as they are (`..` among them)
    - [x] W15: filters and a shown password survive a change of session
    - [x] W16: the map's hover uses the checks of when it was first drawn
    - [x] W17: the login forms have no `method`
    - [x] W18, S8: the content policy allows more than the page uses; the provider's link opened unchecked
    - [x] W19: failures that are ignored or shown wrongly
    - [x] W20: buttons that can be pressed twice while their request runs
    - [x] W21: "All sessions" does nothing for someone with exactly one running session
    - [x] W22: while the tracker is away each open dashboard asks four things every 2 s
    - [x] W23: what a logout leaves behind in the browser and the page
    - [x] W24: two of the five log pollers don't notice a log that starts again
    - [x] W25: on the share-link page a person's header looks clickable and isn't
    - [x] W26: where the app hides or shows by role, and what guards it in the tracker
    - [x] W27: the same patterns written several times
    - [x] W28: texts no code reads, dead code, small leftovers
    - [x] W29: files that grew too large to follow
    - [x] W30: keyboard and screen-reader basics
    - [x] W31: smaller things in hot paths
    - [x] W32: the web app has no tests
    - [x] W33: small leftovers in `index.html` and `page.js`
    - [x] S5: a login link or an invitation opened while logged in stays unused in the URL; a malformed `%`
          stops the login form
    - [x] S11: share and e-mail tokens stay in the URL (by design; noted)
    - Fixed in two waves by five Opus fixers (the UI helpers and the tracker's side first; then the app's core,
      the dashboard, the panel and account pages), three call sites and the focus ring's colour on the top panel
      by the main session. Not as the finding said, or only in part: S2 (see TODO); W29 for two files; W32
    - Tried: all unit tests, the tracker's 16 tests on PostgreSQL; in the demo: the dashboard, the Management
      panel, the new session's form, the map after its rewrite (blocked regions, the hover's marks, enlarged),
      the spoiler page asking and opening on *Everything*, Tab's ring through the panel, no complaint of the
      content policy in the browser's console
- [x] 0.23.6: Archipelago's wrappers and World Locks reviewed (0.23.6). Scanned on 2026-11-23: 3 high, 17 medium, 25 low
      (45 in all, some found by both; A: the review's, S: the security scan's)
    - Decided by the user on 2026-11-23: an opened world's keys reach the logic, and the rebuild is checked
      against the seed's own order: a slot that doesn't fit keeps its numbers, with a warning nobody overlooks
      (A1, A5, A6); a YAML that could roll the locks' game is refused, a second locks slot too (S3); a slot's name
      Archipelago would change is refused (A10); a save that can't be read stops the game server with a reason,
      a copy of the last readable one kept, cleaned up with the session (A7); `!getitem` off for everyone (A30).
      World Locks itself is only mended (the filler it chose, not another of its name: A2): its successor comes
      in Phase 24
    - [x] A1 (high): the logic never has a World Key: an opened world shows 0 available and a blocked map
    - [x] A2 (high): World Locks removes pool items by equality: a progression copy instead of the filler
    - [x] S1 (high): the gateway follows symbolic links Archipelago's user can plant in the folders both write
    - [x] S2, A15 (medium): Archipelago's directory belongs to its processes' user (its code replaced for good)
    - [x] S3 (medium): a player can add a World Locks slot by a weighted `game:`
    - [x] S4 (medium): no limit on processes or disk for Archipelago's user
    - [x] S5 (medium): Python start-up files in that user's own folder run at every start
    - [x] A3 (medium): `spoiler_run.py`'s fallback runs on a multiworld Archipelago left damaged
    - [x] A4, S9 (medium): the room password in plain in Archipelago's own log file
    - [x] A5 (medium): what "available" can get wrong (twelve ways)
    - [x] A6 (medium): the rebuild is trusted when the location IDs match
    - [x] A7 (medium): a save that can't be read makes MultiServer start anew and overwrite it
    - [x] A8 (medium): nothing fixes Python's hash order: the runs of one seed can build different worlds
    - [x] A9 (medium): a seed doesn't record which World Locks built it
    - [x] A10 (medium): a slot's name over 16 characters or with a placeholder is another name in the seed
    - [x] A11, S11 (medium): a chat line can add or remove a "player" of a hosted Minecraft server
    - [x] A12 (medium): World Locks' `remove` leaves the locked world's regions reachable
    - [x] A13 (medium): the logic's answer glued to a half-written line is lost; later questions wait a minute
    - [x] A14 (medium): `minecraft_host.py` starts, prepares and deletes a server without a lock per server
    - [x] A16: early keys that find no early location are silently not early; all worlds locked fails late
    - [x] A17: the lock lives in rules on the origin's exits and locations (set again later, it is gone)
    - [x] A18: `logic_run.py` patches one of the two fill functions
    - [x] A19: the monkey patches and private names the wrappers depend on
    - [x] A20: `serve.py` waits for its first line for ever
    - [x] A21, S6: `seed_info.py` holds the multidata three times; one seed can take several GB
    - [x] A22, S12: `minecraft_host.py`'s HTTP server: no timeouts, waiting connections without a bound
    - [x] A23, S10: the token stays readable beside the Java process
    - [x] A24: a console line may carry a carriage return
    - [x] A25: hosted Minecraft: what has no limit
    - [x] A26: the slot's password typed into a console whose log may be kept
    - [x] A27: three scripts find and read the multidata, each its own way
    - [x] A28: `logic_run.py` builds a state from nothing for every slot of every question
    - [x] A29: the APWorld as an Archipelago world
    - [x] A30: `!getitem` is open to every player
    - [x] A31: the demo doesn't exercise what this review found, and hides A2
    - [x] S7: a YAML's option name crashes the progress parser and leaves Generate.py running
    - [x] S8: the logic's output lines are read into the gateway's memory without a limit
    - [x] S13: Archipelago's user reaches the internet, the proxy's network and the internal ports
    - [x] S14: Python's dependencies and the base images aren't pinned by hash (with 0.23.7)
    - Fixed by three Opus fixers (the Python and the APWorld; the gateway with its images; the tracker and the
      web app). Decided by the main session: A8 and A9 done, S14 to 0.23.7, S13 noted
    - Tried: 59 Python tests, the unit tests of the shared module, the gateway and the tracker, the tracker's
      on PostgreSQL; the demo on the new images: both sessions generated at the first attempt, no error in any
      log; an opened Celeste 64 with 9 available checks (0 before); the self-check run at the logic's build
      (9 spheres, no mismatch); Archipelago's code not replaceable by its user, a file added there not loaded
      for `json`; a game server with its limits, `--disable_item_cheat` and no token in its environment; a
      game server started over a cut save in the image: exit 3, its line, the save kept and copied
- [x] 0.23.7: the scripts, the containers and the dependencies reviewed (0.23.7). Scanned on 2026-11-23:
      1 high, 21 medium, 31 low (53 in two reports, several found by both; C: the review's, S: the security scan's)
    - Decided by the user on 2026-11-23: the switch pulls first, stops, dumps, then writes `.env` and starts, and
      refuses when the database isn't running (C2); everything pinned by content, with a script that shows what
      is newer (C6 to C9); a release's tag must be signed by a key listed in the committed `release-signers`,
      the server keeps pulling by tag (C5 yes, S6 no: "only the signer check"); the audit fixed and a release
      gated on it (C11); `TRUSTED_PROXIES` required with the proxy overlays, and a `PUBLISH_ADDRESS` (C12); limits
      for the database and a read-only tracker (C14); the demo on 127.0.0.1 (S8); the minecraft folder out of
      `data/` (S7); the newest dump's age said at a deploy (C22)
    - [x] C1 (high): a rollback keeps the new compose files; a deploy after a failed one forgets the last good version
    - [x] C2 (medium): the switch writes `.env` before the pull, dumps minutes before the stop, and switches a
          stopped database without a dump
    - [x] C3 (medium): the deploy's check proves only that the tracker listens
    - [x] C4 (medium): a `.env` in the checkout or shell variables change what a release is built from
    - [x] C5, S11 (medium): a release's tag is accepted when any key in the keyring signed it; ignored files
          (`__pycache__`) can reach the image
    - [x] C6, S1 (medium): Archipelago's Python packages aren't pinned by hash (was S14 of 0.23.6)
    - [x] C7, S2, S3, S10 (medium): the base images and the Dockerfile's frontend are moving tags, never pulled anew
    - [x] C8, S4 (medium): no npm lock committed, the image build wouldn't use one (was S2 of 0.23.5)
    - [x] C9, S5 (medium): Gradle verifies nothing it downloads (no dependency verification, no wrapper checksum)
    - [x] C10 (medium): tests the docs say run in the image build don't; the Python tests run nowhere
    - [x] C11, S9 (medium): `audit.sh` covers less than it says, with tools at `latest`, and gates nothing
    - [x] C12, S18 (medium): with the proxy overlay both ports are open on every interface, and an empty
          `TRUSTED_PROXIES` believes every peer
    - [x] C13 (medium): a first set-up by the README ends with a gateway that can't write
    - [x] C14, S19 (medium): what the compose file doesn't limit (the database, the file systems, mailpit)
    - [x] S6, C19 (medium): the server runs images by tag, not by digest
    - [x] S7 (medium): `data/minecraft` swapped for a link gives the minecraft container any host folder
    - [x] S8 (medium): the local overlay and the demo publish everything on all interfaces, mailpit without a login
    - [x] C15, S12: `/tmp/randogeddon-deploy` is a fixed name read by root; the root command built from strings
    - [x] C16: a release that fails on the server is left half-published
    - [x] C17: the minecraft service's third-party code reaches the internet and the tracker
    - [x] C18: with the Traefik overlay the gateway's internal API is on Traefik's shared network
    - [x] C20: `deploy.sh`'s smaller gaps
    - [x] C21: `publish-bridge.sh`: an existing file isn't compared, a container can be left
    - [x] C22: a failed nightly dump tells nobody
    - [x] C23, S20: `demo.sh` goes on when the tracker never came up; a `DEMO_IMAGES` run leaves the checkout
          changed; the demo's password files
    - [x] C24: `measure.sh`: an old browser image, `--build` empties the machine's build cache
    - [x] C25: `.env.example` against what the compose files read
    - [x] C26: commands in the documents that don't match the files
    - [x] C27, S17: the project's own domain is the default in seven places
    - [x] C28: the same thing written several times across the scripts
    - [x] C29: `.dockerignore`, `.gitattributes`, `.gitignore`
    - [x] C30: what the final images carry that they don't need
    - [x] C31: the Gradle build's smaller points
    - [x] C32: versions to look at
    - [x] C33: the Traefik overlay gives the dashboard's router nothing but the route
    - [x] S13: the server's `.env` is never restricted to its owner
    - [x] S14: build code can read the Maven login; the kept Gradle cache carries a bad build forward
    - [x] S15: the bridge signing key must be without a passphrase
    - [x] S16: the prompt before a build reads files outside the repository is switched off
    - Decided later by the user (2026-11-23): the audit stops a release only on a finding in the project's own
      dependencies, the images' are reported; the two findings in setuptools accepted until 2027-02-23
    - Fixed by three Opus fixers (the deploy's scripts; the images and the build; compose, the audit and the
      demo). Made by the main session: the Python locks, Gradle's checksum and verification metadata, the npm
      tooling lock (the plugin ships none: found by building), `osv-scanner.toml`, the digests
    - Tried: the image build with every pin (its unit tests, the 59 Python tests, Gradle's verification, the
      tooling installed from its lock, Archipelago's updater finding nothing to install; the gateway's Python
      packages the same as 0.23.6's); the demo on it (both sessions at the first attempt, all five services
      healthy, the tracker read-only, postgres with its limits on the existing data, everything on 127.0.0.1);
      each overlay's `docker compose config` with and without its required settings; `base-images.sh`; the
      audit on the built images; the deploy's switch against a scratch folder in ten cases (a first deploy, a
      missing version, a missing setting, a link, a stopped database, a switch with its dump and the folder's
      move, a version that fails its check, two rollbacks each with its own compose files, none left)
- [x] The review's leftovers gone through with the user (2026-11-23). Settled since they were written: the npm
      lock and the pinning by hash (0.23.7); a release's build through the signer check, the release cache and
      the audit gate, and the bridge's signing-key check (v0.23.7's publish). **Accepted as they are:**
    - Three narrow races in the gateway's handling of links (a file swapped for a pipe between check and open,
      a seed's zip opened by its path after the check, a folder made through a link put there in that moment):
      each needs an APWorld's code winning the race at that instant, and gains a denial of service or an old
      seed's entries
    - The lock stays in rules on the origin's exits (A17): a region of its own would change how existing seeds
      rebuild; Lockageddon replaces World Locks in Phase 24
    - The server pulls images by tag, not by digest (S6, C19: the user's decision, "only the signer check")
    - The bridge's signing key has no passphrase (S15: a release is built without anyone at the keyboard); the
      list of release signers is read from the tagged commit itself
    - The bridge: its page's one-time code is on the browser opener's command line until the page takes it; two
      starts that find a stale lock in the same instant can both run
    - Large uploads go as base64 (W11); `AdminUsers.kt` and `AdminApworlds.kt` aren't split (W29); chat lines
      from before 0.23.5 stay as they were
    - `X-Forwarded-Proto` and `X-Forwarded-Host` are taken from any peer (nothing in the tracker reads them)
    - `host.yaml` stays writable by Archipelago's user (settings only); a hosted server's folder has no size
      limit (A25); pip, setuptools and cython stay in the gateway's image (the audit reads them, Archipelago
      imports `pkg_resources`); the build's question before reading files outside the repository is off (S16)
- [x] 0.23.8: what the review's parts left, gone through with the user on 2026-11-23 (0.23.8):
    - [x] The gateway writes a stop event at its start for every session folder, also for one whose session is
          gone from the database (refused since 0.23.4: an error line each)
    - [x] The in-place confirmations take Enter and Escape; a tip opens when its button gets the focus by keyboard
    - [x] Polling pauses while the tab is hidden
    - [x] The deploy's switch puts the minecraft folder back if it fails between its move and the new settings
    - [x] `measure.sh`'s browser image pinned by digest
    - [x] The web app's first tests (`Summary.replaces`, `retryDelay`, `homeTarget`, `Route.parse`, `pathSegment`)
    - [x] An old login cookie's login (the name before 0.23.5) is ended on the server, not left to run out
    - [x] Decided: a slot's name is refused only where Archipelago would change it or fail on it (its
          placeholders `%player%`, `%number%`, `%%` and anything in braces: a lone brace ends a generation
          with an error); a single `%` is allowed again
    - [x] Decided: the reason of a slot's logic warning is shown to Session-Managers, Support and
          Administrators only; everyone else sees the warning without it
    - [x] Decided: a slot named like the locks' slot is refused while the session uses locks
    - [x] Decided: no temporary tables for the tracker's and the gateway's database roles, and a connection
          limit on each
    - Fixed by three Opus fixers (the tracker with shared and the database; the web app; the gateway and the
      scripts, with the roles' script). The web app's tests were first put into the web app: their binary
      doesn't load without a browser (skiko's wasm), so the functions moved into `shared`
    - Tried: all unit tests and the database-backed ones; the demo: the YAML check's answers for nine names
      with and without locks, the roles' limits (12 and 6) and both refused a temporary table, the gateway's
      start with leftover session folders (one line, no error in the database's log); the deploy's switch
      against the scratch folder again, eleven cases, with a move that fails
- [x] 0.23.9: a forgotten password (asked for on 2026-11-23; 0.23.9). Decided by the user: they type their name or
      address, are shown the account's address partly hidden (as `m•••@p•••.me`) and type the whole address to
      prove they know it (names are public, on share links for example); the mail's link works 15 minutes and
      once, 3 mails an account an hour; two-factor login stays; every password field gets the eye that shows it.
      By the main session: nothing tells whether an account exists (a made-up hidden address for an unknown
      one, always the same answer after the address); every login of the account ended and a mail about the
      change; not offered without a mail server or for accounts of single sign-on
    - [x] With it (the user on 2026-11-23, asked what a password needs today: its length, 12 to 256, nothing
          else): a new password that is obvious is refused (the account's name or address in it, a repeated
          character or pattern, a run, a common word with only digits or symbols around it); no character
          types required (length does more: the guidance since 2017)
    - Built by two Opus subagents (the tracker with the database, the mails and the rule; the web app: the login
      page's forms are plain HTML, so the new steps and the eye are too)
    - Tried: all unit tests and the database-backed ones (seven new for the reset); in the demo, in a browser
      with its mail catcher: the eye, a made-up hidden address for an unknown name (the same twice), the real
      one for an account, a wrong address (the same answer after 1.3 s, no mail), the right one in capitals (the
      mail), the link's page, three obvious passwords refused each with its sentence, a phrase accepted, the
      second mail, the link gone afterwards, the new password logging in
- [x] Web pages that connect as a client can't reach a session (0.23.10; reported on 2026-11-24 with the Skyward Sword HD
      tracker page): their library (archipelago.js) replaces the port of `wss://{session}.{domain}:443` with 38281,
      because a browser's URL drops a default port; a plain `ws://` is blocked on an `https://` page, and the bridge
      refuses web pages (an `Origin` header) on purpose. Decided on 2026-11-24, as 0.23.10: the session host names on a second
      TLS port, 38281 (a Traefik entry point, the firewall, the router's entry points; `TRAEFIK_AP_ENTRYPOINTS`
      for the labels' overlay). On the live host since 2026-11-24 (Traefik restarted on the user's word); the user
      connected the page to a real slot
- [x] The bridge doesn't offer a session to someone of its support (or a watcher) who also plays a slot in it
      (0.23.10; reported on 2026-11-24: someone with support and one slot): it went by the part alone. For 0.23.10: also
      offered to whoever has slots of their own.
    - Found from the page's script (its library's `connect`) and, for the bridge, from the live database and
      Traefik's access log (the session list fetched, never a connection); made by the main session (a label,
      a line of the bridge's rule, the docs)
    - Tried: compose's rendering of the label with and without `TRAEFIK_AP_ENTRYPOINTS`; on live from outside,
      38281 with the wildcard certificate and the same answer as 443 for an unknown session, the dashboard not
      on it; the bridge's tests (three new cases). Not tried: the new bridge with a support's slot on live
- [x] Left from 0.23.9, fixed on the user's word (0.23.10; 2026-11-24): a new password (by a reset link or in the
      settings) ends the logins begun with the old one that wait for their code; the forgotten-password page's
      limit per network address answers "too many mails in a short time" instead of "too many wrong attempts
      for this account"
    - Tried: the tracker's unit tests (a new one: only that account's pending logins go) and the reset's
      database-backed ones (a pending login gone after the reset, someone else's kept; the limit's problem)
- [x] Cheats, an item's hint: an option whether it names only the slot the item is on or its location too; only
      the slot unless chosen otherwise (0.23.10; asked for on 2026-11-23). For 0.23.10 (the user on 2026-11-24), decided:
      a toggle in the cheat panel beside the item, only the slot by default, the browser remembering it; only the
      slot is a server message in every client's chat, a feed line and a row in the hint log without a location
      (Archipelago's hints always name one); the copy it named is remembered (the next names another); a full
      hint for it later updates the row; its location never leaves the tracker before that.
    - Built by two Opus subagents (the tracker and the shared types; the web app). No schema change: the copy is
      kept in the cheat's own session event. The toggle is a picker of two, as the copy picker beside it (the
      web app has no switch). A hint with the location takes a slot-hinted copy first. The server's chat line is
      left out of the feed (the hint line says it). Without the placements there is no choice (as before)
    - Left: the cheat log doesn't tell the two kinds apart; a later change of a slot's alias brings the chat
      line back into the feed; two such hints at the very same moment could name the same copy
    - Tried: the unit tests (new ones for the pick, the row, the upgrade, the replay, the feed); in the demo by
      its API: the row without a location, the item gone from the only-the-slot list and refused then, the
      upgrade to one ordinary row, the chat line in the game server's log and not in the feed, a location's
      name nowhere in the state, the cheat view or the logs before the upgrade, the rows there after a tracker
      restart; in a browser: the picker in the cheat panel and the feed's line. Not seen: the hint log's row on
      screen, the person's panel, German, a phone's width, a real game client's chat
- [x] The live checklist, the user's word on 2026-11-27 (nothing built):
    - Left from 0.23.9 (the forgotten password's page with two-factor on, the reset link opened while logged in,
      German on the new pages): checked by the user
    - Left from 0.23.8 (Enter and Escape in a confirmation, a tip on keyboard focus, polling paused in a hidden
      tab, the warning without its reason for a player, the old cookie's login ended; the deploy putting back a
      folder it had already moved): checked by the user
    - The bridge of 0.23.10 offers the session to someone of its support who plays a slot: works on live (with
      it, the bridge against a live session)
    - `!getitem` refused: closed on the user's word, their own check comes later
    - A mail's time in the account's zone: not checked, taken as working
    - A client taking a `RoomUpdate` right before `Connected`: not checked, taken as working
- [x] The live checklist's browser and client points, tried on 2026-11-27 in the local demo of 0.23.10 (the
      published images) with a real Chrome driven through its extension (nothing built):
    - The feed's page arrows and its slot filter; a person's panel, on the dashboard and on a share-link page; a
      text selection kept in the panel while its activity list moves on; Tab showing a button's tip and Space
      pressing it; Enter in the login, the two-factor and the bridge's key form, and in a confirmation; someone
      with one session lands on it; the page at a phone's width
    - The slot-only item hint (0.23.10) on screen: the picker in the cheat panel (only the slot by default), the
      hint log's row, the feed's line and a person's open hints, all without a location, in German, also narrow
    - A broken save through the panel: a session's save cut short on purpose; its game server stays stopped, the
      panel gives the reason and the copy's name (`.broken-<time>`), the save is left as it was; with the
      readable save put back it starts, and that start makes the copy of the last readable one (`.bak`)
    - The bridge's page in a browser (the bridge run from source against the demo): the login by a key, the
      sessions (one where the login has no slot says so), a slot opened on a local address, a test client let
      in through it with any name and no password
- [x] 0.23.11, the three findings of the demo's browser run (2026-11-27; the user: fix them as 0.23.11). Built by
      three Opus subagents, each in its own files:
    - [x] A slot just unlocked was refused (`SlotLocked`) for up to about 15 s: the tracker wrote an unlock only
          every 5 s (`SlotPasswords.watch`) and the gateway read the locks at most every 10 s. Now the tracker
          looks every second (only when the session changed), writes, and then tells the gateway
          (`POST /internal/sessions/{id}/slots/locks`: the locks read anew, nobody disconnected); a failed call
          leaves the 10 s reading, a lock never opens early. The simulator tries a `SlotLocked` again for a slot
          whose key it saw (8 times, 2 s apart). Tried in the demo: six unlocks in two sessions, no simulated
          player quit, one refused once (0.2 s before the write) and in at its next try
    - [x] Cheats, the item list for a hint held the spoiler log's events (Hollow Knight: 1189 names for 249
          items): only placements of the slot's real items at locations its world has are offered and picked
          (`hintable`). Tried in the demo: 86 names, all of them items; a hint for an offered item taken with
          only the slot and with the location; an event's name refused
    - [x] A save that can't be read on the panel: its own wording, told by the exit code serve.py ends with (3;
          no new field), in the badge, the head line and the session picker; no restart counted for an end
          that isn't started again (a server that gave up shows 4, not 5); the head line and the picker take
          the picked session's game server from its live state (they were up to 25 s behind, for every
          change). Tried in the demo in Chrome, in German: the badge, the head line at once, no restart
          counted, the reason line as before; running again with the save put back
    - Tests: the shared, the tracker's and the gateway's unit tests (new ones for each fix), the web app compiled
- [x] 0.23.11 released on 2026-11-28, the last build of Phase 23 (the user on 2026-11-27: "so we close 23 and
      release 0.23.11 afterwards"): the base images' pins raised before it (`scripts/base-images.sh`: Debian, Go
      and Python had moved), a full rebuild and the demo on them, the audit clean; the signed tag, the images and
      the bridge's builds published, the pre-release on the forge and on GitHub. Not switched live then
- [x] 0.23.11 is live since 2026-12-01 (the user that day: "update live to 0.23.11"): the tag's images, switched
      with `scripts/deploy.sh --switch` while nobody was connected (the session's game server and its Minecraft
      server asleep), the database dumped before, the schema unchanged. Checked after: the three services healthy
      on 0.23.11, the health check answering, nothing in their logs but the sleeping game server. What was merged
      after the tag (the map's points below) has no build and is not live
- [x] The project's home moved to its own forge (the user on 2026-11-28: "only forge from now and yes everything
      needs to be migrated to forge especially releases"): branches, pull requests and tags go there from 0.23.11
      on; the repository on GitHub stays, fed by the forge's push mirror, and keeps getting each version's
      pre-release too. The 163 pre-releases made on GitHub (v0.1.1 to v0.23.10) copied to the forge, each dated
      by its tag (counted there; their texts not compared one by one)
- [x] The map shows what opens its blocked regions and where that is (the user on 2026-11-29: the items that send
      items to the slot and open ways that are blocked; may be shown once discovered or hinted, else *unknown*;
      the slot alone where the check isn't known; API change allowed, Archipelago itself not touched): the logic
      (`logic_run.py`, `needs`) names for each blocked region the items still to come of which one alone opens it;
      the tracker adds the holder's slot and check only from an unfound hint (`MapView.needs`); a list under the
      map says it in text, so a small screen has it without hover. Tests: `OpenersTest`, `MapNeedsTest`. Not
      looked at in a browser (no web build here)
- [x] The map draws every connection as a line: the tree's with each branch in its own colour and mark where
  the ways part, a box's other connections as thinner lines between the boxes (never across one, beside each other
  down the gaps, which grow with them); the hover's note and outlines of the other connections are gone.
  Where more lines pass between two boxes than fit, the boxes move apart. Layout and lines are in `:shared`
  (`web/WorldMap.kt`, tested; its test writes preview pages to `shared/build/map-preview/`, pictures of them are in
  `.docs/map-preview/`).
- [x] The map's line weights raised (the owner on 2026-11-29: tune them): `TREE_LINE` 2 -> 2.5, `OTHER_LINE`
  1.25 -> 1.5, as thick as the 3 px between lines passing a box allows; chosen from the preview pages (pictures in
  `.docs/map-preview/` made again), not checked on the real canvas or compiled in `:webApp` (see TODO.md)

## Phase 24: What Was Noted for Later (done)

*Lockageddon and what Phase 23 left; started on 2026-11-30, closed on 2026-12-14 with 0.24.22 (the user:
"let's close Phase 24 and start with Phase 25"). The plan of Lockageddon is [LOCKAGEDDON.md](LOCKAGEDDON.md);
what was left of the phase is in [TODO.md](TODO.md) under Phase 25.*

- [x] Lockageddon step 2, the APWorld `apworlds/lockageddon/` (game `Lockageddon`, 1.0.0) with
  `archipelago/tests/test_lockageddon.py`: per key an item (`Lockageddon Key N`, 128 at most) and a location
  (`Key Location N`) in a region only that key reaches, so the pool stays even; the lock rule in `stage_pre_fill`;
  `collect`/`remove` mark every world a key opens; options `locked_worlds`, `sync_locks`, `keys_min`/`keys_max` (picked
  per world), `keys_per_slot`, `early_keys` (Archipelago's balancing and accessibility come with every slot); the
  checks of `generate_early`; slot data `locks: {key: {slots, location, location_id}}`. Decided by the user on
  2026-11-30: one location per key; any one of a world's keys opens it; the slot is called `Lockageddon`; early keys
  kept; the number of keys picked per world. Tested with stand-ins (87 wrapper tests ok); the world also imported
  into Archipelago 0.6.8 by hand (its tables: 129 items, 128 locations). Not a real generation (Archipelago isn't in
  the sandbox's build: the gateway's `GeneratorTest` and the demo). Step 1's probe run again on 2026-11-30 against
  0.6.8 on Python 3.13: all checks ok (the gateway image's `python-tests` stage needs Docker, not run)
- [x] Lockageddon steps 3 and 4, one pull request (the gateway generates with it, the tracker reads it). Decided by
  the owner on 2026-12-01: key names in the game clients from a fixed table per game word (`Boat 3` for a key to a
  The Wind Waker world, else `Lockageddon Key 3`: `KEY_WORDS` in the APWorld); English everywhere, like all item
  names; only *Boat*/*Boats* as a game's own word for now, more later; with several keys to a world `Key 2 to
  {slot}`, no total, and `Key to {slot}` when it has one. Step 3: `GenerateRequest` carries `syncLocks`, `keys`
  (a `KeyRange`), `keysPerSlot` and `earlyKeys`; the gateway writes `zz-lockageddon.yaml` (slot `Lockageddon`, names
  as JSON strings, keys per slot as `"3"` or `"1-3"`) instead of World Locks'; a seed's state keeps the bundled
  Lockageddon's hash (`BUNDLED_LOCKAGEDDON`), World Locks' hash is read as before for old seeds; an uploaded seed with
  a Lockageddon slot is refused as one with World Locks; `kotlin.Dockerfile` needed no change (it copies all of
  `apworlds/`). Step 4: both games are lock games (`LOCK_GAMES`); the slot data's `locks` is read in both shapes
  (a slot name, or `{slots, ...}`); a world is open once any one of its keys is in; a SyncLock's key opens several
  slots (one unlock event naming them all); `KeyNames` (shared) makes the names with the games' words, the plural
  (`Keys to A and B`) and `Key and Boat for A and B` for mixed games; a YAML that could roll Lockageddon is refused
  as World Locks' (`YAML_WORLD_LOCKS`, texts name both), and the slot name `Lockageddon` is refused beside `Locks`.
  The new form's fields (SessionOptions) come in step 6: until then the tracker sends one key a world and no
  SyncLocks. Tests: `:gateway:test` (the YAML with quotes and non-ASCII names, the hash kept and a change named,
  the refusal), `:server:test` (`SessionStateTest` with a Lockageddon room, `PlayerYamlsTest`), `:shared:jvmTest`
  (`KeyNamesTest`), the wrapper tests (88 ok). Not run here: a real generation (`GeneratorTest` with Archipelago),
  the image, the page (the web app's key styling now uses `KeyNames.isKey`; not built here)
- [x] Lockageddon step 5, the handed-out item. Decided by the owner on 2026-12-01 (Q7): its feed line is *{item} for
  {player}, handed out for the key to {slot}*, the Lockageddon slot's line (`EventType.HANDOUT`, its own kind; German
  *{item} für {player}, herausgegeben für den Schlüssel zu {slot}*). When the Lockageddon slot has received a key (found,
  or given by *Unlock*) whose location the room doesn't show checked, the tracker has the gateway send
  `/send_location "Lockageddon" "<location number>"` (every 3 s with the logic's look, `LiveSession.handOutKeys`):
  once per location, written down as an event of kind `handout` the moment the game server took the command (also in
  the baseline: `SavedState.handoutsSent`), so a restart doesn't repeat it; not written when no game server runs, so
  sent again when one does; a game server start (its `start` event) makes what was sent and isn't shown checked due
  again, as the command may have been lost with it. Success is read from the lock slot's checked locations: the
  console only says the line was taken. The line
  is made by the tracker from the scouting (what lies at the lock slot's locations) when it records the send, and by
  the game server's ItemSend packet if that comes first: one line per location (`handoutsShown`). No migration (the
  kind has no constraint). Tests: `:server:test` (`SessionStateTest`: due once, not again when sent, checked or after
  a restart; the commands out once, again after a downtime; one feed line either way), `:shared:jvmTest`
  (`TextsTest`). `:gateway:test` is unchanged (the console command and its route existed). Not run here: a running
  session, whether the game server's ItemSend packet reaches the tracker with no client connected as the slot (the
  tracker's own line covers it), the feed on the page (not built here)
- [x] Lockageddon step 6, the new session's form reworked (asked for on 2026-11-23): the locks' drop-down is gone, a
  checkbox turns the locks on and each slot's three-stop switch (open, left to chance, locked) stays; the bar is the
  number of slots that start open at least in all (the owner on 2026-12-01: "At least: any number from the bar's value up
  to the most", the left side 1, or more if slots are set open; the most is the slots set open plus all but one of the
  random ones, unless a slot is locked for sure or in a SyncLock: then all of them): the tracker picks a number from the
  bar's value up to the most (`pickMixed`; the bar's end is exact), with a checkbox to pick it from the bar's start
  instead; the locks' progression balancing
  (0 to 99) and accessibility (`full`/`minimal`) go to the Lockageddon slot's YAML; SyncLocks: a drop-down per slot
  (*No SyncLock*, *SyncLock 1*, …) that grows by itself as the owner described (a new number once the highest has two
  slots; a slot of a group of two is offered no other number, one of three or more every number; numbers closed up; *Generate* waits while a SyncLock has
  one slot); keys: the session's least and most for every locked slot (the number is picked per world within it, Q10) and
  a drop-down per locked or SyncLock slot for its own (`1`, `2`, `3`, `4`, `1-2`, `1-3`, `2-4`). The "keys take fillers"
  note is gone (they don't any more). API: `SessionOptions` `openByChance`, `locksProgressionBalancing`,
  `locksAccessibility`, `keysMin`, `keysMax`; `WorldPlan` `syncLock`, `keys`; `GenerateRequest` `progressionBalancing`,
  `accessibility`; problems `SYNC_LOCK_ALONE` and `KEYS_RANGE` (EN/DE); the server's `planLocks` makes the locked slots,
  SyncLock groups and keys of a creation (a SyncLock's slots are locked and outside the picking). Pure logic in
  `shared/.../web/LockForm.kt` (`LockForm`, `SyncLocks`) with `LockFormTest`; `SessionAdminTest` covers `planLocks`
  and the pick by chance; `GeneratorTest` the YAML with balancing and accessibility. Every new text is in English and
  German. Not tried: the page itself (the web app can't be built here: `NewSession.kt` and `SlotRows.kt` are written
  without a compiler, so the first Wasm build may name a slip), nor a real generation with SyncLocks and several keys
- [x] Lockageddon step 7, docs and the demo: `FEATURES.md` (the form's locks, SyncLocks, keys, the locked slots and the
  handed-out items) and `OPERATIONS.md` (a *Lockageddon* section: the hash a seed keeps, the tracker's `/send_location`
  every 3 s and how a restart is handled, uploaded seeds, old World Locks sessions); `demo/simulate.py` reads both lock
  slots (`Lockageddon`, or `Locks` of an older session) and both slot data shapes (any one key opens a world, a
  SyncLock's key several); demo group b has a SyncLock (Dave-Timespinner and Erin-DLC), a random slot with two keys
  (Erin-HK) and "at least 1" open; `scripts/demo.sh` waits for either lock slot; the logic's wording knows both lock
  slots (`logic_run.py` was generic). The demo needs Docker: the owner's to run. **Lockageddon is done** (steps 1 to 7,
  the plan in [LOCKAGEDDON.md](LOCKAGEDDON.md)); what only Docker, a browser or a real Archipelago can check is in
  TODO.md, *Lockageddon, to try*.
- [x] 0.24.1, the first build with Lockageddon and the map's changes of 2026-11-29 (the user on 2026-12-01: "docs and
  lockageddon are merged so this is our 0.24.1 release"). The Wasm targets were compiled for the first time on that
  code and didn't build: `toSortedMap` (JVM only) in `LockForm.kt` and `MapNeeds.kt`, now sorted by key with what
  common code has; in `NewSession.kt` two clears of the removed `locked` map, and the keys of a slot read from the
  wrong `it`. Compile fixes only, the behaviour as written. Built in WSL: `:shared:jvmTest` (59), `:server:test`
  (213), `:gateway:test` (173), `:database:test` (11) and `:webApp:compileKotlinWasmJs`. Found with it and decided by the user that day ("clear both there"):
  loading a seed, removing the seed or removing all YAMLs also clears each slot's SyncLock number and keys (`sync`,
  `slotKeys`), as it cleared the slots' lock setting before the rework; a slot added again under the same name got
  them back
- [x] The lock slot secured, in 0.24.1 (the user on 2026-12-01: "since Lockageddon then contains items we should have
  the slot secured, so nobody can release them even tho they shouldn't"; a running World Locks session too). A
  read-only review first: the slot had a working password and was never locked at the gateway, so a game client
  connected as it could check the key locations or declare the goal (release and collect: every slot open); a
  Session-Manager could assign it, open it to all or host it through the API (the pages never offered it), which
  handed its password to players and the bridge. Decided by the user: the gateway refuses every connection as the
  lock slot, also with its password, in new and running sessions, both lock games; the console stays as it is for
  Session-Managers and Administrators. Built: the tracker keeps the lock slot in the gateway's locked set from its
  first look at a session on (`gatewayLocks`, `syncLocks`), no key opens it; `setSlotPlayers` refuses it
  (`requireGivable`); `SlotPasswords.of` leaves it out; a new session gets no password named `Locks` any more
  (found in the demo); a SyncLock's slots are locked from the creation on (they were only once the tracker had read
  the locks, about 8 s later, seen in the demo) and the creation's answer names them; the demo's players read the
  locks as a tracker on an open slot instead of connecting as the lock slot. Tests: `SlotPasswordsTest`,
  `SessionAdminTest`, `CreationTest`
- [x] 0.24.1 tried on 2026-12-01, in WSL with Docker: the unit tests (shared 59, tracker 219, gateway 173, database
  11), `:database:integrationTest` and `:server:integrationTest`, the images' build; the demo with Lockageddon (both
  groups generated at the first attempt, a SyncLock and a slot with two keys; keys found, slots opened, each key's
  item handed out once; the logic running with every slot's available checks); a connection as `Lockageddon` with
  its password refused (`SlotLocked`), before and during play. A running World Locks session over the update: two
  sessions made on the published 0.23.11 images, the same data switched to this build: `Locks` locked at the
  tracker's first look and refused with its password, a world slot connecting as before, the logic running without
  a mismatch, a locked slot opening when its key was found, no `/send_location` sent into them. A first try said
  "World Locks changed since the seed was generated": that build was copied from a Windows working tree, where
  `archipelago.json` had CRLF line endings and so another hash; an image built from git's files is not affected.
  In a browser the same day (the user: "you could test the demo through my browser"; Chrome, German, the demo on
  localhost, the file picker stood in for by a script): the feed's unlock line and the handed-out item's line, a
  locked and an opened slot in the players' cards, no lock slot among the worlds, the slot pickers and the Unlock
  cheat without it; the new session's form with the locks' checkbox, the bar, the three-stop switch, the SyncLock
  drop-down growing (*SyncLock 2* once the first has two slots) and its warning with one slot, the keys' drop-down,
  the reset after *Remove all*; two sessions generated from it (a SyncLock with two keys each; a slot locked for
  sure), *Unlock* then showing the cheat's, the unlock's and the handed-out item's lines; light and dark, and the
  form at 500 px. Found there and fixed: after generating, the form stayed as it was with its ID marked taken
  (the last step of `ended` ran in the effect that `busy` going off cancels: now `NonCancellable`; the code was
  the same in 0.23.11), then tried again: the page goes on to the new session. Found and left in TODO.md: the
  slot's name at phone width. `Lockageddon` in the admin panel's list of supported games stays (the user that day:
  only Administrators see it, and it shows the world was loaded). Not tried: the map (the demo has none)
- [x] The new session's form on a narrow screen, in 0.24.1 (seen in the browser on 2026-12-01 at 500 px: the slot's
  switch and its two checkboxes left the slot's name three letters; the user that day: "1 and 3 now", and no
  minimum width for the page). Below 600 px of page width (`NARROW`, handed down as `LocalPageWidth`) a slot's
  name has its own line, and under it, wrapping, the lock switch without its word (the word stays its state for
  assistive technology, its tip stays) and the two checkboxes, *hosted* as the server icon; *open to all* keeps
  its words, as the app has no icon that says everyone. A wide screen is as before. Looked at in the browser with
  the page held to 500 px by a script (the window wouldn't be made narrower from outside): the full names, the
  icon's box asking the hosted question; and at desktop width, unchanged
- [x] 0.24.1 released and live on 2026-12-01 (the user that day: "merged", then "update live to 0.24.1"): the signed
  tag on the merge, the images and the bridge's builds published, the audit clean, the pre-release on the forge and
  on GitHub. Switched with `scripts/deploy.sh --switch` while nobody was connected (the session's game server and
  its Minecraft server asleep), the database dumped before, the schema unchanged (30). Checked after: the three
  services healthy on 0.24.1, the health check answering, nothing in their logs but the sleeping game server; the
  running World Locks session's lock slot is among its locked slots from the tracker's first sync. Not seen on
  live: that session's logic, which starts with its game server when a player connects (tried before on sessions
  made with 0.23.11). What was merged after the tag (the key hint below) has no build and is not live
- [x] The map without its list of what opens the blocked regions, in 0.24.2 (the user on 2026-12-01, seeing it on
  live with 0.24.1: "In map view there is a list of blocked checks! This should not be. I'd more like a lock icon in
  the map as extra entry which JUST shows the missing item/check, but never slot or location"; on a slot there it
  ran to over a hundred lines above the map). The list is gone. A blocked region's box has a lock as an entry of
  its own after its dots where the items that open it are known (one lock a box, in the warning's colour; the grey
  one before the name stays the mark of a blocked region): on hover or a tap it names the item, or the items of
  which one is enough, and nothing else. `MapNeedView` is a region and an item's name: the tracker no longer reads
  the hints for the map, so an item's slot or check is never sent for it, hinted or not. The layout (`layoutMap`)
  gives the entry its cell: a box whose dots fill their last row, or that has none, grows by a row. The entry
  counts in no number; it fades with *Available now* only. Tests: the layout's (the entry's room, no entry without
  needs or when not blocked, the grouping), the tracker's (a hinted item: neither the finder nor the check in the
  map's view); shared 59, tracker 224, the web app compiled. Not looked at on the canvas (the demo has no map): in
  TODO.md, for live
- [x] Management cheats: the key hint (`KEY_HINT`) has the item hints' *only the slot* / *slot and location* toggle
  (`CheatRequest.detail` applies to key hints too; the owner was told). *Only the slot* says in every client's chat
  "Hint: the key to <worlds> is somewhere in <finder>'s world." (the wording the owner chose on 2026-12-01) and shows
  as a hint row without a location, the lock saying "somewhere in <world>'s world"; it survives a restart. With
  several keys to a world each hint picks one neither found nor hinted (any one opens it); a SyncLock's key is hinted
  once, naming every world it opens, in one row. Without the spoiler log's placements *only the slot* is refused and
  never reveals a location; *slot and location* works as before (a key hinted by its slot alone first). Works for
  World Locks and Lockageddon. Tests: `CheatsTest` (`keyHintPlacement`, `keyHintLine`), `SessionStateTest` (rows,
  locks, SyncLock, restart). Not looked at in a browser (the web app can't be built here: `AdminCheats.kt` and
  `Players.kt` changed without a compiler)
- [x] 0.24.2 released on 2026-12-01 (the user that day: "merged"): the signed tag on the merge, the images and the
  bridge's builds published, the audit clean, the pre-release on the forge and on GitHub. Not switched live with
  it: live ran 0.24.1 until the point below
- [x] 0.24.2 live since 2026-12-01, 21:50 UTC (the user that day: "update live to 0.24.2"). Nobody was connected
  (the last players had left three minutes before; only the tracker's own connections and the hosted Minecraft
  server's were left), the database dumped before, the schema unchanged (30), the three services healthy, no
  errors in their logs, the game server asleep until a player connects
- [x] The map's lock entry, looked at on live in a browser on 2026-12-01 (0.24.2, a slot of the running session,
  dark, a wide window): the list above the map is gone and the map starts under its filters; the request for a
  slot carries a need's region and item and nothing else; a blocked box has the muted lock before its name, and
  the orange lock entry in its row where the logic knows an item that opens it (six of nine blocked boxes of the
  slot looked at; the three without have none); the note on hover and on a click names the item, with "Missing:
  opens this region" under it; with *Open* the boxes with a lock entry keep their strength and the others fade,
  with *Available now* the lock entries are faint; full screen works. What was found and what was not seen is
  in TODO.md
- [x] The key hint's *only the slot*, looked at in a browser on 2026-12-01 (the user that day: "can you check the
  slot lock hint option? I don't see an option for only hinting the slot it's in": live ran 0.24.1, and the option
  was merged after that tag, so it is in 0.24.2 first). In the demo on the published 0.24.2 images, in German:
  the action *Hinweis auf seinen Schlüssel*, and once a locked slot is picked the drop-down *Nur der Slot* /
  slot and location beside it (before a slot is picked there is none, as for an item hint), set to only the slot.
  Sent for a slot of a session nobody plays in: done without a location in its note, the cheats' list says the
  world alone, the game server's chat "Hint: the key to <slot> is somewhere in <finder>'s world.", the dashboard's
  hint row *irgendwo in der Welt von <finder>* with no check. For a key hinted already (the demo's players had
  hinted it, location and all) it is refused, as it should be; that refusal's wording is in TODO.md
- [x] The map's locks as panels of their own, in 0.24.3 (the user on 2026-12-01, having seen 0.24.2's lock entry
  inside the blocked box on live: "I wanted the locks to be their own panels, if anything is locked behind we can
  bundle the lines through the lock panel"; asked what a panel shows, they chose the lock and the item's name over
  a lock alone with the name on hover). A lock is a box of its own between the box the way comes from and what
  the item opens from there: the lock and the item's name, several items below each other where one of them is
  enough. Regions under one box that the same items open share a panel; a region behind the panel of the same
  items gets none; a second way in from an open box ends at the panel. The entry inside the blocked box is gone;
  the note says "Missing: opens what lies behind". Seen on the layout's preview picture only
- [x] The map's notes at its lower edge, in 0.24.3 (seen on live on 2026-12-01 with 0.24.2: the note of the
  lowest box cut off by the map's edge): a note opens above the pointer where it doesn't fit below. Within the
  map's height, not the scrolled view's: a map taller than its view can still cut one at the view's edge
- [x] The map less spread out, in 0.24.3 (the user on 2026-12-01: "also if can get this all little less spread
  out would be nice"; of three things seen on live they chose the long columns of small boxes and the empty room
  between branches, not the boxes' and gaps' own measures). A region gets twelve name-group boxes at the most:
  more than that are merged by the first word of their names, and what is still too many goes back into the
  region's own box, each former group's checks kept together. A branch that leads on starts as soon as the
  columns its own boxes need are free, not below everything the branches before it lead to. On the preview maps:
  one region of 558 checks in some 120 groups from 5680 dp tall to 945, a map of 60 regions in chains from 1072 to
  825, the older ones the same or a little shorter. A gap stays where a branch's deeper boxes must come after
  another's in their column (the order in a column is the tree's)
- [x] 0.24.3 released and live on 2026-12-01 (the user that day: "merged", and while it was built: "after the
  build also put on live"): the signed tag on the merge, the images and the bridge's builds published, the audit
  clean, the pre-release on the forge and on GitHub; switched at 22:37 UTC with nobody connected (the game server
  asleep since the switch before), the database dumped before, the schema unchanged (30), the three services
  healthy, no errors in their logs
- [x] The map of 0.24.3, looked at on live in a browser on 2026-12-01 (dark, a wide window). The slot of 17
  regions and some 1,400 checks: the whole map on one screen where it was seven screens tall, its big region's
  groups five large boxes and a few small ones. Three lock panels with their lock and the item's name (a long
  name cut, in full in the note), each before everything its item opens: one of them before a chain of five
  regions that each had an entry of their own in 0.24.2. A second way in from an open box ends at the panel.
  The note on hover says "Missing: opens what lies behind", and in the lowest row it opens above the pointer.
  With *Open* the panels keep their strength and the rest fades, with *Available now* they are faint. The slot
  of about 850 regions: laid out within the two seconds waited, its branches closer than before. What is left
  is in TODO.md
- [x] A "finishable" pill on each slot, in 0.24.4 (the user on 2026-12-02: "can we have a 'finishable' pill on each
  slot too? design the icon for it with fable"). Decided by the user that day, asked with a page of four icon
  candidates and mockups: it means the goal can be reached with the items the slot has now (not: with what it can
  still find in its own world); the icon is the goal's flag, hollow (drawn by the Fable model, the rest built by a
  subagent); the pill stands before the slot's status pill, the icon alone, what it means as its tip. Mine: green
  as the goal's pill, greyed as the last known while the logic doesn't run; shown only while the slot is neither
  done nor locked, and not where its logic doesn't fit its seed; a person's card counts their finishable slots.
  The session's logic answers it with the available checks (its world's completion condition on the state it
  already builds), the gateway and the tracker pass it on; no schema change
- [x] 0.24.4 released and live on 2026-12-02 (the user that day: "merged, also update live then"): the signed tag
  on the merge, the images and the bridge's builds published, the audit clean, the pre-release on the forge and on
  GitHub; switched at 13:34 UTC with nobody connected (the game server asleep for an hour), the database dumped
  before, the schema unchanged (30), the three services healthy, no errors in their logs; the dashboard loads in
  a browser. The pill itself was not to be seen: the logic was stopped (in TODO.md)
- [x] The games' real maps from PopTracker packs, in 0.24.5 (the user on 2026-12-02: "could we just upload pop
  tracker packs and integrate them if they're available?", then: "ok we do both, but we start with the maps. Best
  would be a switch in map view to change what should be displayed. ours or theirs. And uploads and mapping to
  apworld should be in admin management panel"). Decided by the user that day, asked with mockups: the pack's map
  shows first where a game has one (the browser remembers the last pick); a square that stands for several checks
  is split into parts in its checks' colours; the checks without a place are a folded list below the map; the
  pack's game is suggested from what the pack names and confirmed by the Administrator (by hand where declined).
  Mine: no schema change (packs are files under the data directory, as APWorlds are); a pack is read as data only
  (its maps, places and table of Archipelago IDs; its rules and Lua neither run nor copied); checks matched by the
  pack's ID table first, by name second, against the game's locations as Archipelago itself lists them; green for
  available, red for open, grey for checked, on a border that shows on any picture; zoom buttons; a map without a
  usable image as a list of its places; one pack in use a game; a zip of 64 MB and an image of 25 megapixels at
  the most. Built by two subagents (the upload, reader, panel and API; then the map view)
- [x] The maps of 0.24.5, looked at in the local demo on 2026-12-02 with a made-up pack (two generated pictures,
  places named after a demo game's checks, one map without its image, comments and a trailing comma in its
  JSON): the upload, the suggestion and "in use" through the API, the counts (175 of the game's 748 checks
  placed); the panel's section with the pack's line; in a slot's panel the pack's map first, the squares at their
  places, whole and split ones, the note on hover (its area, its checks with their states, what a checked one
  held), the three filters, the maps' buttons with their available counts, the map without an image as a list,
  the unfolded "not on this map" list, the zoom, the switch to the generated map and back; the fonts and the
  pictures through the new byte fetch without an error in the console. Seen on the way: a lock panel of several
  items on the generated map (open since 0.24.3). What is left is in TODO.md
- [x] 0.24.5 released on 2026-12-02 (the user that day: "merged, also update live then"): the signed tag on the
  merge, the images and the bridge's builds published, the audit clean, the pre-release on the forge and on
  GitHub. Not switched then: two slots were being played at 19:52 UTC, and the user, asked again, chose to wait
- [x] 0.24.5 live on 2026-12-02 (the user later that day: "update live"): switched at 21:56 UTC with nobody
  connected (the last player had left at 21:50), the database dumped before, the schema unchanged (30), the three
  services healthy, no errors in their logs; in a browser the management panel loads with its fonts through the
  new byte fetch, and the tracker packs' list answers (no pack yet, 115 games to choose from)
- [x] Game icons (board task of 2026-12-02; decisions in TODO.md): the gateway keeps them in `data/gameicons/`
  (GameIcons.kt: the type told by the bytes with ImageHeaders.kt, the image whole to its end, 16 to 2048 pixels,
  4 MB, named by its hash, a replaced or removed one's file deleted unless another game has it); the tracker
  passes the Administrators' upload and removal on (logged), lists the games of current and past sessions without
  one, and serves which games have one and each picture by its hash with an ETag (304), kept like the pack maps.
  Tested in the gateway (each image kind, an SVG, HTML, a PNG with a script after its end, cut-off files, sizes,
  names, replace, remove, a picture shared by two games) and the tracker (upload, refusal, replace, remove,
  serving, only Administrators, an index naming files elsewhere)
- [x] Game icons looked at on 2026-12-02 in headless Chromium, the built web app against a stand-in API (two icons,
  two games without, a session of four slots, two of them locked, six item lines): the panel's section (the games
  without an icon with their initials and uploads, the field for another game, each icon with its size, replace
  and remove), also at phone width; in the dashboard the icons in the slot rows (a wide one fitted on the chip's
  colour), a locked slot's icon greyed and faded, a locked one without an icon in the locked colour; the feed's
  icons, its lines starting alike where a game has none (fixed after the first look). What is left is in TODO.md
- [x] The first real pack showed no map, fixed in 0.24.6 (the user on 2026-12-02, after uploading a pack for a
  live session's game and tying it to the game: "no map is showing"). Found on live: the pack's data files end in
  `.jsonc`, and the reader took only `.json`: no maps, no places. Tried against that pack itself (copied from the
  server to a scratch folder for the test, nothing of it in the repository) it then placed only 38 of its 841
  checks: most of its places give their `x` and `y` as strings of digits, which the reader skipped, and one names
  its map in other case. With all three fixed: six maps with their pictures, 841 of 841 checks placed (by ID,
  with made-up names). A pack prepared by an older reader is prepared again by itself (at the gateway's start
  and when the packs are listed), its game, variant and use kept; the notes say which file a pack's Lua names
  that isn't there. A test that runs the reader on a pack named by `REAL_PACK` stays in the repository, skipped
  without it
- [x] The pack fix is released as 0.24.6, not 0.24.5.1, and its changelog section names the game icons too (the
  user on 2026-12-03: "include a changelog entry at least. and maybe retag it then as 0.24.6"): the game icons
  were merged into the phase branch from the panel while the fix's pull request was open, without a version or
  a changelog section, so they ship with it. The conflict that merge left in this file was solved by keeping
  both sides' entries (the user: "there is a merge conflict ... please solve it")
- [x] Ship of Harkinian's pack placed its checks by name only (the user on 2026-12-03: it "didn't work"): its ID table is
  `Locations.MAPPING = {…}`, which the reader looked for only as `LOCATION_MAPPING`. Both are read now (the reader's
  version 2, so packs uploaded before are prepared again by themselves); its 1668 entries all name one section. The
  PopTracker spike of that day (in TODO.md, its scripts in `scripts/poptracker-spike/`) found it; `RealPackTest` also
  writes the copy PopTracker runs on where `REAL_PACK_RUN` names a folder
- [x] Game icons' HTTP 500 on the live server (board task of 2026-12-03): the tracker's and the gateway's native
  images lacked every game icon type in `reachability-metadata.json`, so the panel's list, an upload, a removal and
  the dashboard's `/api/gameicons` failed there (the JVM tests find serializers by reflection anyway). Added; a test
  in the server and the gateway (`NativeImageMetadataTest`) now fails for every `shared` type a route answers or
  receives that isn't listed (it named exactly the six icon types before the fix). The icons' routes answer a
  clear refusal in place of a bare 500, with a log line and its cause: a gateway without the routes (404) as older
  than the tracker with both versions (`GATEWAY_TOO_OLD`), one that can't be reached, one whose icons fail with
  its reason, anything else (`GAME_ICONS_FAILED`) with its cause. The gateway makes a missing `data/gameicons/` at
  its start (its own, `rwxr-x---`) and logs its owner, rights and icons, or what is wrong with it; an index that
  doesn't read is logged. Tested: the tracker's routes with the real client to a stand-in gateway (no routes,
  unreachable, failing), no folder, an empty one, an index that doesn't read, a failure past the gateway; the
  gateway's folder made, empty, with stray files, after a restart, one that can't be made. OPERATIONS.md says what
  to deploy and check
- [x] 0.24.6 released and live on 2026-12-03 (the user: "merged, also update live then", and while it was built:
  "when live you can check in browser if you want. And when done shut down my pc (even when you find
  something)"): the signed tag on the merge, the images and the bridge's builds published, the audit clean, the
  pre-release on the forge and on GitHub; switched at 23:38 UTC on 2026-12-02 with nobody connected (the game
  server asleep since 23:15), the database dumped before, the schema unchanged (30), the three services healthy.
  Before the switch the published images ran in the local demo: the dashboard as before, the game icons' upload
  broken (in TODO.md); switched all the same, as the user had said, since nothing else depends on it
- [x] The first real pack on live with 0.24.6, looked at on 2026-12-03: prepared again by itself at the gateway's
  start ("reader 0 to 1: 6 maps, 841 of 915 locations placed", against the game's real list of locations); its
  slot's pack map has six maps, all with their pictures, every one of the slot's checks with a place (none "not
  on this map"); in the slot's panel the first floor's picture with its squares in the rooms, checked and open
  ones, the maps' buttons, the switch and the legend. The logic was stopped, so no square was green
- [x] The finishable pill seen on live on 2026-12-03 (open since 0.24.4): the hollow flag, greyed (the logic was
  stopped), before the state of two slots. Its tip, the green one while the logic runs and a person's count are
  still not seen
- [x] The panel's two updates since 0.24.6 verified on built images and put together as 0.24.7 (the user on
  2026-12-03: "you should see 2 big updates. verify them. build fixes if needed otherwise prepare 0.24.7 so we can
  update", and: "also update done and todo and finally do not use a second pr for them please": these two files
  go into the version's own pull request from now on). The two: the game icons' fix (pull request #45) and
  PopTracker in the gateway's image with the reader's `Locations.MAPPING` (#46, its step 1). Tried on
  2026-12-03: the tests of shared, gateway, tracker and database and the web app's compile on the merged
  tree; the images built from it and run as the local demo.
    - The game icons on the native images, through the API as the demo's Administrator: the list with the games
      still without an icon, an upload, the icons for everyone, the picture with its ETag and a 304 on a repeat,
      a replacement, an SVG and an 8-pixel picture refused with their reasons, a removal. The defect of 0.24.6 is
      gone. The gateway's start line names the folder, its owner and rights.
    - PopTracker in the gateway's container: the pinned release and its source are there, `--version` answers;
      run without a screen as Archipelago's user on a tiny made-up pack with our Lua file in front it loads the
      pack's items, maps and locations (SDL 2.26.5 from Debian 12) and prints the sections' states: an open
      one reachable, one behind a missing item not, one whose visibility rule doesn't hold as not visible. Its
      request for the community's pack list fails at once for want of its certificate bundle: it doesn't fall
      back to the system's certificates.
    - One fix of mine: the source archive in the image was readable by root alone (a fetched file's default);
      the stage's build step now makes it readable by everyone. Tried by building that stage: a first try with
      the fetch's own `--chmod` took the execute right from PopTracker's folders too (Archipelago's user could
      not have entered them), so it is a `chmod` on the file alone
    - Not tried: the game icons' section in a browser (the browser extension wasn't connected that day), so
      the upload through the file picker, the shrinking of a large picture, the chip and the feed line remain
      unseen; PopTracker on a real pack with a real slot in the image (nothing starts it in 0.24.7)
- [x] 0.24.7 released and live on 2026-12-03 (the user: "merged, also update live then"): the signed tag on the
  merge, the images and the bridge's builds published, the audit clean, the pre-release on the forge and on
  GitHub; switched at 13:29 UTC with nobody connected (the game server asleep since 11:17), the database dumped
  before, the schema unchanged (30), the three services healthy, no errors in their logs. Seen on the server:
  the gateway's line about `data/gameicons/` (its owner and rights, no icon yet); the three packs there prepared
  again by themselves (reader 1 to 2: 1744 of 1753, 841 of 915 and 35 of 487 of their games' checks placed; the
  last one in TODO.md); PopTracker 0.36.0 answering in the gateway's container, its source archive readable.
  Not looked at in a browser (in TODO.md)
- [x] The pack's own logic on the map, Follow and the maps' dropdown, in 0.24.8 (the user on 2026-12-03: "if map
  region buttons to not fit in one line on the screen switch to drop down", "auto switch open map regions like
  poptracker does, when map is open", and, on hearing that 0.24.7 used PopTracker for nothing yet: "then we should
  do that now too starting with map throup poptracker"). Decided by the user that day, asked: the auto switch goes
  through PopTracker itself; a "Follow" toggle, on by default, remembered in the browser. From the panel's task
  (the user's earlier answers): the pack's logic first with a switch to ours; sequence break, visible only and the
  settings' visibility wanted. Mine: PopTracker connects to an entry of the gateway on the loopback address with
  a key for one run, never to the game server; the gateway puts the room's password into its `Connect` and passes
  on only what a tracker needs (no password on a command line, a pack's Lua can't act on the game); it runs only
  while the game server does and doesn't count as a player; green reachable, yellow sequence break, blue visible
  only, red not reachable, checked stays ours, hidden places left out; *Available now* means reachable; four
  PopTrackers at once by default (one took 505 MB on a real pack; the panel's eight would have been four fifths
  of the gateway's memory limit), settable in the compose file. Built by four subagents (the reader; the gateway
  and tracker; the map view; a fix)
- [x] The pack that placed 35 of its game's 487 checks, fixed in 0.24.8 (the user on 2026-12-03: "pikmin 2 pack
  could not match for the apworld, but yeah let's check"): its ID table's keys are a named constant plus a number
  and its values nested one level deeper, which the reader didn't take; a top-level location and one of the same
  name inside an area made its paths ambiguous where PopTracker takes the exact one first; its locations without
  a name are places PopTracker shows. Tried against the pack itself: 211 of the 211 IDs of its table placed (by
  made-up names: the game's real list is on the server)
- [x] 0.24.8 tried on 2026-12-03:
    - the tests of shared, gateway, tracker and database and the web app's compile on the whole tree;
    - the three real packs from the server (copies in a scratch folder, nothing of them in the repository) in
      the real PopTracker in a throwaway container against a stand-in game server: each loads without a Lua
      error of ours, reports its sections about two and a half seconds after its start, the two that switch
      tabs report them (one three nested tabs in a row); 84 to 505 MB and 2 to 5 % of a core each when idle;
    - the images built from the tree, as the local demo with a made-up pack of rules, a hidden place, 14 maps and
      a Lua that switches tabs: **found there: every check came out as not reachable.** Our Lua file had put a
      stand-in in place of PopTracker's `Tracker` to note the tab switches, and PopTracker's own reading of the
      rules needs its own object there (the earlier runs on the real packs had shown all zeros too, taken for
      "no items"). Fixed by wrapping only the one method inside PopTracker's own object; the three real packs
      then gave the same levels with and without our file (for one of them 271 reachable, 275 sequence break,
      1210 not reachable), and the demo the right mix (88 reachable, 21 sequence break, 16 visible only, 73 not
      reachable, 6 hidden) with the map following the pack's tab every time;
    - in a browser on that build: the pack's logic on the squares in its five colours, split squares, the
      legend's counts, the line that says the pack's logic runs, the switch to our logic and back, the hover
      note with "sequence break" after a check, Follow (the map switched by itself, stayed on a map picked by
      hand, followed again when the pack moved on), the row of 14 buttons in a wide panel and the dropdown with
      its search and counts in a narrow one
- [x] 0.24.7's game icons section looked at on live in a browser on 2026-12-03 (the extension was connected
  again): it lists the 25 games of the sessions without an icon, each with its upload button, and the field for
  another game's name. Nothing was uploaded (it would change what the players see)
- [x] 0.24.8 released on 2026-12-03 (the user: "merged, also update live then"): the signed tag on the merge,
  the images and the bridge's builds published, the audit clean, the pre-release on the forge and on GitHub. The
  published images ran in the local demo before anything else: the pack's own logic through the real PopTracker
  with the right mix of levels, the hidden places and the map following the pack's tabs, as on the build from
  the branch. Not switched on live then: two slots were being played at 16:41 UTC, and the user, asked again, chose
  to wait
- [x] 0.24.8 live on 2026-12-03 (the user later that day: "update live"): switched at 22:15 UTC with nobody
  connected (the game server asleep since 22:07), the database dumped before, the schema unchanged (30), the three
  services healthy, no errors in their logs; the gateway's PopTracker settings as the compose file gives them
  (four at once). The packs were prepared again by themselves (reader 2 to 4); the one that had placed 35 of its
  game's 487 checks places 211 now, as many as its ID table names: the other 276 of the game's checks aren't in
  that pack. In a browser on live: six slots have a game map; the logic's route says that the game server
  doesn't run, and the map shows our logic without the switch and without Follow, as it should; a slot whose
  pack has 83 maps shows them as a dropdown, the first with something available chosen
- [x] The pack's own logic against real slots on live, seen on 2026-12-03 at 23:34 UTC (0.24.8; two game maps
  were opened there, nobody was playing): each PopTracker started and was connected to its game server within two
  seconds of the map's first question, on its own copy of the pack; 138 and 192 MB and about 5 % of one core each
  at 4 frames a second, the gateway at 1.15 of its 5 GiB with both. Still open: the same while a slot is played
  (in TODO.md)
- [x] 0.24.9, the available checks from the pack's logic (the user on 2026-12-04: "now the available checks
  through poptracker"; on 2026-12-03 already: "we should do that now too starting with map"). Asked with the
  numbers measured on live, the user decided: PopTracker runs for **every slot with a pack** while the game
  server is awake (not only played slots or open panels), and a count that comes from the pack gets **a small
  mark at the number**. Built by two Opus subagents one after the other (gateway and tracker; then the web
  app), the mark drawn by me:
  - the tracker asks the gateway in the background, about every three seconds and one slot after another, for
    each slot whose game has a pack in use and that has checks left, so its PopTracker runs without a map being
    open; a question of its own kind, which never takes a place from another PopTracker and starts none while
    two are still starting. A map opened at the limit takes the place of one nobody looks at. Eight at once by
    default (four before)
  - the count: of the slot's open checks, those the pack shows count where the pack reaches them (sequence
    break and inspect don't), the others where our logic does; one rule for the dashboard's number and the
    panel's list. The pack's last count stays, marked as such, while the game server sleeps or the gateway
    doesn't answer; a slot beyond the limit, one whose PopTracker failed or whose pack shows none of its open
    checks is on our logic
  - the web app: a folded map before the signpost at the number (green while PopTracker reports, grey for the
    last known count), also at a person's total and in the warning's pill, each with its hover note in both
    languages; the panel's *Available now* lists the pack's count with the mark beside its heading
  - tests: shared 107, gateway 242 (one skipped: the real-pack test), tracker 262, none failed; the web app and
    the tracker's integration tests compile (the integration tests weren't run)
  - tried on the images built from the tree, as the local demo with the made-up pack of 0.24.8 put in use for a
    slot's game and nobody asking for its map: four seconds later the dashboard's count for that slot was the
    pack's (65, where our logic had 55); a PopTracker had started for that game's slot in the other session
    too. Counted by
    hand from the map's route and the details: the same 65 names (139 open checks, 132 judged by the pack, of
    its levels 88 reachable, 21 sequence break, 16 inspect, 73 not reachable, 6 hidden; 2 of the 65 from our
    logic). In a browser: the mark at the slot's number and at its person's total, both hover notes, the
    panel's list with the mark, no errors in the console; with the gateway paused for a moment the count turned
    grey as the last known one (the details said so too), and live again afterwards

- [x] 0.24.9 released and live on 2026-12-04 (the user: "merged, also update live then"): the signed tag on the
  merge, the images and the bridge's builds published, the audit clean, the pre-release on the forge and on
  GitHub. The published images ran in the local demo first, with the same check as on the build from the branch:
  six seconds after the made-up pack was put in use the slot's count was the pack's (65, ours 37), the same 65
  names as counted by hand. Live switched at 01:35 UTC with nobody connected (the game server asleep since 23:44),
  the database dumped before, the schema unchanged (30), the three services healthy, the health check 200, no
  errors in their logs, the gateway with eight PopTrackers at once. In a browser on live: the dashboard loads
  without errors; no slot has a pack's count yet (the game server sleeps, and the kept dashboard is from before
  this version), as expected
- [x] 0.24.9's first wake on live, seen on 2026-12-04 at 01:39 UTC (a player connected four minutes after the
  switch): the six PopTrackers started within ten seconds, one or two at a time, each connected two seconds after
  its start, before our own logic was running (half a minute later). Three minutes in: 566, 531, 191, 191, 138 and
  124 MB (1.7 GB together; the two large ones are new, the pack with 378 maps among them), 37 % of one core
  together; the gateway at 2.5 of its 5 GiB, the machine with 4.4 GB still free. No warnings beyond the tracker's
  two while the game server started
- [x] 0.24.9.1, a locked slot has no available checks (the user on 2026-12-04, minutes after 0.24.9 went live:
  "locked slot should still show 0 available"). A slot still locked with a tracker pack had shown its pack's
  count: PopTracker knows nothing of the lock. Fixed by an Opus subagent with one rule in the tracker: a locked
  slot isn't asked about in the background (so no PopTracker runs for it), a count kept for it is dropped and
  never shown (also one in a kept dashboard of 0.24.9), and from the round after its key is found it is counted
  like any other. Added by me: its game map's logic route says that the slot is locked without asking the
  gateway, so the map shows our logic with that line. Tests: shared 108, gateway 242 (one skipped), tracker 265,
  none failed; the web app compiles. Tried on the images built from the tree, as the local demo with the made-up
  pack in use for a game with a slot locked in one session and unlocked in the other: the locked one showed 0
  with no pack's count in the dashboard and its details, its map's route said locked, and no PopTracker started
  for it in three looks eight seconds apart; the unlocked one had the pack's count (12) and its PopTracker. A
  slot whose key was found during an earlier look got its PopTracker within seconds of that
- [x] The release that holds the panel's map (below) and the locked slot's fix is 0.24.10, not 0.24.9.1: the
  panel's pull request #51 (the pack's map fits its frame) was merged without a version or a changelog entry
  while the fix lay uncommitted, so, as the user decided for 0.24.6 on 2026-12-03, the release gets a step of its
  own and a changelog entry that names both. The fix was put on top of the merged branch (one conflict, at the
  end of this file, both sides kept); on the combined tree: shared 111 tests, gateway 242 (one skipped), tracker
  265, none failed, the web app and the tracker's integration tests compile. The panel's map wasn't seen in a
  browser by the panel or by me yet (in TODO.md)

### The pack's map fits its frame (board task "PopTracker map always fits its frame")
- Design by Fable; decided by the owner on 2026-12-04: the generated map keeps its own scrolling (only the frame's
  look), a small map is enlarged to fill its frame, the plain wheel always zooms
- The game's map from its pack shows whole in its frame by default (shape kept, in the middle, a small one enlarged),
  again after a resize and when another map is shown; in the panel the frame is as tall as the map at its width
  (240 to 600 dp), over the window (*WINDOW*) and in the browser's full screen (*FULL_SCREEN*) it takes the room left
- No scrollbars any more: the wheel and a pinch zoom at the pointer, a drag moves the map, a double click shows it
  whole; zooming or moving turns auto-fit off for that map's view. A bar in the frame's corner: smaller, larger, the
  whole map, and the auto-fit toggle (filled while it holds), remembered in the browser (`ap-map-autofit`)
- The maps' buttons are tabs on the frame (the shown one in the frame's colour with an accent line); the dropdown in
  their place is shaped as a tab too
- Tests: shared `PackMapTest` (fit, keeping on the frame, zoom at a point, the wheel, the panel's frame height); the
  web app builds; not seen in a browser (in TODO.md)

- [x] 0.24.10 released on 2026-12-04 (the user: "merged, and update live then"): the signed tag on the merge, the
  images and the bridge's builds published, the audit clean, the pre-release on the forge and on GitHub. The
  published images ran in the local demo: a slot locked there showed 0 with no pack's count and its map's route
  said locked, no PopTracker for it; once its key was found it showed our count while its PopTracker started and
  the pack's count seconds later; an unlocked slot of the same game had the pack's count all along. In a browser
  on that demo, the panel's fitted map for the first time: whole in its frame and in the middle, the maps as tabs
  joined to the frame, the wheel zooming at the pointer and auto-fit turning off with it, a drag moving the map,
  a double click on the map and the auto-fit button showing it whole again, the corner bar's zoom filling the
  frame's width, Follow still switching the map; no errors in the console. Not switched on live then: a player
  was connected (the game server awake since 13:17 UTC), and the user, asked again, chose to wait
- [x] 0.24.10 live on 2026-12-05 (the user: "update live" on 2026-12-04 with three slots connected, asked again;
  then "update now" the next day): switched at 13:49 UTC with no slot connected (the last player had left a minute
  before; checked per slot from the game server's join and leave lines since its last start), the database dumped
  before, the schema unchanged (30), the three services healthy, the health check 200, no errors in their logs. In
  a browser on live, with the game server asleep: the four slots still locked show 0 without a pack's count in
  the dashboard and their details, and the two of them whose game has a pack answer "locked" on their map's
  logic route (the case that had only been in a test: a dashboard kept by 0.24.9 with pack counts for locked
  slots); five other slots show their pack's last known count; no errors in the console
- [x] 0.24.11, the pack's item grid (step 3 of the pack's own logic; the user on 2026-12-05: "now the pack's item
  grid"; decided that day: both of a pack's item layouts with a switch, and with the map). Built:
  - Found first, by trying PopTracker 0.36.0 on four real packs and reading its documentation and source: an item's
    `Icon` is readable from Lua and names the image PopTracker shows for it right now with its image mods
    (`FILE:mod,mod`, the file as the pack writes it, a leading slash kept), as are its count and its badge text; so
    the web app draws what PopTracker says and works out no item's look itself. A code resolves to the first loaded
    item that has it (stage codes too); each lookup gives a new object and one that finds nothing is costly and
    logs a line, an unknown property logs the item's name, and a callback that runs too long is aborted: each code
    is looked up once, a few a frame, and only named properties are read. No hooks on the items
  - The gateway's reader (version 5) reads the variant's items files and its layouts into two trees (compact: the
    broadcast layout; all: the main layout's item content, its tabs kept, a tab with a map left out; among several
    definitions of a root the one with the most item cells) and has Archipelago's Python (`pack_sprites.py`, Pillow
    from Archipelago's locked requirements) put the item images on sheets, each as small as it is ever shown
  - Our Lua reports the items (`RG-ITEMS`), the gateway passes them on in its report, the tracker gives them with
    `…/pack/logic?items=true` and keeps the last ones a slot's PopTracker reported: in the session's kept state
    (through a restart, through the game server's sleep) and in a finished session's archive (apart from what
    `/archive` sends); dropped when another pack is in use for the game or the slot is still locked
  - The web app's grid under the map in the Map tab and beside the large map (below it where the layout would be
    drawn smaller than three quarters of its size in the column, or the window is higher than wide), on a dark
    surface in both themes, with the Compact / All switch, the pack's tabs, a hover note, a line where the states
    are the last known ones or why none are known, and a button in the large map's bar that hides it
  - Tried: the unit tests (shared 135, gateway 265 with 1 skipped, tracker 274), the integration tests (79), the
    Python tests of the sheets in a container with Pillow 13 (7). The reader on all twelve real packs from live:
    every cell code an item in ten of them (one code without an item in each of the other two), every wanted
    image found but one, 14 to 121 items in the compact layouts and 23 to 467 in the main ones, no compact layout
    in two packs; the sheets of all twelve made in under two seconds each (one sheet of 250 KB to 2.2 MB, two for
    the pack with 19 MB of item images). In the local demo from the working tree: a made-up pack with every item
    type whose Lua turns items on as the slot receives them (states there two seconds after the upload and
    changing with the received items: toggles, a count green at its most, a staged item, a badge over its base
    item, an overlay, a dimmed picture, a text written by Lua, an item made by Lua, a code without an item as an
    empty cell), and three real packs set for demo games (114, 140 and 467 items reported, no icon without a
    picture; their grids greyed, as those slots play another game). In a browser on that demo: both layouts, the
    tabs, overlapping cells, a single item at its own size, the hover note, the large map with the grid beside
    it, a real pack's wide main layout too small in a 440 dp column (the column's cap dropped and the grid put
    below where it would get too small, seen after the tracker was built again), the last known line with the
    gateway paused, the dex of a pack with 238 small grids in three tabs at phone width, no errors in the console
    or the services' logs. PopTracker's memory with the final Lua, sampled each minute for eight minutes on the
    pack with the most Lua-made items: 213 MB from the first sample to the last (56 and 48 MB for two others);
    a finished demo session: each slot's items from its archive on the logic route, none in `/archive`
  - Made by the main session besides the builders' work, each a small edit: two pass-through methods in
    `TrackerService.kt`, the `packItems` field of `ArchivedSession`, the baker's wiring in the gateway's
    `Application.kt`, and the two constraint reads in `SlotMap`
- [x] 0.24.11 released on 2026-12-05 (the user: "merged"): the signed tag on the merge, the images and the
  bridge's builds published, the audit clean, the pre-release on the forge and on GitHub. The published images ran
  in the local demo: the made-up item pack uploaded there had its sheet made by the image's own Python (the one
  thing only the image could show), its layouts on the pack route and its items' states two seconds after the
  upload, changing as the pack's Lua turns them; a real pack set for a demo game was prepared in eight seconds
  (121 and 140 items, one sheet of 150 KB, all 140 states reported, no icon without a picture). In a browser on
  that demo: the real pack's grid under its map in the Map tab, both layouts with the switch, counts on the
  items, no errors in the console or the services' logs. Not switched on live: the user didn't ask for it
- [x] 0.24.11 live on 2026-12-05 (the user: "update live"): switched at 23:40 UTC with no slot connected (every
  slot had left, the game server asleep since 23:31 UTC; checked per slot from its join and leave lines), the
  database dumped before, the schema unchanged (30), the services healthy, the health check 200, no errors in
  their logs. The gateway prepared all twelve packs again by itself (reader 4 to 5) in two minutes, about ten
  seconds each, the same maps and placed locations as before, and each has its sheet of item images (one sheet
  each, 150 KB to 2.8 MB). Not looked at in a browser: with the game server asleep no slot has items to show yet

### Windowed lists (board task "All paged lists become windowed lazy lists with a full-length scroll bar")
- Decided by the owner on 2026-12-05: range routes for the feed's events and a slot's checks and items; the other
  lists, which the web app has whole, windowed in the browser; the state keeps sending the newest 200 events, the
  older ones come by scrolling
- New routes (members' and share links'): `…/events?from&count&slots&kind&q`, `…/player/<slot>/checks?list=`,
  `…/player/<slot>/items?list=`, each filtered as a whole on the server and answered with its total (`RangeRoutes.kt`,
  the filters in shared `Ranges.kt`, the types in the native-image metadata)
- shared `WindowedList`: batches in the direction of scrolling, rows far away dropped (heights kept) and loaded again,
  the total from the first answer, the visible area filled, live rows on top keeping the place, a refresh on change,
  a new filter starting afresh; tested in `WindowedListTest`, the routes in `RangeRoutesTest`, the filters in `RangesTest`
- Web app: `WindowedColumn` (a lazy list as long as the whole list, rows not loaded shown as *Loading…*, its own scroll
  bar, Page up/down, Home and End) instead of `Paged`, `RangePager` and the page arrows: the feed, a person's and a
  slot's dialog, the pack map's lists, the playthrough, the spoiler's placements, paths and full log, the logs; built,
  not seen in a browser (in TODO.md)

### 0.24.12 (built on 2026-12-06, by the main session with three builders; uncommitted when this was written)
- [x] The windowed lists (above) go into this version (the user: "pull and include in next build"): pulled, the
  web app built with them for the first time (the panel can't), a changelog entry written for them
- [x] "add a switch in slot panels to use our or poptracker available checks if both are available", and by the
  user's note to the mockups "This should only be changeable for slot owners, session managers and admins", by
  the panel's number pills: the slot's own setting on the tracker (`AvailableBy`, `PUT …/player/{slot}/available-by`),
  kept with the session's kept state, the pack's until someone chooses; the panel's and the dashboard's count, the
  Checks tab's lists (the range route too) and the pack's mark follow it; the pack's list is sent whatever the
  choice, and its PopTracker runs on. Seen in the demo as the Administrator: the switch, ours and back, the pill,
  the lists and the dashboard's row changing with it
- [x] "rework the map panel with fable. I think we should use like 3 sub view instead of switching settings
  around": Generated, Mixed and Pack logic as the tabs of the map's frame (the user's choice of three mockups), the
  pack's maps (chips or a dropdown), Follow and the filter in a strip on top, the legend with its counts at the
  foot, one line under the frame; the Pack logic view never shows our logic: while its PopTracker doesn't run, the
  pack's last known checks, muted, with a line (the user's choice), and a single missed answer keeps the last
  running one for ten seconds (this also ends the map dropping to our logic after one failed poll, an open point of
  0.24.9). One key in the browser (`ap-map-view`), the two old ones read once. Seen in the demo: all three views in
  the panel and over the window, a made-up pack's two maps as chips and a real pack's 56 as a dropdown, the muted
  last known view with the gateway paused and live again after, a phone's width (the tabs on one line, the filter
  on a second)
- [x] "Also use fable for again a rework of the generated map view. Provide some options, because currently Lines
  are confusing; Panels still to much spaced away; We could put regions in 'parent panels'": three options
  sketched by the main session on made-up maps beside today's (a calm tree, a tree of parent panels, nested
  panels without lines; a page with pictures), the user chose the tree of parent panels and the connections
  besides the tree "On hover, plus a button for all". Built: a region's panel takes in its name groups, the regions
  behind it that lead nowhere further and a lock before only such; smaller gaps; the tree's lines in one quiet
  colour, the branches' colours and marks gone; the other connections as data (`MapLayout.connections`), drawn as
  curves for the hovered panel, all at once on a button in the strip (`ap-map-links`), a small mark with their
  number on each panel. Measured on the test's samples: the map with many connections 869 by 1240 dp (before 1100
  by 1125: a fifth narrower, a tenth taller, 13 % less area), the one with name groups 1171 by 546 (before 1187 by
  945), the one with branches 1211 by 431 (before 1529 by 325: 5 % more area). The preview pictures in
  `.docs/map-preview/` are made again
- [x] "when I click on a panel it should keep the lines from the hover shown until i click (without dragging) into
  empty space or click on another panel. holding ctrl while click adds the clicked panel with it's lines to the
  current shown ones": pins by a click (`MapPins.kt`: by region name, so they survive a new layout), Ctrl or
  Command adds or takes out, a click into empty space anywhere in the map's view clears, a press that moved more
  than 4 dp is a drag. Seen in the demo on a slot with a real region graph: hover, pin, another panel, Ctrl, clear
  inside and outside the laid-out map, the button for all, the same pins in the panel and over the window. Found
  and fixed there: a click outside the laid-out map didn't clear; a click into empty space scrolled the panel by
  what the frame was cut off (the map's view now takes its mouse presses)
- [x] The user on 2026-12-06: "the items from pack should only be visible in mixed and pack not in generated":
  one rule in shared (`itemGridWith`), used where the grid is placed and where its states are asked for; with a
  pack that has no map the grid stays with the generated map (the main session's reading). A small edit by the
  main session itself (two lines in `PackMap.kt` and `PlayerDialog.kt`, the rule and its test); the shared tests
  (173) and the web app's build pass, not seen in a browser (in TODO.md)
- Tried: unit tests (shared 172, gateway 265 with 1 skipped, tracker 284), the integration tests (database and
  tracker, no failure), the web app's build; the demo from the working tree (native images), no errors in the
  tracker's and the gateway's logs. Made by the main session besides the builders' work: one constant renamed in
  `MapViewFrame.kt` (it had another file's name in the same package, the web build failed on it)
- [x] 0.24.12 released on 2026-12-06 (the user: "merged, also update live then"; pull request #56): the signed tag
  on the merge, the images and the bridge's builds published, the audit clean, the pre-release on the forge and on
  GitHub. The published images ran in the local demo: the new routes answered on the native image (the slot's
  choice set to ours and back with the counts and the range list following, 400 for a wrong body, 409 for a slot
  without both; the events' and the checks' ranges), and in a browser the pack's item grid showed with the Pack
  logic view and not with the Generated one (the change of 2026-12-06 that had not been seen before), the switch
  by the pills and the three views as before; no errors in the console or the services' logs
- [x] 0.24.12 live on 2026-12-06 at 10:25 UTC (the user: "merged, also update live then"; one slot was connected,
  asked again, the user chose "Switch now"): the database dumped before, the schema unchanged (30), the services
  healthy, the health check 200, no errors in their logs; the connected player was back ten seconds after the
  gateway's start, the game server and the logic running a minute later, eight PopTrackers started. Seen in a
  browser on live, on that played slot of a game with a real pack: the switch by the pills (not touched), the
  generated map of a real slot in parent panels with lock frames and no item grid under it, the browser's old
  setting (`ap-map-source`) read as the Generated view, the Pack logic view live with the pack's own states (74
  maps in a dropdown), and under it **the item grid of a played slot for the first time**: 115 items, 66 found, in
  their own pictures with counts, the pack's groups, a hover note; no errors in the console. The browser's view
  was set back to Generated afterwards

### 0.24.13 (built on 2026-12-06, by the main session with three builders; uncommitted when this was written)
- [x] "Can you add a functionality in Session-Management panel to check where the current block for a check is?
  Like Check X in Slot A is blocked by Item Y in Slot B which is blocked by Item Z in Slot C ..." and "supportes
  should also be able to check that"; by mockups: a section in the panel, a lookup treated like the spoiler log.
  Built: the session's logic answers a new question (`logic_run.py`, `"blocked"`): the items still to come that
  open a check (one alone; else those it can't do without, and whether they are enough; else "several ways" or
  "never"), where their copies lie, and the same for those checks, eight deep, with loops, a time limit of 20
  seconds and limits on its size; the gateway passes it on (`POST …/logic/blocked`), the tracker asks with every
  slot's state and names the answer (`GET …/manage/blocked`, for Administrators, Session-Managers and support;
  the checks' names along the chain only when asked; logged, not in the feed), and the panel's section **Blocked
  check** (after the cheats, also in Support's view) shows it as a short chain by default (the first of the items
  of which one is enough, the first place of an item, the rest counted) or every way on a tick, with a line on how
  many items away the check is and with whom the next step is. Seen in the demo from the tree as the Administrator:
  the pickers, the question before the first lookup, chains through two and three slots (0.0 to 0.8 seconds an
  answer), the names with the tick, the 404s, the lookups in the tracker's log. Found and fixed there: answers of
  hundreds of lines (the short chain became the default), branch marks, arrows and check marks that the app's
  font doesn't have (drawn now), a chain that stayed after another pick
- [x] "a lot of space above", "a lot of space on the left", "I'd love if we can make the map more usable with using
  that space" (two pictures of a large slot's generated map): three ways sketched on that slot's real structure
  (162 regions; region names and counts taken from live into the scratch folder only), the user chose **boxes rise
  into free space**. Built: every box may stand as high as its column is free and then moves back as near its old
  place as a smaller height allows; a map no taller than 900 dp by the old rule stays exactly as it was (the main
  session's addition after seeing the first build on small maps: there the risen lines were harder to follow);
  trunks that overlap in a gap run beside each other; a box's line never continues at one height into another
  trunk's branch; the hovered and pinned boxes' own tree lines stand out. That slot's map: 4,326 by 3,873 before,
  4,332 by 2,151 now (`REAL_MAP` in `WorldMapTest` writes such a page from a file outside the repository); the
  samples within 900 dp unchanged, the dense one 875 by 916 (before 869 by 1,240). Seen in the demo: a slot's map
  with the new layout, hover and pin with the tree lines standing out. Not chosen: wrapping at the window's width,
  each lock's part on its own. The preview pictures are made again (one new: `walled-dark.png`)
- Tried: unit tests (shared 190, gateway 268 with 1 skipped, tracker 292; the logic helper's 47 Python tests by
  its builder), the integration tests (no failure), the web app's build, the demo from the tree with no errors in
  the services' logs. Made by the main session besides the builders' work: the contract's types
  (`BlockedCheck.kt`), `internal` on the web app's new call (the build failed on it), a missing import in the
  gateway's new test
- [x] 0.24.13 released on 2026-12-06 (the user: "merged, also update live then"; pull request #57): the signed tag
  on the merge, the images and the bridge's builds published, the audit clean, the pre-release on the forge and on
  GitHub. The published images ran in the local demo: the lookup answered on the native images, also for a
  session with a lock slot (a key of the lock slot in the chain, the case that had only been in a test), with the
  404s; 0.0 to 7.7 seconds an answer; no errors in the services' logs
- [x] 0.24.13 live on 2026-12-06 at 12:25 UTC (two slots were connected, asked again, the user chose "Switch
  now"): the database dumped before, the schema unchanged (30), the services healthy, the health check 200, no
  errors in their logs; both players were back within twenty seconds, the logic running a minute later. Three
  lookups on the live session through the signed-in browser (only their time and size looked at): 0.3, 2.8 and
  8.3 seconds, 5 to 69 checks in an answer, none cut off for time

### 0.24.14 (built on 2026-12-06, by the main session with five builders; uncommitted when this was written)

*The user on 2026-12-06, with a picture of a text client full of "tracking ... has joined" and "has stopped tracking"
lines: "somehow clients get notified, because of poptracker".*

- [x] Found on live (looked at only): one slot's PopTracker in a loop since the gateway's start at 12:25 UTC
  (started, connected, 44 seconds later "Ping timeout", started again two seconds later; about 110 times in 90
  minutes, the other seven running for hours). It stops reading its socket a few seconds after it connected (the
  gateway's ping lay unread in its receive queue) while its one thread uses about 70 % of a core with thousands of
  blocking calls a second. The note of the same morning that it loses its connection "in the first minutes" after a
  start was wrong: it never stopped
- [x] MultiServer tells the clients nothing of Randogeddon's own connections: they connect on the path
  `/randogeddon-own` (the tracker's per slot, the gateway's listener and room capture, each PopTracker's upstream),
  and `serve.py` leaves out the Join, Part and TagsChanged texts of a client that came in on it (its log has them
  as "not sent"); players come through the relay without a path and are announced as before
- [x] A PopTracker whose connection ends by itself counts as failed; failures in a row wait 1, 2, 4, 8, 16, then 30
  minutes; a run that worked for 10 minutes, another pack or variant, or an hour without a failure starts anew; a
  game server that stopped or sleeps is no failure
- [x] A failed PopTracker's last 40 lines of output and how much it wrote go to the gateway's log, its run's key
  masked
- [x] A PopTracker has 2 minutes to answer the gateway's ping; one that reported and then wrote no state for 2
  minutes counts as failed
- [x] Tests: shared 190, gateway 281 (1 skipped), tracker 293, the web app compiles; the wrappers' Python tests ran
  in the image's build, one of them against the real MultiServer. In the demo from the tree: 14 connections of our
  own "not sent" at the start, a PopTracker's join "not sent" too, the simulated players and their own tracker
  connections announced; a PopTracker killed by hand twice: failure 1 with its lines and 60 seconds, failure 2 with
  120 seconds, nothing started in between
*The user on 2026-12-06: "Then for the 'blocked check' selection for location or item + show the path like the map view
we created. (use fable for designs)", and after both were built: "can wen include everything in 0.24.14?"*

- [x] Decided by mockups: the path as a picture with **slots as panels** (each step a column, a slot's checks in its
  panel, the items on the lines between, what can be reached now green), and **a switch Check | Item** after the
  slot. Decided by the main session: the text chain stays behind Picture | Text (the picture first); the item's name
  in a pill on the line, in the feed's colours; "one of" and "all of" where a check's lines part
- [x] The logic answers where an item of a slot still lies (`"blocked_item"`: its copies' checks not found yet, each
  followed as in a check's chain, and how many the seed has in all), the gateway passes it on
  (`POST /internal/sessions/{id}/logic/blocked-item`), the tracker lists a slot's item names and answers by names
  (`.../manage/blocked/items`, `.../manage/blocked/item`), for the same people, with its own log line
- [x] The section: Check | Item (`ap-blocked-what`), Picture | Text (`ap-blocked-view`), the picture laid out in
  `shared` (tested, with preview pages) and drawn on a canvas: hover shows a way, a click keeps it, Ctrl adds, drag,
  wheel and a fit button
- [x] The short form follows the nearest way, the one its closing sentence counts (seen in the demo: the first copy's
  check was a long chain while the sentence said "1 item away"); the sentence names the slots that way ends at
- [x] Built in a working copy of its own beside the fix (`.worktrees/02415`) and put into the main tree on the user's
  word (no file in both but the changelog and the operations notes). Tests on the tree with both: shared 209, gateway
  284 (1 skipped), tracker 301, the web app compiles; the demo from it: item lookups by the tracker's routes (0.01 to
  0.6 seconds, the 404s), our own connections "not sent". The section itself was seen in a browser on the demo of the
  working copy (the same code): the switch, the list, the picture, hover, click, Ctrl, drag, wheel, fit, the text
  view, every way, no console errors
- [ ] Not seen: a player's real text client beside it (the game server's log was read instead)
- [x] 0.24.14 released on 2026-12-06 (the user: "merged, also update live then"; pull request #58): the signed tag
  on the merge, the images and the bridge's builds published, the audit clean, the pre-release on the forge and on
  GitHub. The published images ran in the local demo (its game port on 38291 in the demo's copy: another program on
  this machine held 38281): 14 connections of our own "not sent", the simulated players and their own tracker
  connections announced, an item's lookup answered on the native images with its 404s, no errors in the services'
  logs. A lookup took 0.01 to 13 seconds there, in the demo's first minutes (0.01 to 0.6 from the tree before;
  the main session's guess: early on nearly every check is blocked, so the chains are long)
- [x] 0.24.14 live on 2026-12-06 at 17:15 UTC (three slots were connected, asked again, the user chose "Switch
  now"): the database dumped before, the schema unchanged (30), the services healthy, the health check 200, no
  errors in their logs; the three players were back within seconds, the logic running half a minute later. In the
  game server's log 39 connections of our own "not sent" in the first minutes; announced with a tracker's tags
  were only three connections that came in before any PopTracker of ours was started (the players' own trackers,
  as meant)
- [x] Why the one slot's PopTracker hangs, read on live after the switch: it ran 2 minutes, reported state three
  times and items once, then failed with "no report for 120 s" (failure 1, 60 seconds), and its output said why:
  80.5 million lines (2.8 GB) in those two minutes, the same question over and over: a pack update to a newer
  version is available, download it, "y/n:". PopTracker 0.36.0 looks every loaded pack up in its community pack
  list on the internet by the pack's ID, whatever the manifest says (taking `versions_url` out of the copy, as
  the gateway does, doesn't stop it, and `check_for_updates` is only about PopTracker itself); with no dialog
  program in the image the question goes to the console, where nobody answers and it is asked again at once. Its
  place among the eight went to another slot's PopTracker. The fix is 0.24.15 (in TODO.md)

### 0.24.15 (built on 2026-12-06, by the main session with one builder)

*Found on live after 0.24.14's switch (above); the user's report behind it, on 2026-12-06: "somehow clients get
notified, because of poptracker".*

- [x] Tried in the image with a made-up pack that carries a listed pack's ID and an old version: the question
  without end as on live (2.5 GB in 20 seconds); with `SSL_CERT_FILE` and `SSL_CERT_DIR` naming nothing the list
  can't be read and nothing is asked; a pack's own `versions_url` on a host PopTracker doesn't trust asks "Load
  update information from ...?" in the same loop, certificates or not. Read in PopTracker 0.36.0's source (the
  archive in the image, and upstream): the lookup has no switch, the removed certificate bundle falls back to the
  system's, the console questions are tinyfiledialogs' (`y/n:`, `[O]kay/[C]ancel:`, `[Y]es/[N]o/[C]ancel:`)
- [x] PopTracker's processes get no certificates (`popTrackerEnvironment`); the image's comment corrected
- [x] The copy's manifest loses its `versions_url` also with a byte order mark; the copies have a revision of their
  own (`~c2`) and are written anew once, without the packs being prepared again
- [x] A run that asks on its console is ended at that line by its reading thread and counted as failed with its
  last lines
- [x] Tests: gateway 289 (1 skipped). One expected text in a new test was wrong (a comma for a colon), corrected by
  the main session. In the demo from the tree: the made-up pack with the listed ID, a byte order mark and an
  untrusted update address uploaded and in use; two PopTrackers on it ran on at 2 % of a core with no failure
  (past the two minutes after which the same pack failed on live), their environment as meant, the copy
  `...~r5~c2` without `versions_url` and without the mark, `/nonexistent` not there in the image, no errors in the
  gateway's log
- [ ] Not seen: a run ended for a console question with the real PopTracker (a stand-in process in the test)
- [x] **Released on 2026-12-06** (PR #59, merge `c0f06275`, tag `v0.24.15` signed): images published and checked
  (tracker, gateway, minecraft, each as 0.24.15 and latest), pre-releases on the forge and on GitHub; the demo on
  the published images came up with both sessions and no errors (its game port on 38291, as before)
- [x] **Live since 2026-12-06 19:56 UTC**, on the user's word ("merged, also update live then (ignore that someone
  is connected this once)"; two slots were connected and came back within a minute and a half). Schema 30, a dump
  before the switch. Seen there: all services healthy, no errors in tracker, gateway and minecraft; ten copies
  written anew, all ten folders `...~r5~c2`, none with a `versions_url` or a byte order mark, the `~r5` folders
  gone; eight PopTrackers (2.2 GB together) up for three and a half minutes at 3 to 14 % of a core each, the one
  that hung before among them, with no failure, no stop and no console question (on 0.24.14 it failed after two
  minutes every time)

### 0.24.16 (built on 2026-12-06, by the main session with one builder)

*The user, 2026-12-06: "for the blocked check: It should work like the map with full screens and not fit in
frame". Read as: the picture gets the map's size steps instead of its frame in the card alone.*

- [x] The map's two size buttons at the picture (the right end of the line with Picture | Text, only for the
  picture): over the whole window, then full screen, and a step back. Over the window a dialog as the map's: a line
  with the slot and the check (or the item's own line), the info tip and the buttons, the picture in all the height
  left, the cut note and the summary under it. The card keeps its frame empty meanwhile. Back in the card on Esc,
  the button, another slot, check or item, a new lookup, the choice of Text
- [x] `BlockedPictureView` takes the frame it is given (`fill`); the view shown first follows the frame when it
  changes, a view moved by hand is kept. The kept ways are the same in both places, move and zoom each place's own
- [x] The size steps with the page's full screen are one helper now (`MapSizing`, `rememberMapSize` beside
  `MapSize`), used by the slot's map and the picture
- [x] By the main session after the first look in the browser: a picture smaller than the large frame lies in its
  middle (it lay in the top left corner of an almost empty window)
- [x] Tried: the web app compiles, shared tests 209. In the demo from the tree in a browser (the app 1500 by 900):
  the buttons in the card; a check's answer over the window (heading, picture, summary), a way kept there shown in
  the card too after Esc; the step to full screen and back (the buttons change; the page itself didn't go to full
  screen: the browser refuses it to an automated click); an item's answer with one pill, in the middle of the
  frame under the item's line; a new lookup after it in the card. The slot's map: over the window and back with Esc,
  as before
- [ ] Not seen: the page's real full screen and Esc out of it, a large real answer, a phone's width
- [x] **Released on 2026-12-06** (PR #60, merge `4ef991e4`, tag `v0.24.16` signed): images published and checked
  (tracker, gateway, minecraft, each as 0.24.16 and latest), pre-releases on the forge and on GitHub; the demo on
  the published images came up with both sessions and no errors. On live since 2026-12-07 10:34 UTC (together
  with 0.24.17, on the user's word "update live")

### 0.24.17 (built on 2026-12-06, by the main session with one builder)

*The user, 2026-12-06: "also in the new blocked checks view: I want to select checks there (multiple with CTRL)
and have a release button (cheat release location) with double check if I want to."*

- [x] Which checks a release takes (`BlockedPicture.toRelease`, tested): the kept boxes with a name that aren't
  checked, each once, in the picture's order; kept items count for nothing
- [x] The button "Release N checks" at the picture's line in the card and in the heading over the window; it asks
  once more there, naming each check with its slot (eight at most, the rest counted) and that it is a cheat logged
  with the viewer's name and shown in the live feed; then one location cheat per check, one after the other, on
  the viewer's path (a Session-Manager's or support's), stopped at the first failure; a line says how it went
- [x] The slot goes by its number: the picture knows a slot by the name shown, which may be an alias. The
  builder's first answer to that guessed the game server's name from the slot's open checks; the main session had
  it taken out (a cheat must not land on a guessed slot). `CheatRequest.number` instead: the tracker takes the
  name the game server knows from the number (`bySlotNumber`, tested); the cheats' section sends names as before
- [x] By the main session after the first try in the browser: asked again at once, the lookup still gave the answer
  from before (the tracker hears of a check a moment later). The release now looks for the last released check
  among its slot's open checks (every 0.4 s, 6 s at most) before it asks again; the picture and its size (card or
  window) stay through that answer
- [x] Tried: shared tests 212, server tests 303, the web app compiles. In the demo from the tree in a browser: a
  slot given an alias, its check kept, the button, the question, released: the cheat's log and the game server's
  command name the real slot, the check is gone from its open ones; three checks of three slots kept with Ctrl in
  a large picture over the window, released together: all three in the cheats' log, the outcome line, the picture
  renewed in place (two copies fewer to come), the window kept
- [ ] Not seen: support's view, a release that fails on the way, the page's real full screen, a real session
- [x] **Released on 2026-12-06** (PR #61, merge `d971c863`, tag `v0.24.17` signed): images published and checked
  (tracker, gateway, minecraft, each as 0.24.17 and latest), pre-releases on the forge and on GitHub; the demo on
  the published images came up with both sessions and no errors. On live since 2026-12-07 10:34 UTC (the user:
  "update live"; nobody was connected, the game server asleep; all containers healthy, no errors); before it live ran
  0.24.15

### 0.24.18 (built on 2026-12-07, by the main session with seven builders)

*The user, 2026-12-07: "currently blocked checks are cut off. Can we add a check to resolve them fully?" and, while
it was built: "Please also include a rework for releaseing items/locations (using fable) to make it easier. They
should be selectable for multiple items or locations and release them all at once (also only one cheat log entry
then)".*

**The Blocked check resolved fully.** The user's answers: the cut they saw is the box "the chain is deep enough
here"; a full lookup may take 5 minutes; a check that comes up on several ways: "Just connect all lines to that
check. instead of referencing it."

- [x] The script (`logic_run.py`, `Blocked`): with `full` the chain goes 64 deep with every item and place, for at
  most 300 s or 20000 checks; each check is worked out once and gets a number (`ref`), and where it comes again
  the answer has a stub with that number (`again`), in every lookup, full or not. The gateway waits 370 s for a
  full answer, the tracker 7 minutes
- [x] The tracker (`FullBlocked`): one full lookup a session as a job; the routes answer `202` with how long it
  has run until it is done, `409` (`BLOCKED_FULL_BUSY`) to another question meanwhile, a normal lookup included;
  the answer kept 2 minutes for the state it was first given for (found in review: the builder's first version
  dropped a done answer when anything was checked while it was worked out, which in a played session is always);
  the session's `available` questions wait and are asked once after
- [x] Lines and picture (`shared/web`): stubs resolved to their check; the picture one box a check with all its
  lines (`PictureBox.parents`), columns by the longest way, a kept box's way up along every parent; the text names
  a check where it comes again as followed above; a full answer up to 1000 boxes and 2000 lines
- [x] The web app: the tick "resolve fully", the asking line with the time, asking again every 2 s; the picture
  draws only what is in its frame and measures texts when they are first drawn; the text chain a windowed list
- [x] Decided by the main session: one box a check in every answer, not only a full one; one full lookup a session
  at a time; the lookup after a release asks the way the answer at hand was asked; no way to stop a full lookup
  once asked

**A cheat for several items or locations.** Designed by the main session, mockups shown first. The user's choices:
a list with ticks; a count per item ("If we can get from logic if it is a reusable item, we can include that only
these have the count option. otherwise just use it on every item"); asking once more only for several.

- [x] Shared: `CheatPick`, `CheatRequest.picks`, at most 500 picks and 99 copies, `CheatLogEntry.count` and
  `values`, `CheatNames.itemCopies`, the feed event's `cheatCount`
- [x] The tracker (`Cheats.runPicks`): every pick looked at before anything is sent (the single cheat's problems;
  new ones: `CHEAT_PICKS_ACTION`, `TOO_MANY_PICKS`, `CHEAT_COPIES`); the same location twice counts once, the same
  item twice adds up; one command a copy or location; one log line, one cheat log entry, one feed event; what went
  out before the game server stopped is recorded; one pick of one copy is the single cheat as before. Schema 31:
  `cheat_log.pick_count` and `pick_values`, `slot_name` widened to 255 (several slots in one line)
- [x] The count: not offered where the seed places exactly one copy of the item for the slot (`itemCopies`, from
  the spoiler log's placements; the logic doesn't say whether an item can be used several times)
- [x] The web app (`CheatSection`): the list with ticks (search, picked, "all shown", "none", the count's - and +),
  the button with its count, the question for two or more, one request; the log's line with the count opens to
  all of them; the feed's line with the count. The Blocked check's release is one request with a pick a check
- [x] By the main session after the first try in the browser: the count's "+" lay under the list's scroll bar (a
  click moved the list) and a ticked row was 2 px higher; the builder gave the rows room at their end and one height
- [x] Tried: python 61, shared 223, tracker 324, gateway 290 (1 skipped), database 68 (with the migration from
  schema 30) all pass; the web app compiles. In the demo from the tree, over its API: a full lookup gives 202, then
  200, the kept answer at once, no stub without its check; three locations, three copies of one item with another,
  a bad pick (400, nothing sent), another action with picks (400), one pick of one: the log's entries and the
  feed's events as described. In a headless browser: three items ticked, the question, one log line; "all shown"
  on a search, four locations checked, the log's line opened to all four; the feed's line; the tick "resolve
  fully" with its asking line and the picture; a chain with checks on several ways as one box each, a kept box
  lighting both its ways; two kept checks released as one cheat, the picture renewed
- [ ] Not seen: a full lookup that takes minutes (the demo's take a second) or reaches a limit; the busy answer in
  the page; support's view of the cheats; a phone's width; a location checked to the slot through the list; the
  game server stopping on the way; a real session

**The changelog into Discord.** *The user, 2026-12-07: "Can we push Changelog updates in a forum channel entry in
Discord? It should only be this one entry not more"; "in german and english, so it's actually 2 posts";
"discord/CHANGELOG.de.md and discord/CHANGELOG.en.md, summerize the changes in short (under 2000 chars), add it to
#62, starting with 0.24.18 (nothing before)".*

- [x] `discord/CHANGELOG.en.md` and `discord/CHANGELOG.de.md`: a short summary a version, written with the version's
  docs, one Discord message each (with its heading 2000 characters at most); the first is 0.24.18's (838 and 952
  characters)
- [x] `scripts/discord-changelog.sh <version> [--check | --dry-run] [de|en]` (by one builder): each language's
  section as one message into that language's forum post (`thread_id`) through the forum channel's webhook; nobody
  pinged, links not unfolded; everything checked in both languages before anything is sent; the webhook's address
  never printed and never on a command line. Settings of the deploying machine: `DISCORD_CHANGELOG_WEBHOOK`,
  `DISCORD_CHANGELOG_POST_EN`, `DISCORD_CHANGELOG_POST_DE`; without the webhook nothing happens
- [x] `publish-bridge.sh`: the check with the release's notes, before anything is published; the post only by the
  run that made the GitHub release (a second run of a version posts nothing); a failing post fails nothing and
  says how to send it again
- [x] Into PR #62 as commits after its release commit (the pushed branch isn't rewritten; the version stays 0.24.18)
- [x] Tried in WSL against a local stand-in for the webhook: no webhook; check and dry run; a version without a
  section; an address that isn't https; a post's ID that isn't digits; a section too long (nothing sent in either
  language); both languages posted (the request's address, thread, body and length as intended); a file with
  Windows line ends; one language without a post; a refusal by the stand-in for one language (the other still
  goes, exit 1); nobody answering
- [ ] Not seen: how the two messages look in Discord (Discord took both on 2026-12-07; its headings, lists and
  quotation marks as shown there are the user's to look at); a post archived meanwhile; `publish-bridge.sh`
  posting by itself in a real release (held back in 0.24.18's)
- [x] **Released on 2026-12-07** (PR #62, merge `63ab35fd`, tag `v0.24.18` signed): images published and checked
  (tracker, gateway, minecraft, each as 0.24.18 and latest), pre-releases on the forge and on GitHub; the demo on
  the published images came up with both sessions and no errors. Nothing was posted to Discord then: while the
  publishing ran the user said "Note: only push to DC when updating live", so the post was held back in the
  deploy's clone for that run (its copy of the script changed by hand, put back after). On live since 2026-12-07
  14:05 UTC (the user: "update live, then post DC"; nobody was connected, the last player had left four minutes
  before; dump taken, schema 31, all containers healthy, no errors, eight PopTrackers connected again). Then both
  summaries posted by hand (`./scripts/discord-changelog.sh 0.24.18` from the deploy's clone): Discord took both,
  the first real posts

### 0.24.19 (built on 2026-12-07, by the main session with eight builders; committed and in its PR that day)

*The user, 2026-12-07, on the Blocked check's picture of a full answer: "I like the tree view, we should keep that,
but lines need do move differently. They should merge and/or branch off for the same targets -> kind of less lines.
Then never cross panels and least lines possible. And if crossing lines they should do it clearly and not like a
very long nearly parallel cross." Then: "Fable: Design a logo for Randogeddon ask any questions needed"; "one more
addition for the cheat location(s): Add a button to list only the available locations"; and "one bug: Spoiler Log -
Placements - Path. The lists are broken since the lists changed to load on scroll. Include the fix also in the
0.24.19".*

**The picture's lines.** The user's choices from mockups: right angles with rounded corners, a crossing straight
through and a join always a rounded bend, the same shape for the tree's own short lines.

- [x] The routing (`shared/.../web/BlockedPictureLines.kt`, new; `BlockedPicture.kt`): the tree's layout stays; a
  link's `points` are a polyline of level and upright pieces. Upright pieces run on tracks in the rooms between
  columns, level pieces pass a column on a lane where no panel or pill stands (between two, or above or below the
  column's content: the picture moves down together where a lane runs above it); one trunk a target, its lanes
  chosen to travel least (with a small cost a bend); forks a source; lines of different ends never on each other.
  A room after the panels is at least 66 dp wide (56 kept free for the words "one of"/"all of", raised from 50
  after the German "eins davon" was seen cut), a room after the pills 44 dp, each 6 dp more a further track
- [x] The drawing (`webApp/.../manage/BlockedPictureView.kt`): corners rounded by one radius a corner (the least
  of the lines turning there, so lines running together turn alike), all quiet lines one stroked path and the
  shown way another (shared pieces are one line of the usual strength), one arrow head an end point, culling by
  the polyline's bounds, the words beside a box up to 52 dp and shorter where an upright line passes close
- [x] Tests: the six properties over every fixture in both forms and a generated answer of 958 checks (level and
  upright pieces only; nothing through a box, panel or pill; common pieces only with a common end; one arrival a
  box; nothing runs left; the tree's layout unchanged but for one common shift), a merge fixture, the large answer
  laid out in under 3 s and the same each time; preview pages with the new lines (shared: 231 tests)
- [x] Seen in the demo (headless browser): a full answer 17 items away drawn with the new lines, shared pieces as
  one line, a hovered check's whole way lit over the rest
- [ ] Not seen: the picture after the words' room was widened (compiled and tested, the demo built with it, the
  picture not opened again); on live with a real session's dense answer (the user's picture of an item 38 items
  away); a phone. In a very dense answer the rooms still fill with bundles of parallel upright lines: lines to
  different checks each keep their own track

**The mark.** The user chose from six candidates (three moods, each in our colours and in Archipelago's): "A2
with the fire of A1 and we're good", then "You made the background black instead of transparant".

- [x] The files in `logo/` (the full form, the small form for 24 px and below, the two filled icons, the large
  transparent picture, the `.ico`), the web app's icons (192 and 512 px transparent; maskable and Apple touch on
  near black), the README's head
- [x] The dashboard: `ui/Logo.kt` draws the mark (full from 28 dp); left of the name in `Headline` as one row and
  one click target, shrinking together on a narrow page; inline on the sign-in form. Seen in the demo on both
- [x] Randogeddon Bridge: the mark in its page's head and as its tab's icon; `bridge/winres` (a generator with
  Go's standard library, tested with the bridge) makes the Windows builds' icon in the image's stage. Seen: the
  stage built (the bridge's and the generator's tests pass there), the icon read back from the built
  `windows-amd64.exe` at 16, 32, 48 and 256 px; the page's head on a static copy
- [ ] Not seen: the bridge's page served by a running bridge; the `windows-arm64.exe`'s icon; the installed app's
  icon on a phone; the dashboard's head on a phone and in each theme. Archipelago's six colours on the pips are
  from memory, not checked against their own page. `logo/mark-1024.png` is not uploaded anywhere (the user's to
  do, e.g. as the Discord server's icon). On the bridge page's orange head the fire's outer edge stands out little

**Cheats: only the available locations.**

- [x] `CheatNames.availableLocations` and `availableUnknown` (the names request, no new route): the tracker gives
  what the slot's count on the dashboard is made of (`SessionState.availableNow`: the pack's list where that
  counts, else our logic's, checked ones taken out) or why it can't say; the web app's switch "available" narrows
  the list, reloads it every 5 s while on, keeps hidden picks; texts in English and German
- [x] Tests (tracker: 328): which list wins, every reason, old and new JSON both ways, agreement with the
  summary's count. Seen in the demo over the API: for four slots the list's length was the dashboard's count (21,
  36, 0, 18) and every entry an open location
- [ ] Not seen: the switch itself in the browser (pressed, the tip where disabled, "nothing reachable"); a slot
  counted by its pack; support's view

**The spoiler log's lists.**

- [x] Seen broken in the demo first: "Placements" on "Loading…" for ever, no request sent. The cause: the rows
  were asked for only by the windowed column, which the two views compose only once the total is known. Fixed
  with `WindowedRows.first()`, run by `rememberListing`; a windowed column also asks again by itself after a
  failed range, and a load cut off by leaving the tab no longer blocks the list for ever
- [x] Seen in the rebuilt demo: "Placements" lists its rows
- [x] Seen later (2026-12-07, the demo on the published 0.24.19 images): "Paths" lists its rows too
- [ ] Not seen: a failing tracker (the retry every few seconds); the world dialog's tabs switched while loading

**Discord at the live switch** (the user, 2026-12-07: "Note: only push to DC when updating live").

- [x] `discord-changelog.sh --live <version>` (every version not posted yet a language, oldest first, the last one
  kept in a state file), `publish-bridge.sh` only checks, `deploy.sh` posts after a release's switch passed its
  check. Tried in WSL against a local stand-in: no state, behind by several versions, nothing new, a refusal in one
  language, a plain post recording, a missing section. The deploy machine's state file written (0.24.18, both)
- [x] Seen at this version's live switch: it posted both summaries by itself ("posted the changelog of 0.24.19
  into its forum post" for de and en), the state file says 0.24.19 for both

**Before the commit** (the user, 2026-12-07: "split commit, push, create pr"): the whole test set on the last
state: shared 231, tracker 328, gateway 290 (one skipped), database 68, the logic process's 61, the web app
compiles.

### 0.24.20 (built on 2026-12-07)

*The user, 2026-12-07, on live with 0.24.19: "We had to release 425 checks and used the new machanic. It worked, but
the server was hardstack and nothing was logged in live feed. only the cheat itself. and clients got diconnected.
Can you analyse and fix what happend?" (looked into in a session of its own); and "for some reason if I try to mark
text the page is always scrolling up", then: in the Session-Management panel and the spoiler log, "drag, then
jumps/scrolls when clicking in. and marking is just buggy in general."*

**A cheat for many locations held the game server.**

- [x] The cause, from live's logs: the cheat's 425 `/send_location` lines reached the game server's console within
  one second (19:19:43 UTC); each looks its name up by likeness to every location name of the game (about 0.5 s
  for that game's thousands), and MultiServer's console runs waiting lines back to back: no pings answered from
  19:19:44 to about 19:23, every client and the tracker's own connection timed out ("Ping timeout" at 19:21:12),
  so the feed missed the sends; at 19:23 the server flushed what it had queued to the closed connections (about
  30000 log lines of send errors). The checks themselves were all made
- [x] The fix: `archipelago/serve.py`'s console command `/send_locations <slot> <ID> ...` (all in one
  `register_location_checks`, by number); the tracker sends a cheat's locations by ID, at most 200 a line, one line
  a world (`LOCATIONS_A_COMMAND`, `locationsCommand`, `SessionState.locationIds`); a name it can't place still goes
  alone by name; a single location and items unchanged
- [x] Tests: tracker 330 (grouping by world and the split at 200, a refused line keeping the parts before it, the
  ID lookup), `test_serve.py` and the probe against Archipelago 0.6.8's own MultiServer in the gateway's image
  (both locations in one line, nothing sent twice, bad input checks nothing)
- [x] Seen in the demo built from the working tree: one cheat for all 135 open locations of a slot answered in
  14 ms, all checked, one `/send_locations` line in the gateway's log, no ping timeouts, no errors, the tracker's
  connection kept
- [ ] Not seen: a slot with hundreds of locations of a game with thousands (the demo's largest had 135); on live

**Marking text scrolled the page.**

- [x] Reproduced in the demo: in the Session-Management panel, scrolled to the middle, one click on a line of text
  scrolled the page by exactly the click's height (the pressed line went to the window's top), a press to drag
  again (to the page's end). On the dashboard's main page nothing moved (its parts are small and in view)
- [x] First tried: a node in `Selectable` dropping only a request for its whole area (the focus its
  `SelectionContainer` takes on a press): the page still jumped, so the request is another one (an area from the
  pressed point down, the selection's own)
- [x] The fix (`webApp/.../ui/Page.kt`): `Selectable` keeps whether a pointer is pressed in it and when it was let
  go; its `KeepPageStillNode` (a `BringIntoViewModifierNode`) drops every request to be shown while pressed and
  for 500 ms after, and passes every other one on
- [x] Seen in the demo built from the working tree: in the panel a click, a drag across a line, a drag upward over
  several lines and a drag inside the server's log mark exactly what the mouse crossed and the page doesn't move,
  also seconds after; the same in the spoiler log's placements; Tab still scrolls the page down to a focused field
- [ ] Not seen: Ctrl+C after marking (the headless browser has no clipboard to read); a phone's touch; the
  dialogs. Noticed, not changed: a selection in one part stays marked while another is made in a different part

### 0.24.21 (built on 2026-12-07)

*The user, 2026-12-07, on live with 0.24.20: "the last run might have messed up the mass release. We cannot check
some locations of [an Elden Ring slot]. Can you check?", "if you find anything misaligned also check for the 425
release for [the other slot]", then the panel's answer for one of them: "LL/RVV: Golden Seed - seedtree to SW ist
keiner der offenen Orte von [the slot]".*

**A cheat for a location whose name ends in a space was refused.**

- [x] Looked at on live (read only): both mass releases are fully in the game server's save (all 425 of the one
  slot's and all 439 of the other's locations checked; the save written at the switch to 0.24.20 and the one after
  it hold the same checks); nothing was lost. The second one (21:33 UTC, still 0.24.19) held the game server for
  about four minutes like the first. Both slots' state 5 in the save is Archipelago's "connected", not the goal (30)
- [x] The cause: the game's (Elden Ring's) name of the location ends in a space; the open locations the tracker
  lists keep it, but the tracker trimmed the asked name before comparing it with them, so it was in no list. In
  the live session 5 open locations of that slot end in a space, no item name and no other game's
- [x] The fix (`server/.../admin/Cheats.kt`): `knownName` matches a cheat's name as it is, else trimmed, else the
  one name of the list that is the same without its end spaces (two such names: refused); everything after it uses
  the name as the game has it. A single location goes by its ID too (`oneLocationCommand`: `/send_locations
  <world> <ID>`, else `/send_location` by name as before), since the console's `/send_location` joins its words
  and loses a name's end space; a cheat for several with one pick goes the same way
- [x] Tests: tracker 334 (names with an end space found with and without it, single and several, items and
  incoming locations; two names differing only by end spaces; the single location's command with and without an ID)
- [ ] Not seen: in the demo (its games have no such name) and on live with the 5 locations. Not checked: whether
  the spoiler log's placements keep a name's end space (a location checked to a slot from another world and an
  item hint use them; such a location matches trimmed and goes by name if its ID isn't found)

*The user, 2026-12-08: "Is [the Elden Ring slot] a real connection? because he is shown online", then "do it".*

**A cheat for locations made the slot look online.**

- [x] Looked at on live (read only): no game client of the slot had joined since the game server's start, only
  Randogeddon's own tracker connection (every slot has one). Support's two cheats at 22:04 and 22:06 UTC (397 and
  322 locations, by ID in one go each: 0.24.20's fix worked on live) made the slot's world send 412 of the slot's
  own items; `onPrintJson` takes an own item's send as a sign the world is played (`seenPlaying`, an implicit
  connection that only the game server's next start or end closes)
- [x] The fix (`server/.../admin/Cheats.kt`, `ap/TrackerService.kt`, `state/SessionState.kt`): before a location
  cheat's commands go, a line of kind `cheat` without a message keeps the locations it checks (`CheatLine.checks`,
  world number and ID; `TrackerService.cheatChecks`); `SessionState` holds them as due sends (`cheatSends`, also in
  the kept state, cleared at the game server's start) and such a send is no sign of life and not the slot's last
  activity; the feed, the checked lists and the last check take it as before. The cheat's own feed line stays after
  the commands, as before
- [x] Tests: tracker 339 (a cheat's own-item sends leave the slot offline, replayed and fed straight; a real join
  still counts; a send not in the cheat still counts, once; the start clears what is due; the due sends kept across
  a restart; a cheat line of before still reads)
- [ ] Not seen: in the demo and on live. Not changed: a release from the panel makes the slot look online the same
  way (Archipelago sends its remaining own items); an older tracker reading these events shows an empty cheat line

### 0.24.22 (built on 2026-12-14)

*The user, 2026-12-08: "please fix the still online marked [the Elden Ring slot] and remove the entry from yesterday
23:04 beginning".*

- [x] On live, by hand (no code): the slot's guessed connection that began with the cheat at 22:04 UTC (23:04 local)
  removed from the session's kept dashboard and its baseline (`session_snapshots`), the slot marked offline there
  (online count 0), the tracker restarted to read them; backups of both kept on the server. The dashboard kept after
  the tracker connected again shows the slot offline, its last connection 3 Dec. Not changed: its last activity
  (22:06 UTC, from the cheat; the value before isn't known)

*The user, 2026-12-14: "In a slot panel when filtering checks/transported items --> update the counter number".*

- [x] The slot panel's list headings (Available now, the remaining checks, Sent items, Received items) count what the
  filter finds while one is set: the server's total for its filtered list, or the filtered rows shown until it
  answers; without a filter all of the list as before. In the web app alone

### Closing Phase 24 (2026-12-14)

- [x] Accepted (the user, 2026-12-14): 0.24.13, known and left: a lookup holds the session's usual logic questions while
  it runs; the item's colour in the chain is plain where the tracker has no classification for it at hand; a slot
  renamed with an alias gets its open checks from the slot's details (the cheats' names route goes by the real name); a
  map taller than 900 dp by the old rule changes its look as it grows past that (below it nothing changes)

### Not seen when Phase 24 closed

*Built and tested, but not seen in a browser or on live when the phase closed; the notes as they stood in
TODO.md. The look list under Phase 25 in [TODO.md](TODO.md) points at them.*

- 0.24.22's slot panel counts with a filter: not seen in a browser yet (no demo check after its release)
- Windowed lists (board task "All paged lists become windowed lazy lists", in DONE.md), built and tested
  without a browser: **unchecked in a browser** (no PostgreSQL here for page-look, and the canvas can't be clicked):
  the feed (docked, floating, share link), a person's and a slot's dialog (checks, items, connections, activity),
  the pack map's places and checks, the playthrough, the spoiler's placements, paths and full log, every log tab.
  To see: rows load while scrolling and the bar doesn't jump; new events on top keep the place unless on top; a
  short list stops loading; Page up/down, Home, End once a list has the focus; day and dark, a phone's width; the
  log's and the full log's search jumps to the line found. Lists inside a dialog are now boxes of their own (at most
  420 dp, the spoiler's 600 dp) with their own scroll bar inside the dialog's
- **0.24.18, the Blocked check resolved fully** (in DONE.md), not seen: a full lookup that takes minutes or
  reaches a limit (300 s, 20000 checks, 1000 boxes, 2000 lines; the demo's chains are 4 deep and take a second,
  the depth beyond 8 is covered by the script's tests alone); the line for a second question while one runs; a
  real session. To think about: a chain whose checks are shared a lot (seen in the demo: a score check waiting
  for 18 items) draws many long lines across boxes in between; a kept box lights its ways, which is how to read
  it. Not built: a way to stop a full lookup once asked; the gateway's wait at its lock has no limit; a tracker
  that reconnects to the gateway ends a running full lookup without an answer
- **0.24.18, a cheat for several items or locations** (in DONE.md), not seen: support's view; a phone's
  width; a location checked to the slot through the list; the game server stopping on the way; more than 500 kept
  checks released from the Blocked check's picture (they go in parts of 500, a log entry each); a real session
- **0.24.19** (in DONE.md: the Blocked check picture's routed lines, Randogeddon's mark, the cheats' switch
  "available", the spoiler log's lists fixed, Discord told at the live switch), not seen: the switch "available"
  in a browser (pressed, the tip where it can't be pressed, "nothing reachable"; its data was checked over the
  API); the picture after the words' room was
  widened; the bridge's page served by a running bridge and the `windows-arm64.exe`'s icon; a phone and each
  theme; how the two messages look in Discord (the user's to look at); live with a real session's dense answer
- **0.24.20** (in DONE.md: a cheat for many locations no longer holds the game server, marking text no longer
  scrolls the page), not seen: a slot with hundreds of locations of a game with thousands (the demo's largest had
  135) and live; Ctrl+C after marking; a phone's touch; the dialogs. Noticed while testing, not changed: a selection
  in one part of a page stays marked while another is made in a different part (each part has its own selection)
- **0.24.21, a cheat for a location whose name ends in a space** (in DONE.md), not seen: in the demo (its
  games have no such name) and on live with the Elden Ring slot's 5 locations; whether the spoiler log's placements
  keep a name's end space (a location checked to a slot from another world, an item hint)
- **0.24.21, a cheat for locations no longer makes the slot look online** (in DONE.md), not seen: in the demo
  and on live. To decide: whether a release from the panel should leave the slot offline too (it still shows it
  online the same way)
- **0.24.18, the changelog into Discord** (in DONE.md; on live and both summaries posted on 2026-12-07), not
  seen: how the two messages look in Discord (the user's to look at); a post that was archived meanwhile. Every version's PR from now on writes its section in
  `discord/CHANGELOG.en.md` and `discord/CHANGELOG.de.md`
- **0.24.17, release checks from the Blocked check's picture** (on live since 2026-12-07 10:34 UTC), not seen: support's view
  (their path and wording), a release that fails on the way, the page's real full screen, a real session. To
  think about: the boxes on a kept check's way stand out too, though only the kept ones (the accent edge) are
  released; the question names them
- **0.24.16, the Blocked check's picture with the map's sizes** (on live since 2026-12-07 10:34 UTC; in DONE.md), not seen: the page's real
  full screen (the browser gives it to no automated click; the step itself and the way back were seen), a large
  real answer over the window, a phone's width. Read as: the picture gets the map's size steps; if the user meant
  more by "not fit in frame" (such as never shown scaled down), that is still open
- 0.24.15 on live (in DONE.md), not seen: a run ended for a console question with the real PopTracker (no
  question comes up any more; tested with a stand-in process); the reports of the slot whose PopTracker hung as
  the website shows them (its process runs on without a failure, which it couldn't without reporting)
- 0.24.14 on live, not seen: a player's real text client (the game server's log has our own connections as
  "not sent")
- **0.24.14, the Blocked check for a check or an item as a picture** (built, in DONE.md): not seen yet at a
  phone's width, in Support's view, and with a large real session (how big every way gets, how long an item with
  many copies takes)
- 0.24.13 on live (since 2026-12-06 12:25 UTC, in DONE.md), to watch and to think about:
  - a lookup works out the whole tree (every way, six items and six places a check, eight deep) although the
    panel shows the short chain first: 0.3 to 8.3 seconds on the live session, 7.7 seconds once in the demo, and
    the session's other logic questions wait that long. Working out the short chain first and the rest only for
    "show every way" would make the usual lookup quick
  - one slot's PopTracker (the same pack each time) and its "Ping timeout": not only after a start, as noted
    first; it never stopped (see 0.24.14 below)
- 0.24.13, not seen or tried yet: a lookup as Support and as a Session-Manager in a browser (the route's
      roles are tested; seen as the Administrator), with the game server asleep (the button off and its note; the
      409 is tested), on a session with a lock slot (a key in the chain; tested), on a large real session (how
      long it takes: 0.0 to 0.8 seconds in the demo of six slots; the limit is 20 seconds, and the session's other
      logic questions wait that long); the chain at a phone's width; the risen map of a real large slot in a
      browser (its layout was run on that slot's real structure and looked at as a picture; in the demo a slot of
      some 40 regions was seen)
- 0.24.12 on live (since 2026-12-06 10:25 UTC, in DONE.md), watched for half an hour after the switch: the
      eight PopTrackers stayed at 2.7 GB together and the gateway at 3.3 of 5 GiB (0.24.9's first wake was 1.7 GB
      with six); one slot's PopTracker lost its connection three times in the first three minutes ("Ping
      timeout", started again by itself each time) and none after. To look at again when more slots are played
      at once: the memory's headroom (1.7 GiB) with the limit of eight
- 0.24.12, not seen or tried yet: the switch as someone who may not change it (another player, support, a
      watcher, a share link: the route's refusals and the detail's flag are tested, the panel without the switch
      wasn't looked at); the choice through the tracker's restart in the demo (tested, not seen); the day theme in
      a browser (the preview pictures have it); touch (a tap pins, no hover); Command on a Mac; a locked slot's
      Pack logic view and one whose pack never reported (checked and open only; tested, not seen); a pack's
      PopTracker starting (the line then); the three views over the window with a pack whose maps are chips; the
      Pack logic and Mixed views' own click into empty space (the builder expects the panel may scroll a little
      there, as the generated map did before its fix: to try, and to fix the same way if so); the generated map
      of a slot with several hundred regions (its size, and how it reads)
- The windowed lists (forge pull request #55), in 0.24.12 with a changelog entry: their range routes answered
      on the tracker's native image in the demo (the feed, a slot's checks), and the feed and a slot's Checks tab
      were seen in a browser there. Still to look at, as the point above lists: loading while scrolling far, the
      bar, new events on top keeping the place, the keys, the spoiler's and the logs' lists, a phone's width
- 0.24.7's game icons, still to try on live (its section was looked at in a browser on 2026-12-03, in
      DONE.md): a real upload through its file picker with a large picture (shrunk before it is sent), then the
      chip, the feed's line, a locked slot's icon, replace and remove. The user's to do: an upload shows to the
      players
- 0.24.8 on live (since 2026-12-03, in DONE.md), still to see: the pack's own logic while a slot is being
      played. Two game maps were open on live on 2026-12-03 at 23:34 UTC with nobody playing (in DONE.md: their
      PopTrackers started and connected). To look at when someone plays: a slot's game map with the pack's
      colours changing as items come in, the switch, Follow when the player's game moves on, and the gateway's
      log and memory with a PopTracker of the largest pack running
- 0.24.8 (the pack's own logic on the map, Follow, the maps' dropdown, the reader's fixes; built and tried,
      in DONE.md), not seen or tried yet:
    - a real pack with a real slot on a built server: the levels as a real game's items come in, the tab its Lua
      switches to when the player's game moves on (the local demo ran a made-up pack; the three real packs ran in
      PopTracker against a stand-in server only), and what a pack of some 500 MB of memory does to the gateway
    - in a browser: the light theme, phone width, a touch screen, the map over the window and full screen with
      the new header, the dropdown with some hundred maps, the status line for "busy" and "failed"
    - found while building, left as it is: a check of a hidden section that has no level of the pack's isn't
      hidden (`PackLogics.kt` takes the level first); a status text is held to one line and may be cut at narrow
      widths (the map dropping to our logic after one failed poll is gone with 0.24.12's Pack logic view)
- 0.24.11, not seen or tried yet: a real pack on a slot of its own game (the items turning on as the player
      finds them; only a made-up pack's Lua was seen doing that, the real packs ran on slots of other games); a
      pack whose Lua makes its grid's items (none of the twelve places one in a grid; the made-up pack did); the
      grid in the day theme, on a touch screen (a tap for the note), in full screen, and below the large map in a
      window higher than wide; the Administrator's pack list with the item counts in a browser; a slot still
      locked in a browser (its line; the route's answer is tested); the note's stage name; what a pack's
      `overlay_background` and a negative font size look like; the tracker's restart while the game server
      sleeps (the kept state's items are tested, not seen); more than eight sheets or a pack over the limits
- 0.24.10 on live (since 2026-12-05 13:49 UTC, in DONE.md), not seen or tried yet:
    - with a player awake: a locked slot's key found on live (its PopTracker starting then), and that no
      PopTracker starts for the slots still locked
    - the fitted map over the window and in full screen, at phone width, on a touch screen, day theme; the
      map's line for a locked slot in a browser (its route's answer was seen); the tracker's integration tests
      (compiled, not run)
    - my addition, told to the user, theirs to undo: a locked slot's game map doesn't show the pack's logic
      until its key is found
- 0.24.9 on live (since 2026-12-04 01:35 UTC, in DONE.md), still to see: it changes what runs there, one
      PopTracker for each of the six slots with a pack as soon as a player wakes the game server, not only for an
      open map. To look at when someone plays:
    - the dashboard: the map mark at the number of those six slots, their counts beside what our logic gave
      before, the greyed last known count once the game server sleeps again
    - a slot whose pack places only part of its checks (211 of 487; 952 of 1338): its count is the pack's for
      those and ours for the rest
- 0.24.9, not seen or tried yet:
    - a real pack on a built server (the local demo ran the made-up pack again; no real pack was run for this
      version: the reading of a pack and PopTracker's side are 0.24.8's, unchanged)
    - more slots with a pack than the limit: who gets a PopTracker is the order the tracker asks in (by slot),
      and a map opened for a slot without one takes a place from one nobody looks at; in tests only, not on a
      running server
    - several sessions awake at once sharing the limit; a gateway that doesn't answer for long (the tracker
      asks on, one slot after another, five seconds each at most; nothing backs off)
    - in a browser: the light theme, phone width, the warning's pill with the map mark (a slot whose logic's
      rebuild doesn't fit the seed and that has a pack), a finished session's archive
    - found while building, left as it is: while our logic hasn't counted a slot yet (or gave a count without
      its list, an old gateway's answer), the pack's count has only the checks the pack judges; a person's
      total is greyed as soon as one of their pack slots is on its last known count, and green with one live
      pack slot even where our logic doesn't run; in the panel our logic's list was always green, also while
      the logic doesn't run (as before); the hover note of a last known count names the sleeping game server
      also where the gateway just didn't answer
    - my defaults, told to the user on 2026-12-04, theirs to change: available by the pack is *reachable* alone
      (sequence break and inspect don't count; the panel doesn't list those apart); a check the pack has no
      place for, or hides, is judged by our logic; eight PopTrackers at once; the goal's flag stays our logic;
      the map mark is a folded map I drew (four candidates rendered, picked by me, shown to the user in the
      demo's screenshot)
- The map of 0.24.3, not seen yet (the rest was looked at on live on 2026-12-01, in DONE.md): a lock panel
      of several items ("One of these opens what lies behind"); whether a merged box's clusters still read on
      hover (nothing marks where one former group ends); a tap on a touch screen; light; phone width
- The finishable pill of 0.24.4, not seen yet (built and tested without a browser, in DONE.md; live since
      2026-12-02, where the game server slept and the logic was stopped at the switch, and a summary kept from
      before 0.24.4 has no answer: no pill until a player wakes the session and the logic answers again): the
      hollow flag before a slot's state on the real canvas, light and dark, its tip, the count on a person's
      card, the greyed one while the logic doesn't run; and the logic's answer against a real seed (the tests
      use stand-ins for Archipelago's worlds), with a look into the logic's log for "whether its goal is in reach
      can't be told"
- Not tried from 0.23.11: the save's new wording in English; a server that gives up after five
      crashes (its count, 4)

## Phase 25: The New Web App (done)

*Started on 2026-12-14 (the user: "let's close Phase 24 and start with Phase 25"). 0.25.1 to 0.25.2.1 still came
from what Phase 24 left, before the user's decision of 2026-12-15 ("Let's move all points for 25 open to 26 and
start on this change beginning with 0.25.3"): from 0.25.3 on Phase 25 is the new web app. Closed on 2026-12-18 with
0.25.11 (the user, 2026-12-17: "0.25.11 fix, then close"); the old app's deletion and the releases through Jenkins
went to Phase 27 in [TODO.md](TODO.md) (Phase 26 until the user swapped it with the server's rewrite on
2026-12-18).*

- [x] The new web app in SvelteKit with TypeScript (the user's choice of 2026-12-15), static files the tracker serves,
  normal web page elements instead of Compose Multiplatform's canvas, styled as Randogeddon looked: built page by page
  at `/next/` beside the old one (0.25.3 to 0.25.9), compared with the old one side by side, then in its place at `/`
  (0.25.10, live since 2026-12-17); the user's answers of 2026-12-15 held: *"Same look, browser text"*, *"Bundle the
  same face"*, *"Full freeze"* (`webApp/` unchanged until it was archived), *"web/ and shared-js/"*
- [x] `shared/` as a JavaScript library (`shared-js`, Kotlin/JS, the npm package `@randogeddon/shared`) the new app
  imports: the texts in English and German, the API models, the layout logic (the generated map, the Blocked check's
  picture, the pack's map), the logic that lived only in `webApp/` copied into `:shared` as each page came
- [x] The tracker and the gateway stayed Kotlin, as GraalVM native images (the user's point 2 of 2026-12-15)

### 0.25.1 (built on 2026-12-14)

*The user, 2026-12-14: "add the orjson advisories to osv-scanner.toml"; asked whether to raise the bridge's Go
image too, which stopped the same audit: "Yes, raise Go too".*

- [x] orjson's three advisories (PYSEC-2026-4403, -4405, -4406; no fixed version yet) accepted in `osv-scanner.toml`
  until 2027-01-31, each with its reason: orjson 3.11.7, one of Archipelago 0.6.8's Python packages in the gateway's
  image, is used only by six worlds to read their own bundled data, not by MultiServer or the network side. They had
  stopped 0.24.22's publish (published with `SKIP_AUDIT=1` once, on the user's word)
- [x] The bridge built with Go 1.27.5 (`kotlin.Dockerfile`'s `golang:1.27.5-bookworm`, pinned by its digest) instead
  of 1.27.4, whose standard library has four advisories that 1.27.5 fixes (GO-2026-7038, -7049, -7051, -7052; in
  `net/http` and `encoding/json`): govulncheck had found them in the bridge's code at 0.24.22's publish, the second
  reason its audit stopped
    - Tried: `scripts/audit.sh` against 0.24.22's published images with both changes: exit 0, nothing known in the
      project's own dependencies (the Go code with Go 1.27.5 and the Python packages clean, the orjson findings
      filtered); the bridge's build stage with Go 1.27.5 (its `go vet` and tests run in it)
    - Seen, not changed: `scripts/base-images.sh` shows two other pins moved (`eclipse-temurin:17-jre-jammy`,
      `postgres:18.7-alpine`); osv-scanner warns that `ignoreUntil` is deprecated in favour of `effectiveUntil`
      and that PYSEC-2026-3447 (setuptools) is no longer used

### 0.25.2 (built on 2026-12-15)

*The user, 2026-12-15: "start with A as 0.25.2", with "audit approved" and "bridge approved"; on the base images,
after re-pinning both: "is there like a 'stable version' label we can use for them, so do not need to pin every
version?", then for moving labels without digests: "they should be stable enough and if something fails we still
can move back to pinned ones."*

- [x] postgres and eclipse-temurin by their moving labels, without a digest: `docker-compose.yml`'s `postgres` and
  `database-roles` on `postgres:18-alpine` (was `18.7-alpine@sha256:…`), `kotlin.Dockerfile`'s `forge` stage (the
  minecraft image's base) on `eclipse-temurin:17-jre-alpine` (was `17-jre-jammy@sha256:…`); each build takes the
  newest 18.x and 17.x. A comment at each, in `scripts/base-images.sh`'s header (it lists the digest-pinned images only)
  and in `OPERATIONS.md` and `DEVELOPMENT.md`; pinned by digest again if one ever breaks something. Every other
  image from outside stays pinned by its digest
    - First `17-jre`: it stands on Ubuntu 26.04 now, whose user `ubuntu` holds uid 1000, so `useradd` failed at the
      build. *The user: "how about 17-jre-alpine?"*: the minecraft stage takes `apk` (python3, setpriv,
      util-linux-misc for prlimit, findutils for the entrypoint's `find -P`) and Alpine's `adduser`, the same uids
    - Tried in the built image: Forge 1.19.4 with the Dig mod starts on Alpine (musl) as on jammy ("Done" in about
      5 s, netty's epoll too); the image 671 MB instead of 758 MB
- [x] `osv-scanner.toml`: `ignoreUntil` is `effectiveUntil` (osv-scanner had warned it is deprecated), the same
  dates; the entry `PYSEC-2026-3447`, reported as unused since 2026-11-27 (the finding comes under
  `GHSA-h35f-9h28-mq5c`), removed, its reason now on that GHSA entry (noting the other name)
- [x] The bridge's page: a copy button for the slot's name beside it (asked for on 2026-11-23), and in the address's
  copy menu `127.0.0.1:{port}` besides `localhost:{port}` (asked for on 2026-11-29: a player's Minecraft on Windows
  got "connection refused" with `localhost:{port}`, which it took as the IPv6 address, and connected with
  `127.0.0.1:{port}`; the bridge listens on `127.0.0.1` only). Both in English and German, saying Copied for a
  moment as the address's menu does
- Live's switch to 0.25.2 (the user, 2026-12-15: "merged and update live even if online") stopped at its check of
  the minecraft port: `deploy.sh` asked `bash` in the container, which Alpine's image hasn't. The containers ran
  0.25.2, all healthy; the switch's last steps (0.25.2 as the last good version in `.env`, the Discord post) didn't
  run. Fixed in 0.25.2.1

### 0.25.2.1 (built on 2026-12-15)

- [x] `scripts/deploy.sh`'s port check (`listens`) by `python3` instead of `bash -c "exec 3<>/dev/tcp/…"`: both
  images have Python, the minecraft image (Alpine since 0.25.2) no `bash`. Tried against the minecraft and gateway
  images: an open port passes, a closed one fails
- [x] *The user, 2026-12-15: "short bugfix needs to be added: whatchers via link cannot change their viewing theme
  and light/dark mode"*. The share link's page (`WatchApp`, `dashboard/Watch.kt`) had no control for either: it
  showed the theme last used in this browser (`Themes`, `ap-theme`), and only the dashboard's top card (the mode) and
  Your account (both) could change it, neither there without a login. Nothing on the server: the page asks it nothing
  about the theme. Now a theme choice and the mode's button (as on the dashboard's top card) sit above the link's top
  card, in every state of the page; they go through `Themes.apply`, so the browser keeps them for the next visit (and
  index.html's colours follow). Signed-in users unchanged; one who opens a share link changes this browser's only, and
  their account's comes back at their next dashboard. No unit test: the web app has no test source set

### 0.25.3 (built on 2026-12-15)

*The user, 2026-12-15: "can we talk about rewriting this project again for Phase 26 / I feel like the way we went
was not the 'smartest'"; after the proposal, decided by the user that day:*

- [x] *"1. we go for it, maybe use a nice framework and style it exactly as randogeddon is right now"*: the web app
  is rewritten with normal web page elements (DOM) instead of Compose Multiplatform's canvas (Wasm), in SvelteKit
  with TypeScript (the user's choice), built as static files the tracker serves, styled exactly as Randogeddon looks
  now. `shared/` (the texts in English and German, the API models, the layout logic of the generated map, the
  Blocked check's picture and the pack's map) compiled to a JavaScript library the new app imports, so it stays in
  one tested place
- [x] *"2. If these native images build way easier we keep them for now"*: the tracker and the gateway stay Kotlin,
  as GraalVM native images; the backend isn't rewritten now
- [x] *"3. releases are jenkins not forgejo"*: releases later through Jenkins, not Forgejo Actions; to plan later
- [x] *"Let's move all points for 25 open to 26 and start on this change beginning with 0.25.3 / And YES I want this
  change NOW"*; asked how, the user chose: Phase 25 is the new web app from 0.25.3 on (renamed *The New Web App* in
  TODO.md, DONE.md and CHANGELOG.md), and every point still open in Phase 25 (42, unchanged and in their order)
  moved to a planned Phase 26 *What Phase 24 Left* in TODO.md

*The user's answers that day on how (the TODO point of the new web app keeps them):*

- [x] *"Same look, browser text"*: the same colours, sizes, spacing, radii, icons and fonts in every theme, light
  and dark; the text drawn as browsers draw it, not tuned to the pixel
- [x] *"Bundle the same face"*: the default theme's font is the very face Compose for Web draws by default today,
  served as one of the app's own files as the other themes' fonts are, with its licence
- [x] *"Full freeze"*: the old app (`webApp/`) gets no changes at all until the new one replaces it
- [x] *"web/ and shared-js/"*: the new app lives in `web/`, `shared/`'s JavaScript facade in `shared-js/`

*What 0.25.3 builds: the new web app's foundation, nothing users of the old app see.*

- [x] `shared/` also compiled to JavaScript, through the facade module `shared-js/`: the npm package
  `@randogeddon/shared` (the version, the themes, the texts in English and German, the light/dark/automatic cycle),
  `themes.css` with every theme's colours in light and dark generated from `Themes.kt`, and the themes' fonts with
  their `@font-face` rules (`:shared-js:assembleWeb`)
- [x] `web/`: SvelteKit 2 with Svelte 5 and TypeScript, static files for `/next/` with the hash router (`#/…` as the
  old app's links), no inline asset (`assetsInlineLimit` 0), nothing fetched from elsewhere; the theme and mode from
  the old app's stored choice before the first paint, so one choice is both apps'; the base parts and a page
  showing them in every theme (`/next/#/kit`); unit tests (Vitest) and browser tests (Playwright)
- [x] The tracker serves `web/build` at `/next/` (`WEB_NEXT_DIR`, in the image `/app/web-next`; `/next` leads to
  `/next/`), beside the old app, whose serving is unchanged. `/next/`'s content policy is the old one without
  `wasm-unsafe-eval`, with the `sha256` hash of SvelteKit's inline start script, which the tracker takes from the
  served `index.html` at its start (and again when the file changes): no hash written by hand. `_app/immutable/` a
  year in the browser, everything else revalidated, precompressed files as the old app's. Without the folder only
  `/next/` answers 404. Tests: `NextAppTest`, `HardeningTest`
- [x] The image: a `node` stage (Node's current LTS, pinned by digest) installs the packages from
  `web/package-lock.json` (`npm ci`, no install scripts), runs svelte-check, the unit tests and the build; the
  Gradle stage builds and tests `shared-js` first. The new app's files are compressed beside the old one's (Brotli,
  gzip)
- [x] `scripts/audit.sh` looks up the npm packages of `web/package-lock.json` too; `.gitattributes` keeps `web/` and
  `shared-js/` in LF but their Kotlin and Markdown; `.dockerignore` lets both into the build
- [x] Found and fixed while building and trying it: the shared texts got `dialogs.close` and a new `next` group
  (`next.building`); the app's adapter reads the library's field names and Kotlin's `version` getter; SvelteKit's
  hash router refuses page options, so `+layout.ts` went; a closed popup (a list, a tip) stayed drawn in the page
  when its component set `display`: a closed popover is now hidden by one rule for all (a browser test for it)
- [x] The npm packages pinned to their current releases for SvelteKit 2: `@sveltejs/kit` 2.70.4 (SvelteKit 3 came out
  on 2026-10-01: moving to it is a step of its own), `svelte` 5.61.1, `vite` 7.3.8, `vitest` 4.1.12, `typescript`
  5.9.3, `@playwright/test` 1.66.0; Node 26 (`node:26-bookworm-slim`, 26.15.0)
- [x] Tried: `shared` 231 tests on the JVM and 150 on JavaScript, `shared-js` 7 and 11, the server's 349; svelte-check
  without a warning, 11 unit tests, 6 browser tests (Playwright 1.66 in its image); the tracker's image built with the
  new stage, run locally: `/next` leads to `/next/`, the page Brotli and revalidated with the hash in its policy (only
  there), `_app/immutable/` a year; `/next/#/kit` in a browser, default theme dark and NES light, no console error

### 0.25.3.1 (built on 2026-12-15)

*The user, 2026-12-15, after the audit found five known vulnerabilities in `@sveltejs/kit` 2.70.4 and its `cookie`
0.6.0, fixed only in SvelteKit 3: "Move to SvelteKit 3 first": a follow-up 0.25.3.1 instead of releasing 0.25.3.*

- [x] SvelteKit 3 (the TODO point to move to it before the pages grow): `@sveltejs/kit` 3.5.3 instead of 2.70.4
  (GHSA-27mw-82g8-phjj, GHSA-3r8g-jcqq-3p5j, GHSA-6cf5-gc4q-fm3x, GHSA-pfhg-q3qv-9q6r; `cookie` 0.6.0's
  GHSA-pxg6-pf52-xh8x), with `@sveltejs/adapter-static` 4.0.1, `@sveltejs/vite-plugin-svelte` 7.3.3, `vite` 8.4.4,
  `vitest` 5.1.2, `typescript` 6.0.3 (`svelte` 5.61.1, `svelte-check` 4.8.1, `@playwright/test` 1.66.0 as they
  were); `engines.node` `>=22.17.0`, as SvelteKit 3 asks
- [x] SvelteKit's options in the `sveltekit({...})` plugin of `vite.config.ts` (SvelteKit 3 passes
  `configFile: false` to vite-plugin-svelte and reads no `svelte.config.js`: the file went), the same as before:
  adapter-static (`build/`, fallback `index.html`, strict), `paths.base` `/next`, the hash router,
  `vitePreprocess()`; `version.pollInterval` 0, SvelteKit 2's default (3's asks for a newer build every hour; it
  still asks when the tab comes back, which can't be turned off)
- [x] `$lib/...` (removed in SvelteKit 3) as `#lib/...`, `package.json`'s `"imports": { "#lib/*": "./src/lib/*" }`,
  every import with its file's extension (relative ones too); no `$app/...` module was used, nothing else to move
- [x] `tsconfig.json` extends `$app/tsconfig` (written by `svelte-kit sync` to `node_modules/$app/tsconfig.json`),
  with its own `include` (`src`, `vite.config.ts`, as the generated config had them) and `types` `$app/types` and
  `node` (the generated config sets `types`, so Node's aren't taken by themselves any more; a unit test reads a file)
- [x] The page's start script is still one inline `<script>` without attributes (SvelteKit 3's `render.js`), so the
  tracker's hash of it (`inlineScriptHashes`) needs no change; the image's node stage none either
- [x] Checked: svelte-check without warnings, the 11 unit and 6 Playwright tests, the build, the audit (nothing
  known in the npm packages any more), the tracker's image built and `/next/` in a browser under its policy

### 0.25.4 (not built yet)

*The TODO point: "0.25.4: the Watch page (`/next/#/watch/<token>`): the live updates with the old reconnect rules,
the numbers, the people, the hints, the feed, the person and player dialogs, the message for a link that is gone;
compared with the old page in screenshots".*

- [x] `/next/#/watch/<token>` (`web/src/routes/watch/[token]/+page.svelte`) as the old `WatchApp`: the headline
  (the mark and the word in the brand's gradient, shrunk together where the page is narrower), the theme picker, the
  top card (the session's name, its progress, a pill for reconnecting, finished, live or server offline), the
  Overview's tiles, the players, the hints (in two lines each under 700 px) and the feed below them without its
  position and hide buttons; the person's and the slot's panel read-only; *Loading…* and the message for a link that
  is gone; a token that can't be one goes to the first page
- [x] Live as `api/WatchRepository.kt` (`web/src/lib/watch/watch.svelte.ts`): `GET /api/watch/<token>/state` first
  (404: gone), then the stream (`EventSource`, its `state` events); a summary is shown only where it replaces the one
  shown (`Summary.replaces`); a dropped stream waits `retryDelay(failures)`, asks the state (404: gone) and opens
  again, the failures counted from 0 again once it is open; the times move on every 30 seconds and with every change.
  The paths are the origin's, not under `/next/`
- [x] The model and the logic from Kotlin: the summary, a slot's detail and the ranges decoded by `ApiJson` in
  `shared-js` (`Watch.kt`: its defaults filled in and unknown keys passed by as the old app does, so the web app has
  no copy of them; the old app reads the same JSON with the same model), handed over as exported views with their
  colours as CSS (`var(--c-ok)`, a name's hue as `var(--c-hue-N)`) and their icons by name: the tiles, the people's
  cards and slot rows, the pills (the logic's warning framed), the bars, the facts, the hints, the feed's lines, a
  person's and a slot's panel. The old app's dashboard logic that lived only in `webApp/` copied into
  `shared/.../web/dashboard/` (`Overview.kt`, `People.kt`, `Hints.kt`, `Feed.kt`: the tiles, the grid's and the
  masonry's columns, the people's order, the pills, the bars, the hints' filters, the feed's lines, the live events);
  `webApp/` unchanged. `rangePath` in `web/Requests.kt` (the old app's `loadRange` path)
- [x] The texts' library groups as `Texts` has them by name: `frame`, `dashboard`, `feed`, `dialogs` and `watch`
  beside `common`, `account` and `next`, with the language's `number`, `decimal`, `duration`, `age`, `ago`, `clock`
  and `date` (`TextsJs.kt`; the clock and the date as the old app's browser code writes them, `Browser.kt`); the web
  app takes the library's own type for them (`shared.ts`), no hand-written copy
- [x] The windowed lists by the shared `WindowedList` (`WindowedListJs`): the feed (at most 520 px), a person's
  activity and a slot's checks and items by ranges under the link's path, rows near what is shown loaded and drawn,
  measured heights kept, rows that come in live on top keeping the list where it is shown
- [x] New parts in `web/src/lib/ui/` as the old `ui/` has them: `Avatar`, `Dot`, `GameChip` (the initials: the
  games' icons need a login, so the old page showed none either), `HoverRow` (a click that ends a text selection
  opens nothing), `LabeledBar`, `TwoColumns`, `WindowedColumn`; `InfoTip` with an option's choices, `Dialog` with its
  own head and a back button. The page's parts in `web/src/lib/dashboard/`
- [x] Left for later: the slot panel's Map tab says the new app is being built (the maps are 0.25.6); the wide tip
  has no copy button yet
- [x] Tests: `shared` `DashboardTest` (the grid, the masonry, the people's order, the slot names, the pills, the
  bars, the hints' filters, the feed's lines, the live events, the tiles), `shared-js` `WatchTest` (JS: the texts,
  the decoders, the views, the paths, the waits, the windowed list) and `WatchFixturesTest` (JVM: the e2e fixtures
  decode with ApiJson and with no unknown key), Vitest `watch.test.ts` (the repository with a made-up server, stream
  and timers: the first state, a gone link, the replace rule, a drop, the wait, the state and the stream anew, longer
  waits in a row, gone during a wait, stopped), Playwright `e2e/watch.test.ts` (the page against fixtures of made-up
  people: the session, the numbers, the people, the hints, the feed, a pushed state, both panels, a gone link, the
  theme and the mode after a reload, no console error)
- [x] Compose trims a text's line height above its first line and below its last (`LineHeightStyle`'s `Trim.Both`):
  `app.css` does the same with `text-box: trim-both text` on what holds only text (on a box of boxes it would cut a
  chip's line to its text's height). The overview's tiles, the hints and the feed now stand where the old page has
  them; a person's card is still a few pixels taller (the bars' rows)
- [x] The image's Gradle stage gets `web/e2e/fixtures/`: `WatchFixturesTest` reads them, and the build stopped
  without them
- [x] Checked: the Gradle tests, svelte-check without warnings, the 20 unit and 11 Playwright tests, the build, the
  tracker's image; the old page (`/#/watch/`) and the new one (`/next/#/watch/`) side by side in screenshots with the
  same made-up server, dark and light. Not yet compared: the two panels (the old page's are drawn on its canvas)

### 0.25.5 (built on 2026-12-16)

*The TODO point: "0.25.5: login (two-factor, sign-up, a forgotten password, the single sign-on and command line
links, the login problem), the header, Home and Settings".*

- [x] The login (`web/src/lib/login/`) as the old `index.html`, `page.js` and `page.css`: its forms (login, code,
  setup, recovery codes, sign-up, password, forgotten password, its address, sent, reset, gone, set) as real
  `<form>`s with their `autocomplete` and constraints, the password fields' eye, the language chooser (`ap-language`
  kept, its cookie for the server), the provider's link, the forgotten password's link when the server offers it.
  `login.svelte.ts` runs them as `page.js` does: the same requests and bodies (by the library's encoders), the same
  messages (too many attempts, the server's words, the status, unreachable), a refused new password back in its
  field, the links (`#/invite/`, `#/login/`, `#/reset/`) taken at once and out of the address bar, the provider's
  problem from its cookie (cleared after), a link opened while the login shows
- [x] The logged-in frame (`web/src/routes/(app)/+layout.svelte`, `lib/app/`) as `TrackerApp`: `/api/me` first,
  the sessions every 30 seconds while the page shows (`app.svelte.ts`); 401 or 403 the login (401 forgets this
  browser's settings, 403 says why), the server away says so and is asked again after 5 seconds, a 401
  `NOT_LOGGED_IN` of any request shows the login once (LoginWatch); the account's language, theme (an account
  without one takes this browser's) and font, the time zone told; the login, invitation and reset links out of the
  address bar while logged in, their notes; Home's forwarding (`homeTarget`, arriving); the logout once at a time,
  its failure under the top card; *Log out to reset*. The headline goes home on a click
- [x] The top card (`Hero.svelte`) without a session's summary: the session switch (`SearchableSelect`, new in
  `lib/ui/` as the old `ui/` has it), its line, the mode (saved for the account), the panel with the new session's
  bubble, Your account, the logout; stacked under 600 px. The sessions' page (`Home.svelte`) as `SessionPicker`
- [x] Your account (`web/src/lib/account/`) as `Settings.kt`, `OwnAccount.kt`, `TwoFactor.kt` (the QR code drawn
  from its rows, black on white), `Appearance.kt` (the theme cards in their own palettes), `BridgeKeys.kt` and
  `ConfirmEmailView`; the password in the login's frame (`PasswordChange.svelte`). New in `lib/ui/`: `Mono`,
  `CopyTextButton`
- [x] Routes: SvelteKit's hash router mounts `(app)/+page.svelte` and `(app)/[...rest]/+page.svelte`, which draw
  the page of shared's `Route.parse` of the hash (`Routed.svelte`), so every old link opens the same page. The
  dashboard, the spoiler log and the panel say they are being built (0.25.6 and on); the Watch page needs no login
- [x] From Kotlin: `shared/.../i18n/LoginTexts.kt` (the login page's words, `Texts.login`), `shared/.../web/Account.kt`
  (the frame's, the top card's, the sessions' page's and the account's logic, copied from `webApp/`),
  `Router.kt`'s `loginProblemLink`; `shared-js` `App.kt` (the route, the decoders, the requests' bodies, the
  refusals' words, the views) and `TextsJs.kt` (`login`, `sessions`, `panel`, all of `frame` and `account`)
- [x] Server: `GET /api/login/oidc?to=next` comes back to `/next/` (`LoginReturn`: `/` or `/next/` only, carried in
  the state's cookie after a `.`); nothing else changed. `nextPagePolicy` needs no change: the forms send by
  `fetch`, the QR code is the page's own SVG
- [x] Tests: `shared` `AccountTest`, `shared-js` `AppTest` (JS) and `AppFixturesTest` (JVM:
  the new fixtures strict), `server` `LoginReturnTest`, Vitest `app.test.ts`, `login.test.ts`, `account.test.ts`,
  Playwright `login.test.ts`, `home.test.ts`, `settings.test.ts` (with `e2e/server.ts`); `kit.test.ts`'s first page
  is the login now
- [x] Left for later: the top card's session summary (its pills, the feed's button, the progress) comes with the
  dashboard (0.25.6); the letters' change when the font changes (`Themes.changedByHand`) is not there
- [x] As the old app, a reload without a login forgets the language picked on the login page: its 401 at the
  start resets the local settings before the login form reads them (`TrackerRepository`); the test says so now
- [x] Side by side with the old app (the same made-up server, dark and light): the login, the sessions' page and
  Your account. Made like the old: the login's card 340 px wide inside its padding and its buttons' words in
  their middle, the top card's buttons 12 px apart (8 when stacked), the deletion's list as wide as the old one
- [x] Checked: the Gradle tests (`:shared`, `:shared-js`, `:server` with `LoginReturnTest`), svelte-check without
  warnings, the 44 unit and 44 Playwright tests, the build, the tracker's image; on the image's tracker `/next/`
  shows the login under its policy, and a made-up name's login gets the server's refusal in the page's language

### 0.25.6 (built on 2026-12-16)

*The TODO point: "0.25.6: a session's dashboard with the maps (the generated map, the pack's map and item grid)".
Both parts are in (the dashboard, then the maps): the point is done.*

- [x] The dashboard (`web/src/lib/dashboard/Dashboard.svelte`, at `#/<id>` by `Routed.svelte`) as `TrackerApp` at a
  dashboard: the notices, the finish banner (`FinishBanner.svelte`, its own one-second clock; *End now* and *Cancel*
  by `finishPath`, a refusal below it; *Spoiler log* to `#/<id>/spoiler`, still being built), the tiles beside *Your
  connection* (`Stats` filling the row's height) or below it, the players, the hints and the feed beside them
  (as tall as they are, at least 420 px), right after the players or at the very end (`dashboardLayout`). Nothing
  shows until the summary is there, as in the old app
- [x] The session's live data (`web/src/lib/session/session.svelte.ts`) as `TrackerRepository` with a session
  selected: `/state`, `/connection` and `/files` beside the stream, `replaces`, `reloadsConnection` (the players'
  count or the end changed: the connection and the sessions' list again), a dropped stream checks the login, waits
  `retryDelay` and opens only the stream again while someone is logged in, the connection again once it is back.
  The frame (`(app)/+layout.svelte`) keeps one for the session selected, stopped when another or none is; the top
  card and the dashboard share it (`frame().session`)
- [x] The top card (`Hero.svelte`) with the session's summary: its lines (`heroSummary`, one a line when stacked),
  the spoiler log's, the game server's and the logic's pills, the feed's button, the progress number and bar
- [x] *Your connection* (`Connection.svelte`, `BridgePart.svelte`) as `Connection.kt`; new in `lib/ui/`:
  `CopyIconButton` (`copying.svelte.ts`), `MonoLine` (one line, cut before its last ten letters), `Segments`
  (`SegmentedChoice`). Downloads are links (`<a download>`), not script
- [x] The feed's place and whether it shows, the bridge folded (`dashboard/settings.svelte.ts`), under the old keys;
  a logout forgets them. The feed's heading has the place's choice (wide pages only) and its hide button
- [x] A slot's panel: the available-by choice (`PUT …/available-by`, shown at once, the detail again after);
  `logicRunning` from the summary for the person's and the slot's panels (the share link still takes it as running);
  the Map tab held `lib/maps/MapPlaceholder.svelte` in the map's place until part two (gone now). `SessionSource`
  (`dashboard/source.ts`) is what the panels and the feed ask, a share link's repository or a session's
- [x] From Kotlin: `shared/.../web/dashboard/Session.kt` (the layout, the top card's summary, the notices, the
  finish banner, *Your connection*'s slot, notes and parts, the bridge's rows, checks and tip, copied from
  `webApp/`); `shared-js` `Session.kt`, `SummaryJs.logicRunning`, `finishesAt` and `reloadsConnection`,
  `PlayerDetailJs.availableBy` and `availableByChangeable`, `TextsJs` `finish` and `connection` and the feed's and
  the dashboard's new words
- [x] Tests: `shared` `SessionDashboardTest`, `shared-js` `SessionTest` (JS) and `DashboardFixturesTest` (JVM: the
  new fixtures strict), Vitest `session.test.ts`, Playwright `dashboard.test.ts` (the made-up server has a
  session's routes and the bridge's downloads now; its stream ends after each state); `home.test.ts` opens a
  dashboard now
- [x] The pinned feed (`dashboard/FloatingFeed.svelte`) as `FloatingFeed`: the pin in the feed's heading on every
  width (before the place's choice, accent while pinned), the window over the dashboard (unless the feed is hidden
  there), the panel, a spoiler log and *Your account* (`floatingFeedOn`), bottom right until it is moved by its head
  (pointer events, kept at the drag's end), folded to its head, kept inside the window (`floatingPlace`);
  `ap-feed-pinned`, `ap-feed-folded`, `ap-feed-at` (`x,y` in whole pixels) read and written as the old app does. The
  feed's filters and list are `FeedBody.svelte` now, shared by both. Pinned, the feed is out of the dashboard's
  layout (`feedDocked`)
- [x] The games' uploaded icons (`app/gameicons.svelte.ts`) as `GameIconImages`: `GET /api/gameicons` once someone
  is logged in (again only after an asking that failed; forgotten at a logout), given through the frame's context;
  `GameChip` takes `game` (and `dimmed`, a locked slot's picture grey and faded) and shows the picture, its initials
  where there is none or it doesn't load; the feed's lines have their slot's icon and keep its room once any game has
  one (`FeedEventJs.slot`, `SlotJs.game`). The paths are the origin's (`/api/gameicons/…`, the server's are relative
  to the old page). The share link's page has no context: initials, as the old one
- [x] The players' *Watchers* card (`dashboard/WatchersSection.svelte`, `watchers.svelte.ts`) as `WatchersSection`
  for role `player` at the dashboard's end: the watchers and the accounts to add, adding by name or a new address
  (an invitation), taking one away after a question, the share link (on since when and by whom, a new one shown
  once with its copy button, turned off after a question; one at a time). Its address is the site's page without
  `next/` (`/#/watch/…`), not `Platform.pageUrl()`'s: a link goes to others and must keep working once the new app
  moves to `/`; whichever app is there opens it. From Kotlin:
  `shared/.../web/dashboard/Watchers.kt`, `shared-js` `Watchers.kt`, `TextsJs.people`; `SearchableSelect` takes a
  `width` and a `minHeight`
- [x] The user decided: *Your connection*'s fields stay monospace with the middle cut (`MonoLine`), as the old code
  meant, though the old app shows them in the normal font
- [x] Tests for these: `shared` `SessionDashboardTest` (the floating place, `ap-feed-at`, where it floats) and
  `WatchersTest`; `shared-js` `SessionTest`, `WatchersTest` (JS) and `DashboardFixturesTest` (the icons', watchers'
  and share link's fixtures); Vitest `gameicons.test.ts`, `watchers.test.ts`; Playwright: the pinned feed (pin,
  fold, move, kept after a reload, over *Your account*, unpin), the icons (a slot's chip, the feed's lines, the slot
  choice, a slot's panel; asked once), the Watchers card (add by name and by address, remove, a new link copied,
  turned off), the share link's page keeping the initials. The made-up server has the icon (an SVG), the watchers
  and the share link, kept as they change
- [x] Fixed: every `go()` (the top card's buttons, a session opened from the sessions' page; since 0.25.5) loaded the
  whole app again: it set `location.hash`, and SvelteKit's hash router takes a `popstate` it didn't start as a hash
  typed into the address bar (`location.reload()`). `go()` moves by `goto` now; found because the pinned feed was
  gone on *Your account*. Playwright: page to page and the browser's back with one load of the document
- [x] Made as the old after the side-by-side screenshots (the same made-up server, wide and narrow, dark and light,
  a person's and a slot's panel, a player's dashboard with the Watchers card, the pinned feed): the slot choice's
  game chip (`SlotChoiceJs`, `SearchableSelect`'s `chip`), the small buttons trimmed as Compose's text
  (`inline-block`, so app.css's `text-box` applies: the bridge's rows 3 px apart less), the top card's line keeping
  its two spaces around the dot. The made-up icon is an SVG, which the old app can't draw (initials there)
- [x] The maps (part two, `web/src/lib/maps/`) as the old `PackMap.kt`, `MapViewFrame.kt`, `WorldMap.kt`,
  `PackItemGrid.kt` and `PlayerDialog.kt`'s map: `SlotMap.svelte` in the slot panel's Map tab (the three views as
  the frame's tabs where the game's pack has maps, else the generated map alone; "Loading…" while the pack is asked
  for); `MapViewFrame` (the tabs, a strip, the frame, a foot, the line), `PackView` (the maps as chips or a
  dropdown, `StripRow`; *Follow* once the pack's logic was seen; the filter; the legend; the checks on no map,
  `UnplacedChecks` in a `FoldRow`, new in `lib/ui/`), `MapFrame` (zoom by the bar, the wheel, a pinch and a double
  click, a drag moves it, auto-fit, each map's view kept), `PackPicture` (the image by the browser, the squares by
  SVG, the place's note), `WorldMap` and `GeneratedView` (SVG lines and HTML panels, the pins, the connections
  besides the tree, the hover note), `PackItemGrid` / `ItemNode` / `ItemCells` (the layout's tree as HTML, the cells
  on a canvas each node, each image through its colour matrix, its text, the note fixed in the window)
- [x] The map larger than its panel (`MapWindow.svelte`): a modal over the whole window with `GameChip` 30, the
  name, the slot's heading and the mismatch banner; full screen by the page's Fullscreen API (`MapSizing`; leaving
  it by Esc keeps the window); its own buttons or Escape take it back. The item grid beside the large map or below
  it, by `itemsBesideMap`, with its button
- [x] The data: `SessionSource.pack` and `packLogic` (the session's repository: 404 none, 200 the map, else failed;
  `?items=true` while the grid shows). `maps.svelte.ts`: the Map tab's choices under the old keys (`ap-map-view`,
  `-follow`, `-autofit`, `-items`, `-links`, `ap-items-layout`; a logout forgets them), `SlotMapState` (the pack's
  answer, the logic and the one kept for the map a few seconds, the items' states kept, the chosen map, the filter,
  the views, the pins, the tabs), `poll` every 3 s (15 s without an answer), paused while the page is hidden, one
  loop for the panel and the window. The share link has neither: the generated map without the views' tabs
- [x] From Kotlin: `shared/.../web/MapDraw.kt` (the old app's drawing logic that lived only in `webApp/`: the sizes,
  the colours and their alpha, the inspect colour by theme, the views' choices and their keys, the notes' place, the
  strip's fit, the item grid's measures and place, the items' line), `shared-js` `Maps.kt` (the decoders, the views
  of a pack's map, the frame's view, the generated map's layout, the item grid's cells) and `TextsJs` (the maps' and
  the item grid's words, 1:1 by `Texts` name)
- [x] Tests for the maps: `shared` `MapDrawTest`, `shared-js` `MapsTest` (JS) and `MapFixturesTest` (JVM: the pack
  map, the pack's logic and the generated map's fixtures strict and fitting the slot), Vitest `maps/maps.test.ts`
  (the kept logic and its timer, the items kept, Follow, the polling's waits and the hidden page, the choices and
  their reset, the sizes with full screen) and `session.test.ts` (the pack's two requests), Playwright
  `e2e/maps.test.ts` (the squares' states, a place's checks, the filter and the legend, the other map, the checks on
  no map, zoom, a drag and the wheel, the three sizes, the views' tabs kept after a reload, a slot without a pack,
  the item grid and its note and layouts, a new logic picked up by the polling and none after the panel closed),
  `watch.test.ts` (the share link's generated map) and `dashboard.test.ts`. The made-up server has the pack routes
  and its pictures as PNGs built from bytes (`png()`); the kit shows `Segments` and `FoldRow`
- [x] Fixed after the maps' first run: a place's note went at a click (the frame took the pointer at once, and the
  picture lost it): the frame takes it once the pointer moved 3 px (Compose's touch slop), so a click keeps the note
  and a drag still moves the map. The drag's test moves it up: zoomed once, the map is as wide as the frame and kept
  inside it, as the old one. Compiled after renames: `packCssColour` (`WebCss.kt` has `cssColour`), the frame's and
  the item rect's `js()` (exported names clashed), the components' `state` prop as `mapState` inside (`$state`
  clashed with it), `WorldMap`'s `nodeEnd` snippet (a second `ends`)
- [x] Side by side with the old app (the same made-up server, dark): a slot's Map tab with the pack's map (the
  squares and their parts, the views, the map's chips, Follow, the filter, the zoom bar, the legend, the checks on no
  map, the item grid) and the generated map of a slot without a pack: the same
- [x] Checked: the Gradle tests (`:shared`, `:shared-js`), svelte-check without warnings, the 66 unit and 65
  Playwright tests, the build, the tracker's image; on the image's tracker `/next/` shows the login under its policy
  without console messages
- [x] Left for later: the letters' change when the font changes (`Themes.changedByHand`)

### 0.25.7 (built on 2026-12-16)

*The TODO point: "0.25.7: the spoiler and the Session-Management panel's read-only parts". The user's decision
(2026-12-16), asked where the panel's actions would be until they are built: "Note + old panel link": no action
buttons, one line at the panel's top saying changes are still made in the old panel, with a button opening it at the
same session.*

- [x] The spoiler log (`web/src/lib/spoiler/`, at `#/<id>/spoiler` and `#/manage/<id>/spoiler` by `Routed.svelte`)
  as `SpoilerView`: the head (back to the dashboard or the panel, `spoilerBack`), the tabs *Everything*,
  *Playthrough*, *Paths*, *Text* (`SpoilerJs.tabs`), the warning of a running session's log (`spoilerOpen`; one the
  list doesn't have counts as running; nothing asked while the sessions load) and its answer kept for the tab
  (`giveConsent`, the panel's button too). `SpoilerSettingsView` (folded rows), `SpoilerPlacementsView` and
  `SpoilerPathsView` (a range at a time, searched a moment after the last key, by slot: `SpoilerListing`),
  `PlaythroughView` (the spheres foldable, search and slot unfold what they leave, *Expand all* / *Collapse all*, a
  sphere's steps windowed), `FullLog` (the lines by ranges, the server's search a moment after the last key, its
  findings from the line shown on, stepped round by the arrows or Enter and Shift+Enter, marked; an answer to an
  older search dropped), `StepRow` (two lines on a phone), `SlotTag`. State in `spoiler.svelte.ts`
- [x] The panel, read-only (`web/src/lib/manage/`, at `#/manage` and `#/manage/<id>`) as `AdminView`: the head
  (back, the title by part), `OldPanelNote` (the line and the old panel's link at the same page: `oldPanelUrl`, the
  site's address without `next/`, a full load), the framed session space with the switch (`managePage`: the picked
  running session or the newest; `#/manage/new` goes there too, the new session's page isn't built), `SelectedSession`
  (`SessionState` with the overview's lines, the sentence, the dashboard's and the spoiler log's buttons, the
  spoiler log asking first; the game server's state, uptime, details, the gateway's problem and why it gave up),
  `PeopleSection` (the pills, `PersonPanel` read-only with the session's state for the numbers, the share link's
  line), `SlotsSection` (the slot's players, *Open to all* and *Hosted* as greyed checks), `SpoilerRunSection`,
  `LogicSection` (the mismatches every 15 s), `MinecraftSection`, `PatchFilesSection` (downloads as links),
  `LogSection` (the tabs as `PanelLogs`, each section putting its own while its viewer may read it; `LogView` newest
  on top, searchable, windowed). `SupportedSession` for support (the card, `SpoilerRunSection` by `support/`,
  `WatchersSection` with `readonly`). `PastSessions` below the frame with the overview's dialog and the spoiler log
- [x] The data (`manage.svelte.ts`) as `AdminCache`, `AdminRepository` and the sections' loops: `api/manage` every
  15 s (`ManageOverview`, `pollWait`: paused while the page is hidden), the running sessions' views loaded ahead and
  the gone ones let go (`ManageCache`), a session's game server over `…/manage/stream` (`state`, `log`,
  `unreachable`) while it is shown, kept for a switch back, the people, the files, the spoiler log's run, the logic
  and the Minecraft servers every 3 s (60 s while there is none) with their logs as they grow
- [x] The frame asks for the sessions again when the panel opens or closes (`adminOpen`, as `TrackerApp`), not at
  the first page
- [x] New in `lib/ui/`: `LogView` (`ui/LogView.kt`: newest on top, windowed, its search counted and stepped,
  marked, the gateway's lines in the accent), `FindingSteps`, `MarkedText`; `WindowedColumn` draws long `items`
  windowed too (`windowed`, `key`; rows coming in on top keep the ones shown) and shows a row on top
  (`scrollToRow`, `firstShown`); `FoldRow`'s content spaced as the old row's. All on the kit page with `SlotTag`.
  `Building.svelte` and `NextTexts.building` are gone
- [x] From Kotlin: `shared/.../web/spoiler/SpoilerViews.kt` and `shared/.../web/manage/Panel.kt` (the old app's
  spoiler and panel logic that lived only in `webApp/`, copied: the tabs, the paths, the search's count, the
  playthrough's spheres and steps, the panel's page, the switch's lines, the game server's block, the logs' merging
  and search, the people's and slots' lines, the sections' state lines, the finished sessions' lines and overview);
  `shared-js` `Spoiler.kt` and `Manage.kt`; `TextsJs` `spoiler`, `sessionAdmin` (the read-only part), `tips`, and
  the panel's, dialogs' and frame's new words. The note's two lines are new in `NextTexts` (English, German)
- [x] Tests: `shared` `SpoilerViewsTest` and `PanelTest`; `shared-js` `SpoilerTest` and `ManageTest` (JS) and
  `ManageFixturesTest` (JVM: the new fixtures strict); `ExportsTest` without `building`; Vitest
  `spoiler/spoiler.test.ts` (the warning and its answer, the outline and settings and their failures, a list's
  search and slot, the log's ranges and search, an older answer dropped) and `manage/manage.test.ts` (the 15 s
  polling and the hidden page, the stream's events, the cache, the people and files, the sections' loops, the
  Administrator's logs, the tabs' order); Playwright `spoiler.test.ts` (the views, the playthrough, the paths, the
  text and its search, the warning, back without a reload) and `manage.test.ts` (the note and its link, as
  Session-Manager, Administrator and support, the switch, the game server given up, people and slots, the logs' tabs
  and search, the finished sessions, the spoiler log's question, no action button anywhere, the dashboard and back
  without a reload); `home.test.ts` sees the panel. The made-up server has the spoiler log's and the panel's routes
  and the game server's stream
- [x] Bug (the user, 2026-12-16: "light/dark theme switch is lagging on sidequest session"): measured in the user's
  browser on that session's dashboard (only the page's `data-mode` switched, nothing saved): some 4,300 elements, 830
  of them fading their colours for `--fade` (300 ms) each; a switch took a 36 to 43 ms style pass and then dropped
  7 to 9 frames (up to 67 ms). Without the fades: one 20 ms pass and none dropped; only the cards fading: still 5 to
  7; one view transition: 1 or 2 slow frames at the click (50 to 200 ms), then smooth. Asked: the user chose
  *"Whole-page cross-fade"* over an instant switch. `theme-head.js` `change()` paints a change of the theme, the
  mode or the font inside `document.startViewTransition` with `theme-change` on `<html>` (app.css: `--fade: 0ms`
  meanwhile, the root's cross-fade 300 ms); a change while one waits for its picture joins it (a login sets the
  theme, then the font), a skipped one's `ready` is caught, the class goes once the last one is through; with
  reduced motion or without view transitions painted at once as before; the first paint at load stays at once.
  Tests: `theme-head.test.ts` (5 new), Playwright `home.test.ts` (the fades off while the new picture is painted,
  back to 0.3 s after)
- [x] Fixed after the first run: `Manage.kt` without `decimal`'s import; `ManageTest`'s finished session without
  `createdAt` (3 rows, not 4); `slot` as a prop name (`SlotTag`, `SearchAndFilter`: Svelte keeps the attribute
  for itself; `name`, `chosen` now, the kit page too); `manage.test.ts` looked for the finished session's percentage
  inside the overview's body, where the old dialog has it in its head (now: the dialog)
- [x] Side by side with the old app (the same made-up server, dark): the spoiler log's *Everything*, *Playthrough*
  and *Paths*, the panel as a Session-Manager with the finished sessions: the same but for the actions. Made as the
  old after it: the spoiler log's run's pill right after its line (the line took the row), the steps' `@` column
  5 px to the left (the item's padding inside its share of the row, as Compose's weight has it), the spheres'
  pills 10 px apart (FoldRow's spacing). Kept: the log's lines and the files' names in monospace, as the old code
  asks (the old app has no monospace font: the user's decision of 0.25.6)
- [x] At a phone's width (390 px), the user asked ("Then try phone now"), side by side with the old app: the spoiler
  log (*Everything*, *Playthrough*), the panel, a session's dashboard. Found and fixed:
  - the headline (`dashboard/Headline.svelte`, since 0.25.5) cut off at the top on every page: its height came from
    the row's, and the row was stretched to its height, so the measuring shrank both to 0 and the drawing hung over
    the top; the row keeps its own height (`align-items: flex-start`), the 4 px padding on top of the shrunk height
    (`content-box`). Playwright `home.test.ts`: the headline whole at 390 px, above the top card
  - the headline's glow on a phone: a soft square around the word, where the old one hugs the letters. Compose's
    text shadow is in the screen's pixels (offset 4, blur radius 18), so on a 3x screen it is a third as wide; the
    drop shadow is divided by `--dpr` now (`devicePixelRatio`, again at a resize). Seen in close-ups at 1x and 3x
    (the same at 1x before and after; a text shadow on a copy behind the word was tried, as wide)
  - `ui/Section.svelte`: a subtitle longer than the line widened the page (the titles kept their whole width,
    subtitle included; 543 px on the spoiler log); only the title counts now (as `Surfaces.kt` measures it), the
    subtitle ends in "…", the titles take what the actions leave. On the dashboard too
  - the placements' and paths' search on a phone: the field on a line of its own, the slot's dropdown below it at
    its own width (the old `SearchAndFilter` in the section's column); the playthrough's wraps the same way
  - Kept as they are: a running spoiler log's pill beside its wrapped line (the old app's empty there), the
    dashboard's and spoiler log's buttons on the right (with no actions beside them, as the old row puts them)
- [x] Checked: the Gradle tests (`:shared`, `:shared-js`), svelte-check without warnings, the 90 unit and 80
  Playwright tests, the build, the tracker's image
- [ ] Left for later (0.25.8 and on): every action of the panel (finish, reopen, keep, delete, the game server's
  start, stop and restart, the console, people's parts and adding them, the slots' editor, *Hosted*, the share
  link's changes, the spoiler log's and the logic's retry, the Minecraft servers' buttons), cheats, the Blocked
  check, a new session, the Administrator pages

### 0.25.8 (built on 2026-12-16)

*The TODO point: "0.25.8 and on: the Administrator pages, a new session, cheats, the logic, Minecraft, the Blocked
check with its picture". The user's choice (2026-12-16), asked what 0.25.8 should bring: "Panel actions + cheats +
Blocked", everything a Session-Manager does during a run; the Administrator pages and a new session after it.*

- [x] The panel's actions (`web/src/lib/manage/`, state in `actions.svelte.ts`: `SessionActions`, `ConsoleHistory`,
  `PastActions`, `SlotSaving`), the same requests, bodies, questions (`ui/Confirm.svelte`, Fields.kt's), busy states,
  problems and rights as the old panel: `SessionState` (pause or end asked first, end now, cancel, reopen while it
  can be, delete asked first, the automatic deletion asked first, *Keep running* for Administrators; after an action
  the view and the panel's list again), the game server's start, stop and restart (stop and restart asked first),
  `ConsoleSection` (Send or Enter, the arrows through what was sent), `PeopleSection` and `PersonPanel` (adding by
  account or address with the role and its tip, *Make <role>*, *Remove* or *Only player* asked first; the share link
  as `dashboard/ShareLinkPart.svelte`, shared with the Watchers card), `SlotEditor` (players by `ui/PlayerPicker`
  with invitations, *Open to all*, *Hosted* asked once on and twice off, a save that takes a slot from someone red and
  asked first), the spoiler log's *Try again*, the logic's *Build again*, the Minecraft servers' buttons with a problem
  per slot, `PastSessions`' reopen, automatic deletion and delete. Support's Watchers card can be changed now.
  `OldPanelNote` and its texts are gone; `NextTexts` stays, empty, for the new app's own words
- [x] The cheats (`manage/cheats/`: `CheatSection`, `PickList`, `CheatLog`, `SwitchChip`, `CheatState`) as
  `AdminCheats.kt`, in the Session-Manager's view (a hint's next copy once the spoiler log has its playthrough) and
  support's (their own path, their spoiler log's button asked first): every action, by name or by location IDs, the
  slot's names every 5 s while *available* is on, the view every 10 s until every check is done, the outcome, the log
  with a cheat for several unfolded
- [x] The Blocked check (`manage/blocked/`: `BlockedSection`, `BlockedPicture`, `BlockedRow`, `BlockedWindow`,
  `BlockedState`) as `BlockedSection.kt` and `BlockedPictureView.kt`, while the session isn't finished, support's
  too: asked first once per tab while it runs, a full lookup answered 202 asked again every 2 s, the picture from
  `:shared`'s layout (SVG for frames, lines and pills, the text in HTML), zoom, moving, over the whole window, the
  text view, a kept box's checks released after a question (then the slot's details, then the lookup with the
  picture's size kept)
- [x] From Kotlin: `shared/.../web/manage/Actions.kt`, `Cheats.kt`, `Blocked.kt`, `web/BlockedPictureView.kt` (what
  lived only in `webApp/`, copied); `shared-js` `Manage.kt` (the actions), `Cheats.kt`, `Blocked.kt` with their texts
- [x] Tests: `shared` `ActionsTest`, `CheatsTest`, `BlockedTest`, `BlockedPictureViewTest`; `shared-js` `ManageTest`,
  `CheatsTest`, `BlockedTest` (JS), `ManageFixturesTest` and `BlockedFixturesTest` (JVM: the new fixtures strict);
  Vitest `manage/actions.test.ts`, `cheats/cheats.test.ts`, `blocked/blocked.test.ts`; Playwright
  `manage-actions.test.ts`, `cheats.test.ts`, `blocked.test.ts` (each request's method, path and body, cancel sends
  nothing, busy, a refusal's message, the rights) and two kit tests. The made-up server takes more routes from another
  module (`use()`, `server-blocked.ts`) and holds an answer for the busy states (`hold()`)
- [x] Fixed after the first run: two Kotlin test names with `:`; Kotlin's `String?` is `string | null | undefined`
  in TypeScript (`!= null` where it said `!== null`); two texts asked for on `sessionAdmin` live on the Blocked
  check's own texts (`blockedTexts`); `Confirm`'s key listener set in code (a group with a listener warned)
- [x] Found by the tests: *Keep* on a finished session deleted it. The question's Yes read what was asked after the
  question was gone (`{@const ask}` follows `pending`, which it had just cleared), so it fell back to delete; it is
  read first now
- [x] Found by the tests: Escape closing the cheats' action list broke the page (SvelteKit's error page). The
  button got the focus back, its tip showed during the list's closing, and the browser refused it
  (`showPopover`: "Invalid to show a popover during another show operation"). `ui/popup.ts` `showPopup` tries again
  a frame later; `Tip`, `InfoTip` and `LockBadge` use it
- [x] Side by side with the old app (the same made-up server, dark, 1400 px): the panel as Session-Manager and as
  support, the cheats, the Blocked check asked and its picture for a check (the boxes, routed lines, pills and the
  summary line: the same). Made as the old after it: `ui/Button.svelte` a block, not a flex box (its text's line
  wasn't trimmed: 34 px against 31, on every page since 0.25.3); a finished session's row up to its buttons (its arrow
  just before them). The games' icons in the slots' choices differ only by the made-up icon (an SVG, which the old
  app can't draw: it shows the initials)
- [x] Checked: the Gradle tests (`:shared`, `:shared-js`), svelte-check without warnings, the 113 unit and 106
  Playwright tests, the build, the tracker's image
- [ ] Left for later (0.25.9 and on): a new session (and the switch's *New session* button), the Administrator
  sections; the detail picker's tip without each option's meaning (`Tip` has no options); the picture draws
  everything (no culling); the old player picker ignored a reopening click right after closing

### 0.25.9 (built on 2026-12-17)

*The TODO point: "0.25.9 and on: the Administrator pages (users, APWorlds, game icons, tracker packs, versions), a
new session". The user's choice (2026-12-17), asked what 0.25.9 should bring: "Everything", both in one version, so
the new panel has everything the old one has and only the switch is left.*

- [x] A new session (`manage/new/`: `NewSessionSection`, `CreateForm`, `SlotRow`, `LockSwitch`, `YamlChip`,
  `Generating`, `GenerationLog`, `GenerationError`; state in `newsession.svelte.ts`) as `NewSession.kt` and
  `GenerationViews.kt`: the switch's *New session* (`ui/PageButton`, breathing while none runs), `#/manage/new` as
  its own page (`managePage` keeps `+new`), the ID suggested and checked as typed, the YAMLs inspected as they come
  (refused, waiting for an APWorld), removed after a question, the slots' players picked or invited, *Open to all*,
  *Hosted* asked first, the locks with the slider of how many start open (`ui/StepSlider`), the options, an
  Administrator's seed from elsewhere; the generation's steps, stage, work and log, cancel, after a reload, a failed
  one's log to read and download (`app/download.ts`), then the overview again and the new session's page
- [x] The Administrator's sections (`manage/admin/`: `AdminHeading`, `AdminSections`, `UsersSection`,
  `SettingsRow`, `UserPanel`, `OwnLimit`, `AccountActions`, `ApworldsSection`, `UploadPills`, `GameIconsSection`,
  `TrackerPacksSection`, `PackCard`, `VersionsSection`; state in `admin.svelte.ts`) as `AdminUsers.kt`,
  `AdminApworlds.kt`, `AdminGameIcons.kt` and `AdminTrackerPacks.kt`: the same requests and bodies (uploads as JSON
  with base64, APWorlds in the old batches, each replacement asked one by one, a fully good upload's pills gone after
  10 s), a game icon larger than 128 px made smaller in the browser (`images.ts`), the page's game chips told; only
  for Administrators, nobody else sends a request there. New ui parts: `NumberField`, `FilePicker` with `files.ts`
  (the browser's file picker with an ID per kind, else a hidden input), `AvatarPill`
- [x] From Kotlin: `shared/.../web/manage/admin/Users.kt`, `Apworlds.kt`, `Packs.kt`,
  `web/manage/newsession/NewSession.kt` (what lived only in `webApp/`, copied); `shared-js` `Admin.kt`,
  `NewSession.kt` with their own texts (`adminTexts`, `newSessionTexts`, `newSessionTips`)
- [x] Tests: `shared` `AdminSectionsTest`, `NewSessionTest`; `shared-js` `AdminTest`, `NewSessionTest` (JS),
  `AdminFixturesTest`, `NewSessionFixturesTest` (JVM: the new fixtures strict), `ExportsTest`'s texts; Vitest
  `admin/admin.test.ts`, `new/newsession.test.ts` (145 unit tests in all); Playwright `admin.test.ts` (15) and
  `new-session.test.ts` (13), each request's method, path and body, uploads through the file dialog, cancel sends
  nothing, the rights (134 in all)
- [x] Fixed after the first run: two private `code` properties in two exported files (Kotlin/JS refuses the same
  exported name: the lock's is `lockCode`); a Kotlin `ReleaseView?` read as `undefined` in TypeScript (`?? null`); a
  start time read once (`untrack`); a unit test that read the list asked for after an upload instead of the upload; a
  browser test that clicked the breathing *New session* (it holds still under reduced motion)
- [x] Side by side with the old app (the same made-up server, dark, 1400 px), measured down pixel columns (the old app
  is a canvas): the Administrator's sections and the new session's form, with two YAMLs, and with none running. Made
  as the old after it: `ui/TextField` on the font's own line (the old field has no line height: 29 px, not 32; every
  field without a height of its own); `ui/PageButton` exactly 34 px with its text at the top as Compose's; the
  panel's frame draws its border inside (an inset shadow), as Compose's takes no room; the new session's check boxes
  without a text line of their wrapper (4 px each), a slot's lines as tall as the old. Left: *General* and the
  Archipelago card's chip rows round half a pixel differently (2 px at the page's end), the slots' *Open to all* and
  *Hosted* 1 px higher; the made-up icon (an SVG, which the old app can't draw: it shows the initials)
- [x] Checked: the Gradle tests (`:shared`, `:shared-js`), svelte-check without warnings, the 145 unit and 134
  Playwright tests, the build, the tracker's image
- [ ] Not compared yet: the new session's generation and its log, the account panel and the questions, a phone's
  width and the light theme (before the switch, 0.25.10)

### 0.25.10 (built on 2026-12-17)
The switch (the user agreed on 2026-12-17: the old app archived first, deleted later).
- [x] The tracker serves `web/build` at `/` (`WebApp.kt`, in `NextApp.kt`'s place): `_app/immutable/` a year,
  everything else revalidated (`index.html`, `sw.js`, the manifest, the icons, `shared/`), `.br`/`.gz` as they are,
  the manifest as `application/manifest+json`; `/next` and everything below it redirect to `/`; `/fonts/<file>` from
  `shared/fonts/` when the build's `fonts/` hasn't it (the bridge's `BridgeFont` path). One setting, `webDir`
  (`WEB_DIR`, the image's `/app/web`); live's compose and `.env` set neither variable (looked at, names only)
- [x] `Hardening.kt`: the old `PAGE_POLICY` with `wasm-unsafe-eval` gone, every page `pagePolicy(hashes)` from the
  served `index.html`, `/api` and `/bridge` the same without hashes (`isApi`); `LoginRoutes.kt` without `?to=next`
  (`LoginReturn` gone, the provider's way back always `/#/…`)
- [x] The build: `settings.gradle.kts` without `:webApp`, `server/build.gradle.kts`'s `run` without it,
  `kotlin.Dockerfile` without its stage (the node stage checks `build/sw.js` and `build/manifest.webmanifest`),
  `.dockerignore`, `docker-compose.web.yml` (`./web/build`), `scripts/demo.sh` (`DEMO_IMAGES` builds the new app),
  `measure.sh` (the files from `index.html`, the first screen by `[data-testid=session]`), `audit.sh`
  (`:shared-js jsRuntimeClasspath`), the README, `DEVELOPMENT.md`, `OPERATIONS.md`; `kotlin-js-store/` kept (JS and
  `:shared`'s `wasmJs`, which stays until the deletion)
- [x] The themes' fonts moved to `shared-js/fonts/` (48 files and 25 licences), `themeFonts`, `FontsTest`,
  `scripts/fonts.py`
- [x] The web app at `/`: `paths.base` empty, Playwright at `/` (service workers blocked but where tested), the share
  link from the site's folder, the provider's link without `?to=next`; `static/manifest.webmanifest` and `icons/` as
  the old app's (no `id`: the same app), the head's tags (the manifest, `theme-color` per mode, which
  `theme-head.js` sets to the shown theme's, the home screen's tags, `apple-touch-icon`); `static/sw.js` at the old
  worker's address (`randogeddon-v3`, the other caches dropped, network first, only the app's own files, offline the
  kept copy, `_app/immutable/` stamped with their build and kept for two builds), registered on `load` from
  `app/worker.ts` (not in `vite dev`); `$app/env`, not `$app/environment` (SvelteKit 3)
- [x] Tests: `WebAppTest` (`NextAppTest` folded in), `HardeningTest`, `LoginReturnTest`; Vitest `sw.test.ts`,
  `app/worker.test.ts` (159 unit tests in all); Playwright `install.test.ts` (the manifest and icons, the head, the
  worker served, registered for `/`, the app's files kept, an offline reload; 138 in all)
- [x] Side by side with the old app (the 0.25.9 image) before the switch: the panel with the Administrator's sections
  and the new session at 390 px (dark) and at 1400 px (light): the same, the new page at most 28 px longer over
  3,500; the logs and the patch file's name in the monospace face the old canvas couldn't draw; the old
  Archipelago card's empty gaps and cut search field not taken over
- [x] Checked: the Gradle tests (`:shared`, `:shared-js`, `:server`, `:server:integrationTest`), svelte-check
  without warnings, the unit and Playwright tests, the build, the tracker's image
- [ ] Not compared: the new session's generation and its log, the account panel and the questions

### 0.25.11 (built on 2026-12-17)
The user's choice after 0.25.10 went live: "0.25.11 fix, then close" (Phase 25).
- [x] The new session's ID (`NewSessionSection.svelte`): the label, its tip and the field in a line of their own that
  never wraps (`.id-line`), the field `flex: 0 1 220px` and free to shrink, as the old app's `Row` with its
  `width(220.dp)` (Compose gives the last child what is left); the ID's problem still wraps below. At 390 px `General`
  starts at the old app's 425 px again (it was 24 px lower)
- [x] Tests: Playwright `new-session.test.ts` at 390 px (the field's middle at the label's, to its right, inside the
  page; 139 in all), svelte-check without warnings, 159 unit tests, the build

## Phase 26: Rewrite the Server (in progress)

*Started on 2026-12-18 (the user put it before what Phase 24 left, "because of build times and resources needed to
build the app"). Its decisions and open points are in [TODO.md](TODO.md).*

### 0.26.1 (built on 2026-12-18)
The user, 2026-12-18: "webApp can now be dropped", then "delete the old webApp".
- [x] `webApp/` deleted (86 files), with `shared/`'s `wasmJs` target, the root's Compose plugins, the version
  catalogue's Compose entries and `kotlinx-browser`, `kotlin-js-store/wasm/`, and 113 of the 500 components in
  `gradle/verification-metadata.xml` (`androidx.*` 46, `org.jetbrains.androidx.*` 16, `org.jetbrains.compose*` 36,
  Skiko 2, the Compose compiler and the Wasm standard libraries 5, the kotlinx Wasm builds and `kotlinx-browser` 7,
  Binaryen 1). Comments and docs name the old app as history; `MEASUREMENTS.md` keeps its numbers as the old app's
- [x] Tests: `:shared:jvmTest`, `:shared:jsTest`, `:shared-js` (JVM, JS, `assembleWeb`), `:server:test`,
  `:gateway:test` without a failure (Gradle sees the five modules, no `:webApp`); the web app's svelte-check without
  warnings, 159 unit tests, the build
- [ ] Not tried: whether Gradle still needs `-Xmx3g` and the Kotlin daemon `-Xmx4g` (sized with the Wasm compile);
  to see with `scripts/measure.sh --build`

### 0.26.2 (built on 2026-12-19)
The user, 2026-12-19: "yes, close it and start the Elixir foundation" (after the Python foundation, PR #85, was
closed unmerged: the gateway's main part goes Elixir).
- [x] `elixir/` (an umbrella: `core`, `gateway`; Elixir 1.20.5 on OTP 29.2; Bandit, Plug, Ecto SQL, Postgrex, the
  built-in `JSON`; Credo strict, Dialyzer, specs on public functions): the configuration (`application.yaml`'s
  variables, `DB_URL` as JDBC or `postgresql://`), the database (a pool of 3, the wait of 2 minutes in a starter
  process, three tries per transaction, every store the Kotlin gateway uses in plain SQL, the tunnel key's HMAC), the
  30 s settings cache, the internal API (the token in constant time before every path of the internal port, `version`,
  `versions`), the `ApiJson` rules, stdout logs as logback's; the version from `elixir/VERSION`
- [x] Differences from the Kotlin gateway, on purpose: a wrong token answers 401 on every path of the internal port;
  `MINECRAFT_TOKEN` equal to `INTERNAL_TOKEN` is ignored with a warning; the open counts are not dropped at start while
  the Kotlin gateway runs live on the same database
- [x] The contract samples moved to `contract/gateway/` (LF), read by `GatewayContractTest.kt` and the Elixir tests;
  `TunnelKeysTest.kt` got the HMAC's two vectors
- [x] `kotlin.Dockerfile`: the stage `elixir-tests`, which the gateway image's build waits for; `.dockerignore`,
  `.gitattributes`, `scripts/audit.sh` (osv-scanner reads `mix.lock`), DEVELOPMENT.md's section
- [x] `scripts/measure.sh`: the message that broke bash 5.2's parsing reworded; every project script passes `bash -n`
- [x] Checked after PR #86 (merged before its checks; the rest in PR #87, a draft until done): a SQL string with
  `(FORCE)` out of `~s(...)` (it broke the parse), `reraise` with the stacktrace and two functions less nested
  (Credo), `mix.lock`; the stage on `elixir:slim` by its moving tag alone (the user, 2026-12-20), with CA
  certificates for Hex; `copy_opts_to_assign` for the deprecated `builder_opts()`; `Database.rows/2`'s spec with nil;
  a `null` message is missing (`explicitNulls = false`); a broken `%` in the database's name refused (`URI.decode/1`
  no longer raises); ExUnit's `tmp/` ignored
- [x] The Repo's pool: Ecto puts its defaults (`pool_size: 10`) into the config before `init/2`, and they won over
  the stored options; the gateway would have opened 10 connections, its role allows 6. The stored options win now; a
  test's second pool gives its own login as `connect:`
- [x] Tests: `mix compile --warnings-as-errors`, `mix format --check-formatted`, `mix credo --strict`, `mix dialyzer`
  (0 errors), `mix test --warnings-as-errors` (`core` 36 with PostgreSQL 18, no connection refused; `gateway` 25),
  the stage `elixir-tests` built; `GatewayContractTest` and `TunnelKeysTest` pass
- [x] `scripts/measure.sh`: the Playwright digest without the two characters too many; the baseline of v0.26.1
  measured (build 563 s, tracker 131 MiB idle, gateway 834 MiB with two sessions, API medians 1.8 to 5.8 ms, first
  screen 575 ms) for the rewrite to be compared with
- [ ] Not tried: the Elixir gateway started as a program against a database (only its parts in the tests);
  `scripts/audit.sh` with `mix.lock` (at the publish)

### 0.26.2.1 (built on 2026-12-19)
The user, 2026-12-19: "merged" (#87); 0.26.2's publish stopped in the image build, before anything was published.
- [x] `kotlin.Dockerfile`: the build stage copies `contract/` (`:shared:jvmTest`'s input `gatewayContract` since
  0.26.2; Gradle: "Input file does not exist"). The checks of 0.26.2 ran the Kotlin tests by Gradle outside the
  image and built only the stage `elixir-tests`; the tag `v0.26.2` stays (a pushed tag isn't moved)
- [x] Tests: the image's stage `build` from an LF clone of the branch (every Kotlin test, `:shared:jvmTest` with the
  samples, both native images, the web files): built in 3 min 49 s
- [ ] Not tried: the whole publish (at the release)

### 0.26.2.2 (built on 2026-12-19)
The user, 2026-12-19: "merged" (#88); 0.26.2.1's publish stopped in the stage `elixir-tests`: Mix: "Expected
:version to be a valid Version, got: "0.26.2.1"". Nothing was published; the tags `v0.26.2` and `v0.26.2.1` stay.
- [x] `elixir/mix.exs` and the apps' own: `VERSION` in SemVer for Mix, a fourth part as build metadata (`0.26.2+1`,
  with `-SNAPSHOT` before it); `Randogeddon.Gateway.version/0` gives `VERSION` as it is written; tests for both
- [x] Tests: `docker compose build` of the tracker, the gateway and minecraft from a clean clone of `v0.26.2.1` with
  this change and the release's version (`0.26.2.2`), as `deploy.sh` builds them: all three built; the stage
  `elixir-tests` ran anew (Credo no issues, Dialyzer 0 errors, `core` 23 passed and the database's 13 left out,
  `gateway` 26 passed); the Kotlin build in 4 min 44 s. 0.26.2.1's check had built the Kotlin stage alone
- [ ] Not tried: the whole publish (at the release)

### 0.26.3 (built on 2026-12-19)
The user, 2026-12-19: "start with 0.26.3" (the step after the foundation: files and processes); asked how to keep
the shared folders safe without `O_NOFOLLOW` in Erlang: "Small C helper".
- [x] `c_src/shared_folder.c` (C17, libc only, `-Wall -Wextra -Werror`, hardening flags), a Port with `{:packet, 4}`
  frames: stat, list, open/read/pread/close, open/write/commit (`O_EXCL`, then `renameat`), mkdir (`mkdirat` level by
  level), move, delete (a tree, the depth limit, no link entered), give (`fchown`/`fchmod` on what was opened); 128
  handles at most, a handle of an earlier helper refused. Built by a Mix compiler of the gateway's own into `_build`;
  skipped with a message where there is no Linux or no compiler. `SharedFolder` (a GenServer owning the Port, a
  request's 60 s, the helper started again after its end; callers get `{:error, ...}`, never a crash)
- [x] `ProcessUser`, `Processes` (`KEPT`, the Python variables, `MAX_LOG_LINE`, `WORLDS_HASH_SEED`, the oom scores),
  `LineReader`: input closed by `sh -c 'exec "$@" </dev/null'`; no `setsid`: Erlang starts every Port program in a
  session of its own already (`erl_child_setup`), where `setsid` forked and lost the process; a tree ended by its
  pid, its group and its descendants in `/proc`; a watcher ends the tree when the owner ends (the start time compared
  first, so a reused pid is never signalled)
- [x] `SeedFiles`, `SessionDirs`, `SessionFile`, `SeedZip` (stored, deflate, Zip64 through the helper's `pread`; an
  entry that doesn't inflate to its listed size is refused), `SessionIds` in `core`
- [x] Found by the checks and fixed: pins in bitstring sizes (Elixir 1.20); the compiler's target from the umbrella
  (`build_path`, not `app_path`); three specs (Dialyzer); `setsid` forking (exit status 0, no tree, an orphan); the
  zip reader taking `safeInflate`'s `{:finished, _}` for the stream's end (entries cut after 256 KiB of input)
- [x] Tests: compile with warnings as errors, format, Credo strict (no issues), Dialyzer (0 errors), `core` 36 with
  PostgreSQL 18, `gateway` 66 (none left out), in `elixir:slim` with gcc
- [x] Tests: `docker compose build` of the tracker, the gateway and minecraft from a clean clone of `v0.26.2.2` with
  this version's files and the release's version (`0.26.3`): all three built; the stage `elixir-tests` with gcc
  (Credo no issues, Dialyzer 0 errors, `core` 23 and the database's 13 left out, `gateway` 66). A first try was
  stopped while Windows was low on memory (the tracker's native compile, 6 GB)
- [ ] Not ported yet: the link test of `room_info.py` (needs the launcher, a later step), `endAfter`, the `killed()`
  part of `eachLine`, `processTempDir`; nothing starts `SharedFolder` in the application yet

### 0.26.4 (built on 2026-12-19)
The user, 2026-12-19: "start with 0.26.4" (the step after files and processes: game servers with the zygotes). A
zygote's crash must not end its game servers (the user, 2026-12-18: "can we catch crashes of sessions, so not
everything crashes?"): each fork holds its own connection to the gateway.
- [x] `archipelago/zygote.py`: one JSON object per line on stdin and stdout (`ready`, `spawn`, `spawned`, `refused`,
  `exit`); imports serve.py and the preloads, `gc.collect()` and `gc.freeze()`; a fork: `setsid`, its oom score,
  exactly the given environment, `chdir`, the Unix socket on 0, 1 and 2, serve.py's main, `os._exit`; children
  reaped and reported, none ended with the zygote (no `PR_SET_PDEATHSIG`); stdin's end ends the zygote alone
- [x] `serve.py`: `read_switches()` (the hint switches at each run, also in a fork); as a script unchanged
- [x] Elixir: `Zygote` (a GenServer per release; started again after a crash with waits of 1 to 30 s, its forks left
  running: `keep_sessions`), `GameServer` (`GameServer.kt`: states, start only when idle, stop, sleep, restart,
  console, `LogBuffer` of 10 000 lines, the room password masked, `SAVE_REFUSED`, the supervision), `Launch`,
  `LogSecrets`; the console socket in a directory of its own (0700, or 0710 with the socket 0660 for the process
  user's group), the peer's pid checked (`SO_PEERCRED`), removed once connected; a guard ends a game server's tree
  when its owner ends. On Linux the environment's names are compared as written (`Home` isn't `HOME`)
- [x] Found by the checks and fixed: `finish_run` too complex (Credo); `LogBuffer.t` opaque (Dialyzer); tests with a
  race (two seeds 20 ms apart), a `kill` program the image doesn't have, a `setsid` forking away, a process holding
  the port's pipe (no exit status reported)
- [x] Tests: the image's `python-tests` stage (151 passed); in `elixir:slim` with gcc and python3: compile with
  warnings as errors, format, Credo strict (no issues), Dialyzer (0 errors), `core` 36 with PostgreSQL 18, `gateway`
  101 (the zygote with the real `zygote.py`)
- [x] Tests: `docker compose build` of the tracker, the gateway and minecraft from a clean clone of `v0.26.3` with
  this version's files and the release's version (`0.26.4`): all three built; the stage `elixir-tests` with gcc and
  python3 (Credo no issues, Dialyzer 0 errors, `core` 23 and the database's 13 left out, `gateway` 101, the zygote's
  tests among them). A first try was stopped while Windows was low on memory (the tracker's native compile)
- [ ] Not wired yet: nothing calls `Launch.serve` (the session's options, ports, the relay, the kept room, PopTracker,
  the logic's zygote, the routes); the gateway's image doesn't copy `zygote.py` yet; an init for orphans (TODO)

### 0.26.5 (built on 2026-12-20)
The user, 2026-12-20: "start with 0.26.5" (the relay, the step after the game servers).
- [x] `Relay` (Bandit with WebSock, one process per client: `Relay.Connection`; `Relay.Endpoint` routes by host and
  path; `Relay.Session`, the seam the switch fills: the upstream URL with the wake, passwords, locks, room password,
  kept room, joins; `Relay.SlotClients`), `WsClient` (Mint WebSocket), `ConnectCheck`, `ProtocolJson`,
  `ConnectionLimits`, `SlotPasswordCache`, `RoomJson`, `KeptRoom`; `AddressRange.client_address/3` and
  `address_key/1` in the core
- [x] The frame limit, asked (64 KiB × 16, 256 KiB × 4, 1 MiB × 25, no compression): the user chose "1 MiB × 25
  (Bandit default)" (TODO, Phase 26)
- [x] Differences from Kotlin: a compressed message unpacks up to ~25 MiB before the 1 MiB check (the choice above);
  frames sent while the game server wakes are held (at most the packet budget); `X-Forwarded-Host` believed only from
  a trusted proxy; invalid UTF-8 in a client's text closed (1007); no compression and no pings toward MultiServer
  (same host), its pings answered
- [x] Found by the checks and fixed: a private `current/1` beside the public one; `validate_utf8` passed where Bandit
  names it `validate_text_frames`, `max_inflate_ratio` in the upgrade's options where Bandit ignores it; Credo's
  aliases; `1e3` written back as `1.0e3` (Erlang's `json` rewrites a float's text: the numbers are now taken from the
  frame's text); Mint's bytes after the 101 (MultiServer's first `RoomInfo`) dropped; Dialyzer reading
  `Mint.WebSocket.new/4` as never succeeding (also with literal values, so in mint_web_socket on OTP 29): called
  through `apply/3`, and `Mint.WebSocket.recv/3`'s spec naming the wrong error (read on the socket as Mint does)
- [x] Tests: in `elixir:slim` with gcc and python3: compile with warnings as errors, format, Credo strict (no
  issues), Dialyzer (0 errors), `core` 38 with PostgreSQL 18, `gateway` 165
- [x] Tests: `docker compose build` of the tracker, the gateway and minecraft from a clean clone of `v0.26.4` with
  this version's files and the release's version (`0.26.5`): all three built; the stage `elixir-tests` (Credo no
  issues, Dialyzer 0 errors, `core` 25 and the database's 13 left out, `gateway` 165)
- [ ] Not wired yet: nothing starts the relay (`application.ex`: the port, the route from a session's host or path,
  the wake through `GameServer`, hosted slots, `SessionEvents`); the Minecraft tunnel's path and PopTracker's way in

### 0.26.6 (built on 2026-12-20)
The user, 2026-12-20: "go on" (generation and seeds, the step after the relay); and, after asking what the
minecraft image is: "adjust the name for minecraft-dig-<mc-version>-archipelago".
- [x] The minecraft image `minecraft-dig-1.19.4-archipelago` (`docker-compose.yml`); `deploy.sh` reads a version's
  name from its compose file (`minecraft` before 0.26.6: tried on v0.26.5's file), in the switch, the rollback and
  the build; `audit.sh`, `measure.sh`, `demo.sh`, OPERATIONS.md
- [x] Elixir: `Generator` (a GenServer: places, a queue in turn, logs, the background spoiler runs, pause and
  resume by STOP and CONT, the CPU share) with `Generator.Run`, `Generation`, `GenerationLog`, `SpoilerStages`,
  `UploadedZip`, `UploadedSeeds`, `RoomInfo`, `ProcessRun`, `ProcessTemp`, `WorldHashes`; the core's models
  `GenerateRequest`, `GenerateResult`, `GenerationProgress`, `SpoilerProgress`, `LogLines`, `SeedUpload`,
  `SeedInstall`, `SeedInfo` with samples in `contract/gateway/` (Kotlin's `GatewayContractTest` reads them too);
  the internal API's routes; `Generator.Apworlds`, the seam for the next step
- [x] Differences from Kotlin: waiting generations in turn; the background runs on the generator's own timer;
  `stages.json` read at each look; an uploaded zip's entries copied as they were checked, not packed again;
  Lockageddon's `keys_per_slot` sorted by name
- [x] Found by the checks and fixed: Credo (three functions too complex or nested); Dialyzer (a helper giving back
  `:ok` or a value, a pattern that couldn't match, `fail/1` without `no_return`, a zip offset typed as a number); a
  second `/generate` for a session with a seed wiping the first one's log (the generator now answers 409 before
  making a log); three tests building a request without `yamls` (required, as in Kotlin). The last two Dialyzer
  findings fixed by me
- [x] Tests: in `elixir:slim` with gcc and python3: compile with warnings as errors, format, Credo strict (no
  issues), Dialyzer (0 errors), `core` 40 with PostgreSQL 18, `gateway` 209
- [x] Tests: `docker compose build` of the tracker, the gateway and minecraft from a clean clone of `v0.26.5` with
  this version's files and the release's version (`0.26.6`): all three built (the Kotlin stage's tests with the new
  contract samples among them); the stage `elixir-tests` (Credo no issues, Dialyzer 0 errors, `core` 27 and the
  database's 13 left out, `gateway` 209)
- [ ] Not wired yet: nothing starts the generator or the uploaded seeds; the sessions list, a session's deletion,
  `/spoiler` and `/files` (with the sessions, at the switch); the APWorlds (next step)

### 0.26.7 (built on 2026-12-20)
The user, 2026-12-20: "start 0.26.7" (APWorlds, icons and packs, the step after generation). Built by two agents
at once, each with its own files (the APWorlds and icons; the tracker packs, with a router of its own).
- [x] Elixir: `Apworlds` (a GenServer, the `Generator.Apworlds` behaviour for real, holds in turn, released when a
  holder ends) with `Apworlds.Library`, `Apworlds.Changes`, `ApworldZip`; `GameIcons`; `ImageHeaders`;
  `TrackerPacks`, `PackReader` (with `Lua`, `Locations`, `Tabs`), `PackItemsReader` (with `Tree`), `PackSprites`,
  `PackJson`, `PackZip`, `InternalApi.TrackerPacks`; the core's models of the library, the icons and the packs,
  with samples in `contract/gateway/`
- [x] Differences from Kotlin: the APWorlds' zips read through their directory (`:zip.list_dir` and bounded
  reads); a pack's zip by a reader of its own, which counts every unpacked piece (Erlang's `:zip` gives whole
  entries, so a bomb would be unpacked before it was refused); a pack's JSON by a lenient parser of its own
  (comments, trailing commas: no Hex package); failures returned as `{:error, why}` where Kotlin threw;
  exceptions named `...Error` as the project's are
- [x] Found by the checks and fixed: a test string's `)` closing its sigil; a private function beside a public
  one of the same name; sizes pinned in the pattern that binds them; Credo (a dozen functions too complex or
  nested, a doc with too many quotes, an exception named `Problem`); Dialyzer (ignored deletes, as Kotlin ignores
  them; specs narrower than what was returned; `Enum.sum` typed as a number); the test helper's zips two bytes
  short in each directory record (the internal attributes); `assert/2` given `nil` as its message. The contract
  tests' joined sample lists and the router's `forward` done by me
- [x] Tests: in `elixir:slim` with gcc and python3: compile with warnings as errors, format, Credo strict (no
  issues), Dialyzer (0 errors), `core` 48 with PostgreSQL 18, `gateway` 298 (1 skipped: the real pack)
- [x] Tests: `docker compose build` of the tracker, the gateway and minecraft from a clean clone of `v0.26.6` with
  this version's files and the release's version (`0.26.7`): all three built (the Kotlin stage's tests with the new
  contract samples among them; a first try was stopped while Windows was low on memory); the stage `elixir-tests`
  (Credo no issues, Dialyzer 0 errors, `core` 35 and the database's 13 left out, `gateway` 298, 1 skipped)
- [ ] Not wired yet: nothing starts the APWorlds, the icons or the packs (`application.ex`, at the switch); the
  packs' copy for PopTracker (with PopTracker, next step but one)

### 0.26.8 (built on 2026-12-20)
The user, 2026-12-20: "start 0.26.8" (the logic, the step after the APWorlds, icons and packs); the logic forked
from a zygote of its own as the user decided on 2026-12-18 ("game servers and logic, because all sessions run the
logic, when live"). The PR without asking again once every check passed (the user, 2026-12-20).
- [x] Python: `zygote.py` serves the game servers or the logic (`--what`), started with `--hash-seed` and refusing
  another; `logic_run.py`'s `fresh()` at the start of `main()`, so a fork starts from the module as imported
- [x] Elixir: `Logic` (the runs, their progress and logs, the build places, lingering, rebuild, forget, the
  questions), `Logic.Run` (one process per session's run: build, ready line, questions one at a time, answers by
  number), `Logic.Questions`, `ForkConsole` (a fork's Unix socket); `Zygote`'s `:kind`; the core's models of the
  questions and answers, with samples in `contract/gateway/`
- [x] Differences from Kotlin: a question goes straight to its session's run, so a long one holds up no other
  session; a run is killed rather than cancelled, which frees its build place, its hold on the library and its
  folders at once
- [x] Found by the checks and fixed by me: a test read the 404's message from `error` (the field is `message`);
  `Questions.line/2`'s spec named `iodata()` where it returns a list (Dialyzer)
- [x] Tests: the image's `python-tests` stage (155); in `elixir:slim` with gcc and python3: compile with warnings
  as errors, format, Credo strict (no issues), Dialyzer (0 errors), `core` 51 with PostgreSQL 18, `gateway` 316
  (1 skipped: the real pack)
- [x] Tests: `docker compose build` of the tracker, the gateway and minecraft from a clean clone of `v0.26.7` with
  this version's files and the release's version (`0.26.8`): all three built (the Kotlin stage's tests with the new
  contract samples among them, the `python-tests` stage); the stage `elixir-tests` (Credo no issues, Dialyzer 0
  errors, `core` 38 and the database's 13 left out, `gateway` 316, 1 skipped)
- [ ] Not wired yet (the switch's): starting the logic zygotes under a supervisor and again after an APWorld
  change, the game servers' start and end telling the logic, the sweep every minute, the session list's logic
  progress, removing a session

### 0.26.9 (built on 2026-12-20)
The user, 2026-12-20: "start 0.26.9" (PopTracker, the step after the logic); "ok, go on" after hearing of the
one deviation below.
- [x] Elixir: `PopTrackers` (with `State` and `Output`), `PopTrackerEntry` (with `Endpoint` and `Connection`),
  `PopTrackerReports`, `PackRunCopy`, `TrackerPacks.run_copy`; the route `/internal/sessions/:id/poptracker/:slot`;
  the core's `PopTrackerReport` with samples in `contract/gateway/`; `priv/poptracker/randogeddon.lua`
- [x] Differences from Kotlin: a PopTracker is ended with its process tree killed (SIGKILL; Kotlin sent SIGTERM):
  the Elixir side has only that way to end a tree, and PopTracker writes nothing we keep when it ends; line lengths
  counted in characters, not UTF-16 units; Bandit's ping and idle timeouts instead of Ktor's; the Lua file kept
  twice until the Kotlin gateway goes, a test comparing them where both are (not in the image's test stage, which
  has no `gateway/`: compared by hand for this version, the same)
- [x] The gateway's `priv/` now exists, so Mix links the build's `priv/` to it and the shared folders' helper is
  built there: ignored in `elixir/.gitignore` and `.dockerignore`
- [x] Found by the checks and fixed by me: two functions nested too deep (Credo); the old copies' deletion left
  unmatched (Dialyzer)
- [x] Tests: in `elixir:slim` with gcc and python3: compile with warnings as errors, format, Credo strict (no
  issues), Dialyzer (0 errors), `core` 54 with PostgreSQL 18, `gateway` 367 (2 skipped: the real pack, the Lua
  comparison without `gateway/`)
- [x] Tests: `docker compose build` of the tracker, the gateway and minecraft from a clean clone of `v0.26.8` with
  this version's files and the release's version (`0.26.9`): all three built (the Kotlin stage's tests with the new
  contract samples among them); the stage `elixir-tests` (Credo no issues, Dialyzer 0 errors, `core` 41 and the
  database's 13 left out, `gateway` 367, 2 skipped)
- [ ] Not wired yet (the switch's): starting PopTrackers and the entry under the supervisor, their folders, a
  game server's end stopping its session's PopTrackers, the reports' sessions

### 0.26.10 (built on 2026-12-20)
The user, 2026-12-20: "start 0.26.10" (Minecraft, the step after PopTracker; the switch comes next).
- [x] Elixir: `Minecraft` (with `DigSlots`, `HostApi`, `FinishedSessions`), `MinecraftTunnel` (with
  `Connection`), the relay's `minecraft_tunnel` option for `.../minecraft/<slot>`; the routes
  `/internal/sessions/:id/minecraft`, `/minecraft/log`, `/minecraft/:slot/start` and `/stop`,
  `/slots/:slot/disconnect`, and the session's deletion removing its servers; the core's `MinecraftServers` and
  `MinecraftLogs` with samples in `contract/gateway/`
- [x] Differences from Kotlin: each call to the minecraft service waits 15 seconds at most for its whole answer
  (Ktor CIO's default), answers capped at 32 MiB; a server's log that doesn't read gives no lines (Kotlin: a 500);
  a slot number out of range skips only that slot (Kotlin lost all of that seed's); before the server takes over,
  at most 64 KiB wait in the tunnel; the tunnel is pinged like the relay's clients
- [x] Found by the checks and fixed by me: the HTTP client passed its answer's reference and the collected answer
  the wrong way round, so it never saw an answer's end and every call waited out its deadline (5 tests); a clause
  never used (compile warning); `session_of_key`'s spec (Dialyzer); two route tests expecting an error body
  without its `args` (Kotlin writes it too)
- [x] Tests: in `elixir:slim` with gcc and python3: compile with warnings as errors, format, Credo strict (no
  issues), Dialyzer (0 errors), `core` 57 with PostgreSQL 18, `gateway` 393 (2 skipped: the real pack, the Lua
  comparison without `gateway/`)
- [x] Tests: `docker compose build` of the tracker, the gateway and minecraft from a clean clone of `v0.26.9` with
  this version's files and the release's version (`0.26.10`): all three built (the Kotlin stage's tests with the
  new contract samples among them; a first try was stopped while Windows was low on memory); the stage
  `elixir-tests` (Credo no issues, Dialyzer 0 errors, `core` 44 and the database's 13 left out, `gateway` 393, 2
  skipped)
- [ ] Not wired yet (the switch's): starting `Minecraft` with the config, the relay's tunnel option, a slot's
  disconnect, the session's rules and passwords

### 0.26.11 (built on 2026-12-21)
The user, 2026-12-20: "start 0.26.11" (the switch); asked how, the user chose the switch at once, compared with the
Kotlin gateway image of 0.26.10, and the gateway on Debian 13.
- [x] Elixir: `Sessions` (`Sessions.kt`) and `SessionEvents` (`SessionEvents.kt`), `Launcher`, `Zygotes` (two per
  release: game servers; the logic with `PYTHONHASHSEED=0`, started again after an APWorld change), `Running` (the
  whole gateway under supervisors, `rest_for_one`, in `Application.kt`'s order; `Running.Ticker`,
  `Running.Stopper`), `Starter` starting it with the config, `Config.defaults/0`; the core's `SessionServers`,
  `SlotFiles` and `CommandRequest`; the internal API's routes for a session's game server, log, commands, files,
  spoiler log and locks
- [x] The release: `mix release gateway` (`core` and `gateway` permanent, `rel/env.sh.eex` without distribution);
  the gateway image runs it (`/app/gateway`) on `python:3.12-slim` (Debian 13) with `zygote.py` and tini as its
  first process (`-s`); `docker-compose.yml`'s gateway `init: false`; the Kotlin gateway's native image no longer
  built; `scripts/audit.sh` audits the Elixir gateway's packages
- [x] Found by the checks and fixed by me: a test reading the setup's `database` key that the module's tag
  overrode; `Running`'s aliases' order (Credo); `idle_rules`' and `kept_form`'s specs (Dialyzer)
- [x] Found by the comparison and fixed by me: `Apworlds` took `temp_parent` without a default, and `Running` passes
  none, so `ProcessTemp.make/2` expanded `nil`: the APWorlds' list failed and every generation answered 502 (the
  tests always passed the option). `Apworlds` defaults to `ProcessTemp.default_parent/0`, and `ProcessTemp` takes a
  `nil` parent as its default (a test for it)
- [x] Tests: in `elixir:slim`: compile with warnings as errors, format, Credo strict (no issues), Dialyzer (0
  errors), `core` 61 with PostgreSQL 18, `gateway` 416 (2 skipped)
- [x] Tests: the comparison (`.docs/MEASUREMENTS.md`): the Kotlin gateway of `v0.26.10` and the Elixir one of
  0.26.11 each from a clean clone, the demo with its simulated players, `scripts/measure.sh --build`: all three
  images built from nothing with the release's version (`0.26.11`), the stage `elixir-tests` among them; both
  demo sessions generated, played and watched through the Elixir gateway
- [ ] Seen once at the start: the gateway's first three database connections refused (`randogeddon_gateway`'s
  password, 28P01), the next ones fine; probably the start racing the roles' setup. To look into
- [ ] The gateway image is 243 MB larger than 0.26.10's (Debian 13's base); to look into
- [ ] Not done: contract samples for `SessionServers`, `SlotFiles` and `CommandRequest`
- [ ] Live only on the user's word; a rollback is a switch back to 0.26.10

### 0.26.12 (built on 2026-12-21)
The user, 2026-12-21: "start 0.26.12" (the gateway image's size, the TODO of 0.26.11: "yes, add the libgbm1
placeholder as TODO for next version").
- [x] The gateway image installs Debian's `libgbm1` built again without its backend (`gbm/dri_gbm.so`) and without its
  dependency on `mesa-libgallium` (`+randogeddon1`), instead of an empty placeholder: Debian 13's SDL2 (2.32) links
  `libgbm.so.1` itself, so PopTracker didn't start without the file (tried first). The build checks that no Mesa,
  LLVM or z3 package came in; PopTracker's `--version` after it as before
- [x] The gateway image 802 MB (0.26.11: 1024 MB, 0.26.10: 781 MB); `/usr/lib/x86_64-linux-gnu` 70 MB with SDL
- [x] Checked: the three images built from a clean clone of v0.26.11 (Credo, Dialyzer 0, core 48, gateway 415 with 2
  skipped); PopTracker 0.36.0 (SDL 2.32.4) in the image with a real pack (the ALttP AP pack v0.5.1 from GitHub, the
  user: "Download one yourself"), without network: its logic over 148 sections (32 reachable without items, 138 with
  all); the demo with the Elixir gateway: both sessions generated, the simulated players playing
- [ ] Still open: the gateway's first three database connections refused with 28P01 at start (seen again in the
  demo; the later ones connect); contract samples for `SessionServers`, `SlotFiles` and `CommandRequest`

### 0.26.13 (built on 2026-12-21)
The user, 2026-12-21, asked what 0.26.13 is: "Small points first" (the Elixir tracker's foundation in 0.26.14).
Before it, Phase 26 so far merged into `main` (PR #100, the user: "let's also do a small merge on main for this (so
github is being updated)"); the push mirror synced it to GitHub.
- [x] Every base image by a moving tag alone: `docker/dockerfile:1`, `native-image-community:25`, `golang:latest`,
  `node:lts-slim`, `debian:stable-slim` (Debian 13 for the tracker and the web stage), `axllent/mailpit:latest`,
  `osv-scanner:latest`; the Playwright image of `measure.sh` by its release tag without the digest (its Python
  package is read from the tag); `scripts/base-images.sh` deleted, its mentions in the docs and scripts changed
- [x] The database wait at the gateway's start without errors in the log (`Randogeddon.Core.DatabaseWait`: a primary
  filter of the logger from before the pool starts to the end of `Database.await_ready/1`, dropping DBConnection's
  reports for 28P01, 28000, 57P03, 3D000 and no connection, keeping the last reason for the wait's error); the wait
  says once at info level what it waits for (the Kotlin gateway said nothing). Written by an agent; I fixed its
  database test's timing (the pool's queue interval: the first failure came after the 2 s wait) and marked
  `crash_reason` in its test as DBConnection's own metadata for Credo
- [x] Contract samples `session_servers.json`, `session_server_state.json`, `slot_files.json`,
  `command_request.json` with their cases in `contract_test.exs` and `GatewayContractTest.kt` (written by the agent);
  the Elixir side only writes `SessionServers` and `SlotFiles` (the tracker's `from_json` comes with the Elixir
  tracker)
- [x] Checked: Elixir (Credo no issues, Dialyzer 0, core 67 with PostgreSQL 18, gateway 416 with 2 skipped); the three
  images from a clean clone of v0.26.12 on the moving tags (Kotlin's tests with the new samples passed; gateway image
  802 MB, tracker 348 MB); the demo: both sessions generated, simulated players playing, no error in the gateway's log
  (0.26.12's demo: three 28P01 errors); the wait's info line not seen there (the role had its password before the
  gateway's first connection this time), seen in the database test

### 0.26.14 (built on 2026-12-21)
The user, 2026-12-21: "start 0.26.14"; asked, the tracker's steps as proposed ("These steps") and the schema by Ecto
migrations ("Ecto migrations"; TODO.md's Phase 26).
- [x] The `tracker` app in the umbrella and its release: Phoenix 1.8 without LiveView on Bandit, JSON by Elixir's own
  module; the start in Kotlin's order (the Repo, the login's wait, the migrations, the superuser warning, the
  endpoint); `Config` with all 35 settings of `application.yaml` and their defaults (a test compares them with the
  file when the checkout has it); the logs as the Kotlin tracker's
- [x] Ecto migrations 1 to 31 (the SQL of each Flyway file); `Migrations.run/2` under an advisory lock: a new
  database, the hand-over from Flyway, a database on Ecto; tests against PostgreSQL 18: the same catalog as the Flyway
  files, the hand-over at 31, a failed Flyway row, a Flyway version past 31, two starts at once
- [x] `/healthz`, the web app's files (`WebApp.kt`: `.br`/`.gz`, content types, the security headers and inline
  scripts' hashes, the fallback page), with tests on a real Bandit
- [x] Written by an agent; my fixes: `Config.Mail` in a file of its own (a struct of the same file as a default
  doesn't compile), the migrations' redefined modules quiet in the tests; `mix.lock` with Phoenix 1.8.19,
  phoenix_pubsub 2.4.1, phoenix_template 1.1.0
- [x] Checked: Elixir (Credo no issues, Dialyzer 0, core 67, tracker 43, gateway 416 with 2 skipped); the three images
  from a clean clone of v0.26.13 (the tracker's tests in the image: 37, its 6 database tests left out there); the demo:
  both sessions generated, no error in the gateway's log
- [ ] Not in this step (named in the tracker's start for later): the gateway's database role (`GatewayRole.kt`), the
  request limits and guards of `Installs.kt`, the streams, the stores, the routes, the CLI, mail
- [ ] Deviations to keep in mind: the Elixir tracker waits up to 120 s for the database's login (Kotlin's doesn't);
  Bandit gzips bodies from 300 bytes on (Ktor all); a 500 has a JSON body; HEAD on the web app's paths is a 404

### 0.26.15 (built on 2026-12-21)
The user, 2026-12-21: "start 0.26.15"; asked which libraries, "Req + eqrcode" (TODO.md); the step's first half (the
routes in 0.26.16).
- [x] Core: the accounts' stores (`users.ex`, `two_factor.ex`, `invitations.ex`, `email_changes.ex`,
  `login_sessions.ex`, `login_links.ex`, `password_resets.ex`, `account_rows.ex`) with their database tests
- [x] Tracker: the services of `account/` (`accounts/`: about 40 modules), every Kotlin test of them ported
  (AccountCleanup, AccountRules, AddressHints, KeptOut, Limits, Mail with a fake SMTP server, Oidc, Passwords,
  SingleSignOn, TimeFor, Totp, UnwantedWords); the word list in the tracker's `priv/`
- [x] Written by an agent; my fixes: a private function clashing with a public one (`Users.to_account`), the pins in
  bitstring sizes, a dead `||`; then the agent fixed Credo's 23 and Dialyzer's 9 findings from my run (the
  exceptions now end in `Error`); `make` in the Dockerfile's Elixir stages (argon2_elixir builds with elixir_make)
- [x] Password hashes both ways, tested: one with Kotlin's parameters (m=19456, written by argon2-cffi) verifies in
  Elixir, one the Elixir tracker wrote (m=16384, t=3) in Kotlin's `PasswordsTest`
- [x] Checked: Elixir (Credo no issues, Dialyzer 0, core 87, tracker 109, gateway 416 with 2 skipped); the three
  images from a clean clone of v0.26.14; the demo
- [ ] Not ported yet (they need the live state): `SlotPasswords`, `RoomFiles`, `WriteLocks`, `LoginService`'s
  `maySee`/`roleIn`; the problems' texts and the views' JSON come with 0.26.16's routes; nothing of it is started
  (the account cleanup waits for the live sessions)
- [ ] Deviations: new hashes m=16384, t=3 (Kotlin m=19456, t=2); time zones read from the system's tzdata by a reader
  of the tracker's own (`TimeZones`, tzdata is in both base images); the QR code by eqrcode (level M; its modules
  may differ from nayuki's, both scan the same)

### 0.26.16 (built on 2026-12-21)
The user, 2026-12-21: "start 0.26.16" (the second half of accounts and login).
- [x] Routes (`web/`): login, account, administrators' account routes, password resets, `/api/me` and `/bridge/me`,
  the bridge keys and the bridge's downloads; guards as plugs (`site.ex`, `login_check.ex`, `login_guards.ex`,
  `cross_site.ex`, `request_limits.ex`, `client_addresses.ex`, `rate_limits.ex`), `refusals.ex`, `problem_texts.ex`
  (checked against `ProblemTexts.kt`), `cookies.ex` (Ktor's cookie format), the JSON as `ApiJson` writes and reads;
  `ExpiredLogins` (expired logins and resets at the start and every 6 hours)
- [x] Contract samples in `contract/tracker/` (18) with `contract_test.exs` and `TrackerContractTest.kt`
- [x] Tests: the ports of CrossSite, Hardening, RequireLogin, LoginProblem, LoginReturn, Refusals, Bridge, the rate
  limits; route tests through the real endpoint (password and two-factor login, logout, the account and a setting,
  an invitation's sign-up, a password reset, a bridge key, a refused cross-site change, a rate-limited login)
- [x] Written by an agent; it compiled at once; my fixes: the route tests' requests without a content type, Credo's
  aliases and a sigil, a Dialyzer range (`Refusals.language/1` as a `with`),
  an unused default in a test (a warning the image's test stage stops on)
- [x] Checked: Elixir (Credo no issues, Dialyzer 0, core 87, tracker 160, gateway 416 with 2 skipped); the three
  images from a clean clone of v0.26.15 (Kotlin's tests with `TrackerContractTest`); the demo
- [ ] Not ported yet: `/bridge/info`, `/bridge/sessions` and a session's connection for the bridge (they need the live
  sessions), the forwarded scheme and host (nothing reads them yet); session roles give nothing until the sessions'
  step (only Administrators pass a session's guard); the account cleanup not started
- [ ] Deviations: JSON keys in another order (compared by key); every route goes through the error mapping
  (`apiCall`), some in Kotlin don't; request bodies read whatever their content type; Ktor's `$x-enc` in the
  session cookie's header and the rate limits' headers as read from Ktor, to be compared with the Kotlin tracker's
  answers at the switch

### 0.26.17 (built on 2026-12-22)
The user, 2026-12-21: "start 0.26.17" (admin and sessions: the part without live state first, TODO.md).
- [x] Core stores: `session_roles.ex` (the last Session-Manager kept, under the session row's lock),
  `share_links.ex`, `cheat_log.ex`, `session_snapshots.ex`, `session_rows.ex`; the setup, finish, time, events and
  slot passwords' stores extended; the models read back from JSON (`SessionServers`, `SlotFiles`); database tests
- [x] Tracker `sessions/`: `GameServerClient` (Req), `GameServerLimit`, `SessionLimit`, `SessionPeople`, `ShareLinks`,
  `KnownSession` and `Directory` (the sessions as the login and the routes see them: from the database until the live
  state); the login's session roles filled (`may_see`, `role_in`, what an account manages); `SessionRoleRoutes` and
  the share link's routes in the router; 17 more problems' texts
- [x] Contract samples (10 more in `contract/tracker/`) in both contract tests; the gateway's samples read back in
  the core's
- [x] Tests: the stores, the gateway's client against a fake gateway (the gateway's contract samples), the known
  sessions' rules, ApiCallTest, the routes through the real endpoint (parts given, changed and taken, the refusals,
  watchers, share links)
- [x] Written by an agent (it ran `python3` once with no input, against the brief: nothing happened); it compiled at
  once; my fixes: a test's expectation (a path ID that isn't an account's is `NO_ACCOUNT`, as Kotlin's `userId()`;
  `NO_PART` for an account without a part, a case added), Credo's alias in a test, Dialyzer's three (the taken IDs
  a list, the site's sessions by `case`, `Standing.left/1` guarded)
- [x] Checked: Elixir (Credo no issues, Dialyzer 0, core 108, tracker 185, gateway 416 with 2 skipped)
- [ ] Not ported yet (they need the live state or the session admin): Support's routes (with `Cheats`), the rest of
  the new session's routes, watching and the share link's page, the slot passwords' routes; the sessions come from
  the database (Kotlin's `LiveSessions` knows those the gateway has files for and the archived ones); people of an
  archived session without a setup come with `Archives`
- [ ] Deviations: an unreadable answer of the gateway is 502 (Kotlin 500); the gateway's versions cached 30 seconds;
  Ktor's request timeout is Req's `receive_timeout`

### 0.26.17.1 (built on 2026-12-22)
0.26.17's publish stopped at the audit (2026-12-22): docutils 0.23.0 (GHSA-c3cf-rq9c-2hg9, GHSA-v94f-35v7-v735,
fixed in 0.23.1) and Pillow 13.0.0 (GHSA-rr9w-vmjp-9cg9, no fix) in the gateway's Python packages; nothing pushed.
The user chose "0.26.17.1 with the fix" (v0.26.17 stays a tag without images).
- [x] docutils 0.23.1 in `archipelago/requirements-0.6.8.lock` (its two files' hashes from PyPI; Archipelago 0.6.8
  doesn't pin it)
- [x] Pillow's advisory in `osv-scanner.toml` until 2027-02-22: nothing in the gateway's image calls ImageMath
  (looked for in 0.26.16's image outside Pillow itself, and in the repository)

### 0.26.18 (built on 2026-12-22)
The user, 2026-12-22: "start work on 0.26.18"; the live state in three versions (TODO.md), this the first.
- [x] Tracker `state/`: the model and the state as plain functions (`session_state.ex`, `feed.ex`, `lines.ex`,
  `queries.ex`, `output.ex`, `logic.ex`, `kept.ex`, `room.ex`, `pack_count.ex`, `blocked_questions.ex`, `rounds.ex`,
  views and their JSON); `SessionStateTest.kt` (in four files) and `BlockedStepTest.kt` ported in full
- [x] Tracker `live/`: `TrackerService` (a GenServer per session: room info, the saved state, the events followed and
  kept, one connection per slot with its retries), `Connection`, `WsClient` (the gateway's, copied: an app can't
  use another's), `Trackers` (a registry and a supervisor, started empty); tests against a stand-in Archipelago
  server (Bandit and WebSock), the events and replay with the database
- [x] Contract samples `summary.json` and `player_detail.json` in both contract tests
- [x] Written by an agent; it compiled at once apart from one sigil (a `)` in its text); my fixes: a test helper that
  handed the state to a function expecting the tracker (2 failures), Credo's nesting and complexity (helpers
  split out), its struct field count (disabled per struct: the fields mirror Kotlin's and the shared model's),
  Dialyzer's three (`string!`/`int!` by `case`, `no_return` specs), two test warnings (an unused default, a struct
  update's type)
- [x] Checked: Elixir (Credo no issues, Dialyzer 0, core 108, tracker 267 three more times, gateway 416 with 2
  skipped, no warnings)
- [ ] Not wired yet: nothing starts a tracker (0.26.19's live sessions will); the pack logic's rounds exist
  (`Rounds`) but nothing calls them on a timer; the summary's fields the live sessions fill (session ID, logic,
  asleep, times) are left to them
- [ ] Deviations: a packet that fails to read is skipped and logged (Kotlin's connection ended); a change that raises
  leaves the state as it was; sets as maps or sorted lists; the lock slot's data read in its key order

### 0.26.18.1 (built on 2026-12-22)
0.26.18's publish stopped twice (2026-12-22): first before building, WSL's `~/.gradle` gone (asked: the user, "use
windows gradle cache from wsl", the Windows Gradle daemons stopped at their OK, `~/.gradle` now a link to
`D:\ProgramData\gradle`); then at the audit: Plug 1.20.6 (EEF-CVE-2026-155471, CVSS 2.0, fixed in 1.21.0).
Nothing pushed; done as 0.26.17.1 was (the user's choice then: a fix version, the tag without images).
- [x] Plug 1.21.0 in `elixir/mix.lock` (`mix deps.update plug`: nothing else changed)
- [x] Checked: Elixir (Credo no issues, Dialyzer 0, core 108, tracker 267, gateway 416 with 2 skipped); the images
  and the release's audit from a clean clone of v0.26.18
- [x] The audit's Gradle in WSL on the Windows Gradle home failed (`Input/output error`) while a Windows Gradle
  daemon ran (IntelliJ had started one again): Windows locks the files. Stopped at the user's OK, it ran; the check
  stops WSL's own daemon after the audit, so the lock doesn't hit Windows' Gradle either

### 0.26.19 (built on 2026-12-23)
The user, 2026-12-23: "and next version please"; the live state's second version (TODO.md).
- [x] Tracker `sessions/`: `LiveSessions` (a process and a public table: the gateway's sessions and the archived ones
  every 10 s, a tracker for each running one, the logic's, the packs' and the kept dashboards' rounds each in a
  process of its own), `LiveSession`, `LiveViews` (the summary built once per change), `LiveRounds`, `PackFiles`,
  `Archives` (with the import of the old files), `SummaryJson`, `SessionStatus`; `Directory` stays as the login's and
  the routes' view, backed by the live sessions
- [x] Tracker `web/`: `Streams` (one poller per session watched, told through Phoenix.PubSub, a chunked answer) and
  `LiveRoutes` (`/api/sessions/{id}/state|player/{slot}|stream|archive`, `/api/watch/{token}/state|player/{slot}|stream`)
- [x] `LiveSessionsTest.kt` and `SessionIdsTest.kt` ported (without `suggestId`'s part), the routes and a stream
  through the real endpoint with the database; the contract sample `archived_session.json`
- [x] Written by an agent; it compiled and passed at once; my fixes: Credo's nesting (3) and alias order (2), a
  stream whose session is gone ends (it sent an empty object), a test of that and of the streams' count
- [x] The gateway's test "a database that doesn't answer isn't asked at every Connect" failed once in three runs: on
  a busy machine its 100 looks took longer than the 200 ms wait its cache was given; it has a minute now
- [x] Checked: Elixir (Credo no issues, Dialyzer 0, core 108, tracker 278, gateway 416 with 2 skipped); the three
  images from a clean clone and the demo; the audit without its Gradle part (a Windows Gradle daemon ran), the rest
  without findings; the publish runs it whole
- [ ] Left for later steps: `suggestId`, the long lists by ranges, which logic counts a slot's available checks, the
  sessions' list, the full Blocked lookup's holding of the logic's round; `Archives.migrate` (installs older than
  0.19.10) isn't ported
- [ ] Deviations: a stream of an unknown session or a link that is off answers 404 (Kotlin an empty stream; the web
  app handles both); archives are served as they were written, defaults not filled in

### 0.26.19.1 (built on 2026-12-23)
A player's screenshot (the user, 2026-12-23): "Warning: your client does not support compressed websocket
connections!" at joining. The user: "yes, build the fix as 0.26.19.1".
- [x] Cause: MultiServer looks at its own connection, the gateway's. Kotlin's gateway compressed there
  (`WebSocketDeflateExtension`), the Elixir one didn't ("no compression [...] toward MultiServer", noted in 0.26.5 as
  a difference without seeing that players are told)
- [x] `WsClient.connect/2` with `compress: true` (the relay's only): permessage-deflate, the window as MultiServer
  chooses it (11 bits), zlib level 1; `hand_over/2` gives the zlib streams to the new owner with the socket
- [x] The relay's test against a stand-in that compresses: a long first frame, 20 frames after each other both ways
- [x] Checked: Elixir (Credo no issues, Dialyzer 0, core 108, tracker 278, gateway 417 with 2 skipped); the three
  images from a clean clone; the demo, where a slot joined on the real MultiServer got its joining text and no warning;
  the audit without findings (its Gradle part failed once with no Windows daemon seen, cause unknown; run again, it
  listed all 152 libraries)

### 0.26.20 (built on 2026-12-24)
The user, 2026-12-24: "start 0.26.20"; the live state's third version (TODO.md), without the cheats and the support,
which read the spoiler log (0.26.21).
- [x] Tracker `sessions/`: `SessionAdmin`, `NewSession` and `Creations` (each creation a supervised process; at a stop
  its generation ends at the gateway too), `SessionLifecycle` (the 2 minutes' countdown, finish, reopen) with
  `FinalArchive`, `SlotChanges`, `SlotRenewals`, `SlotPasswordsWatch`, `PastSessions`, `PastCleanUp`, `SessionRuns`,
  `LockPlans`, `PlayerYamls`; the accounts' clean-up is started now
- [x] Tracker `web/`: `AdminRoutes`, `ManageRoutes`, `NewSessionRoutes`, `ServerStream`, `Pace`, `AdminJson`;
  `GET /api/sessions`; guards compared with Kotlin's route by route
- [x] `YamlText`, a YAML reader of our own (no package for it here; `yamerl` was the other choice): what it doesn't
  know it refuses. Compared with PyYAML, which Generate.py uses: Archipelago 0.6.8's option templates and the demo's
  YAMLs (161 files) read the same; of 9000 randomly damaged texts 3 read otherwise, none of them a
  player's slot, and 75 it takes PyYAML refuses (Generate.py says so then). Found so: in `{?triggers: ...}` PyYAML
  reads the key `triggers`, ours read `?triggers`, a way past the refusal of the lock game; refused now
- [x] Written by an agent; it compiled and passed at once; my fixes: the reader's `?` and its line breaks at a text's
  end, a creation's hold stays its own once it is started, Credo (1 too complex function, 2 specs), Dialyzer (5
  specs); a test of an uploaded seed up to its session and of a cancel that comes too late
- [x] Checked: Elixir (Credo no issues, Dialyzer 0, core 108, tracker 350 and the new seed test run on its own,
  gateway 417 with 2 skipped); the three images from a clean clone with the shared contract test; the demo without an
  error in the gateway's log; the audit without findings (its Gradle list made by Windows' Gradle, whose daemons ran)
- [ ] Left for later steps: the spoiler log, cheats and support (0.26.21); Blocked, the games' icons, a slot's
  downloads and connection, the packs' maps, the long lists by ranges, the CLI
- [ ] Deviations: the reader is stricter than kaml in rare forms (`? key`, a `%YAML` line, merge keys), such a file is
  refused as no player YAML; one old session that can't be deleted doesn't keep the others; a session whose summary
  can't be made is listed with empty numbers
- [ ] Not tried: starting and stopping the hosted Minecraft servers, a countdown that finishes by itself with a
  connected game server, the server stream's `unreachable`; the switch's own check covers them

### 0.26.21 (built on 2026-12-24)
The user, 2026-12-24: "start 0.26.21"; the live state's last version (TODO.md): the spoiler log's reader with the
cheats and the support.
- [x] Tracker `spoiler/`: `Lines` (the text and its lines' places in two binaries, shared between processes, not
  copied), `Playthrough`, `Settings`, `SeedSlots`, `Placements`, `Paths`, `Log`; `Logs` (a log fetched once for all
  who ask, each part worked out once in a process of its own, forgotten at a session's deletion), `Searches`
- [x] Tracker `cheats/`: `Commands`, `KnownNames`, `Hints`, `Picks`, `Texts` (pure), `Offers`, `Cheating`,
  `LockCheats`, `Carrying`, `Support`; the order kept: a location's checks before the command, the log and the feed
  only once the game server took it
- [x] Tracker `web/`: `SpoilerRoutes`, `CheatRoutes` (the management's and the support's); 17 more problems worded,
  compared with the shared texts in both languages
- [x] `SpoilerTest.kt` and `CheatsTest.kt` ported; who may do what before and after the finish through the real
  endpoint; names made to break out of the console's word; a log of 300,000 lines, each step under 5 s; 11 contract
  samples
- [x] Written by an agent; my fixes: a test helper's missing argument, a test that could take the turn it looked
  for, Credo's nesting (2)
- [x] Checked: Elixir (Credo no issues, Dialyzer 0, core 108, tracker 434, gateway 417 with 2 skipped); the three
  images from a clean clone with the shared contract test; the demo; the audit without findings (0.26.20's Gradle
  list, no dependency has changed)
- [ ] Left for later steps: Blocked, the games' icons, a slot's downloads and connection, the packs' maps, the long
  lists by ranges, which logic counts a slot's available checks, the CLI
- [ ] As in Kotlin: without placements in the spoiler log an item hint is Archipelago's `/hint`, which names every
  copy with its location, also where only the slot was asked for (a key hint is refused then)
- [ ] Not tried: a cheat on a real game server and a real big seed's log through the Elixir tracker; the full demo
  with it, next, covers them

### 0.26.22 (built on 2026-12-25)
The user, 2026-12-25: "back go on now"; the full demo with the Elixir tracker (TODO.md), in a test image built from the
released one, and what it brought.
- [x] The demo on the Elixir tracker with the real gateway and game servers: a database made by Kotlin's tracker taken
  over (and given back: Kotlin ran on it again, logins held each time); both sessions generated, connected, played;
  the locked slots' keys handed out, cheats, hints and the unlock on the game server, in the cheat log and the feed;
  both finished by themselves 2 minutes after the last slot was done, their archives read by both trackers
- [x] Compared with Kotlin on the same database while nothing changed: 64 answers of the routes there were (only
  clocks, suggested IDs, the order of equal hints and event times a few ms apart differ), 206 of the new routes and 221
  after the finish without any difference
- [x] What the dashboard missed: `Sessions.Ranges`, `Connections`, `SlotDownloads`; `Web.RangeRoutes`,
  `ConnectionRoutes`, `AvailableByRoute`; `/bridge/sessions` and its connection; tests of who gets what; 7 contract
  samples. Written by an agent; reviewed against Kotlin, no fix needed but a line's length
- [x] Memory: each open live stream kept about 5.5 MB of what it had sent; it is collected after each update now, and
  the connections, the tracker of a session and the watching processes hibernate between their rounds. At rest and with
  30 viewers on 4 schedulers: 189 and 264 MB before, 178 and 199 MB now (Kotlin 104 and 132 MB)
- [x] Checked: Elixir (Credo no issues, Dialyzer 0, core 108, tracker 471, gateway 417 with 2 skipped)
- [x] The three images from a clean clone with the shared contract test, the audit without findings, the demo on them
  (a first run was stopped for low memory)
- [ ] Left for later steps: Blocked, the packs' maps and logic views, the games' icons, `/bridge/info`, the CLI, the
  gateway's database role
- [ ] For the switch's image: Erlang writes a warning about a missing `libsctp` at its start (harmless; the test image
  only so far)
- [ ] Deviations: where a slot's locks can't be read the connection and the files are refused (Kotlin then counts no
  slot as locked)
- [ ] Not tried: the choice of the available checks' logic with a real pack (it needs both counts); a restarted demo
  player doesn't hear of keys found before, so the demo's last five worlds were finished by a script

### 0.26.23 (built on 2026-12-26)
The user, 2026-12-26: "start 0.26.23"; the last big routes of the Elixir tracker (TODO.md), and the demo with it again.
- [x] Blocked: `Sessions.FullBlocked` (one lookup at a time per session, cancelled when it finishes or goes; what the
  logic's round held back is asked right after it), `Web.BlockedRoutes` for the management and the support
- [x] The tracker packs: `PackFiles`, `PackViews`, `PackLogics` (one question for everyone who looks at a slot),
  `Web.PackRoutes`; the background's round asks through it too
- [x] The games' icons: `GameIconFiles`, `Web.GameIconRoutes`, `Web.Images`
- [x] `Sessions.SharedFiles`: packs, images and icons read once for everyone, gone after 10 minutes unused
- [x] Found on the way, on live too: an icon above about 190 KB was refused, as its upload had the limit of small
  requests (256 KB). 6 MB in both trackers now (4 MB as base64); a 720 KB icon taken in the demo
- [x] 9 contract samples. Written by an agent; reviewed against Kotlin, my fixes: that limit with its tests
- [x] The demo with the Elixir tracker, two small packs made from its real checks in use: played to its end by itself
  (the locked worlds too), both sessions finished 2 minutes after the last slot, no warning; the slot's panel with its
  map, item grid and "Available by" (Pack and Ours, left open in 0.26.22) looked at in a browser
- [x] Compared with Kotlin on the same database, nothing playing: 370 answers of the new routes, only the times of the
  PopTrackers' reports differ
- [x] Memory on 4 schedulers with the packs in use: 186 MB at rest, 214 MB with 30 viewers
- [x] Checked: Elixir (Credo no issues, Dialyzer 0, core 108, tracker 545, gateway 417 with 2 skipped)
- [x] The three images from a clean clone with the Kotlin tests, the audit without findings, the demo on them (a first
  run was stopped for low memory)
- [ ] Left for later steps: `/bridge/info`, the CLI, the gateway's database role; the switch
- [ ] Deviations: above 4000 items of a pack the first by their code are kept; a lookup that was cancelled asks nothing
  after it
- [ ] Not tried: a real, big pack through the Elixir tracker (the demo's are made up)

### 0.26.24 (built on 2026-12-26)
The user, 2026-12-26: "yes, start 0.26.24"; what the Elixir tracker still lacked (TODO.md).
- [x] `/bridge/info`: `Web.BridgeInfo` with the themes' looks as data (`priv/bridge-looks.json`), held to shared's
  palettes and fonts by the Kotlin server's `BridgeTest`; a contract sample
- [x] The host's commands: `Cli`, started by the release's `bin/randogeddon` (`elixir/rel/tracker`)
- [x] The gateway's database role: `GatewayRole`, by the `Starter` after the migrations; `GatewayRoleTest.kt` and
  `IntegrityTest.kt`'s cases ported, logged in as the role on a real PostgreSQL
- [x] Found on the way: `contract/tracker/` wasn't among the inputs of shared's `jvmTest`, so a changed sample alone
  could be answered from Gradle's cache; it is now
- [x] The demo without the Kotlin tracker at all (a new database, its schema, the gateway's role and the logins made by
  the Elixir one), and on a database made by Kotlin's, taken over and given back
- [x] Found in it: people looked up by ID in place of their name (by the tests); every command ended with an `EXIT`
  line on stderr; without `libsctp1` Erlang's warning goes to stdout and breaks `slots --json`
- [x] Compared with Kotlin on the same database: `/bridge/info` with all 26 themes and different fonts (81 answers) the
  same; 26 commands with their texts and codes the same, but for the order of two JSON fields. A command takes about
  0.6 s
- [x] Checks: Elixir (Credo, Dialyzer, core 108, tracker 565, gateway 417 tests, 2 skipped), Kotlin's tests, the three
  images built from a clean clone, the audit, the demo started on them
- [ ] For the switch's image: `libsctp1` (52 KB) has to be in it, and `randogeddon` on its PATH has to be
  `/app/tracker/bin/randogeddon`

### 0.26.25 (built on 2026-12-26)
The user, 2026-12-26: "yes go for it", asked whether to start it and to copy live's database and session data to this
PC for the rehearsal (read-only on live, the copy deleted afterwards).
- [x] The tracker's image with the Elixir release: `debian:stable-slim` with `libsctp1`, `randogeddon` on the PATH,
  Docker's init as process 1; no native image is compiled in any image any more (the `NATIVE_*` settings are gone)
- [x] `scripts/deploy.sh` reads the schema's version from Ecto's table, or from Flyway's where there is only that one
- [x] The rehearsal on a copy of live's data, both trackers on the same database: Kotlin's logins, a new login with a
  password and two-factor login made by Kotlin; 716 answers as an Administrator and as eight users the same but for
  versions and times; 546 refusals of 26 routes the same; cookies, other sites' requests and the login's rate limit
  the same; both game servers started, 28 slots with eight of live's real tracker packs running, the same answers;
  a session finished on Elixir and its archive read on Kotlin, and the other way round, the same; back to Kotlin and
  forth again on the same database
- [x] Found in it: whole sessions copied out of the sessions' table at every question (950 MB and more); they are
  read without a copy now (`Dashboards`). Someone with no part in a session got `ONLY_ROLES` from the routes of a role,
  Kotlin says `NOT_PART` (its own tests install these routes without the guard above them)
- [x] Measured (MEASUREMENTS.md): as fast as Kotlin, about 350 MiB instead of about 150
- [x] The copy of live's data deleted
- [ ] Deviations: JSON fields in another order; a login request without a body gets 400 with an empty text
- [ ] Not tried: single sign-on against a real provider (live's settings aren't in the copy), a real player connected
- [x] Checks: Elixir (Credo, Dialyzer, core 108, tracker 569, gateway 417 tests, 2 skipped), Kotlin's tests, the three
  images built from a clean clone, the audit, the demo started on them. A tracker test that waited only 2 s for a
  connection failed once while Gradle compiled beside it: 10 s now

### 0.26.26 (built on 2026-12-27)
The user, 2026-12-27: "yes, start 0.26.26", the first step of `shared/` to TypeScript.
- [x] The texts (19 areas in English and German), the themes with their fonts, colours and stylesheets, the numbers'
  and times' formatting and the version are TypeScript in `web/src/lib/shared/`; the pages stay as they are, all
  behind `web/src/lib/shared.ts`. The mails' words stay the server's
- [x] Compared with Kotlin at each build: every one of 1,700 plain texts and 8,626 calls of texts with values, and
  both stylesheets, the same. It found one mistake: the language's own name missing in "Automatic (English)"
- [x] Kotlin's tests of them ported (words in every language, no value dropped, the marks, the palettes' contrast,
  the fonts' files and licences); `bridge-looks.json` held to the TypeScript themes
- [x] The fonts moved from `shared-js/fonts/` to `web/static/shared/fonts/`; the stylesheets made by
  `web/scripts/styles.ts` instead of Gradle
- [ ] Until 0.26.30 both copies of the texts are downloaded: the Kotlin library's answers still take their words from
  their own. The JavaScript is 586 KB compressed (gzip) instead of 548

### 0.26.27 (built on 2026-12-27)
The user, 2026-12-27: "yes, start 0.26.27", the second step of `shared/` to TypeScript.
- [x] The routes, the requests' paths and waits, the refusals, the login with its links, the sessions' page with the
  top card's switch, *Your account*, and the Administrators' sections (users, settings, versions, APWorlds, game icons,
  tracker packs) are TypeScript in `web/src/lib/shared/`; the pages stay as they are. The server's answers are read by
  small readers of the app's own (`json.ts`) that take and refuse what Kotlin's did
- [x] Compared with Kotlin at each build (`kotlin-app.test.ts`): both libraries called with the same answers (whole,
  and with one field at a time missing, empty or of another kind) and the same input. Its first version compared
  nothing of an object's values; mistakes made on purpose showed it, and it finds them now
- [x] Kotlin's tests of these parts ported (`app.test.ts`, `admin/admin.test.ts`)
- [x] 60 views (the login, the sessions, the account, the panel's Administrator sections with their accounts; both
  languages, wide and narrow) the same as 0.26.26's, text and pixels. Corrected in 0.26.28: the dashboard named here
  was the page of a session that doesn't exist; the real one is compared there
- [ ] A number is typed with the digits 0 to 9; Kotlin took other scripts' digits too
- [ ] The Kotlin library keeps its functions until the clean-up: the JavaScript is 589 KB compressed instead of 586

### 0.26.28 (built on 2026-12-28)
The user, 2026-12-28: "start 0.26.28", the third step of `shared/` to TypeScript.
- [x] A session's dashboard and the Watch page (the top card, the Overview, the people and their slots, the hints, the
  feed, *Your connection* with Randogeddon Bridge, the Watchers, the layout, the panels of a person and a slot), the
  long lists and the spoiler log are TypeScript in `web/src/lib/shared/` (`dashboard/`, `windowed.ts`, `spoiler.ts`);
  the pages stay as they are
- [x] What the Kotlin library still draws from them (the maps, the panel, the Blocked check) reads a summary or a
  slot's detail again as its own, in `shared.ts`, until 0.26.29 and 0.26.30
- [x] Compared with Kotlin at each build (`kotlin-session.test.ts`): 120 sessions and 150 slots made up at random, every
  answer with each field missing or spoilt, every percentage of seven slot sizes, 9,000 steps of a long list. Mistakes
  made on purpose in 31 places: 28 were found, the tests of the other three made sharper until they were, too
- [x] Kotlin's tests of these parts ported (`dashboard/dashboard.test.ts`, `spoiler.test.ts`, `windowed.test.ts`), the
  one that holds the shown fingerprint to the bridge's signing key too
- [x] 72 views (Home, a session's dashboard, the pinned feed, a person's and a slot's panel with its tabs, the Watchers,
  the Watch page, the spoiler log's tabs, a session in the panel; both languages, wide and narrow) the same as
  0.26.25's, live's version, in text and in pixels, but for a few pixels that also differ when the old one is compared
  with itself
- [x] Found by the browser tests: the panel's "… is support now." lost the name, as the list of accounts is the app's
  own now while the sentence is still Kotlin's. Every such place is compared now
- [ ] The JavaScript is 602 KB compressed instead of 589 until the Kotlin library goes

### 0.26.28.1 (built on 2026-12-28)
0.26.28's publish stopped at the audit (2026-12-28): Mint 1.12.1 (EEF-CVE-2026-155482, CVSS 6.3, fixed in 1.12.2),
published at 16:07 UTC that day, around the time of the version's own check. Nothing pushed; done as 0.26.18.1 was (a
fix version, v0.26.28 stays a tag without images).
- [x] Mint 1.12.2 in `elixir/mix.lock` (`mix deps.update mint`: nothing else changed)
- [x] Checked: Elixir (Credo no issues, Dialyzer 0, core 108, tracker 569, gateway 417 with 2 skipped); the images, the
  release's audit and the demo from a clean clone of v0.26.28

### 0.26.29 (built on 2026-12-28)
The user, 2026-12-28: "start 0.26.29", the fourth step of `shared/` to TypeScript.
- [x] The Session-Management panel (its sessions, a session's state and game server, the logs with their search, the
  people, the slots, the spoiler log's run, the logic, the Minecraft servers, the files), everything it asks, checks and
  sends, the cheats and support's help, and a new session with its YAMLs, locks, options, seed and generation are
  TypeScript in `web/src/lib/shared/manage/`; the pages stay as they are. Of Kotlin's library the web app still takes the
  maps, the item grid and the Blocked check
- [x] Compared with Kotlin at each build (`kotlin-manage.test.ts`): sessions, people and logs made up at random, every
  answer with each field missing or spoilt; the cheats' form through 200 times 30 changes and a new session's through 120
  times 25, made on both sides alike, with what each shows and sends after every one. Mistakes made on purpose in 49
  places: 47 were found; one was in a check without effect, which went, for the other (locks on with every slot open)
  there is a test now
- [x] Kotlin's tests of these parts ported (`manage/manage.test.ts`, `cheats.test.ts`, `new-session.test.ts`)
- [x] 132 pictures of 33 views (the panel with its questions, a person, the slots, the finished sessions, support's view;
  each cheat; a new session with its YAMLs, locks, a seed, while it generates and after it failed; both languages, wide
  and narrow) the same as 0.26.25's, live's version, in text and in pixels, but for a few pixels of a person's panel that
  also differ when the old one is compared with itself
- [x] Found by the image's build alone: SvelteKit keeps files named `server.ts` out of the browser, so the game server's is
  `game-server.ts`
- [ ] A slot's editor starts again when the slot was saved otherwise meanwhile, no longer when only a player's name changed
- [ ] The JavaScript is 606 KB compressed instead of 602 until the Kotlin library goes

### 0.26.30 (built on 2026-12-29)
The user, 2026-12-29: "start 0.26.30", the last step of `shared/` to TypeScript.
- [x] A slot's maps (the pack's with its logic, the generated one with its pins and notes), the pack's item grid and the
  Blocked check (its chain as text and as a picture, what is kept and released) are TypeScript in
  `web/src/lib/shared/` (`maps/`, `blocked/`); the pages stay as they are
- [x] The web app takes nothing of Kotlin's any more: `@randogeddon/shared` is a `devDependency` for the tests that
  compare the two, and goes with them in the clean-up
- [x] The JavaScript is 308 KB compressed (gzip) instead of 606 (0.26.29) and 554 (0.26.25, whose largest file, the one
  with Kotlin's, had 369: it has 120 now)
- [x] Compared with Kotlin at each build (`kotlin-maps.test.ts`, `kotlin-blocked.test.ts`): maps, packs and chains
  made up at random, also maps taller than a screen and chains longer than their picture (1,000 boxes), every answer
  with each field missing or spoilt. Mistakes made on purpose in about 25 places: those not found at first got tests
  (maps taller than a screen were never compared before). All but one are found by the comparison (of two ways equally
  far, the certain one is taken), that one by the app's own tests
- [x] Kotlin's tests of these parts ported (`maps/`: `maps`, `items`, `layout`, `world`; `blocked/`: `blocked`,
  `picture`): nothing lies on anything else and no line runs through anything, on 64 maps and 94 pictures
- [x] 340 pictures of 85 views (the maps in their views and sizes, the items, the generated map small and large, the
  Blocked check with its picture, its text, what is hovered and kept; the panel, the cheats, a new session; both
  languages, wide and narrow) against 0.26.25's, live's version: the text the same in all, the pixels in 332; in the
  other eight a few differ by at most 4 of 255 levels. Two of them, a person's panel, differ like that when the old one
  is compared with itself; in six, a large Blocked check, a line stands a hundredth of a pixel lower (378.125 is
  rounded up, Kotlin rounded it down)
- [ ] For an answer that lists one check twice for one item (the server never does) Kotlin's picture failed; this one
  draws the check once

### 0.26.31 (built on 2026-12-29)
The user, 2026-12-29: "start 0.26.31", the clean-up at the end of Phase 26.
- [x] The Kotlin tracker, gateway and `database/`, the native build, `shared/`, `shared-js/` and Gradle are deleted (about
  109,000 lines); they stay in Git up to `v0.26.30`
- [x] Moved before: the start scripts to `docker/`, `kotlin.Dockerfile` to `Dockerfile`, Flyway's SQL files to the
  tracker's test fixtures (only for the test that a database Flyway made is taken over). `elixir/VERSION` is the only
  place of the version
- [x] The Elixir tests' databases are made with the tracker's own migrations, their modules loaded once a run
- [x] `scripts/` (audit, demo, deploy, measure), the compose file and the documents without Gradle, the Maven mirror and
  its init script
- [x] What only Kotlin's tests checked: the browser tests' made-up answers are what the server sends. Now each of the 68
  with a sample in `contract/` is held to it (`contract.test.ts`; two answers of one field have none). Eight fields the
  server has are in no sample and listed in the test, looked up in the server's code
- [x] The layouts compared with Kotlin's at each build until now (64 generated maps, 94 Blocked check pictures) are held to
  a digest of themselves; a changed order of the picture's lines, made on purpose, is found by it
- [x] Gradle's step was 61 of the 128 seconds in which 0.26.30's tracker image was built for its check (with a filled
  cache); the images are as large as before (321, 803 and 671 MB)
- [ ] About 1,200 comments still name the Kotlin source a part was rewritten from (DEVELOPMENT.md says how to find it)

### The clean-up's rest (2026-12-29, no version)
The user, 2026-12-29: "clean-up the folder here", "run a new measurements test", "also you can move /discord in /.docs".
- [x] The Discord changelogs are in `.docs/discord/`; the scripts and documents say so
- [x] 0.26.31 measured against 0.26.1, the last version all in Kotlin (`MEASUREMENTS.md`): the build a third
  shorter, the page 59 % smaller, the tracker takes more memory, the gateway less
- [x] Gradle's leftover build output deleted from the project folder
