# Randogeddon's changelog for Discord, in German

Each version's section is one message in the German changelog post of the Discord forum, sent when live is updated,
with every version live skipped (`scripts/discord-changelog.sh`). The full notes are in `CHANGELOG.md`.

A section: a line `## <version>`, then the text as Discord shows it, newest version first. One line a paragraph or list
point (Discord keeps line breaks), at most 2000 characters with its heading. Good German, not a translation of the
English sentences: say what the version means for the players, with the dashboard's words.

## 0.27.23
**Neu**
- Große Spiele haben endlich eine Karte, bei der ihr den Überblick behaltet: Lange Ketten von Gebieten laufen jetzt nach unten statt endlos zur Seite.
- Die Namen auf der Karte lassen sich markieren und kopieren.
- Langsame Verbindung? Unser Meteor leistet euch Gesellschaft, bis das Dashboard geladen ist.

**Geändert**
- Für Session-Manager: Das Bild zu „Blockierter Check“ ist ruhiger geworden. Linien, die sich viele Checks teilen, bleiben im Hintergrund, bis ihr darauf zeigt, und die ausgewählten Checks stechen klar heraus.

**Behoben**
- Gebt ihr einen Slot über das Panel frei oder sammelt seine Items ein, sieht es nicht mehr so aus, als würde dort gerade jemand spielen.
- Ist ein Spiel fertig, zeigt es keine angeblich noch offenen Checks mehr an.
- Ziel erreicht? Im Feed steht das jetzt direkt dort, wo eure Items freigegeben werden, und geht nicht mehr unter Hunderten von Zeilen unter.

## 0.27.22
**Neu**
- Wenn ihr eine Session erstellt, ist beim Plando gleich alles eingeschaltet, auch die Items. Legt eure YAML etwas von Hand fest, klappt das also einfach.
- Ihr wisst nicht, welche Art Hinweise ihr nehmen sollt? Das kleine „i“ zeigt jetzt alle drei übersichtlich untereinander.
- Euer Slot lässt sich übersichtlicher einrichten: Was eine Option macht, steht jetzt hinter dem kleinen „i“ neben ihrem Namen.
- Ihr wollt eine Zahl dem Zufall überlassen? Legt mit zwei Reglern fest, in welchem Bereich sie liegen darf.

**Behoben**
- Die Seite mit dem Spoiler-Log zeigt jetzt alles, was eure Spiele dazu schreiben. Manches stand bisher nur im vollständigen Text.

**Unter der Haube**
- Eigene Spiele sind strenger voneinander getrennt: Eine laufende Session lädt nur noch die, die in ihr auch gespielt werden.

## 0.27.21
Wir sind das ganze Dashboard einmal am Handy und am PC durchgegangen und haben behoben, worüber wir gestolpert sind.

**Behoben**
- Im hellen Modus lässt sich alles besser lesen: Kleine farbige Texte wie die Slot-Namen sind jetzt kräftiger.
- Am Handy passt „Dein Konto“ wieder auf den Bildschirm, die Zahlen eines Slots sind nicht mehr abgeschnitten, und die kleinen Knöpfe trefft ihr leichter.
- „Passwort vergessen“ verschwindet nicht mehr aus der Anmeldung, wenn ihr die Seite oft neu geladen habt.
- Öffnet ihr einen Spoiler-Log über einen Link, steht oben gleich die Session und nicht ewig „Verbinde mit dem Tracker…“.
- Die Beschreibungen der Spiele lesen sich wieder flüssig, ohne Zeilenumbrüche mitten im Satz.

## 0.27.20
**Neu**
- Ein paar Spiele kann unser Server nicht generieren, weil ihm das ROM dafür fehlt. Das seht ihr jetzt gleich auf der Seite des Spiels und beim Aussuchen für euren Slot, und nicht erst, wenn schon alle auf die Session warten. Es trifft nur eine Handvoll, die meisten Spiele brauchen auf dem Server kein ROM.

**Behoben**
- Der vollständige „Blockierte Check“ gibt nicht mehr auf, wenn während der Suche kurz die Verbindung hakt.

## 0.27.19
**Neu**
- Sucht euch eure Hinweise selbst aus! Sessions gibt es jetzt auch mit „Selbst aussuchen“: Ihr wählt ein Item, das ihr braucht, und alle erfahren, in wessen Welt es liegt, aber nicht, wo genau. Normalerweise habt ihr zwei Hinweise gleichzeitig offen. Ist ein Item gefunden, dürft ihr den nächsten aussuchen.
- Jemand hat euch zu einer Session hinzugefügt, die gerade vorbereitet wird? Ihr entscheidet erst einmal selbst, ob ihr dabei seid. Das gilt auch für Einladungen per Mail: Wer ablehnt, bekommt auch kein Konto.
- Beim Einrichten eures Slots arbeiten Formular und YAML jetzt zusammen. Ladet eure YAML hoch, ändert im Formular, was ihr wollt, und der Rest eurer Datei bleibt genau so, wie er war.

**Verbessert**
- Schlüssel gefunden? Der Slot geht jetzt sofort auf.
- Gemeinsam vorbereiten ist übersichtlicher: Die Slots sind nach Spielern sortiert, die Einstellungen aufgeräumt, und für Zahlen gibt es einen Schieberegler.

## 0.27.18
**Neu**
- Ihr könnt eine Session jetzt gemeinsam direkt auf der Website vorbereiten: Leute einladen, alle suchen sich Spiel und Optionen selbst aus, fertig. Das Einsammeln von YAML-Dateien hat ein Ende.
- Alle Optionen eines Spiels gibt es als übersichtliches Formular mit Erklärungen und Vorlagen. Was euch egal ist, lasst ihr einfach stehen. Ihr habt lieber eure eigene YAML? Schreibt sie dort oder ladet sie hoch.
- Zufrieden mit euren Slots? Dann bestätigt sie. Haben das alle getan, kann die Session generiert werden. Bis dahin dürft ihr es euch noch anders überlegen.
- Wer die Session startet, legt fest, was ihr voneinander seht: alles, nur die Spiele oder nur, wer schon bestätigt hat. Das bleibt dann so, damit Überraschungen auch Überraschungen bleiben.
- Session-Manager spielen mit oder organisieren nur, und helfen bei Bedarf bei jedem Slot aus.

## 0.27.17
**Neu**
- Für ein Spiel kommt mitten in eurer Session eine neue APWorld? Kein Problem mehr: Eure Session bleibt einfach bei der Version, mit der sie gestartet ist. Erreichbare Checks, „Blockierter Check“ und das Spoiler-Log funktionieren weiter.
- Beim Erstellen einer Session könnt ihr jetzt auch eine ältere Version einer APWorld auswählen, zum Beispiel weil noch nicht alle aktualisiert haben. Wählt ihr nichts aus, nehmt ihr die neueste.

## 0.27.16
**Verbessert**
- Auf der Startseite steht auf jeder Karte jetzt groß der Name der Session. So findet ihr eure auf einen Blick.
- Die Sessions sind auf dem Server strenger voneinander getrennt: Was in einer Session läuft, kommt an die Dateien der anderen nicht heran.

**Behoben**
- Manche Tracker-Packs können Archipelago gar nicht mitverfolgen. Die Karte hing dann ewig bei „startet…“. Jetzt sagt sie es euch und zeigt stattdessen, was nach der Logik der Session erreichbar ist.

## 0.27.15
**Neu**
- Wer eurer Session über einen Link zum Teilen zuschaut, sieht jetzt auch die echten Karten: Gibt es für ein Spiel ein Tracker-Pack, sind dessen Karte und Items dabei.
- Die vollständige Suche beim blockierten Check dauert euch zu lange? Session-Manager und Support können sie jetzt einfach stoppen.

**Verbessert**
- Tracker-Packs dürfen bis zu 96 MB groß sein. Damit passen auch die ganz großen.

## 0.27.14
**Neu**
- Jedes Spiel hat jetzt seine eigene Seite! Klickt oben auf das Buch: Dort findet ihr alle Spiele, die ihr hier spielen könnt, mit Beschreibung, Anleitungen, Links und einer Erklärung zu jeder Option. Die Texte stammen von den Entwicklern der Spiele, die meisten sind auf Englisch.
- Ihr braucht ein YAML? Die Vorlage liegt auf der Seite des Spiels bereit, zum Kopieren oder Herunterladen. Für manche Spiele gibt es auch fertige Voreinstellungen.
- Braucht ein Spiel eine APWorld, ladet ihr dort genau die herunter, mit der auch unser Server arbeitet.
- Zum ersten Mal dabei? „Wie mache ich mit einem Spiel mit?“ erklärt es euch in vier Schritten.

**Verbessert**
- Wechselt ihr im Fenster eines Slots den Tab, gleitet es sanft auf seine neue Größe.
- Wer eine Session verwaltet, findet Leute, Cheats, den blockierten Check, Dateien und Logs jetzt in eigenen Tabs.

## 0.27.13
**Neu**
- Große Momente gehen nicht mehr unter: Wird ein Slot entsperrt, erreicht sein Ziel, ist komplett oder wird freigegeben, gibt es auf seiner Karte eine kleine Show, und oben sagt euch ein Banner, wer es war. Ein Klick darauf bringt euch zum Slot. Ihr wart gerade nicht da? Dann seht ihr es bei eurem nächsten Besuch.
- Dazu gibt es einen Ton. Wer ihn nicht mag, schaltet ihn direkt im Banner oder in den Einstellungen aus.
- Bei erhaltenen und gesendeten Items stehen jetzt zwei Zahlen: alle Items, und mit Stern nur die Progression.
- Spoiler-Log: „Alles“ zeigt jetzt auch, was noch nicht gecheckt ist, und bei World Keys steht dabei, welchen Slot sie öffnen.

**Verbessert**
- Die Animationen lassen sich mehr Zeit, und beim Laden kommt die Seite Stück für Stück herein.

**Behoben**
- Nach dem Ende einer Session wusste das Spoiler-Log nicht mehr, welche Checks erledigt waren.
- Nach einem Neustart des Servers fehlten im Fenster eines Slots eine Weile die verfügbaren Checks. Jetzt seht ihr so lange den letzten bekannten Stand.
- Links zum Teilen zeigen jetzt an, wenn die verfügbaren Checks nicht aktuell sind.

