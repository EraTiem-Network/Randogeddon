// A slot's form: its name, its game and the options changed from their defaults; how each option is set, and the player
// YAML it stands for. What the server keeps of it is `SlotForm`
import type { GameGuide, GameOption } from '../games/games.ts';
import { object, record, string, type Decoded } from '../json.ts';
import type { Texts } from '../texts/index.ts';

type Plain = string | number | boolean;
/** An option's value: a choice by its name, a number, a switch, a list, numbers and texts by their names. */
export type OptionValue = Plain | Plain[] | Record<string, Plain>;

/** What a form can hold: nothing nested. */
const fits = (value: unknown): value is OptionValue =>
  isPlain(value) ||
  (typeof value === 'object' && value !== null && (Array.isArray(value) ? value : Object.values(value)).every(isPlain));

const isPlain = (value: unknown): value is Plain => ['string', 'number', 'boolean'].includes(typeof value);

function optionValue(value: unknown): OptionValue {
  if (fits(value)) return value;
  throw new TypeError("No option's value");
}

export const slotForm = object({ name: string, game: string, options: record(optionValue) });
export type SlotForm = Decoded<typeof slotForm>;

/** Made by the session's locks, never anyone's own slot. */
const LOCK_WORLDS = ['Lockageddon', 'World Locks'];
export const canBeSlot = (game: string): boolean => !LOCK_WORLDS.includes(game);

/** Archipelago cuts a longer name. */
export const SLOT_NAME_MAX = 16;

export function slotNameProblem({ together }: Texts, name: string): string | null {
  return name.trim().length > SLOT_NAME_MAX ? together.nameTooLong(SLOT_NAME_MAX) : null;
}

/** The form can be saved: a game, and a name Archipelago takes. */
export function slotFormReady({ name, game }: SlotForm): boolean {
  return game !== '' && name.trim() !== '' && name.trim().length <= SLOT_NAME_MAX;
}

/** What `option` is while nobody changes it. */
export function defaultValue({ kind, default: value }: GameOption): OptionValue {
  if (kind === 'toggle') return value === 'true' || value === true;
  if (fits(value)) return value;
  return kind === 'dict' ? {} : kind === 'set' || kind === 'list' ? [] : '';
}

/** Equal as the YAML has them; a set's order says nothing. */
function same({ kind }: GameOption, one: OptionValue, other: OptionValue): boolean {
  const key = (value: OptionValue): string => {
    if (Array.isArray(value)) return JSON.stringify(kind === 'set' ? [...value].sort() : value);
    return JSON.stringify(typeof value === 'object' ? Object.entries(value).sort() : value);
  };
  return key(one) === key(other);
}

/** What `option` is in `form`. */
export function valueOf(form: SlotForm, option: GameOption): OptionValue {
  return form.options[option.name] ?? defaultValue(option);
}

export function isChanged(form: SlotForm, option: GameOption): boolean {
  return Object.hasOwn(form.options, option.name);
}

/** `form` with `option` set; back at its default, it is left out. */
export function withOption(form: SlotForm, option: GameOption, value: OptionValue): SlotForm {
  const { [option.name]: _old, ...others } = form.options;
  return { ...form, options: same(option, value, defaultValue(option)) ? others : { ...others, [option.name]: value } };
}

const optionsOf = (guide: GameGuide) => guide.groups.flatMap(({ options }) => options);

/** `form` with the options of `preset` (`null`: every default). */
export function withPreset(form: SlotForm, guide: GameGuide, preset: string | null): SlotForm {
  const values = guide.presets.find(({ name }) => name === preset)?.values ?? {};
  return optionsOf(guide).reduce<SlotForm>(
    (next, option) => {
      if (!Object.hasOwn(values, option.name) || !fits(values[option.name])) return next;
      const value = defaultValue({ ...option, default: values[option.name] });
      return withOption(next, option, values[option.name] === 'random' ? 'random' : value);
    },
    { ...form, options: {} },
  );
}

/** Options set that the game (in its version now) doesn't have. */
export function unknownOptions(form: SlotForm, guide: GameGuide): string[] {
  const known = new Set(optionsOf(guide).map(({ name }) => name));
  return Object.keys(form.options).filter((name) => !known.has(name));
}

export function withoutUnknown(form: SlotForm, guide: GameGuide): SlotForm {
  const unknown = unknownOptions(form, guide);
  const options = Object.entries(form.options).filter(([name]) => !unknown.includes(name));
  return { ...form, options: Object.fromEntries(options) };
}

