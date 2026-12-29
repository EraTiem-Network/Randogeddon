# Randogeddon's changelog for Discord, in English

What a release changes, in short: each version's section here is posted as one message into the English changelog
post of the Discord forum when the live server is updated to the version, together with every version live
skipped (`scripts/discord-changelog.sh`). The full notes are in `CHANGELOG.md`. Nothing above the first version is
posted.

How a section is written: a line `## <version>`, then the text as Discord shows it (its markdown: `**bold**`,
`- ` list points), newest version first. One line a paragraph or list point, however long: Discord keeps every
line break. With its heading (`## Randogeddon <version>`) a section has at most 2000 characters, Discord's limit
for a message; a release stops before it publishes anything where one is longer or missing.

## 0.26.31
**Behind the scenes**
- The last of the old server's code is gone: since the switch to the new server it was only kept to compare the two. Randogeddon is now simpler and quicker to build, and nothing looks or works differently for you.

## 0.26.30
**Improved**
- The dashboard loads faster: its code is a bit more than half as large to download as before.

**Behind the scenes**
- The maps, the item grid and the Blocked check now run on the web app's own code: the last of five steps that make the app simpler to build. The new code was compared with the old one on many made-up maps and chains, so nothing looks or works differently for you.

## 0.26.29
**Behind the scenes**
- The Management panel, with its cheats and the page for a new session, now runs on the web app's own code too: the fourth of five steps that make the app simpler to build. The new code was compared with the old one on many made-up sessions and forms, so nothing looks or works differently for you.

## 0.26.28.1
**Behind the scenes**
- A web library of the server updated for a security advisory (0.26.28 itself was never published).

## 0.26.28
**Behind the scenes**
- The dashboard of your session, the live feed, the watch page and the spoiler log now run on the web app's own code too: the third of five steps that make the app simpler to build. The new code was compared with the old one on many made-up sessions, so nothing looks or works differently for you.

## 0.26.27
**Behind the scenes**
- The login, your list of sessions, *Your account* and the Administrators' pages now run on the web app's own code too: the second of five steps that make the app simpler to build. The new code was compared with the old one, so nothing looks or works differently for you.

## 0.26.26
**Behind the scenes**
- The dashboard's texts, in English and German, and its themes have moved into the web app's own code: the first of five steps that make the app simpler to build. Every text was compared with the one before, so nothing looks or reads differently for you.

## 0.26.25
**Behind the scenes**
- The tracker, the part that shows you the dashboard, is now the newly written one. Its switch was rehearsed with a copy of the real data, back and forth. Everything looks and works as before, and you stay logged in.

## 0.26.24
**Behind the scenes**
- The new tracker now has everything the current one has, including what the Randogeddon Bridge asks it for. Next comes a rehearsal of the switch with a copy of the real data. It isn't in use yet, so nothing changes for you.

## 0.26.23
**Fixed**
- Administrators can now upload game icons up to 4 MB, as the panel says. Until now anything above about 190 KB was refused.
**Behind the scenes**
- The new tracker now has the Blocked check, the tracker packs' maps and the game icons. That completes the dashboard. It isn't in use yet.

## 0.26.22
**Behind the scenes**
- The new tracker went through its first complete test session with real game servers, from creating it to its automatic finish. What was still missing on the dashboard is in now: the live feed's list, your connection details and your slots' files. It isn't in use yet, so nothing changes for you.

## 0.26.21
**Behind the scenes**
- The new tracker now has the spoiler log, the cheats and the support's help. Next it goes through a complete test session. It isn't in use yet, so nothing changes for you.

## 0.26.20
**Behind the scenes**
- The new tracker can now create, manage, finish and delete sessions, and has the admin panel's settings. Cheats, support and the spoiler log come next. It isn't in use yet, so nothing changes for you.

## 0.26.19.1
**Fixed**
- When joining, your game client no longer shows "your client does not support compressed websocket connections". Your client was never the problem, and nothing was wrong with your game.

## 0.26.19
**Behind the scenes**
- The new tracker can now show a running session live, to its players and through a share link, and finished ones from their archive. It isn't in use yet, so nothing changes for you.

## 0.26.18.1
**Behind the scenes**
- A web library of the game servers updated for a security advisory (0.26.18 itself was never published).

## 0.26.18
**Behind the scenes**
- The new tracker can now follow a session: it connects to the game server and keeps its state as the current one does. It isn't in use yet, so nothing changes for you.

## 0.26.17.1
**Behind the scenes**
- A library in the game servers' image updated for two security advisories (0.26.17 itself was never published).

## 0.26.17
**Behind the scenes**
- The new tracker now knows the sessions and who has which part in them (Session-Managers, Support, Watchers). It isn't in use yet, so nothing changes for you.

## 0.26.16
**Behind the scenes**
- The new tracker can now log you in and show your account, as the current one does. It isn't in use yet, so nothing changes for you.

## 0.26.15
**Behind the scenes**
- The new tracker can now handle accounts (logins, two-factor login, password resets, single sign-on). It isn't in use yet, so nothing changes for you.