## 0.27.12
**Neu**
- Avatare! Ladet in euren Einstellungen ein Bild hoch, schneidet es zu, fertig. Es erscheint überall dort, wo bisher euer Anfangsbuchstabe stand.
- Jeder Avatar wird automatisch geprüft, bevor ihn jemand anderes sieht. Das passiert auf unserem eigenen Server, euer Bild wird nirgendwo anders hingeschickt. Falls eures mal zu Unrecht abgelehnt wird, probiert einfach ein anderes.
- Randogeddon kommt in Bewegung: Die Seite baut sich beim Laden auf, und Ansichten, Tabs, Fenster und Spielerkarten gleiten an ihren Platz. Habt ihr in eurem System reduzierte Bewegung eingestellt, bleibt alles ruhig.

**Verbessert**
- Der Verwaltungsbereich ist jetzt in Tabs aufgeteilt, das spart eine Menge Scrollen.

**Behoben**
- Zwei Stellen im Verwaltungsbereich, die auf dem Handy nicht gepasst haben.

## 0.27.11
**Verbessert**
- Alle haben ihr Ziel erreicht? Dann bekommt ihr euren Meteor, auch wenn noch Checks offen sind. Bisher gab es das Finale nur bei 100 %.

## 0.27.10
**Neu**
- Erlebt eure Session noch einmal: Ist sie zu Ende, spielt „Replay“ im Dashboard sie von Anfang bis Ende ab. Im Orbit fliegen die Items zwischen euren Spielen hin und her, im Rennen überholen sich eure Slots, und im Dashboard seht ihr alles in der gewohnten Ansicht. Das Ganze dauert 1, 3 oder 10 Minuten, und auf der Zeitleiste könnt ihr an jede Stelle springen.
- 100 % geschafft? Dann endet eure Session mit einem Knall: Ein Meteor schlägt ein, danach kommen eure Zahlen. Das seht ihr einmal automatisch, und über „Finale“ jederzeit wieder.
- Beides klappt auch über den Link zum Teilen, eure Zuschauer können also mitfeiern.

**Gut zu wissen**
- Auch Sessions, die schon beendet sind, haben ein Replay. Bei älteren fehlen darin eventuell die Namen der Items.

## 0.27.9
**Hinter den Kulissen**
- Für euch ändert sich diesmal nichts: Die täglichen Backups sind jetzt deutlich kleiner. Die Dateien und Spielstände eurer Sessions werden separat gesichert, und das nur dann, wenn sich dort etwas geändert hat.

## 0.27.8
**Verbessert**
- Der blockierte Check antwortet jetzt meist deutlich schneller. Er sucht gezielt den kürzesten Weg, also den mit den wenigsten Items, und findet manchmal sogar einen kürzeren als bisher.
- Ihr wollt auch die anderen Wege sehen? Setzt den Haken bei „alle Wege zeigen“, dann kommen sie zur Antwort dazu. Das kann weiterhin ein paar Sekunden dauern.

## 0.27.7
**Neu**
- Der Live-Feed reicht jetzt bis zum Anfang der Session zurück, und auch Filter und Suche erfassen alles. Bei Sessions, die schon laufen, tauchen die älteren Einträge auf, sobald der Spielserver das nächste Mal gestartet ist.
- Die Spieler lassen sich jetzt auch nach Slotname und Slotfortschritt sortieren. Mit der neuen Stecknadel steht ihr selbst immer ganz oben. Euer Browser merkt sich beides.

**Behoben**
- Minecraft Dig: Solange jemand auf dem Minecraft-Server spielt, schläft die Session nicht mehr ein.

**Gut zu wissen**
- Ein leerer Minecraft-Server stoppt jetzt schon nach 5 Minuten. Er startet wieder, sobald jemand beitritt, und eure Welt bleibt erhalten.

## 0.27.6
**Hinter den Kulissen**
- Das Dashboard holt sich die Kartenpakete samt Bildern jetzt direkt aus der Datenbank und kommt damit ganz ohne eigene Dateien auf dem Server aus. Für euch ändert sich dadurch nichts.

## 0.27.5
**Hinter den Kulissen**
- Auch die nachträglich hinzugefügten Spiele und die Kartenpakete für den Tracker liegen jetzt in der Datenbank. Geht auf dem Server eine dieser Dateien verloren oder kaputt, wird sie beim nächsten Start wiederhergestellt. Für euch ändert sich dadurch nichts.

## 0.27.4
**Hinter den Kulissen**
- Euer Spielstand ist jetzt besser geschützt: Er liegt zusätzlich in der Datenbank und wird dort alle paar Minuten aktualisiert, solange ihr spielt, und noch einmal, wenn sich der Spielserver schlafen legt. Damit steckt er auch in jeder Sicherung.
- Fehlt auf dem Server einmal ein Spielstand, geht es mit dem gesicherten weiter, statt bei null anzufangen. Ein beschädigter Spielstand überschreibt nie einen guten.

## 0.27.3
**Verbessert**
- Auch das Ziel zählt jetzt zum Fortschritt: 100 % gibt es erst, wenn alle Checks erledigt sind und das Ziel erreicht ist. Das gilt für einzelne Slots, für Spieler und für die ganze Session.

**Hinter den Kulissen**
- Seed, Spoiler-Log und YAMLs einer Session liegen jetzt in der Datenbank und sind damit in jeder Sicherung dabei. Geht auf dem Server eine dieser Dateien verloren oder kaputt, ist sie beim nächsten Start wieder da.

## 0.27.2
**Neu**
- Im Live-Feed steht jetzt das Datum, sobald ein neuer Tag beginnt. So seht ihr auf einen Blick, was heute kam und was schon gestern.
- Bei jedem Slot steht, wie lange der letzte Check her ist und wann zuletzt jemand verbunden war. Auf der Karte eines Spielers seht ihr, wann er zuletzt online war.
- Administratoren wechseln direkt oben in der Karte zwischen allen Sessions, auch wenn sie selbst nur in einer mitspielen.

**Verbessert**
- „Komplett“ heißt jetzt auch wirklich fertig: Wer alle Checks erledigt, aber sein Ziel noch nicht erreicht hat, zählt nicht mehr als fertig.

**Behoben**
- Große Spiele wie Minecraft Dig standen manchmal als „freigegeben“ da, obwohl niemand etwas freigegeben hatte. Sie hatten einfach ihr Ziel erreicht und erscheinen jetzt als komplett.

**Hinter den Kulissen**
- Das ausführliche Changelog ist kräftig gekürzt und damit viel schneller gelesen.

## 0.27.1
**Verbessert**
- Löschen heißt jetzt wirklich löschen: Mit einer Session verschwinden auch ihr Seed und ihr Spielstand, selbst wenn sie gerade noch lief. Wollt ihr die Dateien behalten, schaltet vorher ihr automatisches Löschen aus. Was passiert, steht in der Rückfrage vor dem Löschen.

**Hinter den Kulissen**
- Die Spielsymbole liegen jetzt in der Datenbank und sind damit in jeder Sicherung dabei. In den nächsten Versionen zieht noch mehr dorthin um.

## 0.26.32
**Verbessert**
- Updates von Randogeddon gehen schneller: Hat gerade jemand eine Session verfolgt, war die Website bisher rund eine halbe Minute länger weg als nötig.

**Behoben**
- Der Hilfetext zu den Tracker-Packs war veraltet: Die Karten werden nach der eigenen Logik des Packs gefärbt und nur dort nach der von Randogeddon, wo es die nicht gibt.

**Hinter den Kulissen**
- Administratoren kommen jetzt auch dann hinein, wenn ihr gewohnter Anmeldedienst einmal ausfällt.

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
- Auch die Karten sind dabei, mit allen drei Ansichten (Pack-Logik, Gemischt, Erzeugt), Filter, Zoom, Vollbild und dem Item-Raster des Packs.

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

## 0.24.17
**Neu**
- Blockierter Check: Session-Manager und Support können die Checks, die sie sich im Bild gemerkt haben, jetzt direkt mit einem Knopf freigeben. Zur Sicherheit fragt die Seite vorher noch einmal nach.

## 0.24.16
**Verbessert**
- Das Bild des Blockierten Checks lässt sich jetzt wie die Karten auf das ganze Fenster oder in den Vollbildmodus vergrößern. Gemerkte Checks bleiben dabei erhalten.

## 0.24.15
**Behoben**
- Die Pack-Logik einer Karte bleibt nicht mehr hängen, wenn es für das Tracker-Pack ein Update gibt.

## 0.24.14
**Neu**
- Beim Blockierten Check könnt ihr jetzt auch nach einem Item fragen. Ihr erfahrt dann, wo es noch zu finden ist und was den Weg dorthin blockiert.
- Die Antwort gibt es nun als Bild: Jeder Slot hat seinen eigenen Kasten, und Linien zeigen, welcher Check auf welches Item wartet. Grün ist, was ein Slot jetzt schon erreicht. Den Text könnt ihr weiterhin anzeigen lassen.

**Behoben**
- Eure Text-Clients werden nicht mehr mit „… tracking … has joined“ und „… has stopped tracking the game“ zugespammt. Das waren Randogeddons eigene Verbindungen.
- Fällt die Pack-Logik eines Slots immer wieder aus, wartet Randogeddon jetzt mit jedem neuen Versuch etwas länger.

## 0.24.13
**Neu**
- Blockierter Check: Kommt ihr an einen Check nicht heran, können Session-Manager und Support jetzt nachsehen, woran es liegt, Schritt für Schritt und über alle Slots hinweg. Weil dabei herauskommt, wo Items liegen, fragt die Seite vor dem ersten Mal nach.

**Verbessert**
- Die generierte Karte nutzt ihren Platz besser und ist bei großen Spielen längst nicht mehr so hoch.
- Fahrt ihr dort mit der Maus über einen Kasten, wird der Weg dorthin hervorgehoben.

## 0.24.12
**Neu**
- Karten haben jetzt drei Ansichten: Pack-Logik (Karte und Logik aus dem Tracker-Pack), Gemischt (Karte aus dem Pack, Logik von uns) und Erzeugt (eine Karte, die wir aus der Logik der Session erstellen).
- Gibt es für euren Slot beide Logiken, könnt ihr unter „Verfügbar nach“ festlegen, welche die erreichbaren Checks zählt. Das gilt dann für alle, die den Slot sehen.

**Verbessert**
- Durch lange Listen könnt ihr jetzt einfach durchscrollen, statt zu blättern.
- Die generierte Karte ist kleiner und ruhiger. Weitere Verbindungen erscheinen, wenn ihr auf einen Kasten zeigt, und bleiben nach einem Klick stehen.

