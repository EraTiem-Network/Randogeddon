// The players' Watchers card with a made-up server: the watchers and the accounts to add asked for together (and
// why not), a watcher added (the list asked for again) or refused, one taken away (a refusal kept), the share link's
// state, a new link's address shown once, turning it off (the address gone), one at a time. The answers are the e2e
// tests' fixtures, decoded by the library.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { beforeAll, describe, expect, it } from 'vitest';
import type { Requester } from '#lib/app/call.ts';
import { i18n } from '#lib/i18n.svelte.ts';
import { texts, watcherAdd } from '#lib/shared.ts';
import { WatchersState } from './watchers.svelte.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../e2e/fixtures/${name}`, import.meta.url)), 'utf8');

const BASE = '/api/sessions/Testrun';
const PAGE = 'https://example.org/next/';

beforeAll(() => {
  i18n.lang = 'en';
  i18n.t = texts('en');
});

/** Answers by method and path (`null`: none); what was asked, with its body. */
function server(answers: Record<string, { status: number; body: string } | null>) {
  const asked: string[] = [];
  const requester: Requester = {
    request: async (method, path, body) => {
      asked.push(`${method} ${path}${body ? ` ${body}` : ''}`);
      const answer = answers[`${method} ${path}`];
      return answer === undefined ? { status: 404, body: '' } : answer;
    },
  };
  return { requester, asked, answers };
}

const ok = (body: string) => ({ status: 200, body });

function watching() {
  return server({
    [`GET ${BASE}/watchers`]: ok(fixture('watchers.json')),
    [`GET ${BASE}/watchers/choices`]: ok(fixture('watcher-choices.json')),
    [`GET ${BASE}/share`]: ok(fixture('share-on.json')),
  });
}

describe('the players\' Watchers card', () => {
  it('has the watchers and the accounts to add, or says why not', async () => {
    const s = watching();
    const card = new WatchersState(s.requester, 'Testrun');
    await card.load();
    expect(card.watchers?.count).toBe(2);
    expect(Array.from(card.choices?.options ?? []).map((o) => o.label)).toEqual(['Dave', 'erin@example.org']);
    expect(card.problem).toBeNull();
    s.answers[`GET ${BASE}/watchers`] = null;
    await card.load();
    expect(card.problem).toBe(texts('en').common.serverUnreachable);
    expect(card.watchers?.count).toBe(2);
  });

  it('adds a watcher and asks for the list again; a refusal is said', async () => {
    const s = watching();
    s.answers[`POST ${BASE}/watchers`] = ok('{"id": "user-dave", "name": "Dave", "role": "watcher"}');
    const card = new WatchersState(s.requester, 'Testrun');
    const body = watcherAdd(texts('en'), 'user-dave', '', false).body;
    expect(await card.add(body)).toBeNull();
    expect(s.asked).toEqual([
      `POST ${BASE}/watchers {"userId":"user-dave"}`,
      `GET ${BASE}/watchers`,
      `GET ${BASE}/watchers/choices`,
    ]);
    s.answers[`POST ${BASE}/watchers`] = {
      status: 409,
      body: JSON.stringify({ message: 'Already part of the session.' }),
    };
    expect(await card.add(body)).toBeTruthy();
  });

  it('takes a watcher away; a refusal stays after the list is asked for again', async () => {
    const s = watching();
    s.answers[`DELETE ${BASE}/watchers/user-bob`] = { status: 204, body: '' };
    const card = new WatchersState(s.requester, 'Testrun');
    await card.remove('user-bob');
    expect(s.asked[0]).toBe(`DELETE ${BASE}/watchers/user-bob`);
    expect(card.problem).toBeNull();
    s.answers[`DELETE ${BASE}/watchers/user-bob`] = { status: 403, body: JSON.stringify({ message: 'Not yours.' }) };
    await card.remove('user-bob');
    expect(card.problem).toBeTruthy();
  });

  it('makes a share link shown once, and turns it off', async () => {
    const s = watching();
    s.answers[`POST ${BASE}/share`] = ok(fixture('share-new.json'));
    s.answers[`DELETE ${BASE}/share`] = { status: 204, body: '' };
    const card = new WatchersState(s.requester, 'Testrun');
    await card.loadShare();
    expect(card.share?.on).toBe(true);
    expect(card.share?.line(texts('en'))).toMatch(/created by Alice$/);
    expect(card.link).toBeNull();
    await card.makeLink(PAGE);
    expect(card.link).toBe(`${PAGE}#/watch/made-up-share-token`);
    expect(card.linking.problem).toBeNull();
    s.answers[`GET ${BASE}/share`] = ok('{"on": false}');
    await card.turnOff();
    expect(card.link).toBeNull();
    expect(card.share?.on).toBe(false);
    expect(card.linking.problem).toBeNull();
  });

  it('makes one link at a time; a refusal is the link\'s problem', async () => {
    const s = watching();
    s.answers[`POST ${BASE}/share`] = ok(fixture('share-new.json'));
    const card = new WatchersState(s.requester, 'Testrun');
    await Promise.all([card.makeLink(PAGE), card.makeLink(PAGE)]);
    expect(s.asked.filter((a) => a.startsWith('POST'))).toHaveLength(1);
    s.answers[`POST ${BASE}/share`] = null;
    await card.makeLink(PAGE);
    expect(card.linking.problem).toBe(texts('en').common.serverUnreachable);
  });
});
