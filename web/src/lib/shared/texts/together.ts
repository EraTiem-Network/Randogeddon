// A session its players put together: starting one, its page, a slot's form
import type { RANGE_DRAWS } from '../together/slot-form.ts';
import type { Visibility } from '../together/draft.ts';

const plural = (n: number, one: string, more: string) => `${n} ${n === 1 ? one : more}`;

/** A session its players put together, and a slot's form. */
export const englishTogether = {
  // The sessions' page
  title: 'Being put together',
  cardsSubtitle: 'everyone sets up their own slots before the session is generated',
  readyOf(ready: number, players: number): string {
    return `${ready} of ${plural(players, 'player', 'players')} locked in`;
  },
  ready: 'Locked in',
  notReady: 'Still choosing',
  yourTurn: 'Your turn',
  inProgress: 'In progress',
  canGenerate: 'Ready to generate',
  onlyManages: 'Only manages',
  invitedStill: 'Invited',

  // Starting one
  how: 'How the slots come together',
  withYamls: 'From YAMLs',
  onWebsite: 'Together online',
  howTip:
    'From YAMLs: you add a file for each slot and generate right away. Together online: you invite ' +
    'people, each picks their game and its options here, and you generate once everyone has locked in.',
  startIntro: 'Invite people, and everyone picks their own game and options here. No files needed.',
  visibility: 'Players see of each other',
  visibilityNote: 'This stays as it is once the session is started. You see every slot either way.',
  visibilityChoice: {
    all: 'Everything',
    games: 'Games only',
    ready: "Only who's locked in",
  } as Record<Visibility, string>,
  sees(visibility: Visibility): string {
    return {
      all: 'Everyone sees all slots with their options.',
      games: "Everyone sees each other's games and slot names. Options are only visible to Session-Managers.",
      ready: "Players only see who is locked in. Games and options are only visible to Session-Managers.",
    }[visibility];
  },
  slotsEach: 'Slots per player',
  slotsEachTip: 'How many slots each player may add. You can change it later, and add more for anyone yourself.',
  iPlay: 'I play too',
  start: 'Start',

  // Its page
  delete: 'Delete',
  deleteQuestion: 'Delete this session? All slots set up so far are lost.',
  yesDelete: 'Yes, delete',
  leave: 'Leave',
  leaveQuestion: 'Leave this session? Your slots are removed.',
  yesLeave: 'Yes, leave',
  gone: 'This session is no longer being put together.',
  toSessions: 'To your sessions',
  generating: 'The session is being generated. Nothing can be changed right now.',

  yourSlots: 'Your slots',
  slotLimit(most: number): string {
    return most === 1 ? 'one slot per player' : `up to ${most} slots per player`;
  },
  noSlotYet: 'You have no slot yet. Pick a game and set it up the way you like it.',
  notPlaying: "You only manage this session. Add a slot if you'd like to play too.",
  addSlot: 'Add a slot',
  addSlotFor(name: string): string {
    return `Add a slot for ${name}`;
  },
  lockIn: 'Lock in',
  unlock: 'Change something',
  lockedNote: "You're locked in. The session starts once everyone is.",
  unlockedNote: "Lock in when you're happy with your slots. You can still unlock until the session is generated.",
  onlyManage: 'Only manage',
  onlyManageQuestion: 'Only manage the session? Your slots are removed.',
  yesOnlyManage: 'Yes, only manage',
  ownYaml: 'own YAML',
  optionsSet(n: number): string {
    return n === 0 ? 'default options' : `${plural(n, 'option', 'options')} changed`;
  },
  edit: 'Edit',
  view: 'View',
  removeSlot(name: string): string {
    return `Remove ${name}`;
  },
  slotQuestion(name: string): string {
    return `Remove the slot ${name}?`;
  },
  yesRemove: 'Yes, remove',

  people: 'Players',
  you: 'you',
  manager: 'Session-Manager',
  addPerson: 'Add a player…',
  noSlots: 'No slot yet',
  more(name: string): string {
    return `${name}: more`;
  },
  makeManager: 'Make Session-Manager',
  makePlayer: 'Only player',
  lockInFor: 'Lock in for them',
  unlockFor: 'Unlock',
  removePerson: 'Remove from the session',
  personQuestion(name: string): string {
    return `Remove ${name} from the session? Their slots are removed too.`;
  },

  session: 'Session',
  sessionSubtitle: 'only Session-Managers see this',
  slotsAndLocks: 'Slots and locks',
  sessionOptions: 'Options of the session',
  settingsLater: 'The settings for hints, locks and more appear here once there are slots.',
  waitingFor(names: string): string {
    return `Not locked in yet: ${names}`;
  },

  // A slot's form
  newSlot: 'New slot',
  slotFor(name: string): string {
    return `Slot of ${name}`;
  },
  game: 'Game',
  pickGame: 'Pick a game…',
  aboutGame: 'About this game',
  slotName: 'Slot name',
  slotNameTip:
    'The name you play with. It is used once per session and has at most 16 characters; you enter it in your game ' +
    'to connect.',
  nameTooLong(most: number): string {
    return `The name can have at most ${most} characters`;
  },
  howSet: 'How to set it up',
  options: 'Options',
  yaml: 'YAML',
  optionsNote: 'Leave anything as it is that you have no opinion on: the defaults are a good start.',
  yamlNote: 'This text is what gets saved. Switch back to Options to use the form instead.',
  yamlIsOwn: 'This slot is a YAML of its own. The form starts from the defaults and replaces it once you save.',
  uploadYaml: 'Upload a YAML',
  template: "The game's template",
  backToDefault: 'Back to default',
  changedOnly(n: number): string {
    return `Changed (${n})`;
  },
  on: 'On',
  off: 'Off',
  ownText: 'Something else…',
  aNumber: 'Number',
  draw(code: (typeof RANGE_DRAWS)[number]): string {
    return {
      random: 'Random',
      'random-low': 'Random, rather low',
      'random-middle': 'Random, rather middle',
      'random-high': 'Random, rather high',
    }[code];
  },
  rangeProblem(from: number, to: number): string {
    return `A number from ${from} to ${to}`;
  },
  onePerLine: 'One per line',
  pairPerLine: 'One per line, as name: value',
  possible(names: string): string {
    return `Possible: ${names}`;
  },
  onlyInYaml: 'This option can only be set in the YAML.',
  unknownOptions(names: string): string {
    return `This version of the game doesn't have these options any more: ${names}`;
  },
  dropThem: 'Drop them',
  save: 'Save',
  cancel: 'Cancel',
  discardQuestion: 'Leave without saving?',
  yesDiscard: 'Yes, leave',
};