## 0.24.11
**Neu**
- Das Item-Raster des Tracker-Packs ist da! Neben oder unter der Karte seht ihr eure Items samt Anzahl, genau wie in PopTracker.
- Bringt das Pack mehrere Raster mit, könnt ihr zwischen der kompakten und der vollständigen Ansicht wechseln.
- Schläft der Spielserver oder ist die Session beendet, seht ihr den letzten bekannten Stand.

## 0.24.10
**Verbessert**
- Die Karte des Spiels passt sich jetzt ihrem Rahmen an. Ihr zoomt mit dem Mausrad oder zwei Fingern und verschiebt sie durch Ziehen; ein Doppelklick zeigt wieder die ganze Karte.

**Behoben**
- Ein gesperrter Slot zeigt keine verfügbaren Checks mehr an, solange sein Schlüssel nicht gefunden ist.

## 0.24.9
**Neu**
- Gibt es für euer Spiel ein Tracker-Pack, zählt das Dashboard eure verfügbaren Checks jetzt nach dessen Logik. So passen Zahl, Liste und Karte endlich zusammen.
- Kommt die Zahl aus dem Pack, steht ein kleines Karten-Icon daneben. Checks, die das Pack nicht kennt, zählt weiterhin unsere Logik.

## 0.24.8
**Neu**
- Die Karte des Spiels beherrscht jetzt die Logik des Tracker-Packs: Grün ist erreichbar, Gelb nur mit einem Sequence Break, Blau könnt ihr euch nur ansehen, und an Rot kommt ihr noch nicht heran.
- Ihr könnt jederzeit zwischen der Logik des Packs und unserer wechseln.
- Mit „Folgen“ springt die Karte wie in PopTracker automatisch in das Gebiet, zu dem das Pack wechselt.

## 0.24.7
**Behoben**
- Administratoren können jetzt wirklich Spiel-Icons hochladen. In 0.24.6 gab es dabei nur eine Fehlermeldung.
- Bei manchen Tracker-Packs werden die Orte auf der Karte jetzt besser zugeordnet.

**Hinter den Kulissen**
- PopTracker läuft jetzt auf dem Server. Damit bringen wir in den nächsten Versionen die Logik der Packs auf die Karte.

## 0.24.6
**Neu**
- Spiele können jetzt ein eigenes Icon haben. Administratoren laden es hoch, und im Dashboard ersetzt es die Anfangsbuchstaben des Spiels.

**Behoben**
- Tracker-Packs mit .jsonc-Dateien zeigen jetzt ebenfalls ihre Karten an.

## 0.24.5
**Neu**
- Richtige Spielkarten! Hat ein Administrator für euer Spiel ein PopTracker-Pack hinterlegt, findet ihr dessen Karten bei eurem Slot unter „Karte“, mit euren Checks an der richtigen Stelle.
- Grüne Quadrate sind erreichbar, rote noch offen, graue schon gecheckt. Zeigt auf eines, um zu sehen, welche Checks dort liegen.
- Ihr könnt zoomen, filtern, ins Vollbild gehen und jederzeit zur generierten Karte wechseln.

## 0.24.4
**Neu**
- Eine leere Flagge zeigt euch jetzt, dass ein Slot abschließbar ist: Er hat schon alles, was er für sein Ziel braucht. Bei jedem Spieler steht außerdem, wie viele seiner Slots so weit sind.

## 0.24.3
**Verbessert**
- Auf der Karte steht das Schloss jetzt direkt vor dem Gebiet, das es versperrt, und nennt das Item, das ihr dafür braucht.
- Die Karte ist kompakter, auch bei Spielen mit riesigen Gebieten.

**Behoben**
- Zeigt ihr ganz unten auf der Karte auf etwas, wird der Name nicht mehr abgeschnitten.

## 0.24.2
**Verbessert**
- Die ellenlange Liste der versperrten Gebiete über der Karte ist weg. Stattdessen verrät euch ein Schloss im jeweiligen Kasten, welches Item fehlt.
- Wo dieses Item liegt, zeigt die Karte nicht mehr an.

## 0.24.1
**Lockageddon ist da**
- Neue Sessions mit Sperren nutzen jetzt unser eigenes Lockageddon. Wird ein Schlüssel gefunden, bekommt jemand zusätzlich ein normales Item. So verdrängen die Schlüssel keine Items mehr aus euren Spielen.
- Ein Slot kann mehrere Schlüssel haben, und jeder davon öffnet ihn. Mit SyncLock öffnet ein Schlüssel gleich mehrere Slots.
- Manche Spiele haben ihr eigenes Wort dafür: In The Wind Waker findet ihr ein „Boat“.
- Laufende Sessions behalten ihre bisherigen Sperren.

**Verbessert**
- Die Karte zeichnet jetzt alle Verbindungen als Linien ein.
- Neue Sessions lassen sich auf dem Handy besser anlegen, und nach dem Generieren landet ihr direkt in der neuen Session.

**Sicherheit**
- Die Sperren sind besser geschützt.

## 0.23.11
**Behoben**
- Ist der Schlüssel gefunden, öffnet sich der Slot nach etwa einer Sekunde. Bisher konnte das bis zu 15 Sekunden dauern.
- Bei Hinweisen auf ein Item stehen nur noch echte Items zur Auswahl, keine internen Einträge mehr.
- Kann ein Spielserver seinen Spielstand nicht lesen, steht das jetzt auch so in der Verwaltung.

## 0.23.10
**Neu**
- Tracker und Clients, die im Browser laufen, zum Beispiel der für Skyward Sword HD, können sich jetzt verbinden. Gebt dort die Adresse eurer Session ohne Port ein.
- Cheats: Ein Hinweis auf ein Item verrät jetzt nur noch, in wessen Welt es liegt. Wollt ihr wie bisher auch den genauen Ort wissen, wählt ihr „Slot und Ort“.

**Behoben**
- Die Randogeddon Bridge zeigt euch jetzt auch Sessions an, in denen ihr Support oder Zuschauer seid und selbst mitspielt.

## 0.23.9
**Neu**
- Passwort vergessen? Auf der Anmeldeseite könnt ihr euch jetzt einen Link schicken lassen und ein neues festlegen.
- Mit dem Auge im Passwortfeld seht ihr, was ihr getippt habt.

**Sicherheit**
- Zu leicht zu erratende Passwörter werden beim Festlegen abgelehnt. Euer bisheriges funktioniert weiter.

## 0.23.8
**Neu**
- Rückfragen auf der Seite könnt ihr jetzt mit Enter bestätigen und mit Escape abbrechen.

**Verbessert**
- Liegt der Tab im Hintergrund, legt die Seite eine Pause ein. Sobald ihr zurückkommt, ist sie wieder aktuell.

**Behoben**
- Slot-Namen wie „100%“ sind wieder erlaubt.

## 0.23.7
**Sicherheit**
- Der Server und unser Build sind besser abgesichert.

**Hinter den Kulissen**
- Updates laufen zuverlässiger, und im Notfall kommen wir sicherer zur vorherigen Version zurück.

## 0.23.6
**Neu**
- Könnte unsere Logik bei einem Slot danebenliegen, warnt euch jetzt ein Hinweis bei seinen Checks und seiner Karte.

**Behoben**
- Slots, die gesperrt gestartet sind, zeigen nach dem Öffnen endlich ihre verfügbaren Checks und ihre Karte an.
- Die verfügbaren Checks passen besser zu eurem Seed.
- Ist ein Spielstand nicht lesbar, fängt der Spielserver nicht mehr einfach von vorn an. Er stoppt, und der Spielstand bleibt erhalten.
- Seeds mit Sperren lassen sich deutlich zuverlässiger generieren.

**Sicherheit**
- Die Spielserver und eure Passwörter sind besser geschützt. `!getitem` ist für alle abgeschaltet; Items per Cheat gibt es nur noch über die Verwaltung.

## 0.23.5
**Gut zu wissen**
- Nach diesem Update müsst ihr euch einmal neu anmelden.

**Verbessert**
- Ihr könnt die ganze Seite mit der Tastatur bedienen und seht dabei immer, wo ihr gerade seid.
- Die Karte und die Fenster der Slots laufen flüssiger.
- Seid ihr nur in einer einzigen Session, landet ihr sofort dort.

**Behoben**
- Nach einem Server-Update läuft ein offenes Dashboard von allein weiter, ihr müsst die Seite nicht neu laden.
- 100 % stehen erst da, wenn wirklich alle Checks erledigt sind.

**Sicherheit**
- Eure Anmeldung ist besser geschützt, und das Spoiler-Log einer laufenden Session öffnet sich nie ohne Rückfrage.

## 0.23.4
**Gut zu wissen**
- Habt ihr die Zwei-Faktor-Anmeldung schon länger eingeschaltet, sind eure alten Wiederherstellungscodes eventuell gelöscht. Schaut unter „Dein Konto“ nach und erstellt euch bei Bedarf neue. Eure Authenticator-App funktioniert wie gewohnt.

**Neu**
- Uhrzeiten in unseren Mails richten sich jetzt nach eurer Zeitzone.

**Behoben**
- In einer neuen Session tauchen keine Reste einer älteren mit derselben ID mehr auf.

**Sicherheit**
- Die Datenbank ist besser geschützt.

## 0.23.3
**Randogeddon Bridge**
- Die Bridge bleibt offen, solange ein Spiel verbunden ist, auch wenn ihr ihre Seite schließt. Erst nach dem letzten Spiel beendet sie sich.
- Eure Sessions stehen jetzt mit ihrem Titel in der Liste, auch solche, in denen ihr nur gehostete oder für alle offene Slots spielt.
- Ein kurzer Ausfall des Servers meldet euch nicht mehr ab. Wird eine Verbindung abgelehnt, erfahrt ihr jetzt den Grund.

**Sicherheit**
- Verbindungen und Schlüssel sind besser geschützt. Ladet euch dafür bitte die neue Bridge herunter.

## 0.23.2.9
**Verbessert**
- Die Karte bevorzugt offene Wege: Kommt ihr in ein Gebiet schon hinein, hängt es nicht mehr hinter einem versperrten.

**Behoben**
- „Kopiert“ erscheint nur noch, wenn das Kopieren auch geklappt hat.
- Eine kaputte Datei für Minecraft Dig stört die anderen Slots nicht mehr.

## 0.23.2.8
**Neu**
- Das Spoiler-Log ist viel übersichtlicher: Einstellungen, Platzierungen und Wege haben jetzt eigene Ansichten. Platzierungen und Wege könnt ihr durchsuchen und auf einen Slot eingrenzen.
- Das ganze Log als Text gibt es weiterhin in einem eigenen Tab.

