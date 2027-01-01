// What the browser tests' made-up server answers (e2e/fixtures/) is what the real one sends: each fixture is held to
// the contract's samples (contract/), which the server's own tests write from its values and compare. A field that no
// sample has, or that is of another kind there, fails: one misspelt here, or renamed or dropped by the server.
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

const at = (path: string) => fileURLToPath(new URL(path, import.meta.url));
const FIXTURES = at('../../../e2e/fixtures/');
const read = (path: string): unknown => JSON.parse(readFileSync(path, 'utf8'));
const sample = (name: string) => {
  const [tracker, gateway] = ['tracker', 'gateway'].map((side) => at(`../../../../contract/${side}/${name}.json`));
  return read(existsSync(tracker!) ? tracker! : gateway!);
};

/** What the server sends, by its samples. */
interface Model {
  /** Their files' names, with the way to a part of one (`session_people.people.0`). */
  samples: string[];
  /** Parts that are models of their own, by their path (`.people[]`), also this one again (a chain, a tree). */
  parts?: Record<string, string>;
  /** Objects whose keys are names (a check's, an image's), not fields. */
  maps?: string[];
  /** Fields the server has (looked up in its code) that no sample shows, with their kind. */
  also?: Record<string, string>;
}
const FEED = {
  '.events[].slot': 'number',
  '.events[].playerName': 'string',
  '.events[].finder': 'number',
  '.events[].finderName': 'string',
};
const MODELS: Record<string, Model> = {
  admin_overview: {
    samples: ['admin_overview'],
    parts: { '.sessions[]': 'session', '.people[]': 'account' },
    also: { '.left': 'number' },
  },
  admin_session_view: { samples: ['admin_session_view'], parts: { '.people[]': 'person' } },
  account: { samples: ['user_ref', 'user_ref_invited'] },
  admin_user: { samples: ['admin_user'], also: { '.invitationExpiresAt': 'number' } },
  blocked_item_step: { samples: ['blocked_item_step'], parts: { '.need.at[]': 'blocked_step' } },
  blocked_step: { samples: ['blocked_step'], parts: { '.needs[].at[]': 'blocked_step' } },
  cheat_names: { samples: ['cheat_names'], maps: ['.itemCopies'] },
  creation: { samples: ['creation', 'creation_done', 'creation_failed'] },
  game_guide: {
    samples: ['game_guide'],
    maps: ['.groups[].options[].named'],
    // The tracker adds the links; an option's default is of its kind
    also: { '.links': 'array', '.links[]': 'object', '.links[].title': 'string', '.links[].url': 'string' },
  },
  draft_view: { samples: ['draft_view'], maps: ['.people[].slots[].form.options', '.settings'] },
  event_range: { samples: ['event_range'], also: FEED },
  minecraft_logs: { samples: ['minecraft_logs'], maps: ['.logs'], parts: { '.logs.*': 'log_lines' } },
  pack_logic: { samples: ['pack_logic'], maps: ['.levels', '.items'] },
  person: { samples: ['session_person', 'session_people.people.0', 'user_ref_invited'] },
  session: {
    samples: ['session_entry', 'session_entry_finished'],
    maps: ['.avatars'],
    parts: { '.server': 'session_server_state' },
  },
  session_people: { samples: ['session_people'], parts: { '.people[]': 'person' } },
  session_server_state: { samples: ['session_server_state'], also: { '.since': 'number' } },
  slot_pack_map: {
    samples: ['slot_pack_map'],
    maps: ['.items.sprites'],
    parts: { '.items.compact': 'pack_layout', '.items.all': 'pack_layout' },
  },
  pack_layout: {
    samples: ['tracker_pack_prepared.items.all', 'slot_pack_map.items.compact'],
    parts: { '.children[]': 'pack_layout' },
  },
  summary: { samples: ['summary'], also: { ...FEED, '.players[].goalAt': 'number' } },
};

