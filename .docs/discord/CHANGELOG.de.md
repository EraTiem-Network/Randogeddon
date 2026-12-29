# Randogeddon's changelog for Discord, in German

Each version's section is one message in the German changelog post of the Discord forum, sent when live is updated,
with every version live skipped (`scripts/discord-changelog.sh`). The full notes are in `CHANGELOG.md`.

A section: a line `## <version>`, then the text as Discord shows it, newest version first. One line a paragraph or list
point (Discord keeps line breaks), at most 2000 characters with its heading. Good German, not a translation of the
English sentences: say what the version means for the players, with the dashboard's words.

## 0.26.31
**Hinter den Kulissen**
- Wir haben aufgeräumt: Die letzten Reste des alten Servers sind gelöscht. Für euch ändert sich nichts, wir können neue Versionen aber schneller bauen.

## 0.26.30
**Verbessert**
- Das Dashboard lädt spürbar schneller, weil euer Browser nur noch gut halb so viel Code herunterladen muss.

**Hinter den Kulissen**
- Mit den Karten, dem Item-Raster und dem Blockierten Check ist der Umbau der Web-App abgeschlossen. Aussehen und Bedienung bleiben gleich.

## 0.26.29
**Hinter den Kulissen**
- Umbau der Web-App, Schritt 4 von 5: die Verwaltung samt Cheats und das Anlegen neuer Sessions. Ihr solltet davon nichts merken.

## 0.26.28.1
**Hinter den Kulissen**
- Sicherheitsupdate für eine Bibliothek des Servers. Version 0.26.28 haben wir deshalb übersprungen, ihre Änderungen sind hier mit dabei.

## 0.26.28
**Hinter den Kulissen**
- Umbau der Web-App, Schritt 3 von 5: Dashboard, Live-Feed, Zuschauer-Seite und Spoiler-Log. Ihr solltet davon nichts merken.

## 0.26.27
**Hinter den Kulissen**
- Umbau der Web-App, Schritt 2 von 5: Anmeldung, Session-Liste, „Dein Konto“ und die Seiten für Administratoren. Ihr solltet davon nichts merken.

## 0.26.26
**Hinter den Kulissen**
- Wir bauen die Web-App in fünf Schritten um, damit sie einfacher zu pflegen ist. Den Anfang machen die Texte und die Themes. Ihr solltet davon nichts merken.

## 0.26.25
**Hinter den Kulissen**
- Der neue Tracker ist da! Der Teil von Randogeddon, der eure Spiele verfolgt und das Dashboard anzeigt, ist komplett neu geschrieben. Den Umstieg haben wir vorher mit einer Kopie der echten Daten geprobt. Für euch bleibt alles beim Alten, auch eure Anmeldung.

## 0.26.24
**Hinter den Kulissen**
- Der neue Tracker kann jetzt alles, was der alte kann, auch das Zusammenspiel mit der Randogeddon Bridge. Bevor wir umsteigen, proben wir das Ganze mit einer Kopie der echten Daten.

## 0.26.23
**Behoben**
- Administratoren können Spiel-Icons jetzt wirklich bis 4 MB hochladen. Bisher war schon bei rund 190 KB Schluss.

**Hinter den Kulissen**
- Blockierter Check, Karten und Spiel-Icons laufen jetzt auch im neuen Tracker. Damit ist sein Dashboard komplett.

## 0.26.22
**Hinter den Kulissen**
- Der neue Tracker hat seine erste komplette Test-Session mit echten Spielservern überstanden. Neu dabei sind der Live-Feed, eure Verbindungsdaten und die Dateien eurer Slots.

## 0.26.21
**Hinter den Kulissen**
- Der neue Tracker beherrscht jetzt Spoiler-Log, Cheats und Support. Als Nächstes muss er eine ganze Test-Session durchhalten.

## 0.26.20
**Hinter den Kulissen**
- Im neuen Tracker lassen sich jetzt Sessions anlegen, verwalten, beenden und löschen.

## 0.26.19.1
**Behoben**
- Beim Verbinden meldet euer Spiel nicht mehr „your client does not support compressed websocket connections“. Die Meldung war ein Fehler auf unserer Seite, mit eurem Spiel war alles in Ordnung.

## 0.26.19
**Hinter den Kulissen**
- Der neue Tracker zeigt laufende Sessions live an, auch über einen Link zum Teilen, und beendete aus dem Archiv.