## 0.23.2.7
**Verbessert**
- Ein angehefteter Live-Feed schwebt jetzt auch über dem Dashboard, und die Spieler bekommen den frei gewordenen Platz. Euer Browser merkt sich, wohin ihr ihn geschoben habt.

## 0.23.2.6
**Neu**
- Auf der Karte seht ihr jetzt, welche Gebiete noch versperrt sind: Sie sind abgedunkelt und haben ein Schloss.

**Verbessert**
- Die Karte ist kompakter.
- Bei den erhaltenen und gesendeten Items eines Slots zählen jetzt alle mit, nicht nur die für den Fortschritt wichtigen.

## 0.23.2.5
**Hinter den Kulissen**
- Beim Bauen neuer Versionen brauchen wir weniger Speicher. Für euch ändert sich nichts.

## 0.23.2.4
**Verbessert**
- Spoiler-Log, Hinweise und Cheats stehen jetzt bereit, sobald die Session läuft. Lösungsweg und Wege werden im Hintergrund berechnet und bekommen dann eigene Tabs.

## 0.23.2.3
**Neu**
- Ihr könnt den Live-Feed jetzt anheften. Dann begleitet er euch als kleines Fenster auf jeder Seite; verschieben und einklappen lässt er sich auch.

**Verbessert**
- Jeder Kopieren-Knopf zeigt euch jetzt kurz an, dass es geklappt hat.

## 0.23.2.2
**Neu**
- Die Karte lässt sich jetzt auf das ganze Fenster und in den Vollbildmodus vergrößern.

## 0.23.2.1
**Verbessert**
- Ein schlafender Spielserver wacht nur noch auf, wenn sich jemand mit dem richtigen Passwort verbindet.

**Entfernt**
- `!admin` funktioniert im Chat des Spiels nicht mehr.

**Sicherheit**
- Die Spielserver sind besser vom Rest von Randogeddon abgeschottet.

## 0.23.2
**Behoben**
- Nach einem Neustart des Servers wird niemand mehr als verbunden angezeigt, der längst weg ist.
- Spielserver bleiben beim Starten und Stoppen nicht mehr hängen, und abgebrochene Generierungen enden sofort.

**Sicherheit**
- Die Spielserver sind besser gegen Überlastung geschützt.

## 0.23.1.1
**Verbessert**
- Die Karte ist jetzt ein aufgeräumter Baum, in dem sich keine Linien mehr kreuzen. Zeigt auf einen Kasten, um seine übrigen Verbindungen zu sehen.
- Große Karten könnt ihr seitlich scrollen und mit der Maus verschieben.

## 0.23.1
**Verbessert**
- Bei den Statusanzeigen ganz oben steht jetzt dabei, ob sie den Spielserver oder die Logik meinen.

**Behoben**
- Geht bei einer Registrierung oder Einladung etwas schief, könnt ihr es einfach noch einmal versuchen.
- Kurze Aussetzer der Datenbank sperren euch nicht mehr aus eurer Session aus.

**Sicherheit**
- Wir haben den kompletten Tracker überprüft und Konten, Anmeldung und Sessions sicherer gemacht. Verliert jemand seinen Slot, können auch gemeinsam genutzte Slots ein neues Passwort bekommen. Ihr findet es im Dashboard.

## 0.22.4.1
**Behoben**
- Die Karte funktioniert jetzt auch bei Spielen, deren Gebiete ungewöhnliche Namen haben.
- Streikt die Logik bei einem Slot, zeigen die anderen ihre verfügbaren Checks trotzdem an.

## 0.22.4
**Neu**
- Jedes Spiel bekommt eine Karte! Ihr findet sie im Fenster eines Slots unter „Karte“: Gebiete sind Kästen, Checks sind Punkte, und ihr seht, was gecheckt, offen oder gerade erreichbar ist.
- Die Karte entsteht aus der Logik der Session und spoilert nicht: Was in einem Check steckt, erfahrt ihr erst, wenn er gecheckt ist.

## 0.22.3
**Verbessert**
- Das Fenster eines Slots hat jetzt Tabs für Checks, transportierte Items und Verbindungen. Der Filter gilt immer für beide Spalten.

**Behoben**
- Im Überblick zählen gesperrte Slots als nicht gestartet, damit geht die Rechnung wieder auf.

## 0.22.2
**Verbessert**
- „Deine Verbindung“ ist kompakter: Lange Namen bleiben in einer Zeile, und wenn ihr darauf zeigt, seht ihr sie ganz.
- In der Randogeddon Bridge könnt ihr von einer Adresse auch nur den Host oder den Port kopieren.

**Behoben**
- Auf dem Handy sind die Knöpfe einer Session in der Verwaltung nicht mehr abgeschnitten.
- Leerzeichen in der ID einer neuen Session werden schon beim Tippen zu Bindestrichen.

## 0.22.1
**Verbessert**
- Unter „Deine Verbindung“ gibt es jetzt Icons zum Kopieren und zum Anzeigen des Passworts.
- Beim Anlegen einer Session nimmt das Feld für die ID nur noch an, was erlaubt ist, und Plando hat eine eigene Zeile.

**Behoben**
- Nach dem Generieren springt die Verwaltung jetzt wirklich zur neuen Session.

## 0.21.8
**Verbessert**
- Die Fenster von Slots und Spielern öffnen sich auch bei Tausenden Checks schnell, und offene Checks lassen sich filtern.
- Was ihr gerade erreichen könnt, steht jetzt ganz oben und ist grün markiert.
- Die Adresse des Servers könnt ihr komplett kopieren oder nur den Host oder den Port.

## 0.21.7
**Neu**
- Session-Manager können bei einem Slot jetzt auch während der laufenden Session festlegen, ob er gehostet wird.

**Verbessert**
- Cheats: „Entsperren“ holt den Schlüssel eines Slots jetzt aus der Welt, in der er liegt, als hätte ihn dort jemand gefunden. Alternativ gibt es nur einen Hinweis darauf.
- Ein gehosteter Minecraft-Server stoppt jetzt zusammen mit seiner Session.

## 0.21.6
**Verbessert**
- Die Kästen der Spieler füllen das Dashboard jetzt ohne Lücken.

**Hinter den Kulissen**
- Gehostete Minecraft-Server laufen jetzt getrennt von den übrigen Spielservern.

## 0.21.5
**Verbessert**
- Auf großen Bildschirmen nutzt die Seite jetzt die volle Breite. So passen mehr Spieler nebeneinander.

## 0.21.4
**Verbessert**
- Es gibt neue Icons für gesendete Items, freigegebene Slots und verfügbare Checks.

## 0.21.3
**Neu**
- Session-Manager können jetzt auch in einer laufenden Session ändern, wer einen Slot spielt, und neue Leute gleich per Mail einladen.
- Wird jemand aus einem Slot genommen, bekommt dieser ein neues Passwort. Alle anderen finden es im Dashboard und in der Bridge.

## 0.21.2
**Neu**
- Slots können jetzt für alle offen sein: Dann darf jeder aus der Session sie spielen. Im Dashboard stehen sie in einem eigenen Kasten namens „Alle“.
- Gehostete Slots lassen sich nun auch auf bestimmte Spieler beschränken.

## 0.21.1
**Verbessert**
- In der Verwaltung sind alle Logs einer Session jetzt ganz unten in Tabs gesammelt. Ihr seht nur die, die ihr auch lesen dürft.

## 0.20.6
**Hinter den Kulissen**
- Die Arbeit an den gehosteten Servern für Minecraft Dig ist abgeschlossen. Als Nächstes stehen Karten für eure Spiele auf dem Plan.

## 0.20.5
**Verbessert**
- Ob Randogeddon den Server für einen Minecraft-Dig-Slot hostet, entscheidet jetzt ein Administrator. Wenn nicht, betreibt ihr ihn selbst.
- Auf einen gehosteten Server kommt ihr über die Randogeddon Bridge (ab 0.20.5), ohne das Passwort des Slots zu brauchen.

## 0.20.4
**Neu**
- Die Verwaltung hat jetzt einen Bereich für Minecraft: Session-Manager sehen dort, ob ein Server läuft und wer darauf spielt, und können ihn starten und stoppen.

## 0.20.3
**Neu**
- Auf einen gehosteten Minecraft-Dig-Server kommt ihr über die Randogeddon Bridge: Öffnet dort den Slot und gebt die angezeigte Adresse in Minecraft 1.19.4 unter „Direct Connection“ ein.
- Schläft der Server gerade, weckt ihr ihn mit dem Beitreten auf. Das kann einen Moment dauern.

## 0.20.2
**Hinter den Kulissen**
- Randogeddon kann die Server für Minecraft Dig jetzt selbst betreiben. Eure Welt bleibt erhalten, und wenn niemand spielt, schläft der Server. Wie ihr daraufkommt, folgt in den nächsten Versionen.

## 0.20.1
**Hinter den Kulissen**
- Wir bereiten gehostete Server für Minecraft Dig vor. Für euch ändert sich noch nichts.

## 0.19.20
**Hinter den Kulissen**
- Ein größerer Abschnitt ist abgeschlossen, und der nächste ist geplant. Für euch ändert sich nichts.

## 0.19.19
**Neu**
- Für gesperrte Slots gibt es zwei neue Cheats: „Ort seines Schlüssels checken“ tut so, als hätte jemand den Schlüssel gefunden. „Entsperren“ öffnet den Slot direkt, ohne dass ein Ort gecheckt wird.
- Nutzen können sie Session-Manager, Administratoren und der Support. Wie jeder Cheat stehen auch diese im Live-Feed.

## 0.19.18
**Neu**
- Bei jedem Slot seht ihr jetzt, wie viele Tode (DeathLink) und Fallen (TrapLink) er den anderen beschert hat. Auf der Karte des Spielers steht die Summe.

**Verbessert**
- Bei Spielern und Slots stehen jetzt wie im Überblick Symbole mit einer Zahl. Was sie bedeuten, erfahrt ihr, wenn ihr mit der Maus darauf zeigt.

## 0.19.17
**Neu**
- Ihr seht jetzt bei jedem Slot, wie viele Checks er mit seinen Items gerade machen kann, und beim Spieler die Summe.
- Ob die Logik dahinter läuft, steht ganz oben im Dashboard. Läuft sie nicht, seht ihr die letzte bekannte Zahl in Grau.
- Für anderswo generierte Seeds, Races und ältere Sessions gibt es diese Zahl nicht.

