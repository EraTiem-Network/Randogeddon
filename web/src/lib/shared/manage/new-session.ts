// A new session's form: the YAMLs (or a seed from elsewhere), who plays which slot, the locks, the options; what it
// sends. Each change makes a new one
import { PLANDO_MODULES, type PlandoModule } from '../codes.ts';
import {
  body,
  boolean,
  decode,
  type Decoded,
  integer,
  list,
  nullable,
  object,
  oneOf,
  or,
  record,
  string,
} from '../json.ts';
import type { UserRef } from '../option.ts';
import { type ApiError, apiError } from '../refusals.ts';
import { pathSegment } from '../requests.ts';
import type { Texts } from '../texts/index.ts';
import { type Question, question } from './common.ts';
import { type Bar, closedUp, lonelySyncs, openBar, openShown, type SyncLocks } from './locks.ts';
import type { AdminOverview } from './overview.ts';

const MB = 1024 * 1024;
const CREATE_PATH = '/api/sessions';
const NEW_PATH = `${CREATE_PATH}/new`;

/** The most a file and a request may have (bytes), how often what is asked (ms), the page's requests. */
const LIMITS = {
  /** All YAMLs together. */
  yamlBytes: 8 * MB,
  seedBytes: 64 * MB,
  /** After the last key. */
  idCheckMs: 400,
  creationPollMs: 500,
  /** So many answers in a row that the tracker doesn't know a creation: it is lost. */
  lostAfter: 3,
  /** YAMLs that wait for an APWorld. */
  missingCheckMs: 8_000,
  inspectPath: `${NEW_PATH}/inspect`,
  seedPath: `${NEW_PATH}/seed`,
  invitePath: `${NEW_PATH}/invite`,
  createPath: CREATE_PATH,
  creationPath: `${NEW_PATH}/creation`,
};

export function newSessionLimits(): typeof LIMITS {
  return LIMITS;
}

const MOST_KEYS = 16;
/** So many hints of their own at most, and at first, each player has open at a time. */
const MOST_PICKS = 20;
const FIRST_PICKS = 2;

/** How hints are got: for points, each player's own picks, or neither. */
export const HINT_MODES = ['points', 'picks', 'none'] as const;
export type HintMode = (typeof HINT_MODES)[number];
export const hintModeOf = ({ pointHints, hintPicks }: Options): HintMode =>
  hintPicks > 0 ? 'picks' : pointHints ? 'points' : 'none';

/** A slot's lock: open, left to chance, locked. */
export type LockChoice = 'open' | 'random' | 'locked';

const yaml = object({ fileName: string, content: string });
type Yaml = Decoded<typeof yaml>;

const world = object({ fileName: string, name: string, game: string });
export type World = Decoded<typeof world>;

/** A game whose APWorld was replaced: its newest version and the older ones still kept. */
const gameVersions = object({
  game: string,
  newest: nullable(string),
  older: list(object({ hash: string, version: nullable(string) })),
});
export type GameVersions = Decoded<typeof gameVersions>;

const inspected = object({
  worlds: list(world),
  problems: or(list(apiError), []),
  /** The files that are no player YAMLs. */
  invalid: or(list(string), []),
  versions: or(list(gameVersions), []),
});

const seedInfo = object({
  token: string,
  seedName: string,
  /** The release that serves it, and the one that made it. */
  release: string,
  generatedWith: string,
  slots: list(object({ name: string, game: string })),
  spoiler: or(boolean, false),
  /** How many files it has for the players. */
  files: or(integer, 0),
});

/** The options, as a new session's form has them at first. */
const OPTIONS = {
  pointHints: false,
  autoHints: false,
  /** So many of their own each player has open at a time; 0: none. Never beside `pointHints`. */
  hintPicks: 0,
  hintCost: 10,
  locationCheckPoints: 1,
  releaseMode: 'auto',
  collectMode: 'auto',
  remainingMode: 'goal',
  countdownMode: 'auto',
  earlyKeys: false,
  /** So many slots start open at least; `null`: no slot is left to chance. */
  openSlots: null as number | null,
  openByChance: false,
  locksProgressionBalancing: 50,
  locksAccessibility: 'full',
  keysMin: 1,
  keysMax: 1,
  cheatHints: false,
  plando: ['bosses', 'connections', 'texts'] as PlandoModule[],
  skipBalancing: false,
  race: false,
};
export type Options = typeof OPTIONS;