## 0.26.18.1
**Hinter den Kulissen**
- Sicherheitsupdate für eine Bibliothek der Spielserver. Version 0.26.18 haben wir deshalb übersprungen, ihre Änderungen sind hier mit dabei.

## 0.26.18
**Hinter den Kulissen**
- Der neue Tracker kann sich jetzt mit den Spielservern verbinden und den Stand einer Session mitverfolgen.

## 0.26.17.1
**Hinter den Kulissen**
- Sicherheitsupdate für eine Bibliothek der Spielserver. Version 0.26.17 haben wir deshalb übersprungen, ihre Änderungen sind hier mit dabei.

## 0.26.17
**Hinter den Kulissen**
- Der neue Tracker kennt jetzt eure Sessions und weiß, wer darin Session-Manager, Support oder Zuschauer ist.

## 0.26.16
**Hinter den Kulissen**
- Im neuen Tracker funktionieren jetzt die Anmeldung und die Seite „Dein Konto“.

## 0.26.15
**Hinter den Kulissen**
- Der neue Tracker lernt den Umgang mit Konten: Passwörter, Zwei-Faktor-Anmeldung und Single Sign-on.

## 0.26.14
**Hinter den Kulissen**
- Nach dem Gateway ist der Tracker an der Reihe: Der Teil, der eure Spiele verfolgt und die Website anzeigt, wird neu geschrieben. Bis er fertig ist, läuft der alte weiter, und für euch ändert sich nichts.

## 0.26.13
**Hinter den Kulissen**
- Kleine Wartungsarbeiten: Der Server nutzt jetzt immer die neuesten Versionen seiner Bausteine und schlägt beim Start keinen falschen Alarm mehr.

## 0.26.12
**Hinter den Kulissen**
- Das neue Gateway hat abgespeckt: Rund 220 MB Grafiktreiber, die nie gebraucht wurden, sind raus.

## 0.26.11
**Hinter den Kulissen**
- Das neue Gateway ist da! Der Teil von Randogeddon, der die Spielserver betreibt und euch mit ihnen verbindet, ist komplett neu geschrieben. Eigentlich solltet ihr davon nichts merken. Falls doch etwas hakt, sagt uns bitte Bescheid.

## 0.26.10
**Hinter den Kulissen**
- Das neue Gateway kann jetzt auch die Server für Minecraft Dig betreiben.

## 0.26.9
**Hinter den Kulissen**
- Das neue Gateway unterstützt jetzt PopTracker und damit die eigene Logik der Tracker-Packs.

## 0.26.8
**Hinter den Kulissen**
- Das neue Gateway berechnet jetzt selbst, welche Checks erreichbar sind und was einen Check blockiert. Die Welten von Archipelago lädt es dafür nur noch einmal statt für jede Session neu.

## 0.26.7
**Hinter den Kulissen**
- Das neue Gateway verwaltet jetzt auch APWorlds, Spiel-Icons und Tracker-Packs.

## 0.26.6
**Hinter den Kulissen**
- Das neue Gateway kann jetzt Seeds generieren und hochgeladene Seeds übernehmen.

## 0.26.5
**Hinter den Kulissen**
- Über das neue Gateway könnt ihr euch künftig mit dem Spielserver eurer Session verbinden: Es prüft das Passwort eures Slots und weckt die Session auf, falls sie schläft.

## 0.26.4
**Hinter den Kulissen**
- Das neue Gateway kann jetzt Spielserver starten. Sessions sollen damit schneller starten und weniger Speicher brauchen, und wenn eine abstürzt, laufen die anderen einfach weiter.

## 0.26.3
**Hinter den Kulissen**
- Das neue Gateway kann jetzt sicher mit den Dateien der Sessions und den Prozessen von Archipelago umgehen.

## 0.26.2.2
**Hinter den Kulissen**
- Eine kleine Korrektur an unserem Build. Für euch ändert sich nichts.

## 0.26.2.1
**Hinter den Kulissen**
- Eine kleine Korrektur an unserem Build. Für euch ändert sich nichts.

## 0.26.2
**Hinter den Kulissen**
- Wir schreiben den Server neu, damit er weniger Speicher braucht und sich schneller bauen lässt. Den Anfang macht das Gateway, das die Spielserver betreibt. Bis es fertig ist, läuft das alte weiter, und für euch ändert sich nichts.

## 0.26.1
**Entfernt**
- Der Code der alten Website ist gelöscht. Seit 0.25.10 nutzt ihr ohnehin die neue.

