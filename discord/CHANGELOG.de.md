# Randogeddon's changelog for Discord, in German

What a release changes, in short: each version's section here is posted as one message into the German changelog
post of the Discord forum when the version is released (`scripts/discord-changelog.sh`). The full notes are in
`CHANGELOG.md` (English). Nothing above the first version is posted.

How a section is written: a line `## <version>`, then the text as Discord shows it (its markdown: `**bold**`,
`- ` list points), newest version first, with the words the German dashboard uses. One line a paragraph or list
point, however long: Discord keeps every line break. With its heading (`## Randogeddon <version>`) a section has at
most 2000 characters, Discord's limit for a message; a release stops before it publishes anything where one is
longer or missing.

## 0.24.18
**Blockierter Check: vollständig auflösen**
- Ein neuer Haken „vollständig auflösen“: Die Abfrage folgt der Kette bis zum Ende, statt dort aufzuhören, wo die Kette „tief genug“ ist. Das kann bis zu 5 Minuten dauern; eine Zeile zeigt, wie lange sie schon läuft.
- Ein Check, der auf mehreren Wegen erreicht wird, ist jetzt ein einziger Kasten, zu dem alle Linien führen. Ein Klick auf einen Kasten hebt alle Wege zu ihm hervor.

**Cheats: mehrere auf einmal**
- „Item geben“ und „Ort checken“ haben jetzt eine Liste mit Haken, mit einer Suche, „alle gezeigten“ und „keine“. Ein Item lässt sich über eine Anzahl daneben mehrfach geben.
- Mehrere Items oder Orte sind ein Cheat: eine Rückfrage vorher, ein Eintrag im Cheat-Protokoll, eine Zeile im Live-Feed. Lässt sich eines davon nicht geben oder checken, wird nichts gesendet.
- Auch das Freigeben der im Bild des Blockierten Checks gemerkten Checks ist jetzt ein einziger Cheat.
