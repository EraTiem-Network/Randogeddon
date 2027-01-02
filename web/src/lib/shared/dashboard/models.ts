// A session's summary (`…/state`, the stream's `state`) and a slot's detail (`…/player/{slot}`), as the server sends
// them. Times are epoch milliseconds; `null` is what isn't known or hasn't happened.
import { CHEAT_ACTIONS, LOGIC_STATUSES, PLAYER_STATUSES, type PlayerStatus } from '../codes.ts';
import {
  boolean,
  type Decoded,
  type Decoder,
  integer,
  list,
  nullable,
  number,
  object,
  oneOf,
  or,
  string,
} from '../json.ts';

const known = oneOf(PLAYER_STATUSES);
/** `online` was `playing` until 0.19.11 (an archive of before says so). */
const playerStatus: Decoder<PlayerStatus> = (value) => (value === 'playing' ? 'online' : known(value));

export const event = object({
  id: integer,
  ts: integer,
  type: oneOf([
    'item', 'hint', 'goal', 'release', 'collect', 'join', 'part', 'chat', 'countdown', 'unlock', 'handout', 'cheat',
    'link',
  ]),
  /** The slot of goal, release, collect, join, part and chat (0: the server); the unlocked one of a key. */
  slot: nullable(integer),
  /** The slot in whose world an item was found, and who gets it; the slot a hinted item is in. */
  sender: nullable(integer),
  receiver: nullable(integer),
  finder: nullable(integer),
  item: nullable(integer),
  location: nullable(integer),
  flags: or(integer, 0),
  found: or(boolean, false),
  cheat: or(boolean, false),
  /** A chat line, a countdown, a death's cause or a trap's name; an old cheat's English sentence. */
  message: nullable(string),
  /** A cheat in its parts; `cheatCount`: for several items or locations, how many. */
  cheatAction: nullable(oneOf(CHEAT_ACTIONS)),
  cheatBy: nullable(string),
  cheatRole: nullable(string),
  cheatSlot: nullable(string),
  cheatValue: nullable(string),
  cheatCount: nullable(integer),
  /** A link's tag (`DeathLink`, `TrapLink`) and who it came from, in their client's words. */
  link: nullable(string),
  linkSource: nullable(string),
  /** A release that came with the slot's goal. */
  afterGoal: or(boolean, false),
  playerName: nullable(string),
  senderName: nullable(string),
  receiverName: nullable(string),
  finderName: nullable(string),
  itemName: nullable(string),
  locationName: nullable(string),
});
export type EventData = Decoded<typeof event>;

const hint = object({
  receivingPlayer: integer,
  findingPlayer: integer,
  location: integer,
  item: integer,
  found: boolean,
  entrance: or(string, ''),
  itemFlags: or(integer, 0),
  /** Archipelago's HintStatus. */
  status: or(integer, 0),
  finderName: string,
  receiverName: string,
  itemName: string,
  locationName: string,
  /** Names only the slot the item is in, no location. */
  slotOnly: or(boolean, false),
});
export type HintData = Decoded<typeof hint>;

const lock = object({
  key: string,
  unlocked: boolean,
  foundBy: nullable(string),
  foundAt: nullable(integer),
  /** Where the key is, if someone hinted it: in one, then its location and slot. */
  hintedAt: nullable(string),
  hintLocation: nullable(string),
  hintSlot: nullable(string),
  /** A cheat checked its location, no player. */
  byServer: or(boolean, false),
});
export type LockData = Decoded<typeof lock>;

/** What both a slot's summary and its detail count. */
const counts = {
  /** Its locations that hold a progression item (`null`: not known yet), and how many of them are checked. */
  progressionChecks: nullable(integer),
  progressionChecked: or(integer, 0),
  /** The checks its logic reaches now; whether the slot's tracker pack counts them (live or its last count). */
  available: nullable(integer),
  availablePack: nullable(boolean),
  /** Its goal is in reach with what it has. */
  finishable: nullable(boolean),
  /** What it passed on by DeathLink and TrapLink. */
  deaths: or(integer, 0),
  trapLinks: or(integer, 0),
  hintPoints: nullable(integer),
  /** Why its logic's rebuild doesn't fit the seed (empty: without why); `null`: it fits. */
  logicMismatch: nullable(string),
};

const slot = object({
  slot: integer,
  name: string,
  game: string,
  checked: integer,
  total: integer,
  percent: number,
  status: playerStatus,
  online: boolean,
  /** The game clients connected to it now. */
  connections: or(integer, 0),
  lastActivity: nullable(integer),
  itemsReceived: integer,
  itemsSent: or(integer, 0),
  /** `null`: an archive from before it was counted. */
  progressionSent: nullable(integer),
  progressionReceived: integer,
  sent: nullable(integer),
  ...counts,
  /** The points of one hint (0: free). */
  hintCost: nullable(integer),
  person: nullable(string),
  /** Connected in finished sessions; the running one is since `onlineSince`. */
  playTimeMs: or(integer, 0),
  onlineSince: nullable(integer),
  /** When its last game client left; `null`: one is there, or none ever was. */
  lastOnlineAt: nullable(integer),
  firstCheckAt: nullable(integer),
  goalAt: nullable(integer),
  releasedAt: nullable(integer),
  lastCheckAt: nullable(integer),
  completedAt: nullable(integer),
  /** Of a slot that starts locked. */
  lock: nullable(lock),
});
export type SlotData = Decoded<typeof slot>;