/** Each fixture's model; `[]` for a list of them. A name that is no model above is a sample's. */
const LOG = 'log_lines';
const SENT: Record<string, string> = {
  account: 'account_view',
  'admin-apworlds': 'archipelago_info',
  'admin-gameicons': 'game_icon_admin_list',
  'admin-settings': 'app_settings',
  'admin-trackerpacks': 'tracker_pack_list',
  'admin-users': 'admin_user[]',
  'admin-versions': 'versions',
  'blocked-item': 'blocked_item_step',
  'blocked-items': 'blocked_item_names',
  'blocked-step': 'blocked_step',
  'blocked-working': 'blocked_working',
  'bridge-downloads': 'bridge_downloads',
  'bridge-key': 'bridge_key',
  'bridge-keys': 'bridge_key_view[]',
  'cheat-names': 'cheat_names',
  'cheat-view': 'cheat_view',
  'checks-available': 'check_range',
  'checks-missing': 'check_range',
  connection: 'connection',
  draft: 'draft_view',
  'draft-player': 'draft_view',
  drafts: 'draft_entry[]',
  events: 'event_range',
  files: 'slot_files',
  'game-guide': 'game_guide',
  gameicons: 'game_icon_refs',
  games: 'game_index',
  invitation: 'invitation_info',
  'items-received': 'received_item_range',
  'items-sent': 'sent_item_range',
  logic: 'logic_view',
  'logic-log': LOG,
  'login-options': 'login_options',
  'login-step-code': 'login_step',
  'login-step-setup': 'login_step',
  manage: 'admin_overview',
  'manage-people': 'session_people',
  'manage-session': 'admin_session_view',
  me: 'me',
  minecraft: 'minecraft_servers',
  'minecraft-log': 'minecraft_logs',
  'new-created': 'creation',
  'new-creation': 'creation',
  'new-failed': 'creation',
  'new-log': LOG,
  'new-overview': 'admin_overview',
  'new-seed': 'seed_info',
  'pack-logic': 'pack_logic',
  'pack-logic-2': 'pack_logic',
  'pack-map': 'slot_pack_map',
  'people-choices': 'account[]',
  'player-1': 'player_detail',
  'player-1-pack': 'player_detail',
  'recovery-codes': 'recovery_code_list',
  replay: 'replay',
  'server-log': LOG,
  'server-state': 'session_server_state',
  'server-state-failed': 'session_server_state',
  sessions: 'session[]',
  'share-new': 'share_link_view_new',
  'share-on': 'share_link_view',
  spoiler: 'spoiler',
  'spoiler-findings': 'spoiler_findings',
  'spoiler-lines': 'spoiler_lines',
  'spoiler-paths': 'spoiler_paths',
  'spoiler-placements': 'spoiler_placements',
  'spoiler-run': 'spoiler_run_view',
  'spoiler-run-log': LOG,
  'spoiler-settings': 'spoiler_settings',
  summary: 'summary',
  'summary-updated': 'summary',
  'totp-setup': 'totp_setup',
  'watcher-choices': 'account[]',
  watchers: 'session_people',
};
/** Answers of one field, which have no sample. */
const WITHOUT = ['forgot-hint', 'reset-view'];

const modelOf = (name: string): Model => MODELS[name] ?? { samples: [name] };
const kindOf = (value: unknown) => (value === null ? 'null' : Array.isArray(value) ? 'array' : typeof value);

/** Goes through `value`: `see` is told of each part by its path, and says whether to go on into it. */
function walk(value: unknown, { maps = [] }: Model, see: (path: string, value: unknown) => boolean, path = '') {
  if (!see(path, value)) return;
  if (Array.isArray(value)) for (const one of value) walk(one, { samples: [], maps }, see, `${path}[]`);
  else if (value !== null && typeof value === 'object')
    for (const [key, one] of Object.entries(value))
      walk(one, { samples: [], maps }, see, `${path}.${maps.includes(path) ? '*' : key}`);
}

/** The kinds the samples of the model called `name` have at each path. */
function kindsOf(name: string): Map<string, Set<string>> {
  const model = modelOf(name);
  const kinds = new Map(Object.entries(model.also ?? {}).map(([path, kind]) => [path, new Set([kind])]));
  for (const one of model.samples) {
    const [file, ...inside] = one.split('.');
    const value = inside.reduce((from, key) => (from as Record<string, unknown>)[key], sample(file!));
    walk(value, model, (path, part) => {
      kinds.set(path, (kinds.get(path) ?? new Set()).add(kindOf(part)));
      return true;
    });
  }
  return kinds;
}

/** Where `value` isn't what the model called `name` is, by path. */
function unlike(value: unknown, name: string, from = ''): string[] {
  const wrong: string[] = [];
  const model = modelOf(name);
  const kinds = kindsOf(name);
  walk(value, model, (path, part) => {
    const own = model.parts?.[path];
    if (own !== undefined) {
      wrong.push(...unlike(part, own, from + path));
      return false;
    }
    const known = kinds.get(path);
    if (known?.has(kindOf(part))) return true;
    wrong.push(
      `${from}${path}: ${kindOf(part)}, ${known ? `in the samples ${[...known].join(' or ')}` : 'in no sample'}`,
    );
    return false;
  });
  return wrong;
}

describe("the browser tests' made-up server", () => {
  const names = readdirSync(FIXTURES).map((file) => file.replace(/\.json$/, ''));

  it('has a model for every answer', () => {
    expect([...Object.keys(SENT), ...WITHOUT].sort()).toEqual(names.sort());
  });

  it.each(Object.entries(SENT))('sends %s as the server does', (name, model) => {
    const value = read(`${FIXTURES}${name}.json`);
    const list = model.endsWith('[]');
    expect(Array.isArray(value)).toBe(list || Array.isArray(sample(modelOf(model.replace('[]', '')).samples[0]!)));
    for (const one of list ? (value as unknown[]) : [value]) expect(unlike(one, model.replace('[]', ''))).toEqual([]);
  });

  it('would be told of a field misspelt, of another kind, or deep in a chain', () => {
    const step = read(`${FIXTURES}blocked-step.json`) as { needs: { at: Record<string, unknown>[] }[] };
    step.needs[0]!.at[0]!.nots = 'x';
    step.needs[0]!.at[0]!.slot = '1';
    expect(unlike(step, 'blocked_step')).toEqual([
      '.needs[].at[].slot: string, in the samples number',
      '.needs[].at[].nots: string, in no sample',
    ]);
  });
});
