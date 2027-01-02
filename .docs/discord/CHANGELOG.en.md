# Randogeddon's changelog for Discord, in English

What a release changes, in short: each version's section here is posted as one message into the English changelog
post of the Discord forum when the live server is updated to the version, together with every version live
skipped (`scripts/discord-changelog.sh`). The full notes are in `CHANGELOG.md`. Nothing above the first version is
posted.

How a section is written: a line `## <version>`, then the text as Discord shows it (its markdown: `**bold**`,
`- ` list points), newest version first. One line a paragraph or list point, however long: Discord keeps every
line break. With its heading (`## Randogeddon <version>`) a section has at most 2000 characters, Discord's limit
for a message; a release stops before it publishes anything where one is longer or missing.

## 0.27.23
**New**
- Big games finally get a map you can follow: long rows of areas now run down the page instead of far off to the side.
- You can select and copy the names on the map.
- Slow connection? Our meteor keeps you company while the dashboard loads.

**Changed**
- Session managers: the "Blocked check" picture is calmer. Lines shared by lots of checks stay in the background until you point at them, and the checks you picked stand out clearly.

**Fixed**
- Releasing or collecting a slot from the management panel no longer makes it look like someone is playing.
- A finished game no longer claims there are checks left to do.
- Reached your goal? The feed now says so right where your items are released, instead of burying it under hundreds of lines.

## 0.27.22
**New**
- When you create a session, everything from Plando is switched on right away, including items. If your YAML places something by hand, it just works.
- Not sure which kind of hints to pick? The little "i" now lists all three ways next to each other.
- Setting up your slot got tidier: what an option does now sits behind the little "i" next to its name.
- Leaving a number to chance? Pick the range it may land in, on a slider with two knobs.

**Fixed**
- The spoiler log page shows everything your games have to say. Some of it used to hide in the full text.

**Under the hood**
- Custom games are kept apart more strictly: a running session only loads the ones it plays.

## 0.27.21
We went through the whole dashboard on a phone and a desktop and fixed what we stumbled over.

**Fixed**
- Light mode is easier to read: small coloured text like the pills and slot names is darker now.
- On a phone, "Your account" fits the screen again, a slot's numbers are no longer cut off, and the little buttons are easier to hit.
- "Forgot password" no longer goes missing from the login after you've reloaded the page a lot.
- Open a spoiler log from a link, and the top of the page shows the session instead of connecting forever.
- The descriptions of the games read like normal text, without line breaks in odd places.

## 0.27.20
**New**
- A few games can't be generated on our server because it doesn't have their ROM. You now see that right on the game's page and when picking a game for your slot, not only once everyone is waiting for the session. It's just a handful: most games are fine without.

**Fixed**
- The full "Blocked check" no longer gives up when the connection hiccups for a moment while it's thinking.

## 0.27.19
**New**
- Pick your own hints! Sessions can now be created with "Own picks": choose an item you need, and everyone learns whose world it's in, but not where. By default you can have two open at once; find the item and you get the next pick.
- Added to a session that's being put together? You decide first whether you're in. That goes for invitations by mail too: decline, and no account is made.
- Setting up your slot, the form and the YAML now go hand in hand. Upload your YAML, tweak it in the form, and the rest of your file stays just as it was.

**Improved**
- Found a key? The slot opens right away.
- Putting a session together is tidier: slots are sorted by player, the settings have some order, and numbers have a slider.

## 0.27.18
**New**
- Create a session together, right on the website: invite your people, everyone picks their own game and options, and off you go. No more collecting YAML files.
- Every option of a game comes as a simple form with explanations and presets. Leave alone what you don't care about. Prefer your own YAML? Write or upload it there.
- Happy with your slots? Lock in. Once everyone has, the session manager hits Generate. Until then you can still change your mind.
- Whoever starts the session decides what you see of each other: everything, just the games, or only who is locked in. It's fixed from the start, so surprises stay surprises.
- Session managers can play along or just organize, and help out with anyone's slots.

## 0.27.17
**New**
- A game's APWorld got an update mid-session? Your session simply stays on the version it started with. Available checks, Blocked check and the spoiler log keep working.
- When you create a session, you can now pick an older version of a game's APWorld, for example because not everyone has updated yet. Without a choice you get the newest.

## 0.27.16
**Improved**
- On the start page, every card now shows the session's name as its title, so you spot yours right away.
- Sessions are kept apart more strictly on the server: whatever runs in one can't get at another one's files.

**Fixed**
- Some tracker packs can't follow Archipelago at all, and their map was stuck at "starting…" forever. Now it tells you, and shows what the session's logic says is reachable.

## 0.27.15
**New**
- Shared links now show the real thing: if a game has a tracker pack, everyone with the link sees its map and items, not just the generated map.
- Resolving a blocked check fully takes too long? Session managers and support can now stop it.

**Improved**
- Tracker packs can be up to 96 MB, which makes room for the really big ones.

## 0.27.14
**New**
- Every game now has its own page. Click the book at the top: you'll find all the games you can play here, with a short description, setup guides, links and every option explained.
- Need a YAML? Each game's page has the template ready to copy or download, and some games come with presets.
- If a game needs an APWorld, you can download exactly the one our server uses.
- New to this? "How do I take part with a game?" walks you through it in four steps.

**Improved**
- A slot's panel glides smoothly to its new size when you switch tabs.
- Managing a session: people, cheats, the Blocked check, files and logs each have their own tab now.

## 0.27.13
**New**
- Big moments get noticed: when a slot is unlocked, reaches its goal, is completed or gets released, its card puts on a little show and a banner at the top tells you who it was. Click the banner to jump to the slot. If it happened while you were away, you'll see it on your next visit.
- There's a sound to go with it. Don't want it? Turn it off right on the banner or in your settings.
- Received and sent items now show two numbers: all items, and next to the star just the progression.
- Spoiler log: "Everything" now also shows what's still unchecked, and World Keys tell you which slot they open.

**Improved**
- The page's animations take it slower, and when loading, the page comes in piece by piece.

**Fixed**
- After a session ended, the spoiler log forgot which checks were done.
- After a server restart, a slot's panel could show no available checks for a while. Now you see the last known ones.
- Share links now show when the available checks aren't up to date.