/** What the form holds; what belongs to a slot by its name. */
export interface FormState {
  /** The slots and who plays them are a draft's (shared/together): only the session's settings are this form's. */
  together: boolean;
  yamls: Yaml[];
  /** The seed from elsewhere, and its file's name. */
  seed: Decoded<typeof seedInfo> | null;
  seedFile: string;
  /** The slots the check found. */
  worlds: World[];
  problems: ApiError[];
  /** Why files weren't taken. */
  refused: ApiError[];
  /** The slots' players, by their accounts' IDs. */
  users: ReadonlyMap<string, string[]>;
  hosted: ReadonlySet<string>;
  /** The hosted ones whose Minecraft server runs here. */
  direct: ReadonlySet<string>;
  openToAll: ReadonlySet<string>;
  /** The accounts invited from here. */
  invited: UserRef[];
  locksOn: boolean;
  sync: SyncLocks;
  /** Their own number of keys. */
  slotKeys: ReadonlyMap<string, string>;
  choices: ReadonlyMap<string, LockChoice>;
  /** The bar's number; `null`: about half of the slots. */
  openCount: number | null;
  options: Options;
  /** Archipelago's release; `null`: none had. */
  version: string | null;
  /** The last check was asked with locks. */
  usesLocks: boolean;
  gameVersions: GameVersions[];
  /** The older version picked for a game, by its hash. */
  olderPicked: ReadonlyMap<string, string>;
}

export interface NewSessionForm extends FormState {
  yamlCount: number;
  seedToken: string | null;
  /** The check's request. */
  inspectBody(): string;
  /** With the YAMLs `json` added, ones of the same name replaced; `null`: together they are too large. */
  withPicked(json: string): NewSessionForm | null;
  /** Without YAML `file` (`null`: every one). */
  withoutYaml(file: string | null): NewSessionForm;
  /** With the check's answer; `again`: its YAMLs are to be checked again. `null`: it isn't one. */
  withInspected(json: string): { form: NewSessionForm; again: boolean } | null;
  withInspectFailed(message: string): NewSessionForm;
  seedChecking(): NewSessionForm;
  /** With the gateway's answer about the seed of `file`; `null`: it isn't one. */
  withSeed(json: string, file: string): NewSessionForm | null;
  withSeedRefused(message: string, detail: string | null): NewSessionForm;
  withoutSeed(): NewSessionForm;
  withUsers(slot: string, ids: string[]): NewSessionForm;
  /** Hosted, it is open to all at first. */
  withHosted(slot: string, yes: boolean): NewSessionForm;
  withOpen(slot: string, yes: boolean): NewSessionForm;
  withDirect(slot: string, yes: boolean): NewSessionForm;
  withInvited(user: UserRef): NewSessionForm;
  withLocks(on: boolean): NewSessionForm;
  withChoice(slot: string, lock: string): NewSessionForm;
  withOpenCount(count: number): NewSessionForm;
  /** In SyncLock `number` (`null`: in none). */
  withSync(slot: string, number: number | null): NewSessionForm;
  /** Its own number of keys (`3`, `1-3`; `null`: the session's). */
  withKeys(slot: string, keys: string | null): NewSessionForm;
  /** An option by its key: a check box (also `plando:<module>`), a number (kept in its range), a dropdown. */
  withCheck(key: string, on: boolean): NewSessionForm;
  withNumber(key: string, value: number): NewSessionForm;
  withSelect(key: string, value: string): NewSessionForm;
  withHintMode(mode: HintMode): NewSessionForm;
  withVersion(version: string): NewSessionForm;
  withUsesLocks(locks: boolean): NewSessionForm;
  /** `game` with its older version `hash` (`null`: the newest). */
  withGameVersion(game: string, hash: string | null): NewSessionForm;
  /** With a draft's slots as its YAMLs, their players and the accounts these are. */
  withDraft(yamls: Yaml[], users: ReadonlyMap<string, string[]>, accounts: UserRef[]): NewSessionForm;
  /** With a draft's settings (`draftSettings`); what isn't any leaves the form as it is. */
  withDraftSettings(settings: unknown): NewSessionForm;
  draftSettings(): string;
  /** The request that creates session `id`. */
  createBody(id: string): string;
  /** The request that generates a draft as it was at `revision`. */
  draftBody(revision: number): string;
}