/** Its player YAML, as the server writes it: a JSON value is one of YAML's. */
export function slotYaml({ name, game, options }: SlotForm): string {
  const text = JSON.stringify;
  const lines = Object.entries(options)
    .sort(([a], [b]) => (a < b ? -1 : 1))
    .map(([option, value]) => `  ${text(option)}: ${text(value)}\n`);
  const body = lines.length === 0 ? ' {}\n' : `\n${lines.join('')}`;
  return `name: ${text(name.trim())}\ngame: ${text(game)}\n${text(game)}:${body}`;
}

/** A template with the player's name in it. */
export function namedTemplate(template: string, name: string): string {
  return name.trim() === '' ? template : template.replace(/^name:.*$/m, `name: ${JSON.stringify(name.trim())}`);
}

// ------------------------------------------------------------------------------------------- how an option is set

/** How a range is set: a number, one of its names, or drawn. */
export const RANGE_DRAWS = ['random', 'random-low', 'random-middle', 'random-high'] as const;
type RangeDraw = (typeof RANGE_DRAWS)[number];
type Draw = { how: RangeDraw; low: number; high: number };
/** Drawn from a part of the range, as Archipelago writes it (`random-range-low-5-20`); it reads no ends below 0. */
const PART = /^random-range-(?:(low|middle|high)-)?(\d+)-(\d+)$/;

/** How `value` draws a number of `option`'s range, and between which; `null`: it doesn't, or not within the range. */
export function drawOf({ from, to }: GameOption, value: unknown): Draw | null {
  const [first, last] = [from ?? 0, to ?? 0];
  const whole = RANGE_DRAWS.find((one) => one === value);
  if (whole) return { how: whole, low: first, high: last };
  const part = typeof value === 'string' ? PART.exec(value) : null;
  if (!part) return null;
  const ends = [Number(part[2]), Number(part[3])];
  const [low, high] = [Math.min(...ends), Math.max(...ends)];
  const how = part[1] ? (`random-${part[1]}` as RangeDraw) : 'random';
  return low < first || high > last ? null : { how, low, high };
}

/** A number of `option`'s range drawn as `how` between `low` and `high`. */
export function drawnValue({ from, to }: GameOption, how: RangeDraw, low: number, high: number): string {
  if (low === (from ?? 0) && high === (to ?? 0)) return how;
  return `${how.replace('random', 'random-range')}-${low}-${high}`;
}

/** Archipelago's own option of every game: numbers to pick, its names say little. */
const BALANCING = { name: 'progression_balancing', picks: [0, 1, 50, 99] };
/** A text of one's own where an option has choices too. */
const OWN = '#';

export interface Pick {
  value: string;
  label: string;
}

export type OptionField =
  /** One of `picks`; `own`: a text of one's own beside them (`null`: none picked). */
  | { kind: 'pick'; picks: Pick[]; picked: string; own: string | null }
  /** A number, or one of `picks` beside it (`picked`): its names, drawn by chance; `number`: what it stands for
   * (`null`: none of the range); `drawn`: between which it is drawn (`null`: it isn't, or only from all of it). */
  | {
      kind: 'range';
      picks: Pick[];
      picked: string | null;
      number: number | null;
      drawn: { low: number; high: number } | null;
      from: number;
      to: number;
    }
  | { kind: 'text'; text: string }
  /** Any of `choices`. */
  | { kind: 'several'; choices: { value: string; on: boolean }[] }
  /** One a line; `pairs`: a name and its value. */
  | { kind: 'lines'; lines: string; pairs: boolean }
  /** Only a YAML can set it. */
  | { kind: 'none' };

