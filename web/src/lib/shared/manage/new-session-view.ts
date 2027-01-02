// What a new session's page shows: its head, and the form's steps
import { PLANDO_MODULES } from '../codes.ts';
import { hue } from '../colours.ts';
import { initials } from '../game-chips.ts';
import type { UserRef } from '../option.ts';
import { word } from '../refusals.ts';
import type { Texts } from '../texts/index.ts';
import { KEY_CHOICES, offeredSyncs } from './locks.ts';
import {
  type FormState,
  gamesOf,
  type GameVersions,
  HINT_MODES,
  hintModeOf,
  type HintMode,
  type LockChoice,
  type LockPlan,
  lockPlan,
  missingGames,
  type NewSessionForm,
  type Options,
  pickedVersion,
  usableWorlds,
  waitingFiles,
  type World,
} from './new-session.ts';
import type { AdminOverview } from './overview.ts';
import { withInvited } from './session.ts';
import { playedLine, type SlotChip, slotPlayers } from './slots.ts';

/** The game whose hosted server can run here. */
const MINECRAFT_DIG = 'Minecraft Dig';

/** The page's head. */
export interface NewSessionHead {
  subtitle: string;
  /** Every game server is in use. */
  full: boolean;
  /** The user has as many running sessions as they may. */
  atLimit: boolean;
  mayCreate: string | null;
  /** A free ID to start with. */
  suggested: string;
}

export function newSessionHead({ sessionAdmin: s }: Texts, overview: AdminOverview | null): NewSessionHead {
  if (!overview) return { subtitle: '…', full: false, atLimit: false, mayCreate: null, suggested: '' };
  const { capacity, inUse, left, suggestedId } = overview.data;
  return {
    subtitle: s.newSessionSubtitle(capacity),
    full: capacity > 0 && inUse >= capacity,
    atLimit: left === 0,
    mayCreate: left !== null && left > 0 ? s.mayCreate(left) : null,
    suggested: suggestedId,
  };
}

/** A check box (`withCheck`), a number (`withNumber`), a dropdown (`withSelect`) of the options, by its `key`. */
export interface CheckView {
  key: string;
  label: string;
  checked: boolean;
  tip: string | null;
}
export interface NumberView {
  key: string;
  label: string;
  value: number;
  tip: string | null;
}
export interface SelectView {
  key: string;
  label: string;
  tip: string;
  /** What each choice means, in the tip. */
  meanings: { name: string; meaning: string }[];
  choices: string[];
  value: string;
}

/** The bar of how many slots start open; no slider: chance picks the number, or there is only one. */
export interface OpenBarView {
  first: number;
  last: number;
  value: number;
  slider: boolean;
  text: string;
}

/** A slot of the form. */
export interface SlotRow {
  name: string;
  game: string;
  initials: string;
  hue: string;
  line: string;
  chips: SlotChip[];
  /** Its players are its draft's: not changed here. */
  owned: boolean;
  choices: UserRef[];
  placeholder: string;
  open: boolean;
  hosted: boolean;
  /** Its Minecraft server runs here; `null`: not offered. */
  direct: boolean | null;
  notes: string[];
  /** Its lock's switch, and whether it can be locked; `null`: none. */
  lock: { choice: LockChoice; lockAllowed: boolean } | null;
  /** The locks are on: its SyncLock, and its own keys where it is locked (`keyChoices`). */
  extras: boolean;
  syncs: { value: number | null; label: string }[];
  sync: number | null;
  keyChoices: { value: string | null; label: string }[] | null;
  keys: string | null;
}

