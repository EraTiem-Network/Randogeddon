import { describe, expect, it } from 'vitest';
import { decodeGameGuide, type GameOption } from '../games/games.ts';
import { texts } from '../texts/index.ts';
import {
  canBeSlot,
  drawnValue,
  drawOf,
  isChanged,
  linesValue,
  namedTemplate,
  optionField,
  pickedValue,
  type OptionValue,
  rangeValue,
  type SlotForm,
  slotFormReady,
  slotNameProblem,
  slotYaml,
  switchedValue,
  unknownOptions,
  valueOf,
  withOption,
  withoutUnknown,
  withPreset,
} from './slot-form.ts';

const t = texts('en');
const values = ['harvest', 'storm'];
const choice = { name: 'goal', label: 'Goal', kind: 'choice', text: '', values, default: 'harvest' };
const OPTIONS = [
  choice,
  { ...choice, name: 'bees', kind: 'toggle', values: ['false', 'true'], default: 'true' },
  { ...choice, name: 'flowers', kind: 'range', values: [], from: -5, to: 50, named: { few: 5 }, default: 10 },
  { ...choice, name: 'tools', kind: 'set', values: ['Lamp', 'Spade'], default: ['Spade'] },
  { ...choice, name: 'start', kind: 'dict', values: [], default: {} },
  { ...choice, name: 'boss', kind: 'text_choice', values: ['none', 'all'], default: 'none' },
  { ...choice, name: 'hints', kind: 'list', values: [], default: [] },
  { ...choice, name: 'plando', kind: 'other', values: [], default: null },
];
const preset = { goal: 'random', bees: 'false', flowers: 'few', tools: ['Lamp'], gone: '1' };
const guide = decodeGameGuide(
  JSON.stringify({
    game: 'Meadow',
    release: '0.6.8',
    source: 'uploaded',
    groups: [{ name: 'Game', collapsed: false, options: OPTIONS }],
    presets: [{ name: 'Short', template: '', values: preset }],
  }),
)!;
const option = (name: string): GameOption => guide.groups[0]!.options.find((one) => one.name === name)!;
const form: SlotForm = { name: 'Ada', game: 'Meadow', options: {} };

describe("a slot's form", () => {
  it('is never one of the worlds the locks are made of', () => {
    expect(['Lockageddon', 'World Locks', 'Celeste'].filter(canBeSlot)).toEqual(['Celeste']);
  });

  it('needs a game and a name Archipelago takes', () => {
    expect(slotFormReady(form)).toBe(true);
    expect(slotFormReady({ ...form, game: '' })).toBe(false);
    expect(slotFormReady({ ...form, name: '  ' })).toBe(false);
    expect(slotNameProblem(t, 'a'.repeat(16))).toBeNull();
    expect(slotNameProblem(t, 'a'.repeat(17))).toContain('16');
  });

  it('keeps only what differs from the default; a set in any order is the same', () => {
    const storm = withOption(form, option('goal'), 'storm');
    expect(storm.options).toEqual({ goal: 'storm' });
    expect(isChanged(storm, option('goal'))).toBe(true);
    expect(withOption(storm, option('goal'), 'harvest').options).toEqual({});
    const both = { ...option('tools'), default: ['Spade', 'Lamp'] };
    expect(withOption(form, both, ['Lamp', 'Spade']).options).toEqual({});
  });

  it('starts from a preset, without what the game no longer has', () => {
    const short = withPreset(withOption(form, option('boss'), 'all'), guide, 'Short');
    expect(short.options).toEqual({ goal: 'random', bees: false, flowers: 'few', tools: ['Lamp'] });
    expect(withPreset(short, guide, null).options).toEqual({});
  });

  it('finds and drops options the game does not have', () => {
    const old = { ...form, options: { goal: 'storm', gone: 1 } };
    expect(unknownOptions(old, guide)).toEqual(['gone']);
    expect(withoutUnknown(old, guide).options).toEqual({ goal: 'storm' });
  });

  it('is a player YAML, its strings quoted', () => {
    expect(slotYaml(form)).toBe('name: "Ada"\ngame: "Meadow"\n"Meadow": {}\n');
    expect(slotYaml({ ...form, options: { goal: 'no: "x"', bees: false } })).toBe(
      'name: "Ada"\ngame: "Meadow"\n"Meadow":\n  "bees": false\n  "goal": "no: \\"x\\""\n',
    );
    expect(namedTemplate('# It\nname: Player{number}\ngame: Meadow', 'Ada')).toBe('# It\nname: "Ada"\ngame: Meadow');
  });
});

