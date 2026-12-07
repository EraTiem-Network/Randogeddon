# Randogeddon's changelog for Discord, in English

What a release changes, in short: each version's section here is posted as one message into the English changelog
post of the Discord forum when the version is released (`scripts/discord-changelog.sh`). The full notes are in
`CHANGELOG.md`. Nothing above the first version is posted.

How a section is written: a line `## <version>`, then the text as Discord shows it (its markdown: `**bold**`,
`- ` list points), newest version first. One line a paragraph or list point, however long: Discord keeps every
line break. With its heading (`## Randogeddon <version>`) a section has at most 2000 characters, Discord's limit
for a message; a release stops before it publishes anything where one is longer or missing.

## 0.24.18
**Blocked check: resolve fully**
- A new tick "resolve fully": the lookup follows the chain to its end instead of stopping at "the chain is deep enough here". That can take up to 5 minutes; a line shows how long it has been running.
- A check that is reached on several ways is now one box, and every line runs to it. A click on a box lights up all ways to it.

**Cheats: several at once**
- "Give an item" and "Check a location" have a list with ticks now, with a search, "all shown" and "none". An item can be given several times by a count beside it.
- Several items or locations are one cheat: one question before, one entry in the cheats' log, one line in the live feed. If one of them can't be given or checked, nothing is sent.
- Releasing the checks kept in the Blocked check's picture is one cheat as well.
