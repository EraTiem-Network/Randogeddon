# Randogeddon's changelog for Discord, in German

What a release changes, in short: each version's section here is posted as one message into the German changelog
post of the Discord forum when the live server is updated to the version, together with every version live
skipped (`scripts/discord-changelog.sh`). The full notes are in `CHANGELOG.md` (English). Nothing above the first
version is posted.

How a section is written: a line `## <version>`, then the text as Discord shows it (its markdown: `**bold**`,
`- ` list points), newest version first, with the words the German dashboard uses. One line a paragraph or list
point, however long: Discord keeps every line break. With its heading (`## Randogeddon <version>`) a section has at
most 2000 characters, Discord's limit for a message; a release stops before it publishes anything where one is
longer or missing.

## 0.26.31
**Hinter den Kulissen**
- Der letzte Code des alten Servers ist weg: Seit dem Wechsel auf den neuen Server war er nur noch da, um beide zu vergleichen. Randogeddon lässt sich jetzt einfacher und schneller bauen, für euch sieht nichts anders aus und funktioniert nichts anders.

## 0.26.30
**Verbessert**
- Das Dashboard lädt schneller: Sein Code ist beim Herunterladen nur noch gut halb so groß wie bisher.

**Hinter den Kulissen**
- Die Karten, das Item-Raster und die Suche nach blockierten Checks laufen jetzt mit dem eigenen Code der Web-App: der letzte von fünf Schritten, nach denen sich die App einfacher bauen lässt. Der neue Code wurde an vielen ausgedachten Karten und Ketten mit dem alten verglichen, für euch sieht also nichts anders aus und funktioniert nichts anders.

## 0.26.29
**Hinter den Kulissen**
- Auch die Verwaltung mit ihren Cheats und der Seite für eine neue Session läuft jetzt mit dem eigenen Code der Web-App: der vierte von fünf Schritten, nach denen sich die App einfacher bauen lässt. Der neue Code wurde an vielen ausgedachten Sessions und Formularen mit dem alten verglichen, für euch sieht also nichts anders aus und funktioniert nichts anders.

## 0.26.28.1
**Hinter den Kulissen**
- Eine Web-Bibliothek des Servers wegen eines Sicherheitshinweises aktualisiert (0.26.28 selbst wurde nie veröffentlicht).

## 0.26.28
**Hinter den Kulissen**
- Auch das Dashboard eurer Session, der Live-Feed, die Seite zum Zuschauen und das Spoiler-Log laufen jetzt mit dem eigenen Code der Web-App: der dritte von fünf Schritten, nach denen sich die App einfacher bauen lässt. Der neue Code wurde an vielen ausgedachten Sessions mit dem alten verglichen, für euch sieht also nichts anders aus und funktioniert nichts anders.

## 0.26.27
**Hinter den Kulissen**
- Auch die Anmeldung, die Liste eurer Sessions, *Dein Konto* und die Seiten der Administratoren laufen jetzt mit dem eigenen Code der Web-App: der zweite von fünf Schritten, nach denen sich die App einfacher bauen lässt. Der neue Code wurde mit dem alten verglichen, für euch sieht also nichts anders aus und funktioniert nichts anders.

## 0.26.26
**Hinter den Kulissen**
- Die Texte des Dashboards, auf Deutsch und Englisch, und seine Themes sind in den eigenen Code der Web-App umgezogen: der erste von fünf Schritten, nach denen sich die App einfacher bauen lässt. Jeder Text wurde mit dem bisherigen verglichen, für euch sieht also nichts anders aus und liest sich nichts anders.

## 0.26.25
**Hinter den Kulissen**
- Der Tracker, also der Teil, der euch das Dashboard zeigt, ist jetzt der neu geschriebene. Die Umstellung wurde mit einer Kopie der echten Daten geprobt, hin und zurück. Alles sieht aus und funktioniert wie bisher, und ihr bleibt angemeldet.