describe('how an option is set', () => {
  it('picks a choice or a switch, or leaves it to chance', () => {
    expect(optionField(t, form, option('goal'))).toMatchObject({ kind: 'pick', picked: 'harvest', own: null });
    expect(optionField(t, form, option('bees'))).toMatchObject({ kind: 'pick', picked: 'true' });
    expect(pickedValue(form, option('bees'), 'false')).toBe(false);
    expect(pickedValue(form, option('bees'), 'random')).toBe('random');
  });

  it("takes a text of one's own where the game does", () => {
    const own = withOption(form, option('boss'), pickedValue(form, option('boss'), '#'));
    expect(optionField(t, own, option('boss'))).toMatchObject({ picked: '#', own: '' });
  });

  it('takes a number of the range, one of its names, or draws it', () => {
    const flowers = option('flowers');
    expect(optionField(t, form, flowers)).toMatchObject({ kind: 'range', picked: null, number: 10, from: -5, to: 50 });
    expect(rangeValue(flowers, '-5')).toBe(-5);
    for (const wrong of ['-6', '51', '', '-', '1.5']) expect(rangeValue(flowers, wrong)).toBeNull();
    const few = withOption(form, flowers, 'few');
    expect(optionField(t, few, flowers)).toMatchObject({ picked: 'few', number: 5 });
    // Back to a number: the one its name stands for
    expect(pickedValue(few, flowers, null)).toBe(5);
    // A name can stand for one outside the range
    const outside = { ...flowers, named: { off: -9 } };
    expect(optionField(t, withOption(form, outside, 'off'), outside)).toMatchObject({ picked: 'off', number: null });
  });

  it('asks how a range is drawn once it is', () => {
    const picks = (value: OptionValue) => {
      const field = optionField(t, withOption(form, option('flowers'), value), option('flowers'));
      return field.kind === 'range' ? field.picks.map((pick) => pick.value) : [];
    };
    expect(picks(7)).toEqual(['few', 'random']);
    expect(picks('random-low')).toEqual(['few', 'random', 'random-low', 'random-middle', 'random-high']);
  });

  it('draws a number between two ends, as Archipelago writes it', () => {
    const flowers = { ...option('flowers'), from: 0 };
    const of = (value: OptionValue) => withOption(form, flowers, value);
    expect(optionField(t, of('random'), flowers)).toMatchObject({ picked: 'random', drawn: { low: 0, high: 50 } });
    expect(optionField(t, of(7), flowers)).toMatchObject({ drawn: null });
    const part = drawnValue(flowers, 'random', 5, 20);
    expect(part).toBe('random-range-5-20');
    expect(optionField(t, of(part), flowers)).toMatchObject({ picked: 'random', drawn: { low: 5, high: 20 } });
    // Drawn another way, between the same ends; the whole range needs none
    expect(pickedValue(of(part), flowers, 'random-low')).toBe('random-range-low-5-20');
    expect(drawnValue(flowers, 'random-low', 0, 50)).toBe('random-low');
    expect(pickedValue(of(part), flowers, null)).toBe(10);
    expect(drawOf(flowers, 'random-range-high-20-5')).toEqual({ how: 'random-high', low: 5, high: 20 });
    expect(drawOf(flowers, 'random-range-5-51')).toBeNull();
    // Archipelago reads no ends below 0
    const below = option('flowers');
    expect(optionField(t, withOption(form, below, 'random'), below)).toMatchObject({ picked: 'random', drawn: null });
  });

  it('offers numbers for the progression balancing', () => {
    const named = { disabled: 0, normal: 50, extreme: 99 };
    const range = { ...option('flowers'), name: 'progression_balancing', from: 0, to: 99, named, default: 50 };
    const field = optionField(t, form, range);
    expect(field).toMatchObject({ picked: '50', number: 50 });
    expect(field.kind === 'range' && field.picks.map(({ label }) => label)).toEqual(['0', '1', '50', '99', 'Random']);
    expect(pickedValue(form, range, '1')).toBe(1);
    expect(optionField(t, withOption(form, range, 'extreme'), range)).toMatchObject({ picked: '99', number: 99 });
  });

  it('switches some of a few things', () => {
    const tools = option('tools');
    const both = withOption(form, tools, switchedValue(form, tools, 'Lamp', true));
    expect(valueOf(both, tools)).toEqual(['Spade', 'Lamp']);
    expect(switchedValue(both, tools, 'Spade', false)).toEqual(['Lamp']);
  });

  it('reads lines, with a value each where it needs one', () => {
    expect(linesValue(option('hints'), ' Lamp \n\nLamp')).toEqual(['Lamp', 'Lamp']);
    expect(linesValue(option('start'), 'Lamp: 2\nBig: Key: 1')).toEqual({ Lamp: 2, 'Big: Key': 1 });
    expect(linesValue(option('start'), 'Lamp')).toBeNull();
    const some = withOption(form, option('start'), { Lamp: 2 });
    expect(optionField(t, some, option('start'))).toEqual({ kind: 'lines', lines: 'Lamp: 2', pairs: true });
  });

  it('leaves what only a YAML can set', () => {
    const nested = { ...option('start'), default: { coal: { size: 3 } } };
    expect(optionField(t, form, nested)).toEqual({ kind: 'none' });
    expect(optionField(t, form, option('plando'))).toEqual({ kind: 'none' });
  });
});