## 0.27.12
**New**
- Avatars! Upload a picture in your settings, crop it, done. It shows up everywhere your initial used to be.
- Every avatar is checked automatically before anyone else sees it. That happens on our own server, your picture isn't sent anywhere else. If yours gets refused by mistake, try another one.
- Randogeddon moves: the page builds up when you load it, and views, tabs, windows and player cards glide to where they belong. If your system is set to reduced motion, everything stays still.

**Improved**
- The management panel is now split into tabs, so there's a lot less scrolling.

**Fixed**
- Two spots in the management panel that didn't fit on phones.

## 0.27.11
**Improved**
- Everyone made it to their goal? Then you get your meteor, even if some checks are still open. Until now the finale only showed up at 100 %.

## 0.27.10
**New**
- Relive your session: once it has finished, "Replay" on the dashboard plays the whole thing again by itself. Watch items fly between your games in the orbit, see your slots overtake each other in the race, or follow it all on the familiar dashboard. The whole session takes 1, 3 or 10 minutes, and you can jump anywhere on the timeline.
- Made it to 100 %? Then your session goes out with a bang: a meteor strikes, followed by your numbers. You'll see it once automatically, and "Finale" brings it back any time.
- Both work with a share link too, so your viewers can join in.

**Good to know**
- Sessions that have already finished have a replay as well. In older ones the names of the items may be missing.

## 0.27.9
**Behind the scenes**
- Nothing changes for you this time: the daily backups are smaller now. Your sessions' files and saves get a backup of their own, which is only made again when something in them has changed.

## 0.27.8
**Improved**
- The Blocked check answers much faster in most cases. It now goes straight for the shortest way to your check, the one with the fewest items, and sometimes finds a shorter one than before.
- Want to see the other ways too? Tick "show every way" and they're added to the answer you already have. That can still take a few seconds.

## 0.27.7
**New**
- The live feed now goes all the way back to the start of the session. Filters and search cover everything too. In sessions that are already running, the older entries show up once the game server has been started again.
- You can now also sort the players by slot name or slot progress, and a new pin button always shows you first. Your browser remembers both.

**Fixed**
- Minecraft Dig: as long as someone is playing on the Minecraft server, the session no longer falls asleep.

**Good to know**
- An empty Minecraft server now stops after 5 minutes. It starts again as soon as someone joins, and your world is kept.

## 0.27.6
**Behind the scenes**
- The dashboard now gets the map packs and their pictures straight from the database and no longer needs any files on the server. That was the last thing it kept outside. Nothing changes for you.

## 0.27.5
**Behind the scenes**
- The games we add ourselves and the map packs for the tracker are now stored in the database too. If one of their files on the server goes missing or breaks, it is restored the next time the server starts. Nothing changes for you.

## 0.27.4
**Behind the scenes**
- Your progress is now safer: the game saves live in the database as well, updated every few minutes while you play and whenever a game server goes to sleep. They are part of every backup.
- If a save on the server goes missing, the session carries on from the stored one instead of starting from scratch. A damaged save never overwrites a good one.

## 0.27.3
**Improved**
- Reaching the goal now counts towards the progress: 100 % means every check and the goal, for a slot, a player and the whole session. If the last goal is still missing, it says so instead of showing 100 % too early.

**Behind the scenes**
- A session's seed, spoiler log and YAMLs now live in the database, so every backup includes them. If one of these files gets lost or damaged on the server, it is restored by itself at the next start.

## 0.27.2
**New**
- The live feed shows the date wherever a new day begins, so you can tell yesterday's items from today's.
- Every slot now tells you how long ago its last check was and when somebody was last connected. A player's card shows when they were last online.
- Administrators can switch between all sessions right in the top card, even if they only play in one of them.

**Improved**
- "Complete" now really means finished: a slot that has done every check but hasn't reached its goal yet is no longer counted as finished.

**Fixed**
- Large games such as Minecraft Dig could show as "released" although nobody had released them: they had simply reached their goal. They now show as complete.

**Behind the scenes**
- We condensed the full changelog, so it is much quicker to read.

## 0.27.1
**Improved**
- Deleting a session now really deletes it: its seed and save go with it, also if it was still running. If you want to keep a session's files, disable its auto-deletion before you delete it. The question before deleting tells you which of the two happens.

**Behind the scenes**
- The game icons moved into the database, so every backup has them. More will follow there in the next versions.

## 0.26.32
**Improved**
- Updates of Randogeddon are quicker: when somebody was watching a session, the website used to be away about half a minute longer than needed.

**Fixed**
- The help text for tracker packs was out of date: maps are coloured by the pack's own logic, and by Randogeddon's only where the pack's isn't there.

**Behind the scenes**
- Administrators have an emergency way in if their usual login service is down.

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

## 0.24.17
**New**
- Blocked check: Session-Managers and support can release the checks they have kept in the picture with one button. It asks before it does.

## 0.24.16
**Improved**
- The picture of the Blocked check can now fill the whole window or the full screen, just like the maps. The checks you kept stay kept.

## 0.24.15
**Fixed**
- The pack logic on a map no longer gets stuck because PopTracker is waiting for an answer about a pack update.

## 0.24.14
**New**
- Blocked check: you can now ask about an item too, and see where its copies lie and what blocks them.
- The answer is now a picture, with a panel for each slot and lines from every check to the items it waits for. Green is what a slot can reach now. The text is still there.

**Fixed**
- Your text clients no longer fill up with "… tracking … has joined" and "… has stopped tracking the game" from Randogeddon's own connections.
- When the pack logic of a slot keeps failing, it is tried again after a growing pause instead of every few seconds.

## 0.24.13
**New**
- Blocked check: for an open check, Session-Managers and support can look up what it is waiting for, step by step across all slots. It tells where items lie, so it asks before the first lookup.

**Improved**
- The generated map uses its empty space and is much less tall for large games.
- Point at a box on the generated map and the way to it stands out.