## 0.26.14
**Behind the scenes**
- The rewrite of the tracker (what runs the website and follows your games) has begun, beside the current one. Nothing changes for you yet.

## 0.26.13
**Behind the scenes**
- Maintenance: the server's building blocks now always come in their newest versions, and its log no longer shows false alarms while it starts. Nothing changes for you.

## 0.26.12
**Behind the scenes**
- The gateway's image is about 220 MB smaller: it no longer carries graphics drivers that the trackers, which run without a screen, never use. Nothing changes for you.

## 0.26.11
**Behind the scenes**
- The gateway (what hosts the game servers and connects you to them) is now the new one, rewritten from the ground up. Everything should work as before; if something doesn't, tell us.

## 0.26.10
**Behind the scenes**
- The new gateway can now host the Minecraft Dig slots' servers, as the current one does. It isn't in use yet, so nothing changes for you.

## 0.26.9
**Behind the scenes**
- The new gateway can now run PopTracker for the tracker packs' own logic, as the current one does. It isn't in use yet, so nothing changes for you.

## 0.26.8
**Behind the scenes**
- The new gateway can now run each session's logic (the available checks, what blocks a check), loading Archipelago's worlds once instead of once per session. It isn't in use yet, so nothing changes for you.

## 0.26.7
**Behind the scenes**
- The new gateway now handles APWorlds, game icons and tracker packs, as the current one does. It isn't in use yet, so nothing changes for you.

## 0.26.6
**Behind the scenes**
- The new gateway can now generate a session's seed and take uploaded seeds, as the current one does. It isn't in use yet, so nothing changes for you.
- The Minecraft server image is now named after what it runs: Minecraft Dig for Minecraft 1.19.4 with the Archipelago mod.

## 0.26.5
**Behind the scenes**
- The new gateway can now pass your game client's connection on to your session's game server, check your slot's password and wake a sleeping session, as the current one does. It isn't in use yet, so nothing changes for you.

## 0.26.4
**Behind the scenes**
- The new gateway starts game servers from a copy of Archipelago that is loaded only once, meant to start sessions faster with less memory (measured before the switch). One crashing session can't take the others with it. Nothing changes for you yet.

## 0.26.3
**Behind the scenes**
- The new gateway learns to handle the sessions' files and Archipelago's processes as safely as the current one. Nothing changes for you yet.

## 0.26.2.2
**Behind the scenes**
- The new gateway's build takes a fix's version number. Nothing changes for you.

## 0.26.2.1
**Behind the scenes**
- The server's images build again with the new gateway's test samples. Nothing changes for you.

## 0.26.2
**Behind the scenes**
- The first part of the server's new gateway, in Elixir, built beside the current one. Nothing changes for you yet.

## 0.26.1
**Removed**
- The old website's code, replaced by the new one since 0.25.10. Nothing changes for you; the server builds faster.

## 0.25.11
**Fixed**
- On a phone, a new session's ID field stays beside its label again.

## 0.25.10
**New**
- The new website is now the website: everything the current one had, made new, at the same address. Old links and bookmarks (also those to the preview at /next/) keep working.
- It can be installed as an app as before; an app installed from the old website changes over to the new one by itself, and it still opens without a connection with what it last loaded.
**Changed**
- Randogeddon Bridge keeps getting the themes' fonts from the same place.