**Verbessert**
- Auf dem Handy rutschen die Knöpfe oben in eine zweite Zeile, wenn der Platz nicht reicht.

## 0.19.16
**Verbessert**
- Die Kacheln im Überblick zeigen jetzt Symbole mit einer Zahl. Zeigt ihr mit der Maus darauf, steht dort, was gemeint ist.
- Auf der Kachel „Session“ seht ihr, ob der Spielserver läuft und wie lange er schon gelaufen ist.

**Behoben**
- Überschriften wie „Hinweise“ werden auf dem Handy nicht mehr zerrissen. Die Filter stehen jetzt darunter, wenn es eng wird.

## 0.19.15
**Verbessert**
- Bei den Progression-Items steht nur noch, wie viele ein Slot bekommen und verschickt hat. Die Gesamtzahl ist weg, denn sie hätte verraten, wie viel noch fehlt.
- Die Kacheln im Überblick haben Symbole bekommen und sind leichter zu lesen.
- Wie viele Slots eines Spielers fertig sind, steht jetzt an einer Stelle, zum Beispiel „1 / 3 fertig“.

## 0.19.14
**Verbessert**
- Die beiden Fortschrittsbalken haben mehr Platz, weil statt der Beschriftung nun Symbole davorstehen: ein Haken für die Checks, ein Stern für die Progression-Checks.

**Behoben**
- Die Karten der Spieler und ihre Slots sind unten nicht mehr abgeschnitten.

## 0.19.13
**Neu**
- Jeder Slot zeigt jetzt, wie viele Progression-Items er bekommen und wie viele er an andere verschickt hat.

**Verbessert**
- Der zweite Balken zählt jetzt die Progression-Checks in der eigenen Welt, also die Orte, an denen für irgendwen ein wichtiges Item liegt.
- Die Zeile unter dem Namen eines Spielers ist aufgeräumter.

## 0.19.12
**Verbessert**
- Checks und Progression haben jetzt je einen eigenen Balken, bei den Slots wie bei den Spielern. Bisher standen beide in einer Zeile, obwohl sie Verschiedenes zählen.

## 0.19.11
**Neu**
- Der Überblick hat neue Kacheln für verschickte Items sowie für Tode und Fallen. Außerdem seht ihr, wie alt die Session ist und wie lange der Spielserver schon läuft.

**Verbessert**
- Der Zustand eines Slots ist klarer: freigegeben, komplett, Ziel, gesperrt, online, idle oder nicht gestartet, jeweils mit der passenden Zeit daneben.
- Statt „spielt“ heißt es jetzt „online“. Wir wissen ja nur, dass ein Spiel verbunden ist, nicht, ob auch jemand davorsitzt.

## 0.19.10
**Behoben**
- Das Dashboard ist nicht mehr leer, während der Spielserver schläft. Bis wieder jemand spielt, seht ihr den letzten Stand.

**Hinter den Kulissen**
- Der Verlauf eurer Sessions und die beendeten Sessions liegen jetzt in der Datenbank und werden täglich mitgesichert.

## 0.19.9
**Behoben**
- Im Live-Feed fehlt nichts mehr, wenn das Dashboard zwischendurch neu startet. Items, Hinweise, Ziele und Chat werden mit der richtigen Uhrzeit nachgetragen.
- Wer eine schlafende Session durch sein Verbinden aufweckt, wird jetzt auch gleich als online angezeigt.

## 0.19.8
**Neu**
- Administratoren können eine Session auch aus einem Seed starten, der anderswo generiert wurde, etwa mit dem Archipelago Launcher. Statt der YAMLs laden sie einfach seine ZIP-Datei hoch.
- Sperren gibt es in so einer Session nicht, und ein Spoiler-Log nur, wenn der Seed eins mitbringt.

## 0.19.7
**Behoben**
- Bei manchen Seeds blieb das Spoiler-Log ohne Lösungsweg, weil Archipelago mit einem Fehler abbrach. Jetzt bekommt ihr dort eine längere Fassung mit allen Progression-Items. Die Seite weist euch darauf hin.

**Verbessert**
- Ist ein Spoiler-Log nicht fertig geworden, können Session-Manager es mit „Erneut versuchen“ noch einmal anstoßen.
- Bei der Randogeddon Bridge steht die Version jetzt im Namen der heruntergeladenen Datei.

## 0.19.6
**Neu**
- Der Live-Feed zeigt jetzt auch Tode (DeathLink) und Fallen (TrapLink), samt eigenem Filter.
- Ihr könnt den Live-Feed durchsuchen und Seite für Seite zu älteren Ereignissen zurückblättern.

**Behoben**
- Spiele, die ihr Passwort nur auf Nachfrage schicken, können sich jetzt verbinden. Das betraf zum Beispiel Brotato.

## 0.19.5
**Neu**
- Beim Anlegen einer Session gibt es mehr Optionen: was die YAMLs von Hand festlegen dürfen (Plando), Generieren ohne Progression-Balancing und den Race-Modus. Ein Race hat kein Spoiler-Log.
- Sind mehrere Spiele mit einem Slot verbunden, zeigt das Dashboard, wie viele es sind.

**Verbessert**
- „Sortieren“ ordnet jetzt auch die Slots innerhalb eines Spielers.

**Behoben**
- Eure Slots tauschen nicht mehr ständig die Plätze.

## 0.19.4
**Verbessert**
- Es können jetzt mehrere Sessions gleichzeitig generiert werden, ihr wartet also kürzer auf eure. Neue Sessions haben Vorrang vor Spoiler-Logs, die noch berechnet werden.
- Spoiler-Log und Cheats tauchen erst auf, wenn ihr sie auch wirklich nutzen könnt.

## 0.19.3
**Verbessert**
- Neue Sessions starten früher: Der langwierigste Teil des Spoiler-Logs wird im Hintergrund berechnet, während ihr schon spielt.
- Solange das läuft, seht ihr es im Dashboard. Spoiler-Log, Hinweise und Cheats kommen dazu, sobald der Lösungsweg fertig ist.

## 0.19.2
**Verbessert**
- Beim Generieren seht ihr jetzt, wie lange es schon dauert und ob gearbeitet oder gewartet wird oder ob sich gar nichts mehr rührt. Gerade beim Lösungsweg kommt nämlich oft lange keine Meldung.

## 0.19.1
**Behoben**
- Nach „Generieren und starten“ springt die Seite jetzt nach oben zum Fortschrittsbalken. Bisher musstet ihr selbst hochscrollen.

## 0.18.18
**Verbessert**
- Der Bereich „APWorlds“ für Administratoren heißt jetzt „Archipelago“. Dort stehen die unterstützten Versionen und alle Spiele in einer Liste, ob mitgeliefert oder aus einer APWorld. Filtern lässt sie sich auch.

## 0.18.17
**Hinter den Kulissen**
- Wieder ist ein Abschnitt geschafft, und der nächste ist geplant. Für euch ändert sich nichts.

## 0.18.16
**Verbessert**
- APWorlds stehen jetzt mit Spiel und Version in der Liste statt mit ihrem Dateinamen. Zeigt ihr mit der Maus auf eine, seht ihr die Datei und welche Archipelago-Version sie mindestens braucht.

## 0.18.15
**Verbessert**
- Den Text in Tooltips könnt ihr jetzt markieren und kopieren. Bei langen Fehlermeldungen gibt es dafür auch einen Knopf.

**Sicherheit**
- Die E-Mail-Adressen eingeladener Spieler sehen nur noch Administratoren. Alle anderen sehen einen Namen, bis sich die Person registriert hat.

## 0.18.14
**Verbessert**
- Die Fenster für Spieler, Slots und Konten passen sich der Höhe eures Bildschirms an und lassen sich scrollen.

**Hinter den Kulissen**
- Wir haben den Code aufgeräumt. Am Aussehen ändert sich nichts.

## 0.18.13
**Verbessert**
- In der Verwaltung steht jetzt dabei, dass schlafende Sessions bei der Höchstzahl laufender Spielserver nicht mitzählen.

**Hinter den Kulissen**
- Die Dokumentation erklärt jetzt, wie eine Session und ihr Spielserver funktionieren.

## 0.18.12
**Neu**
- Sessions werden jetzt im Hintergrund generiert. Ihr könnt die Seite ruhig schließen oder neu laden und findet eure Session später wieder.
- Habt ihr es euch anders überlegt, brecht ihr das Generieren einfach ab.
- Die Ausgabe von Archipelago könnt ihr live mitlesen und durchsuchen. Geht etwas schief, lässt sie sich herunterladen.

**Verbessert**
- Das Log des Spielservers reicht weiter zurück, ist durchsuchbar und bremst euren Browser nicht mehr aus.

**Behoben**
- Tooltips flackern nicht mehr und bleiben offen, solange die Maus darauf steht.

## 0.18.11
**Verbessert**
- Mit einem Rechtsklick öffnet sich jetzt überall das normale Menü eures Browsers.

**Hinter den Kulissen**
- Wir haben den Code der Web-App aufgeräumt. Sie sieht aus wie vorher.

## 0.18.10
**Neu**
- Spielserver legen sich schlafen, wenn eine Weile niemand spielt, normalerweise nach 30 Minuten. Sobald sich jemand verbindet, wachen sie von selbst wieder auf.
- Schläft der Spielserver, sagt euch das Dashboard das auch so, statt einen Verbindungsfehler zu zeigen.
- Administratoren können eine Session auch ohne Spieler weiterlaufen lassen.

## 0.18.9
**Verbessert**
- Es können jetzt mehr als vier Spielserver gleichzeitig laufen. Wie viele genau, legen die Administratoren fest.
- Das Generieren darf bis zu 60 Minuten dauern, bisher war nach 10 Schluss. Große Multiworlds brauchen einfach länger.
- Stürzt ein Spielserver fünfmal hintereinander ab, bleibt er aus, bis ihn jemand wieder startet.

## 0.18.8
**Hinter den Kulissen**
- Wir haben den Code der Web-App neu sortiert. Aussehen und Bedienung bleiben gleich.

## 0.18.7
**Hinter den Kulissen**
- Diesmal haben wir im Code des Servers aufgeräumt. Für euch ändert sich nichts.

## 0.18.6
**Hinter den Kulissen**
- Das Aufräumen im Server geht weiter. Ihr merkt davon nichts.

## 0.18.5
**Hinter den Kulissen**
- Aufgeräumt haben wir auch den Code, den sich Server und Web-App teilen. Für euch ändert sich nichts.