## 0.25.11
**Behoben**
- Beim Anlegen einer Session steht das Feld für die ID auf dem Handy wieder neben seiner Beschriftung.

## 0.25.10
**Neu**
- Die neue Website ist fertig und ersetzt ab sofort die alte! Alles ist noch da, auch die Adresse bleibt gleich. Eure alten Links und Lesezeichen funktionieren weiter.
- Ihr könnt sie wie gewohnt als App installieren. Habt ihr die alte schon installiert, wird sie automatisch zur neuen.

## 0.25.9
**Neu**
- Die Vorschau der neuen Website (/next/) ist fast komplett. In der Verwaltung könnt ihr jetzt neue Sessions anlegen, vom Hochladen der YAMLs, die sofort geprüft werden, bis zum fertigen Seed.
- Administratoren finden dort auch Benutzer, Einstellungen, APWorlds, Spiel-Icons, Tracker-Packs und Versionen.
- Im nächsten Schritt löst die neue Website die alte ab.

**Behoben**
- Such- und Textfelder in der Vorschau haben wieder die richtige Höhe.

## 0.25.8
**Neu**
- In der Vorschau der neuen Website (/next/) könnt ihr laufende Sessions jetzt vollständig verwalten: pausieren, beenden, wieder öffnen und löschen, den Spielserver steuern, Personen hinzufügen, den Link zum Teilen erstellen, Slots bearbeiten und mehr.
- Cheats und der Blockierte Check mit seinem Bild sind ebenfalls dabei, auch für den Support.
- Neue Sessions legt ihr vorerst noch auf der bisherigen Website an.

**Behoben**
- Die Knöpfe in der Vorschau haben wieder die richtige Höhe.

## 0.25.7
**Neu**
- Das Spoiler-Log gibt es jetzt auch in der Vorschau der neuen Website (/next/): mit Einstellungen, Platzierungen, Lösungsweg, Wegen und dem ganzen Log als durchsuchbarem Text. Läuft die Session noch, fragt euch die Seite wie bisher, bevor sie etwas verrät.
- Auch die Verwaltung ist da, vorerst aber nur zum Anschauen. Wollt ihr etwas ändern, bringt euch ein Knopf oben direkt zur selben Session auf der bisherigen Website.

**Behoben**
- Der Wechsel zwischen Hell und Dunkel ruckelt bei großen Sessions nicht mehr.
- Auf dem Handy wird das Logo nicht mehr abgeschnitten, und die Seite lässt sich nicht mehr seitlich verschieben.

## 0.25.6
**Neu**
- Das Dashboard ist in der Vorschau der neuen Website (/next/) angekommen: Fortschritt, Verbindungsdaten, Spieler, Hinweise, Live-Feed und Zuschauer, dazu die Fenster für jeden Spieler und jeden Slot.
- Auch die Karten sind dabei, mit allen drei Ansichten (Pack-Logik, Gemischt, Generiert), Filter, Zoom, Vollbild und dem Item-Raster des Packs.

**Behoben**
- Die Vorschau lädt nicht mehr bei jedem Seitenwechsel komplett neu.

## 0.25.5
**Neu**
- In der Vorschau der neuen Website (/next/) könnt ihr euch jetzt anmelden. Eure Session-Liste und „Dein Konto“ mit allen Einstellungen sind auch schon da.
- Dashboard, Spoiler-Log und Verwaltung folgen in den nächsten Versionen. Bis dahin nutzt ihr einfach die bisherige Website.

## 0.25.4
**Neu**
- Zuschauen klappt jetzt auch auf der neuen Website: Setzt in einem Link zum Teilen einfach /next/ vor das # (https://randogeddon.eratiem.net/next/#/watch/…), und ihr verfolgt die Session dort live. Nur die Karten fehlen noch.
- Unveränderte Links öffnen weiterhin die bisherige Website.

## 0.25.3.1
**Sicherheit**
- Die Vorschau der neuen Website nutzt jetzt SvelteKit 3. Damit sind fünf bekannte Sicherheitslücken der vorherigen Version geschlossen.

## 0.25.3
**Wir bauen eine neue Website**
- Sie sieht aus wie die alte, ist aber endlich eine ganz normale Webseite: Ihr könnt Text markieren, auf der Seite suchen und alles nutzen, was euer Browser sonst noch kann.
- Einen ersten Eindruck mit allen Themes in Hell und Dunkel gibt es hier: https://randogeddon.eratiem.net/next/#/kit
- Bis die neue fertig ist, bleibt die bisherige Website, wie sie ist.