## 0.26.24
**Hinter den Kulissen**
- Der neue Tracker kann jetzt alles, was der bisherige kann, auch das, was die Randogeddon Bridge von ihm braucht. Als Nächstes wird die Umstellung mit einer Kopie der echten Daten geprobt. Er ist noch nicht im Einsatz, für euch ändert sich also nichts.

## 0.26.23
**Behoben**
- Administratoren können Spiel-Icons jetzt wirklich bis 4 MB hochladen, wie es die Verwaltung sagt. Bisher wurde alles über etwa 190 KB abgelehnt.
**Hinter den Kulissen**
- Der neue Tracker hat jetzt den Blockierten Check, die Karten der Tracker-Packs und die Spiel-Icons. Damit ist das Dashboard vollständig. Er ist noch nicht im Einsatz.

## 0.26.22
**Hinter den Kulissen**
- Der neue Tracker hat seine erste komplette Test-Session mit echten Spielservern hinter sich, vom Erstellen bis zum automatischen Ende. Was auf dem Dashboard noch fehlte, ist jetzt da: die Liste im Live-Feed, eure Verbindungsdaten und die Dateien eurer Slots. Er ist noch nicht im Einsatz, für euch ändert sich also nichts.

## 0.26.21
**Hinter den Kulissen**
- Der neue Tracker hat jetzt das Spoiler-Log, die Cheats und die Hilfe vom Support. Als Nächstes läuft er durch eine komplette Test-Session. Er ist noch nicht im Einsatz, für euch ändert sich also nichts.

## 0.26.20
**Hinter den Kulissen**
- Der neue Tracker kann jetzt Sessions erstellen, verwalten, beenden und löschen und hat die Einstellungen der Administration. Als Nächstes kommen Cheats, Support und das Spoiler-Log. Er ist noch nicht im Einsatz, für euch ändert sich also nichts.

## 0.26.19.1
**Behoben**
- Beim Verbinden zeigt euer Spiel-Client nicht mehr „your client does not support compressed websocket connections“ an. An eurem Client lag es nie, und mit eurem Spiel war alles in Ordnung.

## 0.26.19
**Hinter den Kulissen**
- Der neue Tracker kann jetzt eine laufende Session live zeigen, den Spielern und über einen Freigabe-Link, und beendete aus ihrem Archiv. Er ist noch nicht im Einsatz, für euch ändert sich also nichts.

## 0.26.18.1
**Hinter den Kulissen**
- Eine Web-Bibliothek der Spieleserver wegen eines Sicherheitshinweises aktualisiert (0.26.18 selbst wurde nie veröffentlicht).

## 0.26.18
**Hinter den Kulissen**
- Der neue Tracker kann jetzt eine Session verfolgen: Er verbindet sich mit dem Spieleserver und führt ihren Stand wie der bisherige. Er ist noch nicht im Einsatz, für euch ändert sich also nichts.

## 0.26.17.1
**Hinter den Kulissen**
- Eine Bibliothek im Image der Spieleserver wegen zweier Sicherheitshinweise aktualisiert (0.26.17 selbst wurde nie veröffentlicht).

## 0.26.17
**Hinter den Kulissen**
- Der neue Tracker kennt jetzt die Sessions und wer darin welche Rolle hat (Session-Manager, Support, Watcher). Er ist noch nicht im Einsatz, für euch ändert sich also nichts.

## 0.26.16
**Hinter den Kulissen**
- Der neue Tracker kann euch jetzt anmelden und euer Konto zeigen, wie der bisherige. Er ist noch nicht im Einsatz, für euch ändert sich also nichts.

## 0.26.15
**Hinter den Kulissen**
- Der neue Tracker kann jetzt mit Konten umgehen (Anmeldung, Zwei-Faktor-Anmeldung, Passwort zurücksetzen, Single Sign-on). Er ist noch nicht im Einsatz, für euch ändert sich also nichts.

## 0.26.14
**Hinter den Kulissen**
- Der Tracker (der die Webseite betreibt und eure Spiele verfolgt) wird jetzt neu geschrieben, neben dem bisherigen. Für euch ändert sich noch nichts.

