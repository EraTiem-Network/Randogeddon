// The cheats and the support's help
import type { AvailableUnknown, CheatAction } from '../codes.ts';

function whatEn(action: CheatAction, slot: string, value: string | null): string {
  switch (action) {
    case 'item':
      return `gave ${value} to ${slot}`;
    case 'location':
      return `checked ${value} in ${slot}`;
    case 'release':
      return `released ${slot}`;
    case 'collect':
      return `collected for ${slot}`;
    case 'hint':
      return `hinted ${value} for ${slot}`;
    case 'hint_location':
      return `hinted what is at ${value} in ${slot}`;
    case 'key_location':
      return `checked the key to ${slot} at ${value}`;
    case 'key_hint':
      return `hinted where the key to ${slot} is: ${value}`;
    case 'unlock':
      return value !== null ? `unlocked ${slot} (its key at ${value})` : `unlocked ${slot}`;
  }
}

function whoEn(by: string, role: string | null): string {
  switch (role) {
    case 'manager':
      return `${by} (Session-Manager)`;
    case 'support':
      return `${by} (support)`;
    default:
      return by;
  }
}

// The first few named, how many in all: the names can't be counted reliably (one may hold a comma)
function severalEn(action: CheatAction, slot: string, value: string | null, n: number): string {
  return (
      action === 'item'
        ? `gave items to ${slot}`
        : action === 'location'
        ? `checked locations in ${slot}`
        : whatEn(action, slot, null)
    ) +
    (value !== null ? `: ${value}` : '') +
    ` (${n} in all)`;
}

