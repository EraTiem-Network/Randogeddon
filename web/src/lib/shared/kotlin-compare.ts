// While shared moves to TypeScript: what compares the app's answers with the Kotlin library's own, called with the same.
// Goes with the Kotlin modules.
import * as kotlin from '@randogeddon/shared';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { expect } from 'vitest';
import * as app from '../shared.ts';
import { LANGUAGES } from './language.ts';

type Fn = (...args: unknown[]) => unknown;
export const theirs = kotlin as unknown as Record<string, Fn>;
export const ours = app as unknown as Record<string, Fn>;

/** Each language's texts, with the Kotlin library's behind them for its own functions. */
export const TEXTS = LANGUAGES.map(
  (lang) => Object.create(kotlin.texts(lang) as object, Object.getOwnPropertyDescriptors(app.texts(lang))) as app.Texts,
);
export const NOW = 1_795_000_000_000;

/** What an object's methods are called with (by their names), for comparing what they say. */
const METHODS: Record<string, unknown[][]> = {
  line: TEXTS.map((t) => [t]),
  rows: TEXTS.flatMap((t) => [
    [t, NOW],
    [t, 0],
  ]),
  tabs: TEXTS.map((t) => [t]),
  playthrough: [[]],
  shown: TEXTS.flatMap((t) =>
    [null, 'Alice', 'Bob', 'nobody'].flatMap((slot) => ['', ' ', 'SWORD ', 'alice', 'none'].map((q) => [t, slot, q])),
  ),
  nothing: TEXTS.flatMap((t) => [
    [t, 'Alice', ' '],
    [t, null, ''],
    [t, 'Alice', ' none '],
  ]),
  connections: TEXTS.map((t) => [t, NOW]),
  path: [['Celeste'], ['Hollow Knight'], ['hollow knight'], ['A Hat in Time']],
  pills: TEXTS.map((t) => [t]),
  facts: TEXTS.flatMap((t) => [
    [t, 2, NOW],
    [t, null, 0],
  ]),
  tryBody: [['0.6.2']],
  name: TEXTS.map((t) => [t]),
  card: TEXTS.flatMap((t) => [
    [t, ['Celeste', 'Hollow Knight'], '0.6.2'],
    [t, [], null],
  ]),
  gameBody: [[''], ['Celeste'], ['Hollow Knight']],
  variantBody: [[''], ['items'], ['other']],
  useBody: [[true], [false]],
  options: TEXTS.map((t) => [t]),
  past: TEXTS.flatMap((t) => [
    [t, true],
    [t, false],
  ]),
  reopenable: [[0], [NOW], [NOW + 1]],
  keepChoice: TEXTS.map((t) => [t]),
  deleteQuestion: TEXTS.map((t) => [t]),
  details: TEXTS.map((t) => [t]),
  sentence: TEXTS.flatMap((t) => [
    [t, 0],
    [t, NOW],
  ]),
  slots: TEXTS.map((t) => [t]),
  controls: TEXTS.flatMap((t) => [
    [t, 0, true],
    [t, NOW, false],
  ]),
  level: TEXTS.map((t) => [t]),
  retry: [['manage'], ['support']],
  logSlots: [[true], [false]],
  newestFirst: [[]],
};

/** Kotlin's classes that show nothing of what they hold. */
const OPAQUE = [kotlin.ProgressJs, kotlin.MinecraftLogsJs] as unknown as (new () => object)[];

/** The members a Kotlin object shows: its values (`x_1` is the compiler's) and its methods. */
function members(value: object): string[] {
  const values = [...Object.keys(value), ...getters(Object.getPrototypeOf(value) as object)];
  return [
    ...values.filter((name) => !/_\d+$/.test(name)),
    ...Object.keys(METHODS).filter((name) => isMethod(value, name)),
  ];
}

function getters(type: object): string[] {
  return Object.entries(Object.getOwnPropertyDescriptors(type)).flatMap(([name, { get }]) =>
    get && name !== '__proto__' ? [name] : [],
  );
}

/** `theirs[name]` and `ours[name]`, each called with its own side's objects, say the same. */
export function sameOf(name: string, theirArgs: unknown[], ourArgs: unknown[], said = ''): void {
  const [a, b] = both(theirs[name]!(...theirArgs), ours[name]!(...ourArgs));
  expect(b, `${name} ${said}`).toEqual(a);
}

function isMethod(value: object, name: string): boolean {
  return typeof (value as Record<string, unknown>)[name] === 'function';
}