export interface NewSessionView {
  /** The first step: the YAMLs, or the seed from elsewhere; `null`: a draft's slots are there. */
  step: string | null;
  addYamls: boolean;
  clearAll: boolean;
  useSeed: boolean;
  seed: { file: string; found: string; notes: string; noSpoiler: string | null } | null;
  chips: { fileName: string; games: string | null; remove: string }[];
  refused: string[];
  problems: string[];
  /** The YAMLs that wait for an APWorld (`waiting`: checked again meanwhile). */
  missing: string | null;
  waiting: boolean;
  /** Empty: nothing below it yet. */
  slots: SlotRow[];
  locks: CheckView | null;
  bar: OpenBarView | null;
  byChance: CheckView | null;
  lonely: string[];
  /** The locks' own options; none without locks. */
  lockNumbers: NumberView[];
  lockChecks: CheckView[];
  accessibility: SelectView | null;
  /** How hints are got, and why that can't be (`null`: it can). */
  hintMode: {
    label: string;
    tip: string;
    meanings: SelectView['meanings'];
    options: { value: HintMode; label: string }[];
    value: HintMode;
  };
  hintProblem: string | null;
  hintNumbers: NumberView[];
  hintChecks: CheckView[];
  /** Release, collect, remaining. */
  selects: SelectView[];
  /** The releases to pick from; `null`: only the one of `versionLabel`. */
  versions: string[] | null;
  versionLabel: string | null;
  versionTip: string;
  /** The games whose APWorld has older versions, each with its versions (`null`: the newest). */
  gameVersions: { game: string; options: { value: string | null; label: string }[]; picked: string | null }[];
  plando: CheckView[];
  generation: CheckView[];
  noRelease: string | null;
  unplayed: string | null;
  generate: string;
  canGenerate: boolean;
  /** The session would use locks: the YAMLs are checked again when that changes. */
  usesLocks: boolean;
  summaries: OptionSummaries;
}

/** What is set of each group of options, in a line: its folded row's. */
export interface OptionSummaries {
  slots: string;
  hints: string;
  release: string;
  generation: string;
}

/** `ready`: the ID is fine and a session may be created now. */
export function newSessionView(
  t: Texts,
  form: NewSessionForm,
  overview: AdminOverview | null,
  administrator: boolean,
  ready: boolean,
): NewSessionView {
  const s = t.sessionAdmin;
  const { together, seed, yamls, options, version, users, hosted, openToAll } = form;
  const { apVersions = [], people = [] } = overview?.data ?? {};
  const known = withInvited(people, form.invited);
  const plan = lockPlan(form);
  const usable = usableWorlds(form);
  const missing = missingLine(t, form, administrator);
  const problems = form.problems.filter(({ code }) => code !== 'NO_APWORLD');
  const unplayed = usable
    .map(({ name }) => name)
    .filter((name) => !hosted.has(name) && !openToAll.has(name) && !users.get(name)?.length);
  // The players' own hints are read from the spoiler log
  const noSpoiler = options.hintPicks > 0 && (seed ? !seed.spoiler : options.race);
  const pickVersion = apVersions.length > 1 && !seed;
  return {
    step: together ? null : seed ? s.stepSeed : s.stepYamls,
    addYamls: !seed && !together,
    clearAll: yamls.length > 0 && !together,
    useSeed: administrator && !together && yamls.length === 0 && !seed,
    seed: seed && {
      file: form.seedFile,
      found: s.seedFound(seed.seedName, seed.generatedWith, seed.slots.length, seed.files),
      notes: s.seedNotes,
      noSpoiler: seed.spoiler ? null : s.seedNoSpoiler,
    },
    chips: (together ? [] : yamls).map(({ fileName }) => {
      const games = new Set(form.worlds.filter((one) => one.fileName === fileName).map(({ game }) => game));
      return { fileName, games: games.size > 0 ? [...games].join(', ') : null, remove: s.removeItem(fileName) };
    }),
    refused: form.refused.map((error) => s.notAdded(word(t, error))),
    problems: problems.map((error) => word(t, error)),
    missing,
    waiting: missing !== null,
    slots: usable.map((one) => slotRow(t, form, plan, known, administrator, one)),
    ...locksView(t, form, plan, usable.length),
    ...optionsView(t, options, plan.used),
    versions: pickVersion ? apVersions : null,
    versionLabel: pickVersion || version === null ? null : s.archipelagoVersion(version),
    versionTip: t.tips.releaseVersion,
    gameVersions: seed
      ? []
      : form.gameVersions.map((one) => ({
          game: one.game,
          options: versionOptions(t, one),
          picked: pickedVersion(form, one),
        })),
    ...(seed ? { plando: [], generation: [] } : generationView(t, options)),
    noRelease: apVersions.length === 0 ? t.apworlds.noRelease : null,
    unplayed: unplayed.length > 0 ? s.slotsWithoutPlayer(unplayed.join(', ')) : null,
    generate: seed ? s.startWithSeed : s.generateAndStart,
    canGenerate:
      ready && usable.length > 0 && problems.length === 0 && apVersions.length > 0 && plan.possible &&
      unplayed.length === 0 && !noSpoiler,
    usesLocks: plan.used,
    hintProblem: noSpoiler ? s.hintPicksNeedSpoiler : null,
    summaries: summaries(t, form, plan, usable.length),
  };
}