## 0.25.2.1
**Behoben**
- Wenn ihr über einen Link zum Teilen zuschaut, könnt ihr jetzt das Theme auswählen und zwischen Hell und Dunkel wechseln. Euer Browser merkt sich das für den nächsten Besuch.
- Laufende Minecraft-Server gelten bei einem Server-Update nicht mehr fälschlich als ausgefallen.

## 0.25.2
**Randogeddon Bridge**
- Den Namen eures Slots könnt ihr jetzt mit einem Klick kopieren.
- Die Adresse lässt sich auch als 127.0.0.1:Port kopieren. Das hilft, wenn sich ein Spiel nicht mit localhost verbinden will, zum Beispiel Minecraft unter Windows.

**Hinter den Kulissen**
- Die Datenbank und das Java der Minecraft-Server bleiben jetzt bei jedem Update automatisch auf dem neuesten Stand.

## 0.25.1
**Sicherheit**
- Ein Update der Programmiersprache Go schließt vier bekannte Sicherheitslücken in der Randogeddon Bridge.
- Für eine Bibliothek, mit der einzelne Spiele ihre eigenen Daten lesen (orjson), gibt es drei Sicherheitshinweise, aber noch kein Update. Wir haben sie geprüft: Der Spielserver selbst ist nicht betroffen.

## 0.24.22
**Behoben**
- Filtert ihr im Fenster eines Slots die Checks oder die transportierten Items, zeigt die Zahl in der Überschrift jetzt die Treffer an und nicht mehr die Länge der ganzen Liste.

## 0.24.21
**Behoben**
- Cheats: Auch Orte, deren Name mit einem Leerzeichen endet, lassen sich jetzt checken. Das betraf ein paar Orte in Elden Ring.
- Cheats: Ein Slot wird nicht mehr als online angezeigt, nur weil jemand einen seiner Orte per Cheat gecheckt hat.

## 0.24.20
**Behoben**
- Cheats: Hunderte Orte auf einmal zu checken, bringt den Spielserver nicht mehr zum Stehen. Niemand fliegt mehr raus, und der Live-Feed zeigt alles an, was dabei verschickt wurde.
- Die Seite springt nicht mehr, wenn ihr Text markiert.

## 0.24.19
**Randogeddon hat ein Logo**
- Ein Würfel, der wie ein Meteor vom Himmel fällt! Ihr seht ihn im Dashboard, bei der Anmeldung, im Browser-Tab, als App-Icon und in der Randogeddon Bridge.

**Blockierter Check: ein übersichtlicheres Bild**
- Die Linien verlaufen jetzt gerade und mit runden Ecken statt in langen, schrägen Bögen.
- Linien mit demselben Ziel laufen zusammen und enden in einem gemeinsamen Pfeil.
- Keine Linie führt mehr quer durch einen Kasten oder ein Item.

**Cheats: nur verfügbare Orte**
- Bei „Ort checken“ gibt es jetzt den Schalter „verfügbar“. Damit seht ihr nur die Orte, die der Slot gerade erreichen kann.

**Behoben**
- Spoiler-Log: „Platzierungen“ und „Wege“ bleiben nicht mehr bei „Lädt…“ hängen.

## 0.24.18
**Blockierter Check: vollständig auflösen**
- Mit dem neuen Haken „vollständig auflösen“ verfolgt die Suche jeden Weg bis ganz zum Ende. Das kann bis zu 5 Minuten dauern; wie lange sie schon läuft, seht ihr dabei.
- Führen mehrere Wege zu einem Check, taucht er nur noch einmal im Bild auf. Klickt ihr ihn an, werden alle Wege zu ihm hervorgehoben.

**Cheats: mehrere auf einmal**
- Bei „Item geben“ und „Ort checken“ könnt ihr jetzt mehrere Einträge anhaken und die Liste durchsuchen. Items lassen sich auch mehrfach geben.
- Das Ganze zählt als ein Cheat: eine Rückfrage, ein Eintrag im Protokoll, eine Zeile im Live-Feed. Klappt ein Teil davon nicht, wird gar nichts gesendet.
- Auch die Checks, die ihr euch im Bild des Blockierten Checks gemerkt habt, gebt ihr jetzt mit einem einzigen Cheat frei.