## 0.26.13
**Hinter den Kulissen**
- Wartung: Die Bausteine des Servers kommen jetzt immer in ihrer neuesten Version, und sein Log zeigt beim Start keine falschen Alarme mehr. Für euch ändert sich nichts.

## 0.26.12
**Hinter den Kulissen**
- Das Image des Gateways ist rund 220 MB kleiner: Es enthält keine Grafiktreiber mehr, die die Tracker ohne Bildschirm nie benutzen. Für euch ändert sich nichts.

## 0.26.11
**Hinter den Kulissen**
- Das Gateway (das die Spielserver betreibt und euch mit ihnen verbindet) ist jetzt das neue, von Grund auf neu geschrieben. Alles sollte wie bisher funktionieren; falls nicht, sagt uns Bescheid.

## 0.26.10
**Hinter den Kulissen**
- Das neue Gateway kann jetzt die Server der Minecraft-Dig-Slots betreiben, wie das jetzige. Es ist noch nicht in Betrieb, für euch ändert sich nichts.

## 0.26.9
**Hinter den Kulissen**
- Das neue Gateway kann jetzt PopTracker für die eigene Logik der Tracker-Packs betreiben, wie das jetzige. Es ist noch nicht in Betrieb, für euch ändert sich nichts.

## 0.26.8
**Hinter den Kulissen**
- Das neue Gateway kann jetzt die Logik jeder Session betreiben (die erreichbaren Checks, was einen Check blockiert) und lädt Archipelagos Welten dafür einmal statt einmal pro Session. Es ist noch nicht in Betrieb, für euch ändert sich nichts.

## 0.26.7
**Hinter den Kulissen**
- Das neue Gateway verwaltet jetzt APWorlds, Spiel-Icons und Tracker-Packs, wie das jetzige. Es ist noch nicht in Betrieb, für euch ändert sich nichts.

## 0.26.6
**Hinter den Kulissen**
- Das neue Gateway kann jetzt den Seed einer Session generieren und hochgeladene Seeds übernehmen, wie das jetzige. Es ist noch nicht in Betrieb, für euch ändert sich nichts.
- Das Image der Minecraft-Server heißt jetzt nach dem, was es ausführt: Minecraft Dig für Minecraft 1.19.4 mit dem Archipelago-Mod.

## 0.26.5
**Hinter den Kulissen**
- Das neue Gateway kann jetzt die Verbindung eures Spiel-Clients an den Spielserver eurer Session weitergeben, das Passwort eures Slots prüfen und eine schlafende Session wecken, wie das jetzige. Es ist noch nicht in Betrieb, für euch ändert sich nichts.

## 0.26.4
**Hinter den Kulissen**
- Das neue Gateway startet Spielserver aus einem nur einmal geladenen Archipelago, damit Sessions schneller und mit weniger Speicher starten (gemessen vor der Umstellung). Eine abstürzende Session kann die anderen nicht mitreißen. Für euch ändert sich noch nichts.

## 0.26.3
**Hinter den Kulissen**
- Das neue Gateway lernt, die Dateien der Sessions und die Prozesse von Archipelago so sicher zu behandeln wie das jetzige. Für euch ändert sich noch nichts.

## 0.26.2.2
**Hinter den Kulissen**
- Der Build des neuen Gateways nimmt die Versionsnummer eines Fixes. Für euch ändert sich nichts.

## 0.26.2.1
**Hinter den Kulissen**
- Die Images des Servers bauen wieder mit den Testbeispielen des neuen Gateways. Für euch ändert sich nichts.

## 0.26.2
**Hinter den Kulissen**
- Der erste Teil des neuen Gateways des Servers, in Elixir, neben dem jetzigen gebaut. Für euch ändert sich noch nichts.

## 0.26.1
**Entfernt**
- Der Code der alten Website, die seit 0.25.10 durch die neue ersetzt ist. Für euch ändert sich nichts; der Server baut schneller.

## 0.25.11
**Behoben**
- Auf dem Handy steht das Feld für die ID einer neuen Session wieder neben seiner Beschriftung.