function summaries(t: Texts, form: FormState, plan: LockPlan, slots: number): OptionSummaries {
  const s = t.sessionAdmin;
  const { options, seed, version } = form;
  const line = (...parts: (string | false | null)[]) => parts.filter(Boolean).join(' · ');
  const { bar } = locksView(t, form, plan, slots);
  const mode = hintModeOf(options);
  const older = seed ? 0 : form.gameVersions.filter((one) => pickedVersion(form, one) !== null).length;
  const modules = PLANDO_MODULES.filter((one) => options.plando.includes(one)).map((one) => s.plandoModule(one));
  return {
    slots: line(
      s.summarySlots(slots),
      !plan.on ? s.summaryNoLocks : bar ? s.summaryLocksOpen(bar.text) : s.summaryLocks,
    ),
    hints: line(
      s.hintModes[mode],
      mode === 'points' && s.summaryHintCost(options.hintCost, options.locationCheckPoints),
      mode === 'picks' && s.summaryHintPicks(options.hintPicks),
      options.autoHints && s.automaticHintsCheck,
      options.cheatHints && s.cheatHints,
    ),
    release: line(
      `${s.release} ${options.releaseMode}`,
      `${s.collect} ${options.collectMode}`,
      `${s.remaining} ${options.remainingMode}`,
    ),
    generation: line(
      version !== null && s.archipelagoVersion(version),
      older > 0 && s.summaryOlder(older),
      !seed && (modules.length > 0 ? `${s.plando}: ${modules.join(', ')}` : s.summaryNoPlando),
      !seed && options.skipBalancing && s.skipBalancing,
      !seed && options.race && s.raceMode,
    ),
  };
}

/** Two APWorlds may name the same version, or none: told apart by their hash. */
function versionOptions({ sessionAdmin: s }: Texts, { newest, older }: GameVersions) {
  const named = (version: string | null) => [newest, ...older.map((one) => one.version)].filter((one) => one === version);
  return [
    { value: null, label: s.newestVersion(newest) },
    ...older.map(({ hash, version }) => ({
      value: hash,
      label: version !== null && named(version).length === 1 ? version : `${version ?? '?'} (${hash.slice(0, 7)})`,
    })),
  ];
}

function missingLine({ sessionAdmin: s }: Texts, form: FormState, administrator: boolean): string | null {
  const missing = missingGames(form);
  const files = [...waitingFiles(form)].map((file) => {
    const games = form.worlds.filter(({ fileName }) => fileName === file).flatMap(gamesOf);
    return `${file} (${[...new Set(games.filter((game) => missing.has(game)))].join(', ')})`;
  });
  if (files.length === 0) return null;
  const who = administrator ? s.uploadThem : s.askAdministrator;
  return `${s.missingApworlds(files.join(', '), form.version ?? '')} ${who}`;
}

function slotRow(
  t: Texts,
  form: FormState,
  plan: LockPlan,
  people: UserRef[],
  administrator: boolean,
  { name, game, fileName }: World,
): SlotRow {
  const s = t.sessionAdmin;
  const [open, hosted] = [form.openToAll.has(name), form.hosted.has(name)];
  const locked = plan.locked.has(name);
  const sync = plan.syncs.get(name) ?? null;
  const played = playedLine(t, open, hosted);
  return {
    name,
    game,
    initials: initials(game),
    hue: hue(game),
    line: form.together ? game : `${game} · ${fileName}`,
    owned: form.together,
    ...slotPlayers(t, form.users.get(name) ?? [], people),
    open,
    hosted,
    // The tracker refuses it to anyone else too
    direct: administrator && game === MINECRAFT_DIG ? form.direct.has(name) : null,
    notes: [...(hosted ? [s.hostedLine] : []), ...(played === null ? [] : [played])],
    lock:
      plan.on && sync === null
        ? { choice: plan.choices.get(name) ?? 'open', lockAllowed: locked || plan.canLock }
        : null,
    extras: plan.on,
    syncs: [
      { value: null, label: s.syncLockNone },
      ...offeredSyncs(plan.syncs, name).map((number) => ({ value: number, label: s.syncLockName(number) })),
    ],
    sync,
    keyChoices:
      locked || sync !== null
        ? [
            { value: null, label: s.keysDefault },
            ...KEY_CHOICES.map((keys) => ({ value: keys, label: `${s.keysOfSlot} ${keys}` })),
          ]
        : null,
    keys: form.slotKeys.get(name) ?? null,
  };
}