/** Cheats and help (support's section), both in the panel. */
export const englishCheats = {
  action(action: CheatAction): string {
    switch (action) {
      case 'item':
        return 'Give an item';
      case 'location':
        return 'Check a location';
      case 'release':
        return 'Release';
      case 'collect':
        return 'Collect';
      case 'hint':
        return 'Hint an item';
      case 'hint_location':
        return 'Hint a location';
      case 'key_location':
        return "Check its key's location";
      case 'key_hint':
        return 'Hint its key';
      case 'unlock':
        return 'Unlock';
    }
  },
  tip(action: CheatAction): string {
    switch (action) {
      case 'item':
        return 'The slot gets the item from the server, as if it was found.';
      case 'location':
        return 'From the slot: its location counts as checked; its item goes to whoever it belongs to. To the ' +
          "slot: a location of another world that holds the slot's item counts as checked; the slot gets " +
          'it.';
      case 'release':
        return "The slot's remaining items are sent to their owners, as if it had released them.";
      case 'collect':
        return 'The slot gets its items that are still in other slots.';
      case 'hint':
        return "A free hint: where the slot's item is.";
      case 'hint_location':
        return "A free hint: what is at the slot's location.";
      case 'key_location':
        return 'A locked slot: the location that holds its key is checked, as if its player found it. The key ' +
          'opens the slot; the check counts for the world it is in.';
      case 'key_hint':
        return 'A locked slot: a free hint for its key: the world that holds it, or the location there too. ' +
          'Nothing is checked.';
      case 'unlock':
        return 'A locked slot: the location that holds its key is checked, so the key comes from that world and ' +
          'the slot opens; its lock says the server unlocked it. The check counts for the world it is in.';
    }
  },
  support: 'Support',
  cheats: 'Cheats',
  subtitle(support: boolean): string {
    return `${support ? 'you help as support: ' : ''}logged with your name and shown in the live feed`;
  },
  supportTip:
    'When a player is stuck: give an item, check a location or give a free hint. Everyone sees in the live feed ' +
    'who helped and how.',
  cheatsTip:
    'For when something went wrong: a game bug, a missed item, someone having to drop out. Everyone sees in the ' +
    'live feed who cheated what. Hints are only possible if the session was created with cheat hints.',
  everyCheckDone: 'Every check is done: nothing is left to cheat.',
  noSlots: 'No session with slots yet.',
  onlyWhileRunning: "Only while the game server runs a session that isn't finished.",
  slot: 'Slot…',
  pickSlotFirst: 'Pick a slot first',
  noItems: 'No items',
  noLocations: 'No open locations',
  item: 'Item…',
  location: 'Location…',
  sending: 'Sending…',
  send: 'Send',
  cheat: 'Cheat',
  /** Check a location: one of the slot's own (its item goes out), or one of another world holding the slot's item. */
  fromSlot: 'From the slot',
  toSlot: 'To the slot',
  /** An item hint's copy: by chance, or the next one the playthrough needs. */
  randomCopy: 'Random',
  nextCopy: 'Next in playthrough',
  copyTip:
    'Which copy of the item the hint names (of those neither checked nor hinted): one by chance, or the one the ' +
    'playthrough names first.',
  /**
   * What an item or key hint names: only the slot whose world holds it, or its location there too; with what each
   * means.
   */
  onlySlot: 'Only the slot',
  slotAndLocation: 'Slot and location',
  detailTip: 'What the hint tells: in whose world the item or key is, or its location there too.',
  onlySlotMeaning:
    "Every connected client's chat gets: the item or key is somewhere in that slot's world. The dashboard shows " +
    'it without a location. A later hint with the location turns it into a full hint.',
  slotAndLocationMeaning: "Archipelago's hint: the slot and the location there, for the two players.",
  /** A location of another world for the picker: `Mantis Claw · Crossroads (in Bob-SM64)`. */
  incoming(item: string, location: string, world: string): string {
    return `${item} · ${location} (in ${world})`;
  },
  noIncoming: 'None of its items is left in other worlds',
  noPlacements: "The spoiler log doesn't say where items are",
  /** The lock cheats: no locked slot; where its key lies (or that the spoiler log doesn't say). */
  noLocked: 'No slot is locked',
  keyAt(location: string, world: string): string {
    return `Its key is at ${location} (in ${world})`;
  },
  /** A key's location as the cheat's line names it: `Location (in World)`. */
  locationIn(location: string, world: string): string {
    return `${location} (in ${world})`;
  },
  keyUnknown: "The spoiler log doesn't say where its key is (or it was checked)",
  /** After it was sent: `Done: gave Mantis Claw to Alice-HK`. */
  done(action: CheatAction, slot: string, value: string | null): string {
    return `Done: ${whatEn(action, slot, value)}`;
  },
  /**
   * After an item hint that names only the slot was sent: `Done: hinted Mantis Claw for Alice-HK, without its
   * location`.
   */
  doneSlotOnly(slot: string, item: string): string {
    return `Done: hinted ${item} for ${slot}, without its location`;
  },
  /**
   * After a key hint that names only the slot: `Done: hinted which world holds the key to Alice-HK, without its
   * location`.
   */
  doneKeySlotOnly(slot: string): string {
    return `Done: hinted which world holds the key to ${slot}, without its location`;
  },
  logTitle(support: boolean): string {
    return support ? 'Help and cheats of this session' : 'Cheats of this session';
  },
  /** A cheat in the session's list: `18:21 · Bob: gave Mantis Claw to Alice-HK`. */
  logLine(time: string, by: string, action: CheatAction, slot: string, value: string | null): string {
    return `${time} · ${by}: ${whatEn(action, slot, value)}`;
  },
  /** In the live feed: `Bob (support) gave Mantis Claw to Alice-HK`; `role` `manager`, `support` or none. */
  feedLine(by: string, role: string | null, action: CheatAction, slot: string, value: string | null): string {
    return `${whoEn(by, role)} ${whatEn(action, slot, value)}`;
  },
  /**
   * A cheat for several items or locations (since 0.24.18): the list's line over its ticks (how many rows are `picked`,
   * tick every one the search shows, untick all), the button for `n` in all (copies counted), the question before it
   * (`named`: the first ones as they are logged, `more` after them; `support`: the session's support asks), and how it
   * went (`toSlot`: locations of other worlds checked for the slot).
   */
  picked(n: number): string {
    return `${n} picked`;
  },
  allShown: 'all shown',
  none: 'none',
  sendSeveral(action: CheatAction, n: number): string {
    switch (action) {
      case 'item':
        return `Give ${n} items`;
      case 'location':
        return `Check ${n} locations`;
      default:
        return `Cheat ${n}`;
    }
  },
  more(n: number): string {
    return `and ${n} more`;
  },
  confirmSeveral(action: CheatAction, slot: string, n: number, named: string, support: boolean): string {
    return (
        action === 'item'
          ? `Give ${n} items to ${slot}: ${named}?`
          : action === 'location'
          ? `Check ${n} locations for ${slot}: ${named}?`
          : `Cheat ${n} for ${slot}: ${named}?`
      ) +
      ' One ' +
      (support ? 'help as support' : 'cheat') +
      ', logged with your name and shown in the live feed.';
  },
  doneSeveral(action: CheatAction, slot: string, n: number, toSlot: boolean): string {
    return 'Done: ' +
      (
        action === 'item'
          ? `gave ${n} items to ${slot}`
          : action === 'location'
          ? toSlot ? `checked ${n} locations of other worlds for ${slot}` : `checked ${n} locations in ${slot}`
          : `${whatEn(action, slot, null)} (${n})`
      );
  },
  /**
   * A cheat for several in the session's list and in the live feed: `value` names the first few, `n` how many in all:
   * `18:21 · Bob: checked locations in Alice-HK: A, B, C (12 in all)`; a click on it shows all of them or hides them.
   */
  logLineSeveral(time: string, by: string, action: CheatAction, slot: string, value: string | null, n: number): string {
    return `${time} · ${by}: ${severalEn(action, slot, value, n)}`;
  },
  feedLineSeveral(
    by: string,
    role: string | null,
    action: CheatAction,
    slot: string,
    value: string | null,
    n: number,
  ): string {
    return `${whoEn(by, role)} ${severalEn(action, slot, value, n)}`;
  },
  showAll(n: number): string {
    return `show all ${n}`;
  },
  hideAll: 'hide',
  /**
   * Check a location (since 0.24.19): the list's switch to only the slot's locations reachable now (`availableTip` what
   * it does), why it can't be pressed (`availableUnknown`; `null`: a tracker of before says nothing), and the line of
   * a list with none reachable.
   */
  available: 'available',
  availableTip:
    "Only the locations the logic reaches now, as the slot's available checks on the dashboard count them. The " +
    'search and "all shown" work inside these; picks the list hides stay picked.',
  availableUnknown(why: AvailableUnknown | null): string {
    switch (why) {
      case 'not_running':
        return 'Only while the game server runs: the logic says what is reachable with what the slot has now.';
      case 'no_logic':
        return "No logic knows this slot's game (or this session has none): nothing says what is reachable.";
      case 'logic_starting':
        return 'The logic is being built: what is reachable comes once it runs completely.';
      case 'logic_stopped':
        return "The logic isn't running: it starts with the game server.";
      case 'logic_failed':
        return "The logic couldn't be built: nothing says what is reachable.";
      case 'not_yet':
        return "The logic hasn't counted this slot yet: try again in a moment.";
      default:
        return "The logic can't say what is reachable for this slot now.";
    }
  },
  noneAvailable: 'Nothing is reachable right now',
};