## 0.25.10
**Neu**
- Die neue Website ist jetzt die Website: alles, was die bisherige hatte, neu gemacht, unter derselben Adresse. Alte Links und Lesezeichen (auch die zur Vorschau unter /next/) funktionieren weiter.
- Sie lässt sich wie bisher als App installieren; eine von der alten Website installierte App wechselt von selbst zur neuen und öffnet sich ohne Verbindung weiterhin mit dem zuletzt Geladenen.
**Geändert**
- Randogeddon Bridge bekommt die Schriften der Themes weiter vom selben Ort.

## 0.25.9
**Neu**
- Die Verwaltung in der Vorschau der neuen Website (/next/) hat jetzt alles, was die bisherige hat: eine neue Session (ihre ID, die YAMLs, gleich beim Hochladen geprüft, die Spieler jedes Slots, Für alle und Gehostet, die Sperren, die Optionen, für Administratoren ein anderswo erstellter Seed, und das Generieren mit seinen Schritten und seinem Log) und die Bereiche für Administratoren (die Benutzer und die Einstellungen für alle, die APWorlds, die Spielsymbole, die Tracker-Packs und die Versionen).
- Als Nächstes nimmt die neue Website den Platz der bisherigen ein.
**Behoben**
- Die Such- und Textfelder und die Seitenknöpfe der Vorschau sind so hoch wie auf der bisherigen Website.

## 0.25.8
**Neu**
- Die Verwaltung in der Vorschau der neuen Website (/next/) kann jetzt alles, was die bisherige während eines Runs kann: eine Session pausieren, beenden und wieder öffnen, sie löschen, den Spielserver starten, stoppen und neu starten, die Konsole, Personen hinzufügen und ihre Rolle ändern, den Link zum Teilen, den Slot-Editor, den Spoiler-Log und die Logik erneut versuchen, die Knöpfe der Minecraft-Server und der vergangenen Sessions, jeweils mit denselben Fragen wie bisher.
- Die Cheats und der Blockierte Check mit seinem Bild sind auch in der Verwaltung der Vorschau, auch für den Support. Eine neue Session und die Bereiche für Administratoren gibt es weiterhin auf der bisherigen Website, die bleibt, wie sie ist, bis die neue fertig ist.
**Behoben**
- Die Knöpfe der Vorschau sind wieder so hoch wie auf der bisherigen Website.

## 0.25.7
**Neu**
- Die Vorschau der neuen Website (/next/) hat jetzt den Spoiler-Log einer Session, wie auf der bisherigen Website: ihre Einstellungen, wo jedes Item liegt, den Lösungsweg Sphäre für Sphäre, die Wege und den ganzen Log als Text mit seiner Suche. Der Log einer laufenden Session fragt weiterhin zuerst.
- Die Vorschau hat auch die Verwaltung, vorerst nur zum Ansehen: den Zustand einer Session und ihren Spielserver, ihre Personen, Slots, die Vervollständigung des Spoiler-Logs, die Logik, die Minecraft-Server, die Dateien, die Logs mit ihrer Suche, die Ansicht für den Support und die vergangenen Sessions. Ändern kannst du noch in der bisherigen Verwaltung: ein Knopf oben öffnet sie bei derselben Session. Die bisherige Website bleibt, wie sie ist, bis die neue fertig ist.
**Behoben**
- Der Wechsel zwischen hell und dunkel ruckelt in der Vorschau bei großen Sessions nicht mehr: die Seite blendet als Ganzes über.
- Auf dem Handy ist das Logo oben in der Vorschau wieder ganz zu sehen, und lange Untertitel lassen die Seite nicht mehr seitlich scrollen.