/** A new form, the newest release picked. */
export function newSessionForm(overview: AdminOverview | null): NewSessionForm {
  return formOf({
    together: false,
    yamls: [],
    seed: null,
    seedFile: '',
    worlds: [],
    problems: [],
    refused: [],
    users: new Map(),
    hosted: new Set(),
    direct: new Set(),
    openToAll: new Set(),
    invited: [],
    locksOn: false,
    sync: new Map(),
    slotKeys: new Map(),
    choices: new Map(),
    openCount: null,
    options: OPTIONS,
    version: overview?.data.apVersions[0] ?? null,
    usesLocks: false,
    gameVersions: [],
    olderPicked: new Map(),
  });
}

function formOf(state: FormState): NewSessionForm {
  const { yamls, options, version, usesLocks } = state;
  const change = (next: Partial<FormState>) => formOf({ ...state, ...next });
  const option = (next: Partial<Options>) => change({ options: { ...options, ...next } });
  return {
    ...state,
    yamlCount: yamls.length,
    seedToken: state.seed?.token ?? null,
    inspectBody: () => body({ yamls, apVersion: version, locks: usesLocks }),
    withPicked(json) {
      const files = decode(list(yaml), json);
      if (!files) return null;
      const all = [...yamls.filter(({ fileName }) => files.every((file) => file.fileName !== fileName)), ...files];
      const request = body({ yamls: all, apVersion: version, locks: false });
      if (new TextEncoder().encode(request).length > LIMITS.yamlBytes) return null;
      // Of two picked with one name the last
      const last = all.filter(({ fileName }, i) => all.findLastIndex((file) => file.fileName === fileName) === i);
      return change({ yamls: last, refused: [] });
    },
    withoutYaml(file) {
      const left = file === null ? [] : yamls.filter(({ fileName }) => fileName !== file);
      if (left.length > 0) return change({ yamls: left });
      return change({ yamls: [], worlds: [], problems: [], gameVersions: [], ...NO_PLAYERS });
    },
    withInspected(json) {
      const answer = decode(inspected, json);
      if (!answer) return null;
      const { worlds, problems, invalid, versions } = answer;
      if (invalid.length === 0) {
        return { form: change({ worlds, problems, gameVersions: versions }), again: false };
      }
      const left = yamls.filter(({ fileName }) => !invalid.includes(fileName));
      const why = problems.filter(({ args: { file } }) => file !== undefined && invalid.includes(file));
      const next = { yamls: left, refused: [...state.refused, ...why] };
      if (left.length > 0) return { form: change(next), again: true };
      return { form: change({ ...next, worlds: [], problems: [], gameVersions: [] }), again: false };
    },
    withInspectFailed: (message) => change({ problems: [failure(message)] }),
    seedChecking: () => change({ refused: [], problems: [] }),
    withSeed(json, file) {
      const seed = decode(seedInfo, json);
      if (!seed) return null;
      const worlds = seed.slots.map(({ name, game }) => ({ fileName: file, name, game }));
      return change({ seed, seedFile: file, version: seed.release, worlds, hosted: new Set(), ...NO_PLAYERS });
    },
    withSeedRefused: (message, detail) =>
      change({ problems: [failure(detail === null ? message : `${message}: ${detail}`)] }),
    withoutSeed: () =>
      change({ seed: null, worlds: [], problems: [], hosted: new Set(), ...NO_PLAYERS, choices: state.choices }),
    withUsers: (slot, ids) => change({ users: new Map(state.users).set(slot, ids) }),
    withHosted: (slot, yes) =>
      change({
        hosted: switched(state.hosted, slot, yes),
        openToAll: switched(state.openToAll, slot, yes),
        ...(yes ? { users: new Map(state.users).set(slot, []) } : { direct: switched(state.direct, slot, false) }),
      }),
    withOpen: (slot, yes) => change({ openToAll: switched(state.openToAll, slot, yes) }),
    withDirect: (slot, yes) => change({ direct: switched(state.direct, slot, yes) }),
    withInvited(user) {
      const known = state.invited.some(({ id }) => id === user.id);
      return known ? formOf(state) : change({ invited: [...state.invited, user] });
    },
    withLocks: (locksOn) => change({ locksOn }),
    withChoice: (slot, lock) => change({ choices: new Map(state.choices).set(slot, lock as LockChoice) }),
    withOpenCount: (openCount) => change({ openCount }),
    withSync: (slot, number) => change({ sync: syncsOf({ ...state, sync: put(state.sync, slot, number) }) }),
    withKeys: (slot, keys) => change({ slotKeys: put(state.slotKeys, slot, keys) }),
    withCheck(key, on) {
      const module = PLANDO_MODULES.find((one) => key === `plando:${one}`);
      if (!module) return key in options ? option({ [key]: on }) : formOf(state);
      const modules = switched(new Set(options.plando), module, on);
      return option({ plando: [...modules] });
    },
    withNumber(key, value) {
      switch (key) {
        case 'keysMin': {
          const keysMin = within(value, 1, MOST_KEYS);
          return option({ keysMin, keysMax: Math.max(options.keysMax, keysMin) });
        }
        case 'keysMax':
          return option({ keysMax: within(value, options.keysMin, MOST_KEYS) });
        case 'hintPicks':
          return option({ hintPicks: within(value, 1, MOST_PICKS) });
        case 'locksProgressionBalancing':
          return option({ locksProgressionBalancing: within(value, 0, 99) });
        default:
          return key in options ? option({ [key]: value }) : formOf(state);
      }
    },
    withSelect: (key, value) => (key in options ? option({ [key]: value }) : formOf(state)),
    withHintMode: (mode) =>
      option({
        pointHints: mode === 'points',
        hintPicks: mode === 'picks' ? options.hintPicks || FIRST_PICKS : 0,
      }),
    withVersion: (next) => change({ version: next }),
    withUsesLocks: (locks) => change({ usesLocks: locks }),
    withGameVersion: (game, hash) => change({ olderPicked: put(state.olderPicked, game, hash) }),
    withDraft: (yamls, users, accounts) => change({ together: true, yamls, users, invited: accounts }),
    withDraftSettings(given) {
      const settings = decode(draftSettings, JSON.stringify(given));
      if (!settings) return formOf(state);
      const { hosted, direct, openToAll, sync, slotKeys, choices, olderPicked, options: set, ...rest } = settings;
      return change({
        ...rest,
        hosted: new Set(hosted),
        direct: new Set(direct),
        openToAll: new Set(openToAll),
        sync: new Map(Object.entries(sync)),
        slotKeys: new Map(Object.entries(slotKeys)),
        choices: new Map(Object.entries(choices)),
        olderPicked: new Map(Object.entries(olderPicked)),
        options: optionsFrom(set),
        // A release gone meanwhile: the one picked now
        version: rest.version ?? version,
      });
    },
    draftSettings: () =>
      body({
        hosted: [...state.hosted],
        direct: [...state.direct],
        openToAll: [...state.openToAll],
        locksOn: state.locksOn,
        sync: Object.fromEntries(state.sync),
        slotKeys: Object.fromEntries(state.slotKeys),
        choices: Object.fromEntries(state.choices),
        openCount: state.openCount,
        options,
        version,
        olderPicked: Object.fromEntries(state.olderPicked),
      }),
    createBody: (id) => body({ id, ...sessionOf(state) }),
    draftBody(revision) {
      const { yamls: _slots, seed: _none, ...session } = sessionOf(state);
      return body({ revision, ...session });
    },
  };
}

