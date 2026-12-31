// Motion that keeps a state of its own (motion.ts has the rest): what still shows while it leaves, and a number on
// its way to its value. Both are made while a component starts (their effects end with it).
import { untrack } from 'svelte';
import { count, motion, still } from './motion.ts';

/**
 * `on` while [open] says so and for the leaving time after: a popup's content, which is still seen while the popup
 * fades away.
 */
export function lingering(open: () => boolean): { readonly on: boolean } {
  let late = $state(false);
  $effect(() => {
    if (open()) {
      late = true;
      return;
    }
    if (!untrack(() => late)) return;
    if (still()) {
      late = false;
      return;
    }
    const timer = setTimeout(() => (late = false), motion().quick);
    return () => clearTimeout(timer);
  });
  return {
    get on() {
      return open() || late;
    },
  };
}

/**
 * `shown` follows [value] over the slow time instead of jumping to it, from 0 when it first has one (`null`: none,
 * and none shown).
 */
export function following(value: () => number | null): { readonly shown: number | null } {
  let shown = $state<number | null>(null);
  $effect(() => {
    const to = value();
    if (to === null) {
      shown = null;
      return;
    }
    return count(untrack(() => shown) ?? 0, to, (now) => (shown = now));
  });
  return {
    get shown() {
      return shown ?? value();
    },
  };
}