## 0.25.6
**Neu**
- Die Vorschau der neuen Website (/next/) hat jetzt das Dashboard einer Session: die obere Karte mit dem Fortschritt der Session und ihren Pillen, die Übersicht, Deine Verbindung mit dem Passwort deines Slots, seinen Dateien und Randogeddon Bridge, die Spieler, die Hinweise und den Live-Feed (rechts, links, unten, ausgeblendet oder als Fenster über der Seite angeheftet, wie du ihn verlassen hast), die hochgeladenen Spiel-Icons, die Karte Zuschauer, in der Spieler Zuschauer hinzufügen und den Link zum Teilen erstellen, und die Fenster für jeden Spieler und jeden Slot, mit der Wahl der Logik, die die verfügbaren Checks eines Slots zählt.
- Der Karten-Tab eines Slots in der Vorschau, wie auf der bisherigen Website: die Karte des Packs mit ihren Orten im Zustand ihrer Checks, ihre drei Ansichten (Pack-Logik, Gemischt, Generiert), Folgen, der Filter und die Legende, Zoomen und Verschieben, die generierte Karte, das Item-Raster des Packs und die Karte über dem ganzen Fenster oder im Vollbild. Die bisherige Website bleibt, wie sie ist, bis die neue fertig ist.

**Behoben**
- Die Vorschau lädt sich nicht mehr bei jedem Wechsel der Seite neu.

## 0.25.5
**Neu**
- Die Vorschau der neuen Website (/next/) hat jetzt die Anmeldung und alles bis zum Dashboard einer Session: das Anmelden (mit dem zweiten Faktor, einer Einladung, einem vergessenen Passwort und der Anmeldung über den Anbieter), die obere Karte mit ihren Knöpfen, die Liste deiner Sessions und Dein Konto mit allen Einstellungen.
- Das Dashboard einer Session, ihr Spoiler-Log und das Panel folgen in den nächsten Versionen; bis dahin sagen sie das. Die bisherige Website bleibt, wie sie ist, bis die neue fertig ist.

## 0.25.4
**Neu**
- Die Vorschau der neuen Website hat jetzt die Seite der Freigabe-Links: Setze /next/ vor das # eines Freigabe-Links (https://randogeddon.eratiem.net/next/#/watch/…), um die Session dort live zu verfolgen, mit denselben Fenstern für jeden Spieler und jeden Slot wie auf der bisherigen Website. Die Karte im Fenster eines Slots folgt in einer späteren Version.
- Freigabe-Links öffnen weiterhin die bisherige Website, die bleibt, wie sie ist, bis die neue fertig ist.

## 0.25.3.1
**Sicherheit**
- Die Vorschau der neuen Website baut jetzt auf SvelteKit 3 auf, das fünf bekannte Sicherheitslücken der bisher genutzten Version behebt.

## 0.25.3
**Eine neue Website entsteht**
- Wir bauen die Website neu, mit dem gleichen Aussehen, aber als normale Webseite statt als ein gezeichnetes Bild: Text und die Werkzeuge des Browsers funktionieren dann wie auf jeder anderen Seite.
- Eine erste Vorschau ihres Aussehens: https://randogeddon.eratiem.net/next/#/kit zeigt jedes Theme in Hell und Dunkel und die Bausteine der neuen Seiten. Die bisherige Website bleibt, wie sie ist, bis die neue fertig ist.

## 0.25.2.1
**Behoben**
- Die Prüfung beim Server-Update hält die gehosteten Minecraft-Server nicht mehr für ausgefallen, wenn sie laufen.
- Wer über einen Freigabe-Link zuschaut, kann jetzt das Theme wählen und den Modus (Hell, Dunkel, Automatisch) wechseln; der Browser merkt sich beides für den nächsten Besuch.

## 0.25.2
**Bridge: mehr zum Kopieren**
- Neben dem Slot-Namen gibt es jetzt einen Kopieren-Knopf.
- Das Kopieren-Menü der Adresse bietet jetzt neben localhost:Port auch 127.0.0.1:Port. Nimm sie, wenn sich ein Spiel nicht mit localhost verbindet (gesehen bei Minecraft unter Windows).

**Hinter den Kulissen**
- Die Datenbank und das Java der gehosteten Minecraft-Server bekommen jetzt mit jedem Update ihre neueste Patch-Version statt einer festen.