/** Other slots: their players and locks start again. */
const NO_PLAYERS = {
  users: new Map<string, string[]>(),
  choices: new Map<string, LockChoice>(),
  sync: new Map<string, number>(),
  slotKeys: new Map<string, string>(),
};

const failure = (message: string): ApiError => ({ message, code: null, args: {}, detail: null });
const within = (value: number, least: number, most: number) => Math.min(Math.max(value, least), most);

function switched<T extends string>(set: ReadonlySet<T>, slot: T, on: boolean): Set<T> {
  const next = new Set(set);
  if (on) next.add(slot);
  else next.delete(slot);
  return next;
}

function put<T>(map: ReadonlyMap<string, T>, slot: string, value: T | null): Map<string, T> {
  const next = new Map(map);
  if (value === null) next.delete(slot);
  else next.set(slot, value);
  return next;
}

/** The SyncLocks of the slots there are, closed up. */
function syncsOf(form: FormState): SyncLocks {
  const names = new Set(usableWorlds(form).map(({ name }) => name));
  return closedUp(new Map([...form.sync].filter(([slot]) => names.has(slot))));
}

/** The games the release has no APWorld for. */
export function missingGames({ problems }: FormState): Set<string> {
  return new Set(problems.flatMap(({ code, args }) => (code === 'NO_APWORLD' && args.game ? [args.game] : [])));
}