function locksView(
  { sessionAdmin: s, tips }: Texts,
  { locksOn, options: { openByChance } }: FormState,
  { lockable, bar, shown, lonely }: LockPlan,
  slots: number,
) {
  const range = bar !== null && bar.first < bar.last;
  return {
    locks: lockable ? { key: 'locks', label: s.locks, checked: locksOn, tip: tips.locks } : null,
    bar: bar && shown !== null
      ? {
          ...bar,
          value: shown,
          slider: range && !openByChance,
          text: openByChance ? `${bar.first}–${bar.last}` : s.openOf(shown, slots),
        }
      : null,
    byChance: range
      ? { key: 'openByChance', label: s.openByChance, checked: openByChance, tip: tips.openByChance }
      : null,
    lonely: lonely.map((number) => s.syncLockAlone(number)),
  };
}

const RELEASE_MODES = ['auto', 'enabled', 'disabled', 'goal', 'auto-enabled'];
const REMAINING_MODES = ['enabled', 'disabled', 'goal'];
const ACCESSIBILITY = ['full', 'minimal'];

/** The options by their group; the locks' only with `locks`, the hints' numbers by their mode. */
function optionsView({ sessionAdmin: s, tips }: Texts, options: Options, locks: boolean) {
  type Key<T> = { [K in keyof Options]: Options[K] extends T ? K : never }[keyof Options];
  const check = (key: Key<boolean>, label: string, tip: string) => ({ key, label, checked: options[key], tip });
  const number = (key: Key<number>, label: string, tip: string | null) => ({ key, label, value: options[key], tip });
  const select = (key: Key<string>, label: string, tip: string, choices: string[], meanings: [string, string][]) => ({
    key, label, tip, meanings: meanings.map(([name, meaning]) => ({ name, meaning })), choices, value: options[key],
  });
  return {
    hintMode: {
      label: s.hintMode,
      tip: tips.hintMode,
      meanings: HINT_MODES.map((mode) => ({ name: s.hintModes[mode], meaning: tips.hintModeChoices[mode] })),
      options: HINT_MODES.map((mode) => ({ value: mode, label: s.hintModes[mode] })),
      value: hintModeOf(options),
    },
    hintChecks: [
      check('autoHints', s.automaticHintsCheck, tips.autoHints),
      check('cheatHints', s.cheatHints, tips.cheatHints),
    ],
    lockChecks: locks ? [check('earlyKeys', s.keysEarly, tips.earlyKeys)] : [],
    lockNumbers: locks
      ? [
          number('keysMin', s.keysLeast, tips.keys),
          number('keysMax', s.keysMost, null),
          number('locksProgressionBalancing', s.locksBalancing, tips.locksBalancing),
        ]
      : [],
    accessibility: locks
      ? select('locksAccessibility', s.locksAccessibility, tips.locksAccessibility, ACCESSIBILITY, [])
      : null,
    hintNumbers: options.pointHints
      ? [
          number('hintCost', s.hintCost, tips.hintCost),
          number('locationCheckPoints', s.pointsPerCheck, tips.checkPoints),
        ]
      : options.hintPicks > 0 ? [number('hintPicks', s.hintPicks, tips.hintPicks)]
      : [],
    selects: [
      select('releaseMode', s.release, tips.release, RELEASE_MODES, tips.releaseChoices),
      select('collectMode', s.collect, tips.collect, RELEASE_MODES, tips.collectChoices),
      select('remainingMode', s.remaining, tips.remaining, REMAINING_MODES, tips.remainingChoices),
    ],
  };
}

/** What the YAMLs may plan by hand, and the generation's settings. */
function generationView({ sessionAdmin: s, tips }: Texts, { plando, skipBalancing, race }: Options) {
  return {
    plando: PLANDO_MODULES.map((module) => ({
      key: `plando:${module}`, label: s.plandoModule(module), checked: plando.includes(module), tip: null,
    })),
    generation: [
      { key: 'skipBalancing', label: s.skipBalancing, checked: skipBalancing, tip: tips.skipBalancing },
      { key: 'race', label: s.raceMode, checked: race, tip: tips.raceMode },
    ],
  };
}
