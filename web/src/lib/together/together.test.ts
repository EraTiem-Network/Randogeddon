// A session being put together: asked for while it shows, its changes sent, its settings shared between managers
import { readFileSync } from 'node:fs';
import { beforeEach, describe, expect, it } from 'vitest';
import { i18n } from '#lib/i18n.svelte.ts';
import { texts } from '#lib/shared/texts/index.ts';
import { decodeAdminOverview, draftView, type Draft } from '#lib/shared.ts';
import { FakeDeps, fakeServer, ok, settled } from '#lib/manage/cheats/fakes.ts';
import { SAVED_AFTER_MS, SharedSettings } from './settings.svelte.ts';
import { DRAFT_EVERY_MS, Together } from './together.svelte.ts';

const fixture = (name: string) => readFileSync(new URL(`../../../e2e/fixtures/${name}.json`, import.meta.url), 'utf8');
const DRAFT = fixture('draft');
const overview = decodeAdminOverview(fixture('new-overview'))!;
beforeEach(() => {
  i18n.t = texts('en');
});

const PATH = '/api/drafts/friday-chaos';
const SEEN = `GET ${PATH}?seen=one`;
const INSPECTED = { worlds: [{ fileName: 'Alice.yaml', name: 'Alice', game: 'Hollow Knight' }], problems: [] };

async function opened(answers: Parameters<typeof fakeServer>[0] = {}) {
  const deps = new FakeDeps();
  const server = fakeServer({ [`GET ${PATH}`]: ok(DRAFT), [SEEN]: { status: 204, body: '' }, ...answers });
  const together = new Together(server.requester, 'friday-chaos', deps);
  together.start();
  await settled();
  return { deps, server, together };
}

describe('a session being put together', () => {
  it('is asked for every few seconds, by what is here, and not once it is left', async () => {
    const { deps, server, together } = await opened();
    expect(together.draft?.people).toHaveLength(2);
    deps.advance(DRAFT_EVERY_MS);
    await settled();
    expect(server.count(SEEN)).toBe(1);
    expect(together.draft?.people).toHaveLength(2);
    together.stop();
    deps.advance(DRAFT_EVERY_MS * 2);
    await settled();
    expect(server.count(SEEN)).toBe(1);
  });

  it('is over once it is no more, and only then', async () => {
    const { deps, server, together } = await opened({ [SEEN]: null });
    deps.advance(DRAFT_EVERY_MS);
    await settled();
    expect(together.gone).toBe(false);
    expect(together.problem).not.toBeNull();
    server.answers[SEEN] = { status: 404, body: '{}' };
    deps.advance(DRAFT_EVERY_MS);
    await settled();
    expect(together.gone).toBe(true);
  });

  it('is asked for right after a change; a refused one says why', async () => {
    const { server, together } = await opened({ [`PUT ${PATH}/people/u-bob`]: { status: 204, body: '' } });
    expect(await together.person('u-bob', { ready: true })).toBeNull();
    expect(server.count(SEEN)).toBe(1);
    expect(server.asked.at(-2)?.body).toBe('{"ready":true}');
    server.answers[`PUT ${PATH}/people/u-bob`] = { status: 409, body: '{"message": "No."}' };
    expect(await together.person('u-bob', { ready: true })).toBe('No.');
    expect(together.refused).toBe('No.');
    expect(together.busy).toBe(false);
  });
});

describe('its settings', () => {
  const t = texts('en');

  async function shared() {
    const it = await opened({
      'POST /api/sessions/new/inspect': ok(JSON.stringify(INSPECTED)),
      'GET /api/sessions/new/creation/friday-chaos': { status: 204, body: '' },
      [`PUT ${PATH}/settings`]: { status: 204, body: '' },
    });
    const settings = new SharedSettings(it.server.requester, it.together, it.deps, () => {});
    const draft = it.together.draft!;
    const follow = (next: Draft) => settings.follow(overview, next, draftView(t, next));
    follow(draft);
    await settled();
    return { ...it, settings, draft, follow };
  }
  const SAVE = `PUT ${PATH}/settings`;
  const cost = (settings: SharedSettings) => JSON.parse(settings.session.form.draftSettings()).options.hintCost;
  const withCost = (settings: SharedSettings, draft: Draft, hintCost: number) => {
    const set = JSON.parse(settings.session.form.draftSettings());
    return { ...draft, settings: { ...set, options: { ...set.options, hintCost } } };
  };
  const edit = (settings: SharedSettings, hintCost: number, draft: Draft) => {
    settings.session.form = settings.session.form.withDraftSettings(withCost(settings, draft, hintCost).settings);
    settings.keep();
  };

  it('save nothing by themselves, a change a moment later, once', async () => {
    const { deps, server, settings, draft } = await shared();
    settings.keep();
    deps.advance(SAVED_AFTER_MS);
    await settled();
    expect(server.count(SAVE)).toBe(0);
    edit(settings, 7, draft);
    edit(settings, 8, draft);
    deps.advance(SAVED_AFTER_MS);
    await settled();
    expect(server.count(SAVE)).toBe(1);
    expect(JSON.parse(server.asked.find(({ key }) => key === SAVE)!.body!).options.hintCost).toBe(8);
  });

  it("take another manager's, but not over a change that waits here", async () => {
    const { settings, draft, follow } = await shared();
    follow(withCost(settings, draft, 12));
    expect(cost(settings)).toBe(12);
    edit(settings, 20, draft);
    follow(withCost(settings, draft, 13));
    expect(cost(settings)).toBe(20);
  });

  it('generate the draft as it was seen, its slots left to the server', async () => {
    const { server, settings, draft } = await shared();
    server.answers[`POST ${PATH}/generate`] = { status: 409, body: '{"message": "Changed."}' };
    await settings.generate(draft);
    const body = JSON.parse(server.asked.find(({ key }) => key === `POST ${PATH}/generate`)!.body!);
    expect(body).toMatchObject({ revision: 4, worlds: [{ name: 'Alice' }] });
    expect(body.yamls).toBeUndefined();
    expect(settings.session.busy).toBe(false);
  });
});