/** The games of a world: a YAML may leave its game to chance. */
export const gamesOf = ({ game }: World) => game.split(' / ');

/** The YAMLs with such a game: no slots yet, checked again by themselves meanwhile. */
export function waitingFiles(form: FormState): Set<string> {
  const missing = missingGames(form);
  const waiting = form.worlds.filter((one) => gamesOf(one).some((game) => missing.has(game)));
  return new Set(waiting.map(({ fileName }) => fileName));
}

/** The slots of the others. */
export function usableWorlds(form: FormState): World[] {
  const waiting = waitingFiles(form);
  return form.worlds.filter(({ fileName }) => !waiting.has(fileName));
}

/** The older version picked for a game, while it is still kept; `null`: the newest. */
export function pickedVersion(form: FormState, { game, older }: GameVersions): string | null {
  const hash = form.olderPicked.get(game);
  return older.find((one) => one.hash === hash)?.hash ?? null;
}

/** The locks as the form is set. */
export interface LockPlan {
  /** There can be locks: more than one slot, no seed from elsewhere. */
  lockable: boolean;
  /** They are on. */
  on: boolean;
  syncs: SyncLocks;
  /** Each other slot's switch as it shows: left to chance with its outcome settled by the others, that outcome. */
  choices: ReadonlyMap<string, LockChoice>;
  /** Locked for sure, the SyncLocks' slots aside. */
  locked: ReadonlySet<string>;
  /** How many slots start open at least; `null`: none is left to chance, or none can be locked. */
  bar: Bar | null;
  /** The bar's number. */
  shown: number | null;
  /** Another slot can be locked: one more can still start open. */
  canLock: boolean;
  /** Someone can start, and no SyncLock has a single slot. */
  possible: boolean;
  /** The SyncLocks with a single slot. */
  lonely: number[];
  /** The session would use locks at all. */
  used: boolean;
}

export function lockPlan(form: FormState): LockPlan {
  const worlds = usableWorlds(form);
  const lockable = worlds.length > 1 && form.seed === null;
  const on = lockable && form.locksOn;
  const syncs: SyncLocks = on ? syncsOf(form) : new Map();
  const names = worlds.map(({ name }) => name).filter((name) => !syncs.has(name));
  const chosen = new Map(names.map((name) => [name, form.choices.get(name) ?? 'random']));
  const choices = on ? settled(chosen, syncs.size) : chosen;
  const { random, open, bar } = barOf(choices, syncs.size);
  const locked = new Set(on ? names.filter((name) => choices.get(name) === 'locked') : []);
  const barThere = on && bar !== null && bar.first <= bar.last ? bar : null;
  const lonely = lonelySyncs(syncs);
  return {
    lockable,
    on,
    syncs,
    choices,
    locked,
    bar: barThere,
    shown: barThere && openShown(form.openCount, worlds.length, barThere),
    canLock: names.length - locked.size > 1,
    possible: !on || (open + random > 0 && (bar === null || barThere !== null) && lonely.length === 0),
    lonely,
    used: on && (random > 0 || locked.size > 0 || syncs.size > 0),
  };
}

/** How many of the switches are left to chance or open, and the bar they give (`syncs` slots are locked besides). */
function barOf(choices: LockPlan['choices'], syncs: number) {
  const count = (choice: LockChoice) => [...choices.values()].filter((one) => one === choice).length;
  const [random, open] = [count('random'), count('open')];
  return { random, open, bar: openBar(random, open, count('locked') + syncs) };
}

