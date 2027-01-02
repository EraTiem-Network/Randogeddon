// The tips of the panel and of a new session
import type { HintMode } from '../manage/new-session.ts';

/** What each option of a new session and each action does, for their ⓘ. */
export const englishSessionTips = {
  players:
    'Who plays this slot. A slot with several players is played together: they share it and its slot password. ' +
    'Someone without an account: type their e-mail address to invite them.',
  invite:
    'An invitation mail with a link, valid for 7 days: they choose their name and password themselves. The name ' +
    'you give is only a suggestion; until they sign up, sessions show them by it.',
  locks:
    "A locked slot can't be played until one of its keys is found, somewhere in another slot (Lockageddon). At " +
    "least one slot starts open. Each slot's switch: open, left to chance, or locked.",
  openSlots:
    'At least this many slots start open in all: from 1, or from the slots you set open, up to all but the ones ' +
    'set locked. The session picks a number from here up to the right end, and which of the slots left to ' +
    'chance are open, when it is generated; the right end makes it exact.',
  openByChance:
    "The number is picked by chance anywhere in the bar's range, from its left end, whatever the slider says.",
  locksBalancing:
    "Archipelago's progression balancing for the locks' slot (0 to 99, 50 is its default): how much it moves " +
    'progression items to earlier spheres.',
  locksAccessibility:
    "Archipelago's accessibility for the locks' slot: full needs every location reachable, minimal only what " +
    'the goal needs.',
  syncLock:
    'Slots with the same SyncLock open together: one key opens all of them. A SyncLock needs at least two ' +
    'slots. A SyncLock slot is locked.',
  keys:
    'Several keys a locked slot: any one of them opens it. The number is picked by chance for each slot between ' +
    "the least and the most; a slot's own entry replaces it for that slot (for a SyncLock, name one of its " +
    'slots).',
  lockSwitch:
    'Left: starts open. Middle: left to chance. Right: starts locked, as long as another slot can still start ' +
    'open.',
  hintMode: 'How players get hints. The server console can always give some.',
  hintModeChoices: {
    points: 'Players buy them with !hint in their client, for points they earn by checking locations.',
    picks: 'On the dashboard each player picks an item of theirs; everyone learns which slot holds it, but not where.',
    none: 'Players get none themselves.',
  } as Record<HintMode, string>,
  hintPicks:
    "How many hints each player has open at a time, over all their slots. One is free again once its item is found.",
  autoHints:
    'Games may create hints by themselves, e.g. a shop that shows whose item it sells. Off: those only show the ' +
    'item to the game; no hint is created.',
  earlyKeys:
    'The keys of the locked slots are placed early: somewhere reachable from the start, so the locked slots ' +
    'open soon instead of whenever the logic needs them.',
  hintCost:
    "What one hint costs, in % of the slot's locations. With 10 % and 200 locations a hint costs 20 points. 0: " +
    'hints are free.',
  checkPoints: 'Points a slot earns for each location it checks; hints are paid with them.',
  release: "When a slot's remaining items are sent to their owners.",
  /** Archipelago's values (as they are in the dropdown) with what they mean. */
  releaseChoices: [
    ['auto', 'By itself when the slot reaches its goal.'],
    ['enabled', 'Any time, with !release.'],
    ['disabled', 'Never; only its Session-Managers can, with a cheat.'],
    ['goal', 'With !release, once the slot has reached its goal.'],
    ['auto-enabled', 'By itself at the goal, and any time with !release.'],
  ] as [string, string][],
  collect: 'When a slot gets its own items that are still in other slots.',
  collectChoices: [
    ['auto', 'By itself when the slot reaches its goal.'],
    ['enabled', 'Any time, with !collect.'],
    ['disabled', 'Never; only its Session-Managers can, with a cheat.'],
    ['goal', 'With !collect, once the slot has reached its goal.'],
    ['auto-enabled', 'By itself at the goal, and any time with !collect.'],
  ] as [string, string][],
  remaining: 'Whether a player may ask which of their items are still out there.',
  remainingChoices: [
    ['enabled', 'Any time.'],
    ['disabled', 'Never.'],
    ['goal', 'Once the slot has reached its goal.'],
  ] as [string, string][],
  releaseVersion:
    'The Archipelago release that generates and serves this session; the session stays on it. Which games it ' +
    'has is listed under APWorlds.',
  gameVersions:
    "The version of a game's APWorld that generates this session; the session stays on it. Older ones are there " +
    'for players who still play with them.',
  cheatHints:
    'Session-Managers may give free hints with the cheats (support always may). Every one is logged and shown ' +
    'in the live feed. Giving items and checks works without this.',
  plando:
    "Archipelago's plando: a YAML can fix parts of its game by hand instead of leaving them to chance. A ticked " +
    'kind is used when a YAML sets it; an unticked one is ignored (a game that insists on it refuses the YAML). ' +
    'All are on at first.',
  skipBalancing:
    'Archipelago leaves out its progression balancing: the step that moves progression items to earlier spheres ' +
    'for players who would wait long. Generating a big multiworld gets faster; some may wait longer for their ' +
    "items. The YAMLs' own progression_balancing doesn't count then.",
  raceMode:
    "Archipelago's race mode: the seed can't be reproduced, games that can do it protect their patch, and there " +
    'is no spoiler log (none in the panel either; hints and cheats work without it).',
  sessionId:
    "The session's name in the links, and its address for game clients (<ID>.<domain>). Lowercase letters, " +
    "digits and -, starting with a letter; it can't be changed later.",
  dashboard: "The session's dashboard as its players see it (slot passwords only for your own slots).",
  pause:
    'Pausing stops the game server: the session is read-only, the dashboard shows how far it got, and its ' +
    'players see the spoiler log. It can be reopened within 14 days.',
  end:
    'Every check is done. Ending stops the game server for good: the dashboard keeps showing how it ended, and ' +
    "its players see the spoiler log. A completed session can't be reopened. It also ends by itself 2 minutes " +
    'after every slot is done.',
  reopen:
    'A finished session can be reopened within 14 days, unless it was completed (100 %): the game server serves ' +
    'it again, if one is free.',
  keep:
    'A finished session is deleted by itself some time after it finished (SESSION_RETENTION_DAYS, 90 by ' +
    'default). With its auto-deletion disabled it stays until it is deleted by hand; enabled again, the time ' +
    'counts from then.',
  spoiler:
    'The spoiler log shows where every item of the seed is, and the playthrough sphere by sphere. Players see ' +
    'it once the session is finished.',
};

