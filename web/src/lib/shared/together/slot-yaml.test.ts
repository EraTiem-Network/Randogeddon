import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { decodeGameGuide, type GameGuide } from '../games/games.ts';
import { changedOptions, formYaml, yamlForm, yamlHead, yamlWith } from './slot-yaml.ts';

const fixture = readFileSync(new URL('../../../../e2e/fixtures/game-guide.json', import.meta.url), 'utf8');
/** `goal` (harvest, the_storm), `friendly_bees` (true), `flowers` (1–50, 10, few: 5), `start_tools` (Spade). */
const guide: GameGuide = { ...decodeGameGuide(fixture)!, game: 'Meadow' };
// As Archipelago writes it
const TEMPLATE = `# What is this?
#     name: x
name: Player{number}

game: Meadow # the game
requires:
  version: 0.6.8 # needed

Meadow:
  ################
  # Game Options #
  ################
  goal:
    # What to do.
    #
    harvest: 50
    the_storm: 0

  friendly_bees:
    # Kind: 'yes'.
    'false': 0
    'true': 50

  ###########
  # Harvest #
  ###########
  flowers:
    # How many.
    random: 0
    few: 0 # equivalent to 5
    10: 50

  start_tools:
    ['Spade']
`;
const form = { name: 'Ada', game: 'Meadow', options: {} };
const read = (options: string) => yamlForm(`name: Ada\ngame: Meadow\nMeadow:\n${options}`, guide)!;

describe('a player YAML beside the form', () => {
  it('is the template with what the form sets, its comments kept', () => {
    const text = formYaml({ ...form, options: { goal: 'the_storm', flowers: 12 } }, TEMPLATE);
    expect(text).toBe(
      TEMPLATE.replace('Player{number}', '"Ada"')
        .replace('    harvest: 50\n    the_storm: 0\n', '    "the_storm"\n')
        .replace('    random: 0\n    few: 0 # equivalent to 5\n    10: 50\n', '    12\n'),
    );
    expect(yamlForm(text, guide)).toEqual({
      form: { ...form, options: { goal: 'the_storm', flowers: 12 } },
      unshown: [],
    });
    expect(formYaml(form, '')).toBe('name: "Ada"\ngame: "Meadow"\n"Meadow": {}\n');
  });

  it('reads the template as nothing changed', () => {
    expect(yamlForm(TEMPLATE, guide)).toEqual({ form: { ...form, name: 'Player{number}' }, unshown: [] });
  });

  it('reads what people write', () => {
    const { form: found, unshown } = read(
      '    "goal": the_storm # quick\n    friendly_bees: off\n    flowers: few\n    start_tools:\n    - Lamp\n    - "Spade"\n',
    );
    expect(found.options).toEqual({
      goal: 'the_storm',
      friendly_bees: false,
      flowers: 'few',
      start_tools: ['Lamp', 'Spade'],
    });
    expect(unshown).toEqual([]);
    expect(read('  start_tools: [Lamp, "Spade"]\n').form.options).toEqual({ start_tools: ['Lamp', 'Spade'] });
    expect(read('  start_tools: [000808, 12, 0]\n').form.options).toEqual({ start_tools: ['000808', 12, 0] });
    expect(read('  flowers: random-low\n').form.options).toEqual({ flowers: 'random-low' });
    expect(read('  flowers: random-range-5-20\n').form.options).toEqual({ flowers: 'random-range-5-20' });
  });

  it('says nothing of what it can’t show where the template has the same', () => {
    const [group] = guide.groups;
    const extra = ['plando', 'preset'].map((name) => ({ ...group!.options[0]!, name, kind: name === 'preset' ? 'dict' : 'other' }));
    const more = { ...guide, groups: [{ ...group!, options: [...group!.options, ...extra] }] };
    const text = `${TEMPLATE.trimEnd()}\n  # Its own\n  plando:\n    []\n  preset:\n    knows: {}\n`;
    expect(yamlForm(text, { ...more, template: text })).toEqual({ form: { ...form, name: 'Player{number}' }, unshown: [] });
    expect(yamlForm(text.replace(':\n    []', ': []'), { ...more, template: text })?.unshown).toEqual([]);
    const own = text.replace('knows: {}', 'knows: {a: 1}').replace('    []', '    - item: Spade');
    expect(yamlForm(own, { ...more, template: text })?.unshown).toEqual(['plando', 'preset']);
  });

  it('names what the form can’t show, and leaves it alone', () => {
    const own = 'name: Ada\r\ngame: Meadow\r\nMeadow:\r\n  goal:\r\n    harvest: 1\r\n    the_storm: 2\r\n  flowers: 70\r\n';
    expect(yamlForm(own, guide)).toEqual({ form, unshown: ['goal', 'flowers'] });
    const text = yamlWith(own, 'Ada', { friendly_bees: false })!;
    expect(text).toContain('  goal:\n    harvest: 1\n    the_storm: 2\n  flowers: 70\n  "friendly_bees": false\n');
    expect(yamlWith(text, 'Ada', { goal: 'harvest' })).toContain('  goal: "harvest"\n  flowers: 70\n');
  });

  it('writes only what changed, a default too', () => {
    const before = { ...form, options: { goal: 'the_storm', flowers: 12 } };
    const after = { ...form, options: { flowers: 12 } };
    expect(changedOptions(before, after, guide)).toEqual({ goal: 'harvest' });
  });

  it('adds a game’s options where there are none yet', () => {
    expect(yamlWith('name: Ada\ngame: Meadow\nMeadow: {}\n', 'Bo', { flowers: 3 })).toBe(
      'name: "Bo"\ngame: Meadow\n"Meadow":\n  "flowers": 3\n',
    );
    expect(yamlWith('game: Meadow\n', 'Bo', { flowers: 3 })).toBe('name: "Bo"\ngame: Meadow\n"Meadow":\n  "flowers": 3\n');
  });

  it('is left to its text where it is no single plain one', () => {
    expect(yamlHead('game: {A: 1, B: 1}\n')).toBeNull();
    expect(yamlHead('game:\n  A: 0\n  Meadow: 5\n')).toEqual({ game: 'Meadow', name: null });
    expect(yamlHead("name: 'Ada B' # me\ngame: Meadow\n")?.name).toBe('Ada B');
    expect(yamlHead('game: Meadow\n---\ngame: Meadow\n')).toBeNull();
    expect(yamlWith('game: Meadow\nMeadow: {flowers: 3}\n', 'Ada', {})).toBeNull();
    expect(yamlForm('game: Other\n', guide)).toBeNull();
  });
});