## 0.18.4
**Behoben**
- Bei einer neuen Session verbindet sich das Dashboard ohne unnötige Wartezeit. Vorher konnten das 10 Sekunden sein.

**Hinter den Kulissen**
- Der Teil, der die Spielserver betreibt, ist deutlich kleiner geworden, und neue Versionen sind schneller gebaut.

## 0.18.3
**Hinter den Kulissen**
- Offene Dashboards belasten den Server jetzt viel weniger, auch wenn viele gleichzeitig zuschauen.

## 0.18.2
**Verbessert**
- Die Website lädt schneller, weil euer Browser rund ein Viertel weniger herunterladen muss.

## 0.18.1
**Hinter den Kulissen**
- Wir haben gemessen, wie schnell Randogeddon ist und wie viel Speicher es braucht. So wissen wir, wo sich das Verbessern lohnt. Für euch ändert sich noch nichts.

## 0.17.2
**Hinter den Kulissen**
- Der Quellcode ist jetzt so weit, dass wir ihn zeigen können. Für euch ändert sich nichts.

## 0.17.1
**Hinter den Kulissen**
- Wir räumen den Quellcode auf, damit wir ihn später zeigen können. Für euch ändert sich nichts.

## 0.16.15
**Hinter den Kulissen**
- Dieser Abschnitt ist abgeschlossen, als Nächstes nehmen wir uns den Quellcode vor. Für euch ändert sich nichts.

## 0.16.14
**Neu**
- Gibt es ein Item mehrfach, könnt ihr euch aussuchen, welche Kopie ein Hinweis nennt: eine zufällige oder die, die im Lösungsweg als Nächstes kommt.

**Behoben**
- Zoomen klappt wieder mit Strg und Mausrad oder mit zwei Fingern auf dem Touchpad.

## 0.16.13
**Behoben**
- Beim Zoomen lädt der Browser die Seite nicht mehr neu. Ausgefüllte Formulare, Uploads und der Fortschritt beim Generieren bleiben also erhalten.

## 0.16.12
**Behoben**
- Während eine neue Session generiert wird, steht dort jetzt die richtige ID.

**Verbessert**
- Beim Hochladen von APWorlds ist eine überflüssige Textzeile verschwunden.

## 0.16.11
**Verbessert**
- Wurde eine APWorld abgelehnt, seht ihr den Grund, wenn ihr mit der Maus darauf zeigt. Auf dem Handy tippt ihr sie dafür lange an.

## 0.16.10
**Verbessert**
- Beim Hochladen zeigt jede APWorld ihren eigenen Fortschritt, und an der Farbe erkennt ihr, ob es geklappt hat. Die Meldungen könnt ihr danach wegklicken. Ging alles glatt, verschwinden sie von selbst.

## 0.16.9
**Verbessert**
- Der Filter für unerwünschte Wörter in Namen und Session-IDs kennt jetzt viel mehr Wörter und schlägt seltener bei harmlosen an.

## 0.16.8
**Verbessert**
- Ein Hinweis zu einem Item nennt nur noch eine Kopie davon, statt gleich alle zu verraten.
- Für einen Ort, zu dem es schon einen Hinweis gibt, könnt ihr keinen zweiten mehr anfordern.
- Was „offen“, „Priorität“ und die anderen Angaben in der Liste der Hinweise bedeuten, erklärt jetzt ein ⓘ.

## 0.16.7
**Verbessert**
- Beim Anlegen einer Session seht ihr jetzt vier Schritte: prüfen, generieren, einrichten, starten. Müsst ihr auf eine andere Session warten, steht das auch da.
- Die Dateien eines gesperrten Slots erscheinen erst, wenn er entsperrt ist, genau wie sein Passwort.

## 0.16.6
**Verbessert**
- Während eine neue Session generiert wird, seht ihr nur noch ihre ID und den Fortschritt. Geht etwas schief, ist euer ausgefülltes Formular wieder da, zusammen mit dem Grund.
- Die Session-ID wird schon beim Tippen geprüft. So wisst ihr sofort, ob sie noch frei ist.

## 0.16.5
**Neu**
- Für Benutzernamen gibt es jetzt Regeln: nur Buchstaben ohne Akzente und Umlaute, Ziffern und „_“. Namen, die nach dem Team klingen, sind reserviert, und unerwünschte Wörter werden abgelehnt. Eure bisherigen Namen behaltet ihr.
- Der Support kann jetzt Zuschauer hinzufügen und den Link zum Teilen erstellen.

**Verbessert**
- Das Panel heißt jetzt „Verwaltung“, und der Support hilft nur noch dort.

**Behoben**
- Der Bereich „Support“ flackert nicht mehr.

## 0.16.4
**Neu**
- Der Support findet seine Sessions jetzt in der Verwaltung, mit Cheats, Hinweisen und Spoiler-Log.

**Verbessert**
- Große Spoiler-Logs bringen euren Browser nicht mehr zum Einfrieren, denn ihr blättert jetzt seitenweise. Die Suche findet trotzdem alles und lässt sich mit einem Klick leeren.

**Behoben**
- In einer neuen Session zeigt das Spoiler-Log keine Schritte mehr als gecheckt an, die es gar nicht sind.

## 0.16.3
**Verbessert**
- Ohne Session ist die Startseite aufgeräumter und zeigt euch, wo ihr eine anlegen könnt, falls ihr das dürft. Ein Klick auf „RANDOGEDDON“ bringt euch immer dorthin zurück.
- Sprache, Modus und Schriftmodus stellt ihr in „Dein Konto“ jetzt direkt über Knöpfe um.
- Administratoren haben bei der Auszeit für ein Konto mehr Zeiträume zur Wahl.

**Behoben**
- Meldet ihr euch per Single Sign-on an, wird eure E-Mail-Adresse jetzt zuverlässig von dort übernommen.

## 0.16.2
**Hinter den Kulissen**
- Eine frische Installation von Randogeddon startet jetzt ohne Fehlermeldungen. Für euch ändert sich nichts.

## 0.16.1
**Verbessert**
- Wir haben alle Texte auf Deutsch und Englisch durchgelesen und rund 150 davon überarbeitet. Sie sind kürzer und klarer, und dieselbe Sache heißt überall gleich.
- Die Animation der Schrift seht ihr nur noch, wenn ihr Schrift oder Theme wechselt, und nicht mehr bei jedem Laden der Seite.

## 0.15.2
**Neu**
- Administratoren können für jedes Konto einzeln festlegen, wie viele Sessions gleichzeitig laufen dürfen.

**Verbessert**
- Für euer Limit zählen nur noch Sessions, die ihr selbst angelegt habt. Die, die ihr bloß mitverwaltet, zählen nicht.

## 0.15.1
**Neu**
- Administratoren können Konten eine Auszeit geben, sie sperren oder löschen. Wen es trifft, der erfährt es per Mail.
- Die Sessions laufen trotzdem weiter. Fällt dadurch der Session-Manager aus, sagt euch das Dashboard, dass ihr euch an einen Administrator wenden könnt.

## 0.14.6
**Neu**
- Bei jeder Schrift könnt ihr jetzt wählen, wo sie auftaucht: so, wie sie gedacht ist, im ganzen Text oder nur in den Überschriften. Die Randogeddon Bridge macht das mit.

## 0.14.5
**Neu**
- Wechselt ihr die Schrift, springen die Buchstaben jetzt kurz nacheinander in die neue um.

## 0.14.4
**Neu**
- Die Randogeddon Bridge übernimmt jetzt neben eurem Theme auch eure Schrift. Dafür braucht ihr die neue Version der Bridge.

## 0.14.3
**Neu**
- Fast jedes Theme bringt jetzt seine eigene Schrift mit, NES und SNES zum Beispiel eine Pixelschrift. Insgesamt sind es 25.
- Ihr könnt auch die Schrift eines anderen Themes nehmen oder beim Original von Randogeddon bleiben. Einstellen lässt sich das in „Dein Konto“.

## 0.14.2
**Neu**
- Vier neue Themes, jeweils in Hell und Dunkel: Mitternacht (Indigo mit Cyan und Violett), Sakura (zartes Rosa), Terminal (Grün auf fast Schwarz) und Sepia (wie altes Papier).

## 0.14.1
**Neu**
- Elf neue Themes, die an Konsolen angelehnt sind, jeweils in Hell und Dunkel: NES, SNES, PlayStation 1 bis 5, Xbox, Xbox 360, Xbox Series X|S und SteamOS.
- In „Dein Konto“ sind die Themes jetzt nach Gruppen sortiert.

**Verbessert**
- Das Theme Glut ist in Hell besser lesbar.

## 0.13.19
**Sicherheit**
- Auch die restlichen Funde unserer zweiten Sicherheitsprüfung sind behoben: Jetzt sind die Server selbst besser geschützt.

**Hinter den Kulissen**
- Damit ist Phase 13 geschafft, in der wir alles von Hand getestet und die Sicherheit geprüft haben.

## 0.13.18
**Sicherheit**
- Wir haben Randogeddon ein zweites Mal auf Sicherheitslücken geprüft und die wichtigsten Funde behoben.

**Verbessert**
- Wie viele Sessions ihr gleichzeitig laufen lassen dürft, wird jetzt auch geprüft, wenn ihr eine Session wieder öffnet oder Session-Manager einer laufenden werdet.
- Wird jemand aus einer Session entfernt oder ein Link zum Teilen abgeschaltet, endet auch die Live-Ansicht nach spätestens einer halben Minute.

## 0.13.17
**Sicherheit**
- Weitere Funde der Sicherheitsprüfung sind behoben: auf der Website, auf den Servern und in der Bridge.
- Ändert sich die E-Mail-Adresse eures Kontos, bekommt auch die alte Adresse eine Mail.
- Zu den Downloads der Bridge gibt es jetzt Prüfsummen und eine Signatur. Damit könnt ihr nachprüfen, ob eine Datei wirklich von uns stammt.

**Verbessert**
- Pro Konto sind jetzt bis zu 10 Bridge-Schlüssel und 20 Anmeldungen je Art möglich. Kommt eine weitere Anmeldung dazu, endet die älteste.

## 0.13.16
**Sicherheit**
- Die nächsten Funde der Sicherheitsprüfung sind behoben. Administratoren brauchen für die Anmeldung jetzt immer einen zweiten Faktor.
- Nach 10 falschen Passwörtern oder Codes innerhalb von 10 Minuten müsst ihr ein paar Minuten warten, bevor ihr euch wieder anmelden könnt.