## 0.25.9
**New**
- The management panel in the preview of the new website (/next/) now has everything the current one has: a new session (its ID, the YAMLs checked as they come, each slot's players, Open to all and Hosted, the locks, the options, a seed made elsewhere for Administrators, and the generation with its steps and log) and the Administrator's sections (the users and the settings for everyone, the APWorlds, the game icons, the tracker packs and the versions).
- Next, the new website takes the current one's place.
**Fixed**
- The preview's search and text fields and its page buttons are as tall as on the current website.

## 0.25.8
**New**
- The management panel in the preview of the new website (/next/) now does everything the current one does during a run: pausing, ending and reopening a session, deleting it, the game server's start, stop and restart, the console, adding people and changing their part, the share link, the slots' editor, trying the spoiler log and the logic again, the Minecraft servers' buttons and the finished sessions' buttons, each with the same questions as before.
- The cheats and the Blocked check with its picture are in the preview's panel too, also for support. A new session and the Administrator's sections are still made on the current website, which stays as it is until the new one is ready.
**Fixed**
- The preview's buttons are as tall as on the current website again.

## 0.25.7
**New**
- The preview of the new website (/next/) now has a session's spoiler log, as on the current website: its settings, where every item lies, the playthrough sphere by sphere, the paths and the whole log as text with its search. A running session's log still asks first.
- The preview also has the management panel, for now only to look at: a session's state and its game server, its people, slots, the spoiler log's run, the logic, the Minecraft servers, the files, the logs with their search, support's view and the finished sessions. Changes are still made in the current panel: a button at the top opens it at the same session. The current website stays as it is until the new one is ready.
**Fixed**
- Switching between light and dark in the preview no longer stutters on large sessions: the page fades as a whole.
- On a phone the preview's logo at the top is whole again, and long section subtitles no longer make the page scroll sideways.

## 0.25.6
**New**
- The preview of the new website (/next/) now has a session's dashboard: the top card with the session's progress and its pills, the overview, Your connection with your slot's password, its files and Randogeddon Bridge, the players, the hints and the live feed (right, left, below, hidden or pinned as a window over the page, as you left it), the games' uploaded icons, the Watchers card where players add watchers and make the share link, and the panels for each player and each slot, with the choice of the logic that counts a slot's available checks.
- A slot's Map tab in the preview, as on the current website: the pack's map with its places in their checks' states, its three views (Pack logic, Mixed, Generated), Follow, the filter and the legend, zoom and moving it, the generated map, the pack's item grid, and the map over the whole window or in full screen. The current website stays as it is until the new one is ready.

**Fixed**
- The preview no longer loads itself again at every move from page to page.

## 0.25.5
**New**
- The preview of the new website (/next/) now has the login and everything up to a session's dashboard: logging in (with the second factor, an invitation, a forgotten password and the login through the provider), the top card with its buttons, the list of your sessions and Your account with all its settings.
- A session's dashboard, its spoiler log and the panel follow in the next versions; until then they say so. The current website stays as it is until the new one is ready.

## 0.25.4
**New**
- The preview of the new website now has the share link's page: put /next/ in front of a share link's # (https://randogeddon.eratiem.net/next/#/watch/…) to watch the session there, live, with the same panels for each player and each slot as on the current website. The map in a slot's panel follows in a later version.
- Share links still open the current website, which stays as it is until the new one is ready.

## 0.25.3.1
**Security**
- The preview of the new website is now built on SvelteKit 3, which fixes five known vulnerabilities of the version it used before.

## 0.25.3
**A new website is on its way**
- We are rebuilding the website with the same look, as a normal web page instead of one drawn picture, so text and the browser's own tools work as on any other page.
- A first preview of its look: https://randogeddon.eratiem.net/next/#/kit shows every theme in light and dark mode and the building blocks of the new pages. The current website stays as it is until the new one is ready.

## 0.25.2.1
**Fixed**
- The server update's check no longer takes the hosted Minecraft servers for down when they are running.
- Watching by a share link, you can choose the theme and switch between light and dark mode now; your browser keeps both for your next visit.

## 0.25.2
**Bridge: more to copy**
- Next to the slot's name there is now a copy button.
- The address's copy menu now also offers 127.0.0.1:port besides localhost:port. Use it when a game can't connect to localhost (seen with Minecraft on Windows).

**Behind the scenes**
- The database and the Java of the hosted Minecraft servers now get their newest patch release with every update instead of a fixed one.

## 0.25.1
**Security**
- The bridge is now built with Go 1.27.5, which fixes four known vulnerabilities in Go's standard library.
- Three advisories in a library of the game server's image (orjson, no fix yet) are reviewed and accepted: only a few games use it to read their own data, not the game server.

## 0.24.22
**Fixed**
- In a slot's panel, the count in each list's heading now follows the filter on the Checks and the Transported items tabs: it shows how many rows the filter finds instead of the whole list's size.

## 0.24.21
**Fixed**
- Cheats: a location whose name ends in a space (a few in Elden Ring) can now be checked; it was refused as not open.
- Cheats: checking a slot's locations no longer shows the slot as online when nobody is playing it.

## 0.24.20
**Fixed**
- Cheats: checking hundreds of locations at once no longer freezes the game server. They now go to it in a few commands instead of one each, so nobody gets disconnected and the live feed shows what they sent.
- Marking text no longer makes the page jump: in the Session-Management panel, the spoiler log and everywhere else.

## 0.24.19
**Randogeddon has a logo**
- A die falling like a meteor: in the dashboard's head, on the sign-in page, as the icon of the app and of the browser tab, and in Randogeddon Bridge (on its page and as the icon of its Windows program).

**Blocked check: tidier lines in the picture**
- The lines run level and upright with rounded corners now, instead of long slanted curves.
- Lines to the same check join into one and arrive as one arrow; the lines of one check or item leave as one and branch off.
- No line runs through a slot's panel, a box or an item any more: they pass between them or around them. Where two lines cross, they cross at a right angle.

**Cheats: only the available locations**
- "Check a location" has a switch "available": the list then shows only the locations the slot can reach right now, the same ones its count of available checks is made of.

**Fixed**
- Spoiler log: "Placements" and "Paths" load again; they had been stuck on "Loading…".

## 0.24.18
**Blocked check: resolve fully**
- A new tick "resolve fully": the lookup follows the chain to its end instead of stopping at "the chain is deep enough here". That can take up to 5 minutes; a line shows how long it has been running.
- A check that is reached on several ways is now one box, and every line runs to it. A click on a box lights up all ways to it.

**Cheats: several at once**
- "Give an item" and "Check a location" have a list with ticks now, with a search, "all shown" and "none". An item can be given several times by a count beside it.
- Several items or locations are one cheat: one question before, one entry in the cheats' log, one line in the live feed. If one of them can't be given or checked, nothing is sent.
- Releasing the checks kept in the Blocked check's picture is one cheat as well.