export type TogetherTexts = typeof englishTogether;

export const germanTogether: TogetherTexts = {
  title: 'In Vorbereitung',
  cardsSubtitle: 'hier stellen alle ihre eigenen Slots ein, bevor die Session generiert wird',
  readyOf(ready: number, players: number): string {
    return `${ready} von ${players} Spielern bestätigt`;
  },
  ready: 'Bestätigt',
  notReady: 'Wählt noch',
  yourTurn: 'Du bist dran',
  inProgress: 'Läuft noch',
  canGenerate: 'Kann generiert werden',
  onlyManages: 'Verwaltet nur',
  invitedStill: 'Eingeladen',

  how: 'Woher die Slots kommen',
  withYamls: 'Aus YAMLs',
  onWebsite: 'Gemeinsam online',
  howTip:
    'Aus YAMLs: Du fügst für jeden Slot eine Datei hinzu und generierst sofort. Gemeinsam online: ' +
    'Du lädst Leute ein, alle wählen hier ihr Spiel und die Optionen dazu, und du generierst, sobald alle bestätigt ' +
    'haben.',
  startIntro: 'Lade Leute ein, und alle wählen hier selbst ihr Spiel und ihre Optionen. Ganz ohne Dateien.',
  visibility: 'Spieler sehen voneinander',
  visibilityNote: 'Das lässt sich später nicht mehr ändern. Du selbst siehst immer alle Slots.',
  visibilityChoice: {
    all: 'Alles',
    games: 'Nur die Spiele',
    ready: 'Nur, wer bestätigt hat',
  },
  sees(visibility: Visibility): string {
    return {
      all: 'Alle sehen sämtliche Slots mit ihren Optionen.',
      games: 'Alle sehen die Spiele und Slot-Namen der anderen. Die Optionen sehen nur die Session-Manager.',
      ready: 'Spieler sehen nur, wer bestätigt hat. Spiele und Optionen sehen nur die Session-Manager.',
    }[visibility];
  },
  slotsEach: 'Slots pro Spieler',
  slotsEachTip:
    'So viele Slots darf jeder Spieler hinzufügen. Du kannst das später ändern und selbst für alle weitere ' +
    'hinzufügen.',
  iPlay: 'Ich spiele mit',
  start: 'Starten',

  delete: 'Löschen',
  deleteQuestion: 'Diese Session löschen? Alle bisher eingestellten Slots gehen verloren.',
  yesDelete: 'Ja, löschen',
  leave: 'Verlassen',
  leaveQuestion: 'Diese Session verlassen? Deine Slots werden entfernt.',
  yesLeave: 'Ja, verlassen',
  gone: 'Diese Session ist nicht mehr in Vorbereitung.',
  toSessions: 'Zu deinen Sessions',
  generating: 'Die Session wird gerade generiert. Im Moment lässt sich nichts ändern.',

  yourSlots: 'Deine Slots',
  slotLimit(most: number): string {
    return most === 1 ? 'ein Slot pro Spieler' : `bis zu ${most} Slots pro Spieler`;
  },
  noSlotYet: 'Du hast noch keinen Slot. Such dir ein Spiel aus und stell es ein, wie du es magst.',
  notPlaying: 'Du verwaltest diese Session nur. Füge einen Slot hinzu, wenn du mitspielen möchtest.',
  addSlot: 'Slot hinzufügen',
  addSlotFor(name: string): string {
    return `Slot für ${name} hinzufügen`;
  },
  lockIn: 'Bestätigen',
  unlock: 'Etwas ändern',
  lockedNote: 'Du hast bestätigt. Sobald alle so weit sind, kann es losgehen.',
  unlockedNote:
    'Bestätige, sobald du mit deinen Slots zufrieden bist. Bis zum Generieren kannst du das wieder zurücknehmen.',
  onlyManage: 'Nur verwalten',
  onlyManageQuestion: 'Die Session nur verwalten? Deine Slots werden entfernt.',
  yesOnlyManage: 'Ja, nur verwalten',
  ownYaml: 'eigene YAML',
  optionsSet(n: number): string {
    return n === 0 ? 'Standardoptionen' : `${plural(n, 'Option', 'Optionen')} geändert`;
  },
  edit: 'Bearbeiten',
  view: 'Ansehen',
  removeSlot(name: string): string {
    return `${name} entfernen`;
  },
  slotQuestion(name: string): string {
    return `Den Slot ${name} entfernen?`;
  },
  yesRemove: 'Ja, entfernen',

  people: 'Spieler',
  you: 'du',
  manager: 'Session-Manager',
  addPerson: 'Spieler hinzufügen…',
  noSlots: 'Noch kein Slot',
  more(name: string): string {
    return `${name}: mehr`;
  },
  makeManager: 'Zum Session-Manager machen',
  makePlayer: 'Nur Spieler',
  lockInFor: 'Stellvertretend bestätigen',
  unlockFor: 'Bestätigung aufheben',
  removePerson: 'Aus der Session entfernen',
  personQuestion(name: string): string {
    return `${name} aus der Session entfernen? Die zugehörigen Slots werden mit entfernt.`;
  },

  session: 'Session',
  sessionSubtitle: 'das sehen nur die Session-Manager',
  slotsAndLocks: 'Slots und Locks',
  sessionOptions: 'Optionen der Session',
  settingsLater: 'Sobald es Slots gibt, stellst du hier Hints, Locks und alles Weitere ein.',
  waitingFor(names: string): string {
    return `Noch nicht bestätigt haben: ${names}`;
  },

  newSlot: 'Neuer Slot',
  slotFor(name: string): string {
    return `Slot von ${name}`;
  },
  game: 'Spiel',
  pickGame: 'Spiel aussuchen…',
  aboutGame: 'Über dieses Spiel',
  slotName: 'Slot-Name',
  slotNameTip:
    'Der Name, mit dem du spielst. Es gibt ihn in jeder Session nur einmal, er hat höchstens 16 Zeichen, und du ' +
    'gibst ihn beim Verbinden im Spiel ein.',
  nameTooLong(most: number): string {
    return `Der Name darf höchstens ${most} Zeichen haben`;
  },
  howSet: 'Art der Einstellung',
  options: 'Optionen',
  yaml: 'YAML',
  optionsNote: 'Was dir egal ist, lässt du einfach so: Die Standardwerte sind ein guter Anfang.',
  yamlNote: 'Gespeichert wird genau dieser Text. Für das Formular wechsle zurück zu „Optionen“.',
  yamlIsOwn:
    'Dieser Slot hat eine eigene YAML. Das Formular beginnt mit den Standardwerten und ersetzt sie, sobald du ' +
    'speicherst.',
  uploadYaml: 'YAML hochladen',
  template: 'Vorlage des Spiels',
  backToDefault: 'Auf Standard zurücksetzen',
  changedOnly(n: number): string {
    return `Geändert (${n})`;
  },
  on: 'An',
  off: 'Aus',
  ownText: 'Etwas anderes…',
  aNumber: 'Zahl',
  draw(code: (typeof RANGE_DRAWS)[number]): string {
    return {
      random: 'Zufällig',
      'random-low': 'Zufällig, eher niedrig',
      'random-middle': 'Zufällig, eher mittel',
      'random-high': 'Zufällig, eher hoch',
    }[code];
  },
  rangeProblem(from: number, to: number): string {
    return `Eine Zahl von ${from} bis ${to}`;
  },
  onePerLine: 'Pro Zeile ein Eintrag',
  pairPerLine: 'Pro Zeile ein Eintrag: Name: Wert',
  possible(names: string): string {
    return `Möglich: ${names}`;
  },
  onlyInYaml: 'Diese Option lässt sich nur in der YAML einstellen.',
  unknownOptions(names: string): string {
    return `Diese Optionen gibt es in dieser Version des Spiels nicht mehr: ${names}`;
  },
  dropThem: 'Weglassen',
  save: 'Speichern',
  cancel: 'Abbrechen',
  discardQuestion: 'Ohne Speichern verlassen?',
  yesDiscard: 'Ja, verlassen',
};