**Verbessert**
- Für neue Sessions gibt es jetzt Obergrenzen: höchstens 100 YAML-Dateien und 250 Slots, und jeder kann immer nur eine Session auf einmal generieren.

## 0.13.15
**Sicherheit**
- Wir haben ganz Randogeddon auf Sicherheitslücken geprüft. Als Erstes sind jetzt die Verbindungen zu den Spielservern besser geschützt, der Rest folgt in den nächsten Versionen.

## 0.13.14
**Hinter den Kulissen**
- Wir haben alte offene Punkte abgearbeitet. Randogeddon bleibt vorerst bei Deutsch und Englisch, weitere Sprachen sind später möglich.

## 0.13.13
**Verbessert**
- Läuft eure Anmeldung ab, während die Seite offen ist, erscheint sofort das Anmeldeformular statt einer Fehlermeldung.
- Spoiler-Log: Beim Lösungsweg richten sich die Knöpfe zum Ein- und Ausklappen jetzt nach dem, was ihr gerade seht. Auch bei aktivem Filter könnt ihr einzelne Sphären einklappen.

## 0.13.12
**Neu**
- Spoiler-Log: Im Lösungsweg seht ihr, welche Schritte schon erledigt sind und wie viele Checks pro Sphäre geschafft sind. Die Suche zeigt nur noch passende Schritte.
- Seiten, Fenster und Listen haben jetzt Scrollbalken, die ihr mit der Maus ziehen könnt.
- Cheats: Mit „Ort checken“ könnt ihr einem Slot auch ein Item zukommen lassen, das in einer anderen Welt liegt. Gecheckt wird dann der Ort dort.

**Randogeddon Bridge**
- Session-Manager können die Bridge auch für gehostete Slots nutzen.
- Auf Rechnern ohne Browser läuft sie jetzt über die Kommandozeile.
- Schließt ihr ihre Seite, beendet sie sich von selbst.

**Verbessert**
- Wer sich bei Authentik abmeldet, ist damit auch hier abgemeldet.

## 0.13.11
**Verbessert**
- In der Verwaltung gibt es statt „Spieler“ und „Personen“ nur noch eine gemeinsame Liste. Klickt ihr jemanden an, seht ihr Slots, Fortschritt, Spielzeit und letzte Aktivität und könnt die Rolle in der Session ändern.
- Eine Session behält immer mindestens einen Session-Manager.

## 0.13.10
**Neu**
- Gesperrte Slots sind jetzt wirklich gesperrt: Solange der Schlüssel nicht gefunden ist, kann sich niemand mit ihnen verbinden. Unter „Deine Verbindung“ steht dann, dass der Slot noch zu ist.

**Verbessert**
- Der Fortschrittsbalken beim Generieren läuft gleichmäßiger.
- „Dein Konto“ zeigt oben die ausgewählte Session an.
- Wechselt ihr Theme oder Sprache, zieht die Randogeddon Bridge schneller nach.

## 0.13.9
**Neu**
- Beim Generieren einer Session zeigt ein Balken, was gerade passiert und wie weit es ungefähr ist.

**Verbessert**
- „Generieren und starten“ lässt sich erst anklicken, wenn jeder Slot einen Spieler hat oder gehostet wird. Das Formular sagt euch, wo noch jemand fehlt.

**Behoben**
- Auch Welten, die einen Teil ihrer Items selbst verteilen, können jetzt gesperrt starten, zum Beispiel A Link Between Worlds.
- Ein Rechtsklick öffnet kein überflüssiges Menü mehr.

## 0.13.8
**Verbessert**
- Neue Session: „Gehostet“ hakt ihr jetzt direkt beim Slot an, und die Spieler wählt ihr aus einer Liste mit Suche. Wer noch kein Konto hat, lässt sich dort gleich per E-Mail einladen.
- Fehlt für eine YAML die passende APWorld, sagt euch das Formular, um welches Spiel es geht. Sobald sie jemand hochlädt, taucht der Slot von allein auf.
- Endet eine Session, verfallen auch ihre offenen Einladungen.

## 0.13.7
**Verbessert**
- Meldet ihr euch ab, stellt der Browser Aussehen und Sprache auf den Standard zurück. Bei der nächsten Anmeldung sind eure Einstellungen wieder da.
- Administratoren sehen in der Verwaltung, welche Versionen von Randogeddon und Archipelago laufen.

## 0.13.6
**Neu**
- Gehostete Slots: Manche Spiele laufen als eigener Server, dem alle gemeinsam beitreten, statt sich einzeln mit Archipelago zu verbinden. Solche Slots könnt ihr jetzt als „Gehostet“ eintragen.
- Im Dashboard haben sie ihre eigene Karte. Die Patch-Dateien findet ihr unter „Deine Verbindung“. Session-Manager sehen dort auch die Zugangsdaten, um den Server einzurichten.

## 0.13.5
**Verbessert**
- „Deine Verbindung“ ist aufgeräumter: links der Slot mit Passwort und Patch-Dateien, rechts die Randogeddon Bridge. Braucht ihr die Bridge nicht, klappt ihr sie einfach ein.
- Session-Manager können sich nicht mehr aus Versehen selbst entfernen.
- Die Knöpfe für den Live-Feed erscheinen nur noch dort, wo sie auch etwas bewirken.

**Behoben**
- Einige APWorlds, die bisher nicht geladen haben, funktionieren jetzt, darunter Minecraft Dig.

## 0.13.4
**Behoben**
- Auf breiten Bildschirmen blieb das Dashboard unter der obersten Karte leer. Jetzt ist wieder alles zu sehen.
- Tippt ihr auf dem Handy in ein Feld der Anmeldung, zoomt die Seite nicht mehr ungefragt hinein.

**Verbessert**
- Administratoren sehen mit einem Klick auf einen Benutzer alles Wichtige zu seinem Konto.

## 0.13.3
**Verbessert**
- APWorlds lassen sich viel schneller hochladen und entfernen. Auch das Generieren und der Start der Spielserver gehen flotter.
- Mehrere APWorlds könnt ihr jetzt zusammen auswählen und auf einmal entfernen.

## 0.13.2
**Verbessert**
- Ein neues Theme wird sanft eingeblendet, ebenso der Wechsel zwischen Hell und Dunkel. Der Knopf dafür zeigt jetzt eine Sonne, einen Mond oder einen halb gefüllten Kreis.
- „Deine Verbindung“ nutzt auf breiten Bildschirmen zwei Spalten. Die Bridge gibt es dort für jedes System, neuerdings auch für Windows auf ARM.
- Bevor eine hochgeladene APWorld eine andere ersetzt, werdet ihr gefragt. Auch umbenannte Dateien wie „Spiel (1).apworld“ funktionieren jetzt.

## 0.13.1
**Verbessert**
- Zu jedem Theme gibt es eine kleine Vorschau, damit ihr die Farben schon vor dem Auswählen seht.
- Ladet ihr mehrere APWorlds auf einmal hoch, kommen jetzt auch alle an, und ihr seht bei jeder, ob es geklappt hat. Bisher wurde nur die erste übernommen.

## 0.12.3
**Hinter den Kulissen**
- Phase 12 mit der Randogeddon Bridge ist abgeschlossen. Geändert hat sich nur die Dokumentation.

## 0.12.2.1
**Behoben**
- Die Randogeddon Bridge zeigt Sessions jetzt mit ihrer ID an, damit ihr sie auseinanderhalten könnt.

## 0.12.2
**Neu: die Randogeddon Bridge**
- Manche Spiele beherrschen die sichere Verbindung nicht, die unsere Spielserver verlangen. Das übernimmt jetzt die Randogeddon Bridge, eine kleine App für euren PC. Es gibt sie für Windows, Linux und macOS.
- Ladet sie unter „Deine Verbindung“ herunter und meldet euch mit einem Schlüssel an. Dann wählt ihr Session und Slot, öffnet die Verbindung und tragt die angezeigte Adresse (localhost) im Spiel ein. Um Name und Passwort des Slots kümmert sich die Bridge.
- Mehrere Spiele gleichzeitig sind kein Problem, und bei einer neuen Version sagt sie euch Bescheid.

## 0.12.1
**Neu**
- Die Randogeddon Bridge ist unterwegs! Unter „Deine Verbindung“ könnt ihr schon einen Schlüssel für sie erstellen. In „Dein Konto“ seht ihr alle eure Schlüssel und könnt sie dort auch beenden. Die App selbst kommt mit der nächsten Version.

## 0.11.2
**Hinter den Kulissen**
- Phase 11 ist abgeschlossen. Geändert hat sich nur die Dokumentation.

## 0.11.1
**Verbessert**
- Administratoren ändern Name, Passwort und E-Mail-Adresse jetzt bei Authentik, „Dein Konto“ führt sie direkt dorthin. Für alle anderen bleibt es, wie es ist.

## 0.10.3
**Hinter den Kulissen**
- Phase 10 mit den Themes ist abgeschlossen. Geändert hat sich nur die Dokumentation.

## 0.10.2
**Neu**
- Zehn neue Themes, jedes in Hell und Dunkel: Ozean, Wald, Glut, Hoher Kontrast und sechs, die an Nintendos Konsolen angelehnt sind (N64, GameCube, Wii, Wii U, Switch und Switch 2). Euren Favoriten wählt ihr in „Dein Konto“ unter „Aussehen“.

## 0.10.1.1
**Hinter den Kulissen**
- Randogeddon hat jetzt eine Lizenz. Für euch ändert sich nichts.

## 0.10.1
**Neu**
- In „Dein Konto“ gibt es jetzt den Bereich „Aussehen“. Dort stellt ihr Hell, Dunkel oder Automatisch ein; Automatisch richtet sich nach eurem Gerät. Die Auswahl gehört zu eurem Konto und gilt überall, wo ihr euch anmeldet.
- Auch das Theme lässt sich dort auswählen. Die neuen Themes kommen mit der nächsten Version.

## 0.9.4
**Hinter den Kulissen**
- Phase 9 ist abgeschlossen: Randogeddon spricht Deutsch und Englisch.

## 0.9.3
**Neu**
- Jetzt sind auch Fehlermeldungen und Mails in eurer Sprache. Damit gibt es Randogeddon komplett auf Deutsch und Englisch.

## 0.9.2
**Neu**
- Fast alle Seiten gibt es jetzt auf Deutsch: das Dashboard, den Live-Feed, das Spoiler-Log und die ganze Verwaltung. Nur Fehlermeldungen und Mails sind noch auf Englisch.

