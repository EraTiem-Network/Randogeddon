// For the cheats' and the Blocked check's unit tests: a made-up server (answers by method and path, what was asked
// with its body), a clock and timers that move only when told with a page that can be hidden, settings kept in a map.
import type { Requester } from '#lib/app/call.ts';
import type { FullScreen } from '#lib/maps/maps.svelte.ts';
import type { ManageStream, PanelDeps } from '../manage.svelte.ts';
import type { Settings } from './cheats.svelte.ts';

export type FakeAnswer = { status: number; body: string } | null;

/** Answers by `METHOD path` (a function: by the body; `null`: no answer at all); what was asked, with its body. */
export function fakeServer(answers: Record<string, FakeAnswer | ((body: string | null) => FakeAnswer)>) {
  const asked: { key: string; body: string | null }[] = [];
  const requester: Requester = {
    request: async (method, path, body) => {
      const key = `${method} ${path}`;
      asked.push({ key, body: body ?? null });
      const answer = answers[key];
      if (answer === undefined) return { status: 404, body: '{"message": "Not found."}' };
      return typeof answer === 'function' ? answer(body ?? null) : answer;
    },
  };
  const count = (key: string) => asked.filter((a) => a.key === key).length;
  return { requester, asked, answers, count };
}

export const ok = (body: string) => ({ status: 200, body });

/** A clock that moves only when told, its timers, a page that can be hidden. */
export class FakeDeps implements PanelDeps {
  time = 1_765_800_000_000;
  hiddenNow = false;
  private timers = new Map<number, { at: number; run: () => void }>();
  private next = 1;
  private listeners = new Set<() => void>();

  now() {
    return this.time;
  }

  setTimeout(run: () => void, ms: number) {
    const id = this.next++;
    this.timers.set(id, { at: this.time + ms, run });
    return id;
  }

  clearTimeout(timer: unknown) {
    this.timers.delete(timer as number);
  }

  hidden() {
    return this.hiddenNow;
  }

  onVisibility(listener: () => void) {
    this.listeners.add(listener);
    return () => void this.listeners.delete(listener);
  }

  stream(): ManageStream {
    return { onerror: null, addEventListener() {}, close() {} };
  }

  hide(hidden: boolean) {
    this.hiddenNow = hidden;
    for (const listener of Array.from(this.listeners)) listener();
  }

  advance(ms: number) {
    const until = this.time + ms;
    for (;;) {
      const due = Array.from(this.timers.entries())
        .filter(([, t]) => t.at <= until)
        .sort((a, b) => a[1].at - b[1].at)[0];
      if (!due) break;
      this.timers.delete(due[0]);
      this.time = due[1].at;
      due[1].run();
    }
    this.time = until;
  }
}

/** Settings kept in a map. */
export class FakeSettings implements Settings {
  readonly kept = new Map<string, string>();

  load(key: string) {
    return this.kept.get(key) ?? null;
  }

  save(key: string, value: string | null) {
    if (value === null) this.kept.delete(key);
    else this.kept.set(key, value);
  }
}

/** Full screen as asked for, never left by the browser. */
export const noFullScreen: FullScreen = {
  set() {},
  onChange: () => () => {},
};

/** Lets the promises waiting settle. */
export const settled = async () => {
  for (let i = 0; i < 10; i++) await new Promise((resolve) => setTimeout(resolve, 0));
};