/** `theirValue` as plain data, and `ourValue` as far as Kotlin's has it. */
export function both(theirValue: unknown, ourValue: unknown): [unknown, unknown] {
  if (Array.isArray(theirValue) && Array.isArray(ourValue)) {
    if (theirValue.length !== ourValue.length) return [`${theirValue.length} of them`, `${ourValue.length} of them`];
    const pairs = theirValue.map((one, i) => both(one, ourValue[i]));
    return [pairs.map(([a]) => a), pairs.map(([, b]) => b)];
  }
  if (typeof theirValue !== 'object' || theirValue === null) return [theirValue ?? null, ourValue ?? null];
  if (typeof ourValue !== 'object' || ourValue === null) return ['something', ourValue ?? null];
  const result: [Record<string, unknown>, Record<string, unknown>] = [{}, {}];
  const names = members(theirValue);
  if (!OPAQUE.some((type) => theirValue instanceof type)) expect(names.length, 'members').toBeGreaterThan(0);
  for (const name of names) {
    let [a, b] = [theirValue, ourValue].map((value) => (value as Record<string, unknown>)[name]);
    // A slot as saved: Kotlin's has what the panel doesn't show, too
    if (name === 'key' && `${a}`.startsWith('{'))
      [a, b] = [a, b].map((key) => JSON.parse(key as string).name as unknown);
    if (typeof a === 'function' && typeof b === 'function') {
      METHODS[name]?.forEach((args, i) => {
        [result[0][`${name} ${i}`], result[1][`${name} ${i}`]] = both(
          a.apply(theirValue, args),
          b.apply(ourValue, args),
        );
      });
    } else {
      [result[0][name], result[1][name]] = both(a, b);
    }
  }
  return result;
}

export function same(name: string, ...args: unknown[]): void {
  const [a, b] = both(theirs[name]!(...args), ours[name]!(...args));
  const said = args.map((arg) => (typeof arg === 'object' ? '…' : JSON.stringify(arg)));
  expect(b, `${name}(${said.join(', ')})`).toEqual(a);
}

/** Every combination of each argument's values. */
export function each(name: string, ...values: unknown[][]): void {
  const calls = values.reduce<unknown[][]>((all, one) => all.flatMap((args) => one.map((arg) => [...args, arg])), [[]]);
  for (const args of calls) same(name, ...args);
}

export function fixture(name: string): string {
  return readFileSync(fileURLToPath(new URL(`../../../e2e/fixtures/${name}.json`, import.meta.url)), 'utf8');
}

/** `value` with one field at a time missing, `null` or of another kind, at any depth. */
export function* spoilt(value: unknown): Generator<unknown> {
  if (Array.isArray(value)) {
    for (let i = 0; i < Math.min(value.length, 6); i++) for (const one of spoilt(value[i])) yield value.with(i, one);
    return;
  }
  if (typeof value !== 'object' || value === null) return;
  for (const [name, field] of Object.entries(value)) {
    const { [name]: _, ...without } = value as Record<string, unknown>;
    yield without;
    for (const other of [null, typeof field === 'number' ? 1.5 : 7, 'no such code', true, [], {}]) {
      yield { ...value, [name]: other };
    }
    for (const one of spoilt(field)) yield { ...value, [name]: one };
  }
  yield { ...value, added: 'by a newer server' };
}

/** The same but for the last bits of its numbers, also those in an SVG path: Kotlin's `Float` has fewer. */
export function near(a: unknown, b: unknown): boolean {
  if (typeof a === 'number' && typeof b === 'number') return Math.abs(a - b) <= 2e-3 + 1e-6 * Math.abs(a) || a === b;
  if (typeof a === 'string' && typeof b === 'string') {
    if (a === b || !/^M-?\d/.test(a)) return a === b;
    const [x, y] = [a, b].map((path) => ({
      shape: path.replace(/-?\d+(\.\d+)?/g, '#'),
      numbers: (path.match(/-?\d+(\.\d+)?/g) ?? []).map(Number),
    }));
    return x!.shape === y!.shape && x!.numbers.every((n, i) => Math.abs(n - y!.numbers[i]!) < 0.011);
  }
  if (typeof a !== 'object' || typeof b !== 'object' || a === null || b === null) return a === b;
  const [names, others] = [Object.keys(a), Object.keys(b)];
  return names.length === others.length && names.every((name) => near((a as Any)[name], (b as Any)[name]));
}
type Any = Record<string, unknown>;

/** What one side made and what the other did: given to a function, each side has its own. */
export class Two {
  constructor(
    readonly theirs: unknown,
    readonly ours: unknown,
  ) {}
}
export const NONE = new Two(null, null);

type Side = 'theirs' | 'ours';
export type Methods = Record<string, (...args: unknown[]) => unknown>;
export const of = (args: unknown[], side: Side) => args.map((arg) => (arg instanceof Two ? arg[side] : arg));

export function compared(a: unknown, b: unknown, said: string): Two {
  const [x, y] = both(a, b);
  if (!near(x, y)) expect(y, said).toEqual(x);
  return new Two(a ?? null, b ?? null);
}

export const worded = (args: unknown[]) =>
  args.map((arg) =>
    arg instanceof Two || (typeof arg === 'object' && !Array.isArray(arg)) ? '…' : `${arg}`.slice(0, 300),
  );

/** Both sides' `name`, saying the same. */
export function say(name: string, ...args: unknown[]): Two {
  const said = `${name}(${worded(args).join(', ')})`;
  return compared(theirs[name]!(...of(args, 'theirs')), ours[name]!(...of(args, 'ours')), said);
}

/** The same method of both. */
export function call(on: Two, name: string, ...args: unknown[]): Two {
  const a = (on.theirs as Methods)[name]!(...of(args, 'theirs'));
  const b = (on.ours as Methods)[name]!(...of(args, 'ours'));
  return compared(a, b, `.${name}(${worded(args).join(', ')})`);
}

/** `json` as both read it, which they do. */
export function read(name: string, json: unknown, ...before: unknown[]): Two {
  const two = say(name, ...before, JSON.stringify(json));
  expect(two.theirs, name).not.toBeNull();
  return two;
}