## 0.9.1
**Neu**
- Randogeddon lernt Deutsch! Die Sprache stellt ihr in „Dein Konto“ ein, oder ihr überlasst die Wahl eurem Browser. Auch auf der Anmeldeseite könnt ihr umschalten.
- Den Anfang machen die Anmeldung, die Session-Liste und „Dein Konto“. Die übrigen Seiten folgen.
- Auch Datum und Zahlen erscheinen so, wie es in der jeweiligen Sprache üblich ist.

## 0.8.4
**Hinter den Kulissen**
- Wir haben die Backups ausgebaut und räumen bei Updates besser auf. Damit ist Phase 8 abgeschlossen.

## 0.8.3
**Verbessert**
- Administratoren brauchen hier keine eigene Zwei-Faktor-Anmeldung mehr, weil Authentik das schon prüft.

**Hinter den Kulissen**
- Jede Version bekommt ab jetzt ihre eigene Nummer und eigene Versionshinweise.

## 0.8.2.1
**Hinter den Kulissen**
- Die fertigen Builds von Randogeddon liegen jetzt an einem neuen Ort. Für euch ändert sich nichts.

## 0.8.2
**Neu**
- Administratoren melden sich jetzt über Authentik an. Ihr nutzt weiter euren Namen und euer Passwort.

## 0.8.1
**Hinter den Kulissen**
- Den Server können wir jetzt mit einem einzigen Befehl aktualisieren, und die Datenbank wird jeden Tag gesichert.

## 0.7.3
**Hinter den Kulissen**
- Phase 7 mit den Patch-Dateien ist abgeschlossen. Geändert hat sich nur die Dokumentation.

## 0.7.2
**Neu**
- Die Dateien eurer Slots, zum Beispiel ROM-Patches und Mods, könnt ihr jetzt direkt unter „Deine Verbindung“ herunterladen. Wie das Patchen mit dem Archipelago Launcher geht, steht beim ⓘ.
- Session-Manager finden in der Verwaltung die Dateien aller Slots.

## 0.7.1
**Hinter den Kulissen**
- Der Server kann euch jetzt die Dateien eurer Slots bereitstellen. Die Knöpfe zum Herunterladen kommen mit der nächsten Version.

## 0.6.4
**Hinter den Kulissen**
- Phase 6 mit den Rollen ist abgeschlossen. Geändert hat sich nur die Dokumentation.

## 0.6.3
**Neu**
- Die Verwaltung ist jetzt für alle da: Legt eure eigene Session an und bestimmt, wer mithilft und wer zuschaut.
- Zuschauer hinzufügen oder einen Link zum Teilen erstellen könnt ihr direkt im Dashboard. Mit dem Link kann jeder zuschauen, auch ohne Konto.
- Der Support hat einen eigenen Bereich mit Items, Checks, kostenlosen Hinweisen und dem Spoiler-Log.

## 0.6.2
**Neu**
- Der Support kann mit Items, Checks und kostenlosen Hinweisen aushelfen. Im Live-Feed ist zu sehen, wer wem geholfen hat.
- Auch Spieler dürfen Zuschauer zu ihrer Session einladen.
- Mit einem Link zum Teilen kann man eine Session ohne Anmeldung verfolgen. Passwörter und Spoiler bleiben dabei verborgen. Erstellt ihr einen neuen Link, gilt der alte nicht mehr.

**Hinter den Kulissen**
- Die passenden Knöpfe dazu kommen mit der nächsten Version.

## 0.6.1
**Neu**
- Ab jetzt kann jeder Sessions anlegen und ist dann ihr Session-Manager.
- Als Session-Manager könnt ihr weitere Session-Manager ernennen und Support oder Zuschauer dazuholen.
- Wie viele Sessions jeder gleichzeitig laufen lassen darf, legen die Administratoren fest. Anfangs ist es eine.

## 0.5.4
**Hinter den Kulissen**
- Phase 5 mit den Konten ist abgeschlossen. Geändert hat sich nur die Dokumentation.

## 0.5.3
**Neu**
- Zwei-Faktor-Anmeldung: Ihr könnt sie in „Dein Konto“ einschalten und dafür jede Authenticator-App nehmen. Falls ihr euer Gerät verliert, helfen euch 10 Wiederherstellungscodes. Für Admins ist sie Pflicht.

## 0.5.2
**Neu**
- Über den Link in eurer Einladung legt ihr Namen und Passwort jetzt selbst fest.
- Neu ist auch die Seite „Dein Konto“: Dort ändert ihr Namen, Passwort und E-Mail-Adresse und bestimmt, wann sich euer Konto von selbst löscht.
- Anmelden könnt ihr euch mit eurem Namen oder eurer E-Mail-Adresse.
- Admins verwalten alle Konten auf der Website und können neue Leute gleich beim Anlegen einer Session einladen.

## 0.5.1
**Neu**
- Euer Konto gehört jetzt euch und hängt nicht mehr an einer einzelnen Session. Wer neu dazukommt, wird per E-Mail eingeladen.
- Auf Wunsch löscht sich euer Konto einige Zeit nach eurer letzten Session von selbst. 14 Tage vorher bekommt ihr eine Mail.

## 0.4.4
**Hinter den Kulissen**
- Phase 4 mit mehreren Sessions gleichzeitig ist abgeschlossen. Für euch ändert sich nichts.

## 0.4.3
**Neu**
- Jede Session hat jetzt ihre eigene Adresse, unter der sich euer Spiel verbindet.

**Behoben**
- Nach einem Server-Update laufen die Sessions zuverlässig weiter. Und wird ein Spielserver gleich nach dem Start wieder gestoppt, bleibt nichts mehr hängen.

## 0.4.2
**Neu**
- Jede Seite hat jetzt einen eigenen Link. Ihr könnt sie also neu laden, ohne woanders zu landen, und im Browser vor- und zurückgehen.
- Nach der Anmeldung öffnet sich direkt eure laufende Session. Habt ihr mehrere, wählt ihr aus einer Liste und seht dort gleich, wie weit sie sind und wer online ist.
- Im Dashboard wechselt ihr mit einem Klick auf die ID zu einer anderen Session.

## 0.4.1
**Neu**
- Es können jetzt mehrere Sessions gleichzeitig laufen. Jede hat eine eigene ID wie „brave-otter“, die auch in ihrer Adresse steckt.
- Ihr seht alle Sessions, in denen ihr mitspielt. Admins sehen sämtliche.

## 0.3.5
**Neu**
- Gemischte Sperren: Für jeden Slot könnt ihr festlegen, ob er offen oder gesperrt startet oder ob der Zufall entscheidet.
- Lange Listen haben ein Suchfeld, und im Spoiler-Log springt die Suche von Treffer zu Treffer.

**Verbessert**
- YAMLs und APWorlds werden gleich beim Hochladen geprüft. Stimmt etwas nicht, erfahrt ihr den Grund.
- Mindestens ein Slot startet immer offen.
- Auf dem Handy lässt sich Randogeddon besser bedienen.

## 0.3.4
**Neu**
- Haben alle Slots ihr Ziel erreicht oder wurden freigegeben, endet die Session 2 Minuten später von selbst. Im Dashboard läuft dazu ein Countdown. Admins können ihn anhalten und eine Session auch pausieren oder vorzeitig beenden.
- Endet eine Session, bevor alle Checks geschafft sind, lässt sie sich 14 Tage lang wieder öffnen.
- Vergangene Sessions könnt ihr euch weiter ansehen, normalerweise 90 Tage lang.
- Das Spoiler-Log samt Lösungsweg und Suche: Spieler dürfen hineinschauen, sobald die Session vorbei ist.
- Cheats für Admins: Items geben, Orte checken, Slots freigeben, Items einsammeln und, falls erlaubt, kostenlose Hinweise geben. Jeder Cheat erscheint im Live-Feed.

## 0.3.3
**Neu**
- Zufällige Sperren: Ihr legt fest, wie viele Slots offen starten, und der Zufall sucht sie aus.
- Admins können APWorlds jetzt auf der Website hochladen und entfernen. Fehlt das Spiel zu einer YAML, erfahrt ihr das schon vor dem Generieren.
- Jede Option einer neuen Session hat ein ⓘ, das sie erklärt.

**Verbessert**
- Überall gelten jetzt dieselben Begriffe: Ein Spieler ist ein Mensch, ein Slot eines der Spiele in der Multiworld.

## 0.3.2
**Neu**
- Admins können Sessions jetzt auf der Website anlegen: YAMLs hochladen, festlegen, wer was spielt und welche Welten gesperrt starten, den Rest erledigt der Server.
- Eine Welt kann man auch zu mehreren spielen.
- Löschen lassen sich Sessions dort ebenfalls.

## 0.3.1
**Neu**
- Admins haben jetzt einen eigenen Bereich. Dort sehen sie, wie es dem Spielserver geht, können ihn starten, stoppen und neu starten, sein Log lesen und seine Konsole benutzen.

**Verbessert**
- Wird das Dashboard aktualisiert, bleibt euer Spiel verbunden. Stürzt der Spielserver ab, startet er von selbst neu.

## 0.2.1
**Neu**
- Für das Dashboard braucht ihr jetzt eine Anmeldung. Euer Passwortmanager kann sie speichern.
- Statt eines gemeinsamen Passworts hat jeder Slot sein eigenes. Ihr findet es zusammen mit der Serveradresse unter „Deine Verbindung“.

**Hinter den Kulissen**
- Der Server startet jetzt in Millisekunden statt in Sekunden.

## 0.1.2
**Neu**
- Das Projekt hat einen Namen: Randogeddon! Passend dazu haben Dashboard und Spielserver neue Adressen.

## 0.1.1
**Neu**
- Die erste Version ist da! Im Dashboard verfolgt ihr eure Archipelago-Session live: Fortschritt, Spieler, Hinweise, Spielzeit, wer gerade online ist und was im Live-Feed passiert. Hell und Dunkel gibt es auch schon.
- Auf Android und iOS könnt ihr es als App installieren.
- Zu jeder Person gibt es eine eigene Ansicht mit ihren Welten, offenen Hinweisen und letzten Aktivitäten.
- Hinweise lassen sich filtern, und den Live-Feed könnt ihr verschieben oder ausblenden.
- World Locks: Welten können gesperrt starten, bis jemand ihren Schlüssel in einer anderen Welt findet. Durchspielbar bleibt der Seed trotzdem immer.