export type CheatTexts = typeof englishCheats;

function whatDe(action: CheatAction, slot: string, value: string | null): string {
  switch (action) {
    case 'item':
      return `${slot} hat ${value} bekommen`;
    case 'location':
      return `${value} in ${slot} gecheckt`;
    case 'release':
      return `${slot} freigegeben`;
    case 'collect':
      return `für ${slot} eingesammelt`;
    case 'hint':
      return `Hinweis auf ${value} für ${slot}`;
    case 'hint_location':
      return `Hinweis, was bei ${value} in ${slot} liegt`;
    case 'key_location':
      return `Schlüssel zu ${slot} bei ${value} gecheckt`;
    case 'key_hint':
      return `Hinweis, wo der Schlüssel zu ${slot} liegt: ${value}`;
    case 'unlock':
      return value !== null ? `${slot} entsperrt (sein Schlüssel bei ${value})` : `${slot} entsperrt`;
  }
}

function whoDe(by: string, role: string | null): string {
  switch (role) {
    case 'manager':
      return `${by} (Session-Manager)`;
    case 'support':
      return `${by} (Support)`;
    default:
      return by;
  }
}

// The first few named, how many in all (as in English)
function severalDe(action: CheatAction, slot: string, value: string | null, n: number): string {
  return (
      action === 'item'
        ? `${slot} hat Items bekommen`
        : action === 'location'
        ? `Orte in ${slot} gecheckt`
        : whatDe(action, slot, null)
    ) +
    (value !== null ? `: ${value}` : '') +
    ` (${n} insgesamt)`;
}