## 0.24.12
**New**
- The Map tab has three views: Pack logic (the game's map with the tracker pack's own logic), Mixed (the game's map with the session's logic) and Generated (a map made from the session's logic).
- Is there both a pack logic and ours for your slot? Then you choose at "Available by" which of them counts its available checks. The choice applies to everyone who sees the slot.

**Improved**
- Long lists scroll all the way through, without turning pages.
- The generated map is smaller and calmer. Point at a panel to see its other connections, click to keep them.

## 0.24.11
**New**
- The tracker pack's item grid now stands beside or below the map. It shows your items just as PopTracker does, with their counts.
- If the pack has several layouts, you can switch between the compact one and all of them.
- While the game server sleeps, and in finished sessions, you see the last known state.

## 0.24.10
**Improved**
- The game's map now fits its frame. Zoom with the wheel or two fingers, drag to move it, double-click to see all of it again.

**Fixed**
- A locked slot no longer shows available checks before its key is found.

## 0.24.9
**New**
- If your game has a tracker pack, the dashboard now counts your available checks by the pack's own logic, so the number, the list and the map agree.
- A small map beside the number tells you that it comes from the pack. Checks the pack doesn't know are still counted by our logic.

## 0.24.8
**New**
- The game's map can now use the tracker pack's own logic: green is reachable, yellow is reachable with a sequence break, blue can only be looked at, red is out of reach.
- You can switch between the pack's logic and ours.
- With Follow, the map changes to the area the pack switches to, as in PopTracker.

## 0.24.7
**Fixed**
- Administrators can really upload game icons now; in 0.24.6 that only gave an error.
- Tracker packs: the places of some packs are matched better with the checks.

**Behind the scenes**
- PopTracker now runs on the server. The next versions use it for the packs' own logic on the map.

## 0.24.6
**New**
- Games can have icons: Administrators upload a picture for each game, and it takes the place of the initials on the dashboard.

**Fixed**
- Tracker packs with .jsonc files now show their maps too.

## 0.24.5
**New**
- Real game maps! If an Administrator has added a PopTracker pack for your game, your slot's Map tab shows its maps, with your checks in the right places.
- Green squares are available, red ones still open, grey ones checked. Point at a square to see its checks.
- You can zoom, filter and fill the whole screen, and switch to the generated map at any time.

## 0.24.4
**New**
- Finishable: a hollow flag shows that a slot can reach its goal with the items it has now. A person's card says how many of their slots are finishable.

## 0.24.3
**Improved**
- On the map, a lock now stands right in front of the area it closes and names the item that opens it.
- The map is more compact, even for games with very big regions.

**Fixed**
- Names in the map's lowest boxes are no longer cut off when you point at them.

## 0.24.2
**Improved**
- The long list of blocked areas above the map is gone. Instead, a lock in the box itself names the item you need.
- The map no longer tells where that item lies.

## 0.24.1
**Lockageddon is here**
- New sessions with locks use our own Lockageddon. When a slot's key is found, a normal item is handed out along with it, so keys no longer push items out of the pool.
- A slot can have several keys; any one of them opens it. With SyncLock, several slots open together with one key.
- Some games have their own word for a key: in The Wind Waker you find a Boat.
- Sessions already running keep the locks they have.

**Improved**
- The map draws all its connections as lines.
- The form for a new session is easier to use on a phone, and takes you to your session once it is generated.

**Security**
- The locks are better protected.

## 0.23.11
**Fixed**
- When a key is found, its slot opens after about a second instead of up to 15.
- Hints for an item only offer real items now, no more internal entries.
- The panel says so when a game server can't read its save.

## 0.23.10
**New**
- Trackers and clients that are web pages, such as the one for Skyward Sword HD, can now connect: enter your session's address without a port.
- A cheated hint for an item can name just the slot it lies in, without the location. That is the default now; "Slot and location" gives you the full hint.

**Fixed**
- Randogeddon Bridge also offers you sessions in which you are support or a Watcher and play yourself.

## 0.23.9
**New**
- Forgot your password? The login page can now send you a mail with a link to set a new one.
- An eye in every password field shows what you typed.

**Security**
- New passwords that are too easy to guess are refused. Your current one keeps working.

## 0.23.8
**New**
- Enter confirms a question on the page, Escape cancels it.

**Improved**
- The page rests while its tab is in the background and is up to date again as soon as you come back.

**Fixed**
- Slot names such as "100%" are allowed again.

## 0.23.7
**Security**
- The server and our builds are better secured.

**Behind the scenes**
- Updates now run more reliably, and going back to an older version is safer.

## 0.23.6
**New**
- If our logic may be wrong for a slot, a warning now says so at its checks and its map.

**Fixed**
- Slots that started locked show their available checks and their map once they are open.
- The available checks match your seed better.
- If a save can't be read, the game server stops instead of starting over with a new game. The save is kept.
- Generating with locks fails far less often.

**Security**
- The game servers and your passwords are better protected. `!getitem` is off for everyone; items by cheat only come from the panel.

## 0.23.5
**Good to know**
- After this update, everyone has to log in once more.

**Improved**
- You can use the whole page with the keyboard and always see where you are.
- The map and the slot panels run more smoothly.
- If you are in exactly one session, you go straight to it.

**Fixed**
- An open dashboard carries on by itself after a server update, without a reload.
- 100 % now really means that every check is done.

**Security**
- Your login is better protected, and a running session's spoiler log always asks before it opens.

## 0.23.4
**Good to know**
- If you turned on two-factor login a long time ago, your old recovery codes may be gone. Look under "Your account" and make new ones if needed. Your authenticator works as before.

**New**
- Our mails now give times in your own time zone.

**Fixed**
- A new session no longer shows leftovers of an older one with the same ID.

**Security**
- The database is better protected.

## 0.23.3
**Randogeddon Bridge**
- The bridge stays open while a game is connected, even if you close its page. It quits when the last game has left.
- It shows your sessions by their titles, and also those in which you only play slots that are open to all or hosted.
- A short outage of the server no longer logs you out, and a refused connection now says why.

**Security**
- The connection and your keys are better protected. Please download the new bridge.

## 0.23.2.9
**Improved**
- The map follows open ways first: an area you can reach no longer hangs behind a blocked one if there is an open way to it.

**Fixed**
- "Copied" only appears when the copy really worked.
- One broken Minecraft Dig file no longer affects the other slots.

## 0.23.2.8
**New**
- The spoiler log is much easier to read: the settings, the placements of all items and the paths each have their own view. You can search placements and paths and narrow them to a slot.
- The whole log as text is still there, in a tab of its own.

## 0.23.2.7
**Improved**
- A pinned live feed now floats on the dashboard too, and the players get its space. Your browser remembers where you put it.

## 0.23.2.6
**New**
- The map shows which areas you can't reach yet: they are dimmed and have a lock.

**Improved**
- The map is more compact.
- The numbers for received and sent items on a slot now count all items, not just progression.

## 0.23.2.5
**Behind the scenes**
- Building a new version takes less memory. Nothing changes for you.

## 0.23.2.4
**Improved**
- The spoiler log, hints and cheats are ready as soon as the session is. The playthrough and the paths follow once they have been worked out, each in its own tab.

## 0.23.2.3
**New**
- You can pin the live feed. It then stays with you as a small window on every page, and you can move or fold it.

**Improved**
- Every copy button now shows that it worked.

## 0.23.2.2
**New**
- The map can now fill the whole window or the full screen.

## 0.23.2.1
**Improved**
- A sleeping game server only wakes up when someone joins with the right password.

**Removed**
- `!admin` no longer works in the game chat.

**Security**
- The game servers are better separated from the rest of Randogeddon.

## 0.23.2
**Fixed**
- Players no longer stay shown as connected after a server restart.
- Game servers that fail to start or stop no longer get stuck, and neither do cancelled generations.

**Security**
- The game servers are better protected against overload.

## 0.23.1.1
**Improved**
- The map is now a tidy tree whose lines never cross. Point at a box to see what else it connects to.
- You can scroll large maps sideways and drag them with the mouse.

## 0.23.1
**Improved**
- The status at the top now says what it means: the game server or the logic.

**Fixed**
- A sign-up or invitation that fails halfway can simply be repeated.
- A short database problem no longer locks you out of your session.

**Security**
- We checked the whole tracker and made accounts, logins and sessions safer. If someone loses a slot, slots they shared may get a new password; you find it on the dashboard.

## 0.22.4.1
**Fixed**
- The map now works for games with unusual region names.
- If the logic fails for one slot, the others still get their available checks.

## 0.22.4
**New**
- Every game gets a map! The new Map tab in a slot's panel shows its regions as boxes and its checks as dots: checked, open or available now.
- The map is made from the session's logic and gives nothing away: you only see what a check held once it is checked.

## 0.22.3
**Improved**
- A slot's panel now has tabs for its checks, transported items and connections, with one filter for both columns.

**Fixed**
- The overview counts locked slots as not started, so the numbers add up again.

## 0.22.2
**Improved**
- "Your connection" is more compact: long names stay on one line, and you see all of it when you point at it.
- Randogeddon Bridge also lets you copy just the host or the port of an address.

**Fixed**
- On a phone, a session's buttons in the panel are no longer cut off.
- A space in a new session's ID becomes a hyphen as you type.

## 0.22.1
**Improved**
- "Your connection" uses icons for copying and showing the password.
- When you create a session, the ID field only takes what is allowed, and Plando has its own row.

**Fixed**
- After generating, the panel really goes to the new session.

## 0.21.8
**Improved**
- The panels of slots and players open quickly even with thousands of checks, and you can filter the remaining ones.
- The checks you can reach now are listed first and marked green.
- You can copy the server's address whole, or just its host or port.

## 0.21.7
**New**
- Session-Managers can now switch "Hosted" on and off for a slot while the session runs.

**Improved**
- Cheats: "Unlock" now takes a slot's key from the world it lies in, as if it had been found there. You can also just get a hint for it.
- A hosted Minecraft server stops together with its session.

## 0.21.6
**Improved**
- The players' cards fill the dashboard without gaps.

**Behind the scenes**
- The hosted Minecraft servers now run separately from the other game servers.

## 0.21.5
**Improved**
- The page now uses the full width of large screens, so more players fit side by side.

## 0.21.4
**Improved**
- New icons for sent items, released slots and available checks.

## 0.21.3
**New**
- Session-Managers can change who plays a slot while the session runs, and invite new players by mail right there.
- If someone loses a slot, it gets a new password. The remaining players find it on the dashboard and in the bridge.

## 0.21.2
**New**
- A slot can be open to all: everyone in the session may play it. On the dashboard it has its own card, "Everyone".
- A hosted slot can now also be kept to certain players.

## 0.21.1
**Improved**
- All logs of a session are now together at the bottom of the panel, in tabs. You only see the ones you may read.

## 0.20.6
**Behind the scenes**
- The work on hosted Minecraft Dig servers is done. Next on the list: maps for your games.

## 0.20.5
**Improved**
- An Administrator now decides for each Minecraft Dig slot whether Randogeddon hosts its server. If not, you run it yourselves.
- The session's players reach the hosted server through Randogeddon Bridge (0.20.5 or newer), without needing the slot's password.

## 0.20.4
**New**
- The panel has a Minecraft section: Session-Managers see whether a server is running and who is on it, and can start and stop it.

## 0.20.3
**New**
- You reach a hosted Minecraft Dig server through Randogeddon Bridge: open the slot there and enter the address it shows under "Direct Connection" in Minecraft 1.19.4.
- If the server is asleep, joining wakes it up. That can take a moment.

## 0.20.2
**Behind the scenes**
- Randogeddon can now run the servers for Minecraft Dig itself. They keep their world and sleep when nobody plays. How you get onto them comes next.

## 0.20.1
**Behind the scenes**
- We are preparing hosted servers for Minecraft Dig. Nothing changes for you yet.

## 0.19.20
**Behind the scenes**
- We closed this phase of the work and planned the next one. Nothing changes for you.

## 0.19.19
**New**
- Two cheats for locked slots: "Check its key's location" checks the place where the key lies, as if its player had found it. "Unlock" opens the slot without checking anything.
- Session-Managers, Administrators and support can use them. Like every cheat, they show up in the live feed.

## 0.19.18
**New**
- Every slot now shows how many deaths (DeathLink) and traps (TrapLink) it has passed on to others. The player's card adds them up.

**Improved**
- The players' cards and slots now use icons with a number, as the Overview does. Point at one to see what it means.

## 0.19.17
**New**
- Every slot now shows how many checks it can make right now, with the items it has. The player's card adds them up.
- The top of the dashboard shows whether the logic behind that number is running. While it isn't, you see the last known number in grey.
- There is no number for seeds made elsewhere, races and older sessions.

**Improved**
- On a phone, the buttons at the top wrap onto a second line when they don't fit.

## 0.19.16
**Improved**
- The Overview's tiles now show icons with a number. Point at one to see what it means.
- The Session tile shows whether the game server is running, and for how long it has run.

**Fixed**
- On a phone, headings such as "Hints" are no longer broken apart: the filters move below them instead.

## 0.19.15
**Improved**
- You now only see how many progression items a slot has received and sent, not how many there are in total. That would give away how much is still missing.
- The Overview's tiles have icons, and their details are easier to tell apart.
- The player's card shows the finished slots in one place, such as "1 / 3 done".

## 0.19.14
**Improved**
- The two progress bars now have icons instead of labels, which leaves more room for the bars: a check mark for checks, a star for progression checks.

**Fixed**
- Players' cards and slots are no longer cut off at the bottom.

## 0.19.13
**New**
- Each slot now shows how many progression items it has received and how many it has sent to others.

**Improved**
- The second progress bar now counts the progression checks in the slot's own world: the places that hold an important item for anyone.
- The line under a player's name is tidier.

## 0.19.12
**Improved**
- Checks and progression now have a progress bar each, for every slot and every player. Until now they shared one line, although they count different things.

## 0.19.11
**New**
- The Overview has new tiles for the items sent and for deaths and traps. It also shows how old the session is and how long its game server has been running.

**Improved**
- A slot's state is clearer: released, complete, goal, locked, online, idle or not started, with the matching time beside it.
- "Online" replaces "playing", because all we can know is that a game is connected.

## 0.19.10
**Fixed**
- The dashboard is no longer empty while the game server sleeps. You see the last known state until someone plays again.

**Behind the scenes**
- Your sessions' history and the finished sessions are now kept in the database and are part of the daily backup.

## 0.19.9
**Fixed**
- The live feed no longer misses anything while the dashboard restarts. Items, hints, goals and chat turn up afterwards with the right time.
- If you wake a sleeping session by connecting, you are shown as online right away.

## 0.19.8
**New**
- Administrators can start a session from a seed that was generated elsewhere, for example with the Archipelago Launcher. They upload its ZIP file instead of YAMLs.
- Such a session has no locks, and it has a spoiler log only if the seed brings one.

## 0.19.7
**Fixed**
- Some seeds never got a playthrough in their spoiler log, because Archipelago stopped with an error. You now get a longer version that lists every progression item, and the page says so.

**Improved**
- If a spoiler log couldn't be completed, Session-Managers can start it again with "Try again".
- The downloads of Randogeddon Bridge now have their version in the file name.

## 0.19.6
**New**
- The live feed shows deaths (DeathLink) and traps (TrapLink), with a filter of their own.
- You can search the live feed and go back through older events page by page.

**Fixed**
- Games that only send a password when asked for one, such as Brotato, can connect now.

## 0.19.5
**New**
- A new session has more options: what the YAMLs may set by hand (plando), generating without progression balancing, and race mode. A race has no spoiler log.
- If several games are connected to a slot, the dashboard says how many.

**Improved**
- "Sort" now also orders the slots of each player.

**Fixed**
- Slots no longer change places every time you look.

## 0.19.4
**Improved**
- Several sessions can now generate at the same time, so you wait less for yours. New sessions go before the spoiler logs that are still being worked out.
- The spoiler log and the cheats only appear once they are ready to use.

## 0.19.3
**Improved**
- New sessions start sooner: the longest part of the spoiler log is now worked out in the background, while you can already play.
- The dashboard shows while that is going on. The spoiler log, hints and cheats follow as soon as the playthrough is ready.

## 0.19.2
**Improved**
- While a session generates, you now see how long it has been running and whether it is working, waiting for its turn or no longer responding. The playthrough in particular can take long and say nothing meanwhile.

## 0.19.1
**Fixed**
- After "Generate and start", the page goes back up to the progress bar instead of leaving you far below it.

## 0.18.18
**Improved**
- The Administrators' "APWorlds" section is now called "Archipelago". It lists the supported versions and all games together, the bundled ones and those from APWorlds, and you can filter them.

## 0.18.17
**Behind the scenes**
- We closed this phase of the work and planned the next one. Nothing changes for you.

## 0.18.16
**Improved**
- The APWorlds are now listed by game and version instead of by file name. Point at one to see its file and the oldest Archipelago version it needs.

## 0.18.15
**Improved**
- You can now select and copy the text of a tooltip. Long error messages also have a "Copy" button.

**Security**
- Only Administrators now see the email addresses of invited players. Everyone else sees a name until the player signs up.

## 0.18.14
**Improved**
- The windows for players, slots and accounts now fit your screen's height and scroll inside.

**Behind the scenes**
- We tidied up the code. Everything looks as before.

## 0.18.13
**Improved**
- The panel now says that a sleeping session doesn't count towards the game servers that may run at once.

**Behind the scenes**
- The project's documentation now explains how a session and its game server work.

## 0.18.12
**New**
- New sessions generate in the background: you can close or reload the page and find your session again later.
- You can cancel a generation while it is running.
- You can follow Archipelago's output, search it, and download it if the generation failed.

**Improved**
- The game server's log goes back further, can be searched, and no longer slows down your browser.

**Fixed**
- Tooltips stay open while you point at them and no longer flicker.

## 0.18.11
**Improved**
- A right click now opens your browser's own menu everywhere.

**Behind the scenes**
- We tidied up the web app's code. Everything looks as before.

## 0.18.10
**New**
- Game servers go to sleep when nobody has played for a while, by default after 30 minutes. They start by themselves as soon as someone connects.
- The dashboard tells you when a game server is asleep, instead of showing a connection error.
- Administrators can keep a session running without players.

## 0.18.9
**Improved**
- More than four game servers can now run at once. Administrators set how many.
- A generation may now take up to 60 minutes instead of 10. Large multiworlds need that time.
- A game server that crashes five times in a row stays off until someone starts it again.

## 0.18.8
**Behind the scenes**
- We sorted the web app's code. Everything looks and works as before.

## 0.18.7
**Behind the scenes**
- We sorted the server's code. Nothing changes for you.

## 0.18.6
**Behind the scenes**
- More tidying up in the server's code. Nothing changes for you.

## 0.18.5
**Behind the scenes**
- We sorted the code that the server and the web app share. Nothing changes for you.

## 0.18.4
**Fixed**
- The dashboard connects to a new session without a needless wait of 10 seconds.

**Behind the scenes**
- The part that runs the game servers is a good deal smaller, and new versions build faster.

## 0.18.3
**Behind the scenes**
- Open dashboards now put far less load on the server, even with many viewers at once.

## 0.18.2
**Improved**
- The website loads faster: your browser downloads about a quarter less.

## 0.18.1
**Behind the scenes**
- We measured how fast Randogeddon is and how much memory it needs, so we know where it's worth improving. Nothing changes for you yet.

## 0.17.2
**Behind the scenes**
- The source code is ready to be shared. Nothing changes for you.

## 0.17.1
**Behind the scenes**
- We tidied up the source code so that it can be shared. Nothing changes for you.

## 0.16.15
**Behind the scenes**
- We closed this phase of the work and planned the next one. Nothing changes for you.

## 0.16.14
**New**
- When you ask for a hint for an item, you can choose which copy it names: a random one, or the one that comes next in the playthrough.

**Fixed**
- You can zoom with Ctrl and the mouse wheel again, or by pinching on a trackpad.

## 0.16.13
**Fixed**
- Zooming in the browser no longer reloads the page. Forms, uploads and a running generation stay where they were.

## 0.16.12
**Fixed**
- While a new session generates, it now shows the right ID.

**Improved**
- An APWorld upload no longer has an extra line of text above it.

## 0.16.11
**Improved**
- If an APWorld is refused, you now find the reason by pointing at it, or with a long press on a phone.

## 0.16.10
**Improved**
- Each uploaded APWorld now shows its own progress, and its colour tells you whether it worked. "Clear" removes the messages; if all went well, they disappear by themselves.

## 0.16.9
**Improved**
- The filter for unwanted words in names and session IDs knows many more words and is less likely to refuse ordinary ones.

## 0.16.8
**Improved**
- A hint for an item now names just one copy instead of giving away all of them at once.
- You can no longer ask for a hint for a location that is already hinted.
- An ⓘ in the hints' list explains what "open", "priority", "avoid" and the others mean.

## 0.16.7
**Improved**
- While a new session is made, you see its four steps: Check, Generate, Set up and Start. It also tells you when it has to wait for another session.
- A locked slot's files only appear once the slot is unlocked, just like its password.

## 0.16.6
**Improved**
- While a new session generates, you only see its ID and its progress. If something goes wrong, the form comes back as you filled it in, with the reason.
- A session ID is checked while you type, so you know right away if it is taken.

## 0.16.5
**New**
- User names may now only have letters without accents, digits and "_". Names that sound like the team are reserved, and unwanted words are refused. Names you already have stay.
- Support can now add watchers and make the share link.

**Improved**
- The panel is now called "Management panel", and support does its work only there.

**Fixed**
- The Support section no longer flickers.

## 0.16.4
**New**
- Support now finds its sessions in the panel, with cheats, hints and the spoiler log.

**Improved**
- Large spoiler logs no longer freeze your browser: they come page by page. You can search all of it and clear the search with one click.

**Fixed**
- The spoiler log no longer marks steps as checked in a new session when they aren't.

## 0.16.3
**Improved**
- Without a session, the main page is tidier and shows you where to create one, if you may. A click on "RANDOGEDDON" takes you there.
- In "Your account", you pick the language, the mode and the font mode with buttons.
- Administrators have more lengths to choose from for a time-out.

**Fixed**
- Accounts linked through single sign-on now get their email address from there.

## 0.16.2
**Behind the scenes**
- A newly installed Randogeddon starts without errors. Nothing changes for you.

## 0.16.1
**Improved**
- We read every text in English and German and changed about 150 of them. They are shorter, clearer and use the same words for the same things.
- The font's animation only plays when you change the font or the theme, no longer each time the page loads.

## 0.15.2
**New**
- Administrators can set for each account how many sessions it may have running.

**Improved**
- Only sessions you created yourself count towards your limit, not those you merely manage.

## 0.15.1
**New**
- Administrators can give an account a time-out, suspend it or delete it. The person is told by email.
- The account's sessions go on. If their Session-Manager is no longer available, the dashboard tells you to turn to an Administrator.

## 0.14.6
**New**
- For every font, you can now choose where it shows: as the font is meant to be used, in all text, or in the headings only. Randogeddon Bridge follows your choice.

## 0.14.5
**New**
- When you change the font, the letters switch over one by one in a short animation.

## 0.14.4
**New**
- Randogeddon Bridge now shows the font you chose, not only your theme. You need the new version of the bridge for that.

## 0.14.3
**New**
- Almost every theme now has a font of its own, such as a pixel font for NES and SNES. There are 25 in all.
- You can also pick another theme's font or stay with Randogeddon's original. You find the choice in "Your account" under "Appearance".

## 0.14.2
**New**
- Four new themes, each light and dark: Midnight (indigo with cyan and violet), Sakura (soft pink), Terminal (green on near-black) and Sepia (like old paper).

## 0.14.1
**New**
- Eleven new themes inspired by consoles, each light and dark: NES, SNES, PlayStation 1 to 5, Xbox, Xbox 360, Xbox Series X|S and SteamOS.
- The themes are now sorted into groups in "Your account" under "Appearance".

**Improved**
- The light version of the Ember theme is easier to read.

## 0.13.19
**Security**
- The remaining findings of our second security scan are fixed: the servers themselves are better protected now.

**Behind the scenes**
- With this, Phase 13 (testing by hand and security) is done.

## 0.13.18
**Security**
- We scanned Randogeddon for security problems a second time and fixed the most important findings.

**Improved**
- The limit of running sessions per person now also counts when you reopen a session or become the Session-Manager of a running one.
- If your part in a session is taken away or a share link is switched off, the live view ends within about 30 seconds.

## 0.13.17
**Security**
- More findings of the security scan are fixed, on the website, on the servers and in the bridge.
- If the e-mail address of your account changes, the old address gets a mail about it.
- The bridge's downloads now come with checksums and a signature, so you can check that a file is really ours.

**Improved**
- An account can have up to 10 bridge keys and 20 logins of each kind. A login beyond that ends the oldest one.

## 0.13.16
**Security**
- The next findings of the security scan are fixed. Administrators now always log in with a second factor.
- After 10 wrong passwords or codes within 10 minutes, the account's login pauses for a few minutes.

**Improved**
- New sessions have limits now: one generation at a time per person, at most 100 YAML files and 250 slots.

## 0.13.15
**Security**
- We checked the whole of Randogeddon for security problems. The first fixes protect the game servers' connections better. The rest follows in the next versions.

## 0.13.14
**Behind the scenes**
- We went through the open points of the earlier phases. Randogeddon stays in English and German for now; another language can come later.

## 0.13.13
**Improved**
- If your login ends while the page is open, the login form appears right away instead of an error message.
- Spoiler log: *Fold all* and *Unfold all* in the playthrough now follow what you see, and spheres can be folded by hand while you filter.

## 0.13.12
**New**
- Spoiler log: the playthrough marks the steps that are already checked, and each sphere shows how many of its checks are done. The search shows only the steps that match.
- Pages, dialogs and lists have scroll bars you can drag.
- Cheats: *Check a location* can also send a slot one of its items, by checking the location in another world where it lies.

**Randogeddon Bridge**
- Session-Managers can use the bridge for hosted slots.
- It can be used on the command line, for computers without a browser.
- It quits by itself once you close its page.

**Improved**
- Logging out at Authentik also logs you out here.

## 0.13.11
**Improved**
- The panel's *Players* and *People* are now one list. A click on a person shows their slots, their progress, how long they played and when they were last active. You can also change their part in the session there.
- A session always keeps at least one Session-Manager.

## 0.13.10
**New**
- Locked slots are really locked now: you can't connect to one until its key is found. *Your connection* shows it as locked until then.

**Improved**
- The progress bar while a session is generated moves more smoothly.
- *Your account* shows the selected session at the top.
- Randogeddon Bridge picks up a changed theme or language faster.

## 0.13.9
**New**
- While a session is generated, a bar shows the current stage and roughly how far it is.

**Improved**
- *Generate and start* only becomes active once every slot has a player or is hosted. The form tells you which ones are missing.

**Fixed**
- Worlds that place some items by themselves, such as A Link Between Worlds, can now start locked.
- A right click no longer opens an extra menu.

## 0.13.8
**Improved**
- New session: *Hosted* is now a checkbox beside the slot, and you pick players from a list with a search. An e-mail address without an account can be invited right there.
- If the APWorld for a YAML is missing, the form tells you which game it is. Once somebody uploads it, the slot appears by itself.
- When a session ends, its open invitations are cancelled.

## 0.13.7
**Improved**
- After you log out, the browser goes back to the default look and language. Your own settings return with your next login.
- Administrators see the versions of Randogeddon and Archipelago in the panel.

## 0.13.6
**New**
- Hosted slots: some games run as a server of their own that everyone joins, instead of connecting to Archipelago one by one. Such a slot can now be marked as *Hosted*.
- Hosted slots have their own card on the dashboard. You find their patch files under *Your connection*; Session-Managers also see the connection details to set the server up.

## 0.13.5
**Improved**
- *Your connection* is tidier: the slot, its password and its patch files on the left, Randogeddon Bridge on the right. You can fold the bridge away.
- Session-Managers can no longer remove themselves by mistake.
- The buttons for the live feed only appear where they do something.

**Fixed**
- More APWorlds load now, for example Minecraft Dig.

## 0.13.4
**Fixed**
- On wide screens, a session's dashboard stayed empty below the top card. It shows everything again.
- Phones no longer zoom in by themselves when you tap a field of the login form.

**Improved**
- Administrators can click on a user to see everything about the account in one place.

## 0.13.3
**Improved**
- Uploading and removing APWorlds is much faster, and sessions and game servers start faster too.
- Several APWorlds can now be picked and removed together.

## 0.13.2
**Improved**
- A new theme or mode fades in, and the mode button shows a sun, a moon or a half-filled circle.
- *Your connection* uses two columns on wide screens and offers the bridge for every system, now also for Windows on ARM.
- Uploading an APWorld asks before it replaces another one, and a renamed file such as "Game (1).apworld" works now.

## 0.13.1
**Improved**
- Themes are now small preview cards, so you see the colours before you pick one.
- When several APWorlds are uploaded at once, all of them are added and each one shows its result. Before, only the first one was.

## 0.12.3
**Behind the scenes**
- Phase 12, Randogeddon Bridge, is done. We only updated the documentation.

## 0.12.2.1
**Fixed**
- Randogeddon Bridge shows sessions by their ID, so you can tell them apart.

## 0.12.2
**New: Randogeddon Bridge**
- Some games can't make the secure connection our game servers need. Randogeddon Bridge, a small app for your PC, does it for them. It is available for Windows, Linux and macOS.
- Download it under *Your connection* and log in with a key. Pick your session and slot, press *Open* and enter the shown address (localhost) in your game. The bridge fills in the slot's name and password for you.
- Several games at once are fine, and the bridge tells you when there is a new version.

## 0.12.1
**New**
- Getting ready for Randogeddon Bridge: under *Your connection* you can create a key for it, and *Your account* lists your keys and lets you end them. The app itself follows in the next version.

## 0.11.2
**Behind the scenes**
- Phase 11 is done. We only updated the documentation.

## 0.11.1
**Improved**
- Administrators now manage their name, password and e-mail address at Authentik; *Your account* links to it. Nothing changes for everyone else.

## 0.10.3
**Behind the scenes**
- Phase 10, the themes, is done. We only updated the documentation.

## 0.10.2
**New**
- Ten new themes, each in light and dark: Ocean, Forest, Ember, High contrast, and six inspired by Nintendo's consoles (N64, GameCube, Wii, Wii U, Switch and Switch 2). Pick yours under *Your account*, *Appearance*.

## 0.10.1.1
**Behind the scenes**
- Randogeddon now has a license. Nothing changes for you.

## 0.10.1
**New**
- *Your account* has a new section *Appearance*: choose light, dark or automatic, which follows your device. Your choice is saved with your account and applies wherever you log in.
- You can also choose a theme there. The new ones arrive with the next version.

## 0.9.4
**Behind the scenes**
- Phase 9 is done: Randogeddon speaks English and German.

## 0.9.3
**New**
- Error messages and mails are now in your language too. With this, all of Randogeddon is available in English and German.

## 0.9.2
**New**
- Nearly every page is now available in German: the dashboard, the live feed, the spoiler log and the whole panel. Only error messages and mails are still in English.

## 0.9.1
**New**
- Randogeddon is learning German! Choose the language under *Your account*, or let it follow your browser. The login page has a switch as well.
- So far this covers the login, the list of sessions and *Your account*. The other pages follow.
- Dates and numbers follow the language too.

## 0.8.4
**Behind the scenes**
- Better backups and tidier updates of the server. Phase 8 is done.

## 0.8.3
**Improved**
- Administrators no longer need a second two-factor login here: Authentik already checks it.

**Behind the scenes**
- Every version now has its own number and its own release notes.

## 0.8.2.1
**Behind the scenes**
- We moved the storage for our builds. Nothing changes for you.

## 0.8.2
**New**
- Administrators log in through Authentik. You keep logging in with your name and password.

## 0.8.1
**Behind the scenes**
- The live server can now be updated with one command, and the database is backed up every day.

## 0.7.3
**Behind the scenes**
- Phase 7, the patch file downloads, is done. We only updated the documentation.

## 0.7.2
**New**
- Download your slots' files, such as ROM patches and mods, directly under *Your connection*. The ⓘ explains how to patch with the Archipelago Launcher.
- Session-Managers find the files of all slots in the panel.

## 0.7.1
**Behind the scenes**
- The server can now hand out the files that belong to your slots. The download buttons follow in the next version.

## 0.6.4
**Behind the scenes**
- Phase 6, the roles, is done. We only updated the documentation.

## 0.6.3
**New**
- The panel is there for everyone now: create your own session and choose who helps or watches.
- You can add watchers or create a share link right on the dashboard. Anyone with the link can watch without an account.
- Support gets its own section with items, checks, free hints and the spoiler log.

## 0.6.2
**New**
- Support can help out with items, checks and free hints. The live feed shows every bit of help.
- Players can invite watchers to their session.
- Share links show a session without a login, only to look at and without passwords or spoilers. A new link replaces the old one.

**Behind the scenes**
- The buttons for all this follow in the next version.

## 0.6.1
**New**
- Every user can now create sessions and becomes the Session-Manager of their own ones.
- Session-Managers can share the work with others, or add support and watchers.
- Administrators set how many running sessions a person may have at once. At first it is one.

## 0.5.4
**Behind the scenes**
- Phase 5, the accounts, is done. We only updated the documentation.

## 0.5.3
**New**
- Two-factor login: turn it on under *Your account* and use any authenticator app. You also get 10 recovery codes in case you lose your device. Admins must use it.

## 0.5.2
**New**
- You open your invitation's link and choose your own name and password.
- *Your account* is new: change your name, password and e-mail address there, and when your account deletes itself.
- You can log in with your name or your e-mail address.
- Admins manage all accounts in the panel and can invite new people while creating a session.

## 0.5.1
**New**
- Your account now belongs to you instead of a single session. New people get an invitation by e-mail.
- If you like, your account deletes itself some time after your last session. A mail warns you 14 days before.

## 0.4.4
**Behind the scenes**
- Phase 4, several sessions at once, is done. Nothing changes for you.

## 0.4.3
**New**
- Every session now has its own address for your game client.

**Fixed**
- Running sessions start again reliably after an update of the server, and stopping one right after its start no longer hangs.

## 0.4.2
**New**
- Every page has its own link now. Reloading keeps you where you are, and your browser's back and forward buttons work.
- After the login, your running session opens directly. If you have several, you choose from a list that shows how far each one is and who is online.
- On the dashboard, click the session's ID to switch to another one.

## 0.4.1
**New**
- Several sessions can now run at the same time. Each has its own ID, such as "brave-otter", which is also part of its address.
- You see all sessions you play in; admins see every session.

## 0.3.5
**New**
- Mixed locks: decide for each slot whether it starts open, locked or is left to chance.
- Long lists have a search field, and the spoiler log's search jumps from one match to the next.

**Improved**
- Uploaded YAMLs and APWorlds are checked right away; if something is wrong, you see why.
- At least one slot always starts open.
- Randogeddon is easier to use on a phone.

## 0.3.4
**New**
- A session ends by itself 2 minutes after every slot reached its goal or was released, with a countdown on the dashboard. Admins can also pause it, end it early or stop the countdown.
- A session that ended before every check was done can be reopened within 14 days.
- Finished sessions stay available under *Past sessions*, normally for 90 days.
- The spoiler log with the playthrough and a search: players can open it once the session is over.
- Cheats for admins: give items, check locations, release, collect and free hints. The live feed shows every cheat.

## 0.3.3
**New**
- Random locks: set how many slots start open, and chance decides which ones.
- Admins can upload and remove APWorlds in the panel. If a game is missing for a YAML, the form says so before generating.
- Every option of a new session has an ⓘ that explains it.

**Improved**
- The same words everywhere: a player is a person, a slot is one of the games in the multiworld.

## 0.3.2
**New**
- Admins can create a session on the website: upload the YAMLs, choose who plays what and which worlds start locked, and the server does the rest.
- Several people can play one world together.
- Sessions can be deleted there too.

## 0.3.1
**New**
- The admin panel is here: admins see how the game server is doing, can start, stop and restart it, read its log and use its console.

**Improved**
- Your game stays connected while the dashboard is updated, and a crashed game server starts again by itself.

## 0.2.1
**New**
- The dashboard now has a login, and password managers can save it.
- Every slot has its own password. You find it with the server address under *Your connection*; it replaces the shared password.

**Behind the scenes**
- The server now starts in milliseconds instead of seconds.

## 0.1.2
**New**
- The project has a name: Randogeddon! The dashboard and the game server have new addresses to match.

## 0.1.1
**New**
- The first version! The dashboard shows live how your Archipelago session is going: progress, players, hints, play time, who is online, and a live feed. It has a light and a dark theme.
- You can install it as an app on Android and iOS.
- Every person has a view of their own with their worlds, open hints and latest activity.
- Hints can be filtered, and you can move or hide the live feed.
- World Locks: worlds can start locked until somebody finds their key in another world. Seeds stay completable.