const person = object({
  name: string,
  /** Their slots' numbers, by the slots' names. */
  slots: list(integer),
  checked: integer,
  total: integer,
  percent: number,
  goals: integer,
  online: boolean,
  lastActivity: nullable(integer),
  playTimeMs: or(integer, 0),
  /** Their account's ID; `null`: a session from before accounts. */
  userId: nullable(string),
  /** Their avatar's hash; `null`: none. */
  avatar: nullable(string),
  deleted: or(boolean, false),
});
export type PersonData = Decoded<typeof person>;

export const summary = object({
  title: string,
  sessionId: nullable(string),
  connected: boolean,
  /** Why the tracker can't follow the game server; `errorRefused`: the server turned it away. */
  error: nullable(string),
  errorRefused: or(boolean, false),
  serverAsleep: or(boolean, false),
  spoilerCompleting: or(boolean, false),
  spoilerReady: or(boolean, true),
  /** What counts the available checks; `null`: it has none. */
  logic: nullable(object({ status: oneOf(LOGIC_STATUSES), since: nullable(integer), problem: nullable(string) })),
  seedName: nullable(string),
  serverVersion: nullable(string),
  generatorVersion: nullable(string),
  hintCost: nullable(integer),
  hintSettings: or(
    object({
      pointHints: or(boolean, true),
      autoHints: or(boolean, true),
      /** So many hints of their own each player has open at a time; 0: none. */
      picks: or(integer, 0),
      costPercent: or(integer, 0),
      checkPoints: or(integer, 1),
    }),
    { pointHints: true, autoHints: true, picks: 0, costPercent: 0, checkPoints: 1 },
  ),
  /** When the tracker started following it: `version` counts from there. */
  startedAt: integer,
  /** How long the game server ran for this seed, up to `sessionRunningSince` (`null`: it is stopped). */
  sessionTimeMs: or(integer, 0),
  sessionRunningSince: nullable(integer),
  /** Every slot is done: it ends by itself then. */
  finishesAt: nullable(integer),
  finishedAt: nullable(integer),
  managerUnavailable: or(boolean, false),
  createdAt: nullable(integer),
  releaseMode: nullable(string),
  version: integer,
  totals: object({
    checked: integer,
    total: integer,
    percent: number,
    players: integer,
    goals: integer,
    online: integer,
    /** The slots still locked, of those that start locked. */
    locked: or(integer, 0),
    lockable: or(integer, 0),
    itemsSent: or(integer, 0),
    progressionSent: or(integer, 0),
    trapsSent: or(integer, 0),
    deaths: or(integer, 0),
    trapLinks: or(integer, 0),
  }),
  people: or(list(person), []),
  players: list(slot),
  /** The most recent ones, oldest first. */
  events: list(event),
  hints: list(hint),
});
export type SummaryData = Decoded<typeof summary>;

export const receivedItem = object({ item: string, from: string, location: string, flags: integer });
export const sentItem = object({ item: string, to: string, location: string, flags: integer });

const connection = object({
  start: integer,
  end: nullable(integer),
  /** The tracker didn't see it start. */
  implicit: or(boolean, false),
  cut: or(boolean, false),
});
export type ConnectionData = Decoded<typeof connection>;

export const detail = object({
  slot: integer,
  name: string,
  game: string,
  items: list(receivedItem),
  /** Its unchecked locations. */
  missing: list(string),
  checked: integer,
  total: integer,
  progressionReceived: or(integer, 0),
  sent: nullable(integer),
  ...counts,
  /** Its available checks by the session's logic, and by its tracker pack (`null`: it has none that counts). */
  availableLocations: or(list(string), []),
  packAvailableLocations: nullable(list(string)),
  /** Which of the two counts, where both know them; whether the viewer may choose it. */
  availableBy: nullable(oneOf(['PACK', 'OURS'])),
  availableByChangeable: or(boolean, false),
  /** Oldest first. */
  sessions: or(list(connection), []),
  sentItems: or(list(sentItem), []),
  /** Its regions, what connects them, those out of reach and what opens them. */
  map: nullable(
    object({
      regions: or(list(object({ name: string, locations: or(list(string), []) })), []),
      links: or(list(list(integer)), []),
      blocked: or(list(integer), []),
      needs: or(list(object({ region: integer, item: string })), []),
    }),
  ),
});
export type DetailData = Decoded<typeof detail>;
