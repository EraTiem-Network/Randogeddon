// A slot's maps' state with a made-up clock, page and full screen: the map keeps PopTracker's last running answer for
// a few seconds and lets it go by itself, the item grid's states are kept through answers without them, the Follow
// toggle shows once the pack's logic was seen; the pack's logic is asked for every 3 seconds (15 without an answer),
// not while the page is hidden, and no more once stopped; the browser's choices and their reset; the map's size with
// the page's full screen. The answers are the e2e tests' fixtures, decoded by the library.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it, vi } from 'vitest';

// The browser's storage, before the choices are read
const stored = vi.hoisted(() => {
  const values = new Map<string, string>();
  (globalThis as { localStorage?: unknown }).localStorage = {
    getItem: (key: string) => values.get(key) ?? null,
    setItem: (key: string, value: string) => void values.set(key, value),
    removeItem: (key: string) => void values.delete(key),
  };
  return values;
});

import { decodePackLogic, type PackLogicJs } from '#lib/shared.ts';
import {
  chooseFollow,
  chooseView,
  mapSettings,
  MapSizing,
  resetMapSettings,
  SlotMapState,
  type FullScreen,
  type MapDeps,
} from './maps.svelte.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../e2e/fixtures/${name}`, import.meta.url)), 'utf8');

const RUNNING = decodePackLogic(fixture('pack-logic.json'))!;
const BUSY = decodePackLogic(JSON.stringify({ status: 'BUSY' }))!;
const STARTING = decodePackLogic(JSON.stringify({ status: 'STARTING' }))!;

/** A clock that moves only when told, its timers, and a page that can be hidden. */
class FakeDeps implements MapDeps {
  time = 1_000_000;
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

  hide(hidden: boolean) {
    this.hiddenNow = hidden;
    for (const listener of Array.from(this.listeners)) listener();
  }

  /** [ms] later: the timers due run, in their order. */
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

const settled = () => new Promise((resolve) => setTimeout(resolve, 0));

describe('a slot map state', () => {
  it('keeps the last running answer a few seconds over a failed one, then lets it go by itself', () => {
    const deps = new FakeDeps();
    const state = new SlotMapState(deps);
    state.take(RUNNING);
    expect(state.mapLogic).toBe(RUNNING);
    expect(state.answered).toBe(true);
    deps.advance(2_000);
    state.take(null);
    expect(state.logic).toBeNull();
    expect(state.mapLogic).toBe(RUNNING);
    deps.advance(10_000);
    expect(state.mapLogic).toBeNull();
  });

  it('keeps the item grid\'s states through answers without them, live only while running', () => {
    const state = new SlotMapState(new FakeDeps());
    state.take(RUNNING);
    expect(state.items?.count).toBeGreaterThan(0);
    expect(state.itemsLive).toBe(true);
    expect(state.itemsAt).toBe(RUNNING.itemsAt);
    state.take(BUSY);
    expect(state.items?.count).toBeGreaterThan(0);
    expect(state.itemsLive).toBe(false);
  });

  it('shows Follow once the pack\'s logic ran or started', () => {
    const state = new SlotMapState(new FakeDeps());
    state.take(BUSY);
    expect(state.logicSeen).toBe(false);
    state.take(STARTING);
    expect(state.logicSeen).toBe(true);
    state.take(null);
    expect(state.logicSeen).toBe(true);
  });

  it('asks every 3 seconds with an answer, every 15 without, not while hidden, no more once stopped', async () => {
    const deps = new FakeDeps();
    const state = new SlotMapState(deps);
    const asked: boolean[] = [];
    let answer: PackLogicJs | null = RUNNING;
    const stop = state.poll(async (items) => {
      asked.push(items);
      return answer;
    }, true);
    await settled();
    expect(asked).toEqual([true]);
    deps.advance(2_999);
    await settled();
    expect(asked).toHaveLength(1);
    deps.advance(1);
    await settled();
    expect(asked).toHaveLength(2);
    // None: 15 seconds
    answer = null;
    deps.advance(3_000);
    await settled();
    expect(asked).toHaveLength(3);
    deps.advance(14_999);
    await settled();
    expect(asked).toHaveLength(3);
    deps.advance(1);
    await settled();
    expect(asked).toHaveLength(4);
    // Hidden: it waits until the page shows again
    deps.hide(true);
    deps.advance(60_000);
    await settled();
    expect(asked).toHaveLength(4);
    deps.hide(false);
    await settled();
    expect(asked).toHaveLength(5);
    stop();
    deps.advance(60_000);
    await settled();
    expect(asked).toHaveLength(5);
  });

  it('keeps a map\'s own view and lets the others go', () => {
    const state = new SlotMapState(new FakeDeps());
    state.setView(0, { scale: 2, x: 0, y: 0 } as never);
    state.setView(1, { scale: 3, x: 0, y: 0 } as never);
    state.keepOnlyView(1);
    expect(Object.keys(state.views)).toEqual(['1']);
    state.setView(1, null);
    expect(state.views).toEqual({});
    state.setItemTab('compact/0', 2);
    expect(state.itemTabs['compact/0']).toBe(2);
  });
});

describe('the map\'s choices', () => {
  it('are kept under the old app\'s keys and go back to the defaults', () => {
    chooseView('GENERATED');
    chooseFollow(false);
    expect(mapSettings.view).toBe('GENERATED');
    expect(stored.get('ap-map-view')).toBe('generated');
    expect(stored.get('ap-map-follow')).toBe('off');
    chooseView('PACK_LOGIC');
    expect(stored.has('ap-map-view')).toBe(false);
    resetMapSettings();
    expect(mapSettings.view).toBe('PACK_LOGIC');
    expect(mapSettings.follow).toBe(true);
    expect(mapSettings.links).toBe(false);
  });
});

describe('the map\'s size', () => {
  it('takes the page into full screen and out, and Escape past the page leaves it over the window', () => {
    const calls: boolean[] = [];
    let changed: (on: boolean) => void = () => {};
    const screen: FullScreen = {
      set: (on) => void calls.push(on),
      onChange: (listener) => {
        changed = listener;
        return () => {};
      },
    };
    const sizing = new MapSizing(screen);
    sizing.larger();
    expect(sizing.size).toBe('WINDOW');
    expect(calls).toEqual([]);
    sizing.larger();
    expect(sizing.size).toBe('FULL_SCREEN');
    expect(calls).toEqual([true]);
    changed(false);
    expect(sizing.size).toBe('WINDOW');
    sizing.change('FULL_SCREEN');
    sizing.dispose();
    expect(calls).toEqual([true, true, false]);
  });
});