export const germanCheats: CheatTexts = {
  action(action: CheatAction): string {
    switch (action) {
      case 'item':
        return 'Item geben';
      case 'location':
        return 'Ort checken';
      case 'release':
        return 'Freigeben';
      case 'collect':
        return 'Einsammeln';
      case 'hint':
        return 'Hinweis auf ein Item';
      case 'hint_location':
        return 'Hinweis auf einen Ort';
      case 'key_location':
        return 'Ort seines Schlüssels checken';
      case 'key_hint':
        return 'Hinweis auf seinen Schlüssel';
      case 'unlock':
        return 'Entsperren';
    }
  },
  tip(action: CheatAction): string {
    switch (action) {
      case 'item':
        return 'Der Slot bekommt das Item vom Server, als wäre es gefunden worden.';
      case 'location':
        return 'Vom Slot: Sein Ort gilt als gecheckt, sein Item geht an den, dem es gehört. Zum Slot: Ein Ort ' +
          'einer anderen Welt mit einem Item des Slots gilt als gecheckt, der Slot bekommt es.';
      case 'release':
        return 'Die restlichen Items des Slots gehen an ihre Besitzer, als hätte er freigegeben.';
      case 'collect':
        return 'Der Slot bekommt seine Items, die noch in anderen Slots liegen.';
      case 'hint':
        return 'Ein Gratis-Hinweis: wo das Item des Slots liegt.';
      case 'hint_location':
        return 'Ein Gratis-Hinweis: was am Ort des Slots liegt.';
      case 'key_location':
        return 'Ein gesperrter Slot: Der Ort, an dem sein Schlüssel liegt, wird gecheckt, als hätte ihn sein ' +
          'Spieler gefunden. Der Schlüssel öffnet den Slot; der Check zählt für die Welt, in der er liegt.';
      case 'key_hint':
        return 'Ein gesperrter Slot: ein Hinweis auf seinen Schlüssel: die Welt, in der er liegt, oder auch der ' +
          'Ort dort. Nichts wird gecheckt.';
      case 'unlock':
        return 'Ein gesperrter Slot: Der Ort, an dem sein Schlüssel liegt, wird gecheckt; der Schlüssel kommt ' +
          'aus dieser Welt, und der Slot öffnet sich. Seine Sperre sagt, dass der Server ihn entsperrt ' +
          'hat. Der Check zählt für die Welt, in der er liegt.';
    }
  },
  support: 'Support',
  cheats: 'Cheats',
  subtitle(support: boolean): string {
    return `${support ? 'du hilfst als Support: ' : ''}mit deinem Namen protokolliert und im Live-Feed gezeigt`;
  },
  supportTip:
    'Wenn ein Spieler feststeckt: ein Item geben, einen Ort checken oder einen Gratis-Hinweis. Alle sehen im ' +
    'Live-Feed, wer wie geholfen hat.',
  cheatsTip:
    'Für den Fall, dass etwas schiefging: ein Spielfehler, ein verpasstes Item, jemand muss aussteigen. Alle ' +
    'sehen im Live-Feed, wer was gecheatet hat. Hinweise gehen nur, wenn die Session mit Cheat-Hinweisen ' +
    'erstellt wurde.',
  everyCheckDone: 'Alle Checks sind erledigt: Es gibt nichts mehr zu cheaten.',
  noSlots: 'Noch keine Session mit Slots.',
  onlyWhileRunning: 'Nur, während der Spielserver eine nicht beendete Session bereitstellt.',
  slot: 'Slot…',
  pickSlotFirst: 'Wähle zuerst einen Slot',
  noItems: 'Keine Items',
  noLocations: 'Keine offenen Orte',
  item: 'Item…',
  location: 'Ort…',
  sending: 'Wird gesendet…',
  send: 'Senden',
  cheat: 'Cheaten',
  fromSlot: 'Vom Slot',
  toSlot: 'Zum Slot',
  randomCopy: 'Zufällig',
  nextCopy: 'Nächstes im Lösungsweg',
  copyTip:
    'Welche Kopie des Items der Hinweis nennt (von denen, die weder gecheckt oder bereits darauf hingewiesen ' +
    'wurden): eine zufällige, oder die, die der Lösungsweg zuerst nennt.',
  onlySlot: 'Nur der Slot',
  slotAndLocation: 'Slot und Ort',
  detailTip: 'Was der Hinweis verrät: in wessen Welt das Item oder der Schlüssel liegt, oder auch den Ort dort.',
  onlySlotMeaning:
    'Der Chat jedes verbundenen Clients bekommt: Das Item oder der Schlüssel liegt irgendwo in der Welt dieses ' +
    'Slots. Das Dashboard zeigt den Hinweis ohne Ort. Ein späterer Hinweis mit dem Ort macht daraus einen ' +
    'vollen Hinweis.',
  slotAndLocationMeaning: 'Der Hinweis von Archipelago: der Slot und der Ort dort, für die beiden Spieler.',
  incoming(item: string, location: string, world: string): string {
    return `${item} · ${location} (in ${world})`;
  },
  noIncoming: 'Keins seiner Items liegt noch in anderen Welten',
  noPlacements: 'Das Spoiler-Log sagt nicht, wo die Items liegen',
  noLocked: 'Kein Slot ist gesperrt',
  keyAt(location: string, world: string): string {
    return `Sein Schlüssel liegt bei ${location} (in ${world})`;
  },
  locationIn(location: string, world: string): string {
    return `${location} (in ${world})`;
  },
  keyUnknown: 'Das Spoiler-Log sagt nicht, wo sein Schlüssel liegt (oder er wurde gecheckt)',
  done(action: CheatAction, slot: string, value: string | null): string {
    return `Erledigt: ${whatDe(action, slot, value)}`;
  },
  doneSlotOnly(slot: string, item: string): string {
    return `Erledigt: Hinweis auf ${item} für ${slot}, ohne seinen Ort`;
  },
  doneKeySlotOnly(slot: string): string {
    return `Erledigt: Hinweis, in welcher Welt der Schlüssel zu ${slot} liegt, ohne seinen Ort`;
  },
  logTitle(support: boolean): string {
    return support ? 'Hilfe und Cheats dieser Session' : 'Cheats dieser Session';
  },
  logLine(time: string, by: string, action: CheatAction, slot: string, value: string | null): string {
    return `${time} · ${by}: ${whatDe(action, slot, value)}`;
  },
  feedLine(by: string, role: string | null, action: CheatAction, slot: string, value: string | null): string {
    return `${whoDe(by, role)}: ${whatDe(action, slot, value)}`;
  },
  picked(n: number): string {
    return `${n} gewählt`;
  },
  allShown: 'alle gezeigten',
  none: 'keine',
  sendSeveral(action: CheatAction, n: number): string {
    switch (action) {
      case 'item':
        return `${n} Items geben`;
      case 'location':
        return `${n} Orte checken`;
      default:
        return `${n} cheaten`;
    }
  },
  more(n: number): string {
    return `und ${n} weitere`;
  },
  confirmSeveral(action: CheatAction, slot: string, n: number, named: string, support: boolean): string {
    return (
        action === 'item'
          ? `${n} Items an ${slot} geben: ${named}?`
          : action === 'location'
          ? `${n} Orte für ${slot} checken: ${named}?`
          : `${n} für ${slot} cheaten: ${named}?`
      ) +
      ' ' +
      (support ? 'Eine Hilfe als Support' : 'Ein Cheat') +
      ', mit deinem Namen protokolliert und im Live-Feed gezeigt.';
  },
  doneSeveral(action: CheatAction, slot: string, n: number, toSlot: boolean): string {
    return 'Erledigt: ' +
      (
        action === 'item'
          ? `${slot} hat ${n} Items bekommen`
          : action === 'location'
          ? toSlot ? `${n} Orte anderer Welten für ${slot} gecheckt` : `${n} Orte in ${slot} gecheckt`
          : `${whatDe(action, slot, null)} (${n})`
      );
  },
  logLineSeveral(time: string, by: string, action: CheatAction, slot: string, value: string | null, n: number): string {
    return `${time} · ${by}: ${severalDe(action, slot, value, n)}`;
  },
  feedLineSeveral(
    by: string,
    role: string | null,
    action: CheatAction,
    slot: string,
    value: string | null,
    n: number,
  ): string {
    return `${whoDe(by, role)}: ${severalDe(action, slot, value, n)}`;
  },
  showAll(n: number): string {
    return `alle ${n} zeigen`;
  },
  hideAll: 'ausblenden',
  available: 'verfügbar',
  availableTip:
    'Nur die Orte, die die Logik jetzt erreicht, so wie sie die verfügbaren Checks des Slots im Dashboard ' +
    'zählt. Die Suche und „alle gezeigten“ wirken innerhalb dieser; Gewählte, die die Liste ausblendet, ' +
    'bleiben gewählt.',
  availableUnknown(why: AvailableUnknown | null): string {
    switch (why) {
      case 'not_running':
        return 'Nur, während der Spielserver läuft: Die Logik sagt, was mit dem erreichbar ist, was der Slot ' +
          'jetzt hat.';
      case 'no_logic':
        return 'Keine Logik kennt das Spiel dieses Slots (oder diese Session hat keine): Nichts sagt, was ' +
          'erreichbar ist.';
      case 'logic_starting':
        return 'Die Logik wird aufgebaut: Was erreichbar ist, kommt, sobald sie vollständig läuft.';
      case 'logic_stopped':
        return 'Die Logik läuft nicht: Sie startet mit dem Spielserver.';
      case 'logic_failed':
        return 'Die Logik konnte nicht aufgebaut werden: Nichts sagt, was erreichbar ist.';
      case 'not_yet':
        return 'Die Logik hat diesen Slot noch nicht gezählt: Versuch es gleich noch einmal.';
      default:
        return 'Die Logik kann für diesen Slot gerade nicht sagen, was erreichbar ist.';
    }
  },
  noneAvailable: 'Jetzt ist nichts erreichbar',
};