export type SessionTips = typeof englishSessionTips;

export const germanSessionTips: SessionTips = {
  players:
    'Wer diesen Slot spielt. Ein Slot mit mehreren Spielern wird zusammen gespielt: Sie teilen ihn und sein ' +
    'Slot-Passwort. Jemand ohne Konto: Gib die E-Mail-Adresse ein, um die Person einzuladen.',
  invite:
    'Eine Einladungsmail mit einem Link, 7 Tage gültig: Namen und Passwort wählt die Person selbst. Der Name, ' +
    'den du angibst, ist nur ein Vorschlag; bis zur Registrierung zeigen Sessions sie damit.',
  locks:
    'Ein gesperrter Slot kann erst gespielt werden, wenn einer seiner Schlüssel gefunden ist, irgendwo in einem ' +
    'anderen Slot (Lockageddon). Mindestens ein Slot startet offen. Der Schalter jedes Slots: offen, dem Zufall ' +
    'überlassen oder gesperrt.',
  openSlots:
    'Mindestens so viele Slots starten insgesamt offen: ab 1 oder ab den Slots, die du auf offen gestellt hast, ' +
    'bis alle außer den gesperrten. Beim Generieren wird eine Zahl von hier bis zum rechten Ende gewählt, ' +
    'ebenso welche der dem Zufall überlassenen Slots offen sind; das rechte Ende macht es genau.',
  openByChance:
    'Die Zahl wird zufällig irgendwo im Bereich des Reglers gewählt, ab seinem linken Ende, egal wo der Regler ' +
    'steht.',
  locksBalancing:
    'Archipelagos Progression Balancing für den Slot der Sperren (0 bis 99, 50 ist der Standard): wie stark er ' +
    'Progression-Items in frühere Sphären verschiebt.',
  locksAccessibility:
    'Archipelagos Erreichbarkeit für den Slot der Sperren: full verlangt, dass jeder Ort erreichbar ist, ' +
    'minimal nur, was das Ziel braucht.',
  syncLock:
    'Slots mit derselben SyncLock öffnen sich zusammen: Ein Schlüssel öffnet alle. Eine SyncLock braucht ' +
    'mindestens zwei Slots. Ein SyncLock-Slot ist gesperrt.',
  keys:
    'Mehrere Schlüssel je gesperrtem Slot: Jeder einzelne öffnet ihn. Die Zahl wird für jeden Slot zufällig ' +
    'zwischen dem Kleinsten und dem Größten gewählt; der eigene Eintrag eines Slots ersetzt sie für ihn (bei ' +
    'einer SyncLock nenne einen ihrer Slots).',
  lockSwitch:
    'Links: startet offen. Mitte: dem Zufall überlassen. Rechts: startet gesperrt, solange noch ein anderer ' +
    'Slot offen starten kann.',
  hintMode: 'Wie Spieler an Hinweise kommen. Die Server-Konsole kann immer welche geben.',
  hintModeChoices: {
    points: 'Sie kaufen sie mit !hint in ihrem Client, für Punkte, die sie fürs Checken von Orten bekommen.',
    picks: 'Jeder wählt auf dem Dashboard ein eigenes Item; alle erfahren, in welchem Slot es liegt, aber nicht, wo.',
    none: 'Die Spieler bekommen selbst keine.',
  },
  hintPicks:
    'So viele Hinweise hat jeder Spieler gleichzeitig offen, über alle seine Slots. Sobald ein Item gefunden ist, ' +
    'wird wieder einer frei.',
  autoHints:
    'Spiele können selbst Hinweise erzeugen, z. B. ein Laden, der zeigt, wessen Item er verkauft. Aus: Diese ' +
    'zeigen das Item nur dem Spiel, ein Hinweis entsteht nicht.',
  earlyKeys:
    'Die Schlüssel der gesperrten Slots werden früh platziert: irgendwo, das vom Start aus erreichbar ist, ' +
    'damit die gesperrten Slots bald aufgehen statt erst, wenn die Logik sie braucht.',
  hintCost:
    'Was ein Hinweis kostet, in % der Orte des Slots. Mit 10 % und 200 Orten kostet ein Hinweis 20 Punkte. 0: ' +
    'Hinweise sind gratis.',
  checkPoints: 'Punkte, die ein Slot für jeden gecheckten Ort bekommt; mit ihnen werden Hinweise bezahlt.',
  release: 'Wann die restlichen Items eines Slots an ihre Besitzer gehen.',
  releaseChoices: [
    ['auto', 'Von selbst, wenn der Slot sein Ziel erreicht.'],
    ['enabled', 'Jederzeit, mit !release.'],
    ['disabled', 'Nie; nur seine Session-Manager können es, mit einem Cheat.'],
    ['goal', 'Mit !release, sobald der Slot sein Ziel erreicht hat.'],
    ['auto-enabled', 'Von selbst beim Ziel, und jederzeit mit !release.'],
  ] as [string, string][],
  collect: 'Wann ein Slot seine eigenen Items bekommt, die noch in anderen Slots liegen.',
  collectChoices: [
    ['auto', 'Von selbst, wenn der Slot sein Ziel erreicht.'],
    ['enabled', 'Jederzeit, mit !collect.'],
    ['disabled', 'Nie; nur seine Session-Manager können es, mit einem Cheat.'],
    ['goal', 'Mit !collect, sobald der Slot sein Ziel erreicht hat.'],
    ['auto-enabled', 'Von selbst beim Ziel, und jederzeit mit !collect.'],
  ] as [string, string][],
  remaining: 'Ob ein Spieler fragen darf, welche seiner Items noch irgendwo liegen.',
  remainingChoices: [
    ['enabled', 'Jederzeit.'],
    ['disabled', 'Nie.'],
    ['goal', 'Sobald der Slot sein Ziel erreicht hat.'],
  ] as [string, string][],
  releaseVersion:
    'Das Archipelago-Release, das diese Session generiert und bereitstellt; die Session bleibt dabei. Welche ' +
    'Spiele es hat, steht unter APWorlds.',
  gameVersions:
    'Die Version der APWorld eines Spiels, mit der diese Session generiert wird; die Session bleibt dabei. ' +
    'Ältere stehen für alle bereit, die noch damit spielen.',
  cheatHints:
    'Session-Manager dürfen mit den Cheats Gratis-Hinweise geben (Support darf das immer). Jeder wird ' +
    'protokolliert und im Live-Feed gezeigt. Items und Checks geben geht auch ohne das.',
  plando:
    'Archipelagos Plando: Eine YAML kann Teile ihres Spiels von Hand festlegen, statt sie dem Zufall zu ' +
    'überlassen. Eine angehakte Art wird verwendet, wenn eine YAML sie setzt; eine nicht angehakte wird ' +
    'ignoriert (ein Spiel, das darauf besteht, lehnt die YAML ab). Am Anfang sind alle an.',
  skipBalancing:
    'Archipelago lässt sein Progression-Balancing weg: den Schritt, der Progression-Items für Spieler, die ' +
    'lange warten würden, in frühere Sphären schiebt. Eine große Multiworld generiert schneller; manche warten ' +
    'länger auf ihre Items. Das progression_balancing der YAMLs zählt dann nicht.',
  raceMode:
    'Archipelagos Race-Modus: Der Seed lässt sich nicht nachstellen, Spiele, die es können, schützen ihren ' +
    'Patch, und es gibt kein Spoiler-Log (auch nicht im Panel; Hinweise und Cheats funktionieren ohne).',
  sessionId:
    'Der Name der Session in den Links und ihre Adresse für Spiel-Clients (<ID>.<Domain>). Kleinbuchstaben, ' +
    'Ziffern und -, mit einem Buchstaben am Anfang; später nicht mehr änderbar.',
  dashboard: 'Das Dashboard der Session, wie ihre Spieler es sehen (Slot-Passwörter nur für deine eigenen Slots).',
  pause:
    'Pausieren stoppt den Spielserver: Die Session ist nur noch lesbar, das Dashboard zeigt, wie weit sie kam, ' +
    'und ihre Spieler sehen das Spoiler-Log. Sie kann innerhalb von 14 Tagen wieder geöffnet werden.',
  end:
    'Alle Checks sind erledigt. Beenden stoppt den Spielserver endgültig: Das Dashboard zeigt weiter, wie sie ' +
    'ausging, und ihre Spieler sehen das Spoiler-Log. Eine komplette Session kann nicht wieder geöffnet werden. ' +
    'Sie endet auch von selbst 2 Minuten, nachdem jeder Slot fertig ist.',
  reopen:
    'Eine beendete Session kann innerhalb von 14 Tagen wieder geöffnet werden, wenn sie nicht komplett war (100 ' +
    '%): Der Spielserver stellt sie wieder bereit, wenn einer frei ist.',
  keep:
    'Eine beendete Session wird einige Zeit nach ihrem Ende von selbst gelöscht (SESSION_RETENTION_DAYS, ' +
    'standardmäßig 90). Ist ihr automatisches Löschen aus, bleibt sie, bis sie von Hand gelöscht wird; wieder ' +
    'eingeschaltet, zählt die Zeit ab dann.',
  spoiler:
    'Das Spoiler-Log zeigt, wo jedes Item des Seeds liegt, und den Lösungsweg Sphäre für Sphäre. Spieler sehen ' +
    'es, sobald die Session beendet ist.',
};