/** Where the bar leaves a single number, chance has nothing to decide: of two slots, one open, the other is locked. */
function settled(choices: LockPlan['choices'], syncs: number): LockPlan['choices'] {
  const { random, open, bar } = barOf(choices, syncs);
  if (!bar || bar.first !== bar.last) return choices;
  let outcome: LockChoice = 'random';
  if (bar.last === open) outcome = 'locked';
  else if (bar.first === open + random) outcome = 'open';
  return new Map([...choices].map(([name, choice]) => [name, choice === 'random' ? outcome : choice]));
}

const names = or(list(string), []);
const draftSettings = object({
  hosted: names,
  direct: names,
  openToAll: names,
  locksOn: or(boolean, false),
  sync: or(record(integer), {}),
  slotKeys: or(record(string), {}),
  choices: or(record(oneOf(['open', 'random', 'locked'])), {}),
  openCount: nullable(integer),
  options: or(record((value): unknown => value), {}),
  version: nullable(string),
  olderPicked: or(record(string), {}),
});

/** The options set, of each kind as it must be; the others as at first. */
function optionsFrom(set: Record<string, unknown>): Options {
  const kept = Object.entries(OPTIONS).map(([key, first]) => {
    const value = set[key];
    if (key === 'plando') {
      return [key, Array.isArray(value) ? PLANDO_MODULES.filter((module) => value.includes(module)) : first];
    }
    return [key, typeof value === typeof first && !Array.isArray(value) ? value : first];
  });
  return Object.fromEntries(kept) as Options;
}

function sessionOf(form: FormState) {
  const { seed, yamls, users, hosted, direct, openToAll, slotKeys, options, version } = form;
  const plan = lockPlan(form);
  const waiting = waitingFiles(form);
  const worlds = usableWorlds(form).map(({ name }) => {
    const syncLock = plan.syncs.get(name) ?? null;
    const locked = plan.locked.has(name);
    const open = openToAll.has(name);
    return {
      name,
      users: [],
      userIds: open ? [] : (users.get(name) ?? []),
      locked,
      random: plan.on && plan.choices.get(name) === 'random',
      syncLock,
      keys: locked || syncLock !== null ? keyRange(slotKeys.get(name)) : null,
      hosted: hosted.has(name),
      direct: hosted.has(name) && direct.has(name),
      open,
    };
  });
  const lockOptions = plan.used ? {} : { earlyKeys: false, openByChance: false };
  return {
    yamls: seed ? [] : yamls.filter(({ fileName }) => !waiting.has(fileName)),
    worlds,
    options: { ...options, ...lockOptions, openSlots: plan.shown },
    apVersion: version,
    versions: Object.fromEntries(
      form.gameVersions.flatMap((one) => {
        const hash = pickedVersion(form, one);
        return hash === null ? [] : [[one.game, hash]];
      }),
    ),
    seed: seed?.token ?? null,
  };
}

/** `3`, `1-3` as the server takes it. */
function keyRange(keys: string | undefined): { min: number; max: number } | null {
  if (keys === undefined) return null;
  const [min, max = min] = keys.split('-').map(Number) as [number, number?];
  return { min, max };
}

/** Before YAML `file` is removed (`null`: all `count` of them). */
export function removeQuestion(t: Texts, file: string | null, count: number): Question {
  const s = t.sessionAdmin;
  return question(file === null ? s.removeAll(count) : s.removeFile(file), t.apworlds.yesRemove);
}

/** Before a slot is made hosted: its players are removed. */
export function hostedQuestion({ sessionAdmin: s }: Texts): Question {
  return question(s.hostedQuestion, s.yesHosted, false);
}

/** `files` weren't added: with the others they are more than a session takes. */
export function yamlsTooLarge(t: Texts, files: string[]): string {
  return t.sessionAdmin.yamlsTooLarge(files.join(', '), t.fileSize(LIMITS.yamlBytes));
}

/** A seed from elsewhere, uploaded for release `version`. */
export function seedBody(fileName: string, base64: string, version: string | null): string {
  return body({ fileName, base64, apVersion: version });
}

/** `DELETE`: the uploaded seed is forgotten. */
export function seedPath(token: string): string {
  return `${LIMITS.seedPath}/${pathSegment(token)}`;
}