export function optionField({ together: w }: Texts, form: SlotForm, option: GameOption): OptionField {
  // Shown empty, it would be lost once changed
  if (typeof option.default === 'object' && option.default !== null && !fits(option.default)) return { kind: 'none' };
  const value = valueOf(form, option);
  const draws = (codes: readonly (typeof RANGE_DRAWS)[number][]) =>
    codes.map((code) => ({ value: code, label: w.draw(code) }));
  switch (option.kind) {
    case 'toggle': {
      const picks = [{ value: 'true', label: w.on }, { value: 'false', label: w.off }, ...draws(['random'])];
      return { kind: 'pick', picks, picked: String(value), own: null };
    }
    case 'choice':
    case 'text_choice': {
      const picks = [...option.values.map((one) => ({ value: one, label: one })), ...draws(['random'])];
      const text = String(value);
      if (picks.some((one) => one.value === text)) {
        const all = option.kind === 'choice' ? picks : [...picks, own(w.ownText)];
        return { kind: 'pick', picks: all, picked: text, own: null };
      }
      return { kind: 'pick', picks: [...picks, own(w.ownText)], picked: OWN, own: text };
    }
    case 'range': {
      const numbers = option.name === BALANCING.name;
      const named = numbers
        ? BALANCING.picks.map((one) => ({ value: String(one), label: String(one) }))
        : Object.entries(option.named).map(([name, one]) => ({ value: name, label: `${name} (${one})` }));
      const from = option.from ?? 0;
      const to = option.to ?? 0;
      const number = typeof value === 'number' ? value : option.named[String(value)];
      // How it is drawn is a second question, once it is
      const draw = drawOf(option, value);
      const picked = draw ? draw.how : numbers ? String(number) : typeof value === 'number' ? null : String(value);
      return {
        kind: 'range',
        picks: [...named, ...draws(draw ? RANGE_DRAWS : ['random'])],
        picked,
        number: typeof number === 'number' && number >= from && number <= to ? number : null,
        drawn: draw && from >= 0 ? { low: draw.low, high: draw.high } : null,
        from,
        to,
      };
    }
    case 'text':
      return { kind: 'text', text: String(value) };
    case 'set':
      if (option.values.length > 0) {
        const on = Array.isArray(value) ? value.map(String) : [];
        return { kind: 'several', choices: option.values.map((one) => ({ value: one, on: on.includes(one) })) };
      }
      return { kind: 'lines', lines: linesOf(value), pairs: false };
    case 'list':
      return { kind: 'lines', lines: linesOf(value), pairs: false };
    case 'dict':
      return { kind: 'lines', lines: linesOf(value), pairs: true };
    default:
      return { kind: 'none' };
  }
}

const own = (label: string): Pick => ({ value: OWN, label });

/** What the pick `picked` makes of `option`; `null`, for a range: a number again. */
export function pickedValue(form: SlotForm, option: GameOption, picked: string | null): OptionValue {
  if (option.kind === 'toggle') return picked === 'random' ? picked : picked === 'true';
  const now = valueOf(form, option);
  if (option.kind === 'range' && picked !== null) {
    // Drawn another way: between the same ends
    const [how, draw] = [RANGE_DRAWS.find((one) => one === picked), drawOf(option, now)];
    if (how && draw) return drawnValue(option, how, draw.low, draw.high);
    return option.name === BALANCING.name ? (rangeValue(option, picked) ?? picked) : picked;
  }
  if (picked !== null && picked !== OWN) return picked;
  if (option.kind !== 'range') return '';
  const standard = defaultValue(option);
  const number = typeof now === 'number' ? now : (option.named[String(now)] ?? standard);
  return typeof number === 'number' ? Math.min(Math.max(number, option.from ?? 0), option.to ?? 0) : (option.from ?? 0);
}

/** `text` as a number of `option`'s range; `null`: it is none. */
export function rangeValue({ from, to }: GameOption, text: string): number | null {
  const number = /^-?\d+$/.test(text) ? Number(text) : NaN;
  return number >= (from ?? 0) && number <= (to ?? 0) ? number : null;
}

/** One of several switched. */
export function switchedValue(form: SlotForm, option: GameOption, choice: string, on: boolean): string[] {
  const value = valueOf(form, option);
  const now = (Array.isArray(value) ? value.map(String) : []).filter((one) => one !== choice);
  return on ? [...now, choice] : now;
}

function linesOf(value: OptionValue): string {
  if (Array.isArray(value)) return value.join('\n');
  if (typeof value !== 'object') return String(value);
  return Object.entries(value).map(([name, one]) => `${name}: ${one}`).join('\n');
}

/** The lines as `option`'s value; `null`: one of a name's lines has no value. */
export function linesValue({ kind }: GameOption, text: string): OptionValue | null {
  const lines = text.split('\n').map((line) => line.trim()).filter(Boolean);
  if (kind !== 'dict') return kind === 'set' ? [...new Set(lines)] : lines;
  const pairs = lines.map((line) => /^(.+?)\s*:\s*([^:]+)$/.exec(line));
  if (pairs.some((pair) => pair === null)) return null;
  return Object.fromEntries(pairs.map((pair) => [pair![1]!, scalar(pair![2]!)]));
}

function scalar(text: string): Plain {
  if (/^-?\d+$/.test(text)) return Number(text);
  return text === 'true' || text === 'false' ? text === 'true' : text;
}