## 0.25.1
**Sicherheit**
- Die Bridge wird jetzt mit Go 1.27.5 gebaut, das vier bekannte Schwachstellen in Gos Standardbibliothek behebt.
- Drei Hinweise zu einer Bibliothek im Image des Spielservers (orjson, noch ohne Fix) sind geprüft und akzeptiert: Nur wenige Spiele lesen damit ihre eigenen Daten, nicht der Spielserver.

## 0.24.22
**Behoben**
- Im Panel eines Slots folgt die Zahl in der Überschrift jeder Liste jetzt dem Filter auf den Tabs Checks und Transportierte Items: Sie zeigt, wie viele Einträge der Filter findet, statt der Größe der ganzen Liste.

## 0.24.21
**Behoben**
- Cheats: Ein Ort, dessen Name mit einem Leerzeichen endet (ein paar in Elden Ring), lässt sich jetzt checken; er wurde als nicht offen abgelehnt.
- Cheats: Orte eines Slots zu checken, zeigt den Slot nicht mehr als online, wenn niemand ihn spielt.

## 0.24.20
**Behoben**
- Cheats: Hunderte Orte auf einmal zu checken, friert den Spielserver nicht mehr ein. Sie gehen jetzt in wenigen Befehlen statt einzeln an ihn, also fliegt niemand raus und der Live-Feed zeigt, was sie verschickt haben.
- Text markieren lässt die Seite nicht mehr springen: in der Verwaltung, im Spoiler-Log und überall sonst.

## 0.24.19
**Randogeddon hat ein Logo**
- Ein Würfel, der wie ein Meteor fällt: im Kopf des Dashboards, auf der Anmeldeseite, als Icon der App und des Browser-Tabs und in Randogeddon Bridge (auf ihrer Seite und als Icon des Windows-Programms).

**Blockierter Check: aufgeräumte Linien im Bild**
- Die Linien laufen jetzt waagerecht und senkrecht mit runden Ecken statt als lange schräge Kurven.
- Linien zum selben Check laufen zu einer zusammen und kommen als ein Pfeil an; die Linien eines Checks oder Items gehen als eine los und verzweigen sich.
- Keine Linie läuft mehr durch den Rahmen eines Slots, einen Kasten oder ein Item: Sie führen dazwischen hindurch oder außen herum. Wo sich zwei Linien kreuzen, kreuzen sie sich im rechten Winkel.

**Cheats: nur die verfügbaren Orte**
- „Ort checken“ hat einen Schalter „verfügbar“: Die Liste zeigt dann nur die Orte, die der Slot jetzt erreichen kann, also genau die, aus denen seine Zahl verfügbarer Checks besteht.

**Behoben**
- Spoiler-Log: „Platzierungen“ und „Wege“ laden wieder; sie blieben bei „Lädt…“ stehen.

## 0.24.18
**Blockierter Check: vollständig auflösen**
- Ein neuer Haken „vollständig auflösen“: Die Abfrage folgt der Kette bis zum Ende, statt dort aufzuhören, wo die Kette „tief genug“ ist. Das kann bis zu 5 Minuten dauern; eine Zeile zeigt, wie lange sie schon läuft.
- Ein Check, der auf mehreren Wegen erreicht wird, ist jetzt ein einziger Kasten, zu dem alle Linien führen. Ein Klick auf einen Kasten hebt alle Wege zu ihm hervor.

**Cheats: mehrere auf einmal**
- „Item geben“ und „Ort checken“ haben jetzt eine Liste mit Haken, mit einer Suche, „alle gezeigten“ und „keine“. Ein Item lässt sich über eine Anzahl daneben mehrfach geben.
- Mehrere Items oder Orte sind ein Cheat: eine Rückfrage vorher, ein Eintrag im Cheat-Protokoll, eine Zeile im Live-Feed. Lässt sich eines davon nicht geben oder checken, wird nichts gesendet.
- Auch das Freigeben der im Bild des Blockierten Checks gemerkten Checks ist jetzt ein einziger Cheat.
