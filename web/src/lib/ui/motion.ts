// The app's motion in one place. Its timings, curves and distances are app.css' `--t-*`, `--ease-*`, `--shift`
// (reduced motion: all 0); this reads them and animates with the Web Animations API, opacity and `translate`/`scale`
// only (the browser's compositor moves them: no layout, and an element's own `transform` stays its own).
//
// What arrives fades in from where it comes ([arrive]); a page builds up in a wave from its top ([builds]), from the
// side a view change heads to ([heads]). Nothing waits for an animation: an element is in its place and usable from
// the start, and an animation leaves nothing behind once it ran. Nothing is animated in a hidden tab.
import type { Attachment } from 'svelte/attachments';
import type { TransitionConfig } from 'svelte/transition';

/** The timings in ms, the curves as CSS writes them, the distance in px. */
export interface Motion {
  /** A press's answer. */
  press: number;
  /** Leaving, and small changes. */
  quick: number;
  /** Arriving, and moving to another place. */
  move: number;
  /** A bar or a number going to its value. */
  slow: number;
  /** How much later a page's far corner builds up than its top. */
  wave: number;
  /** A slot's effect when it is unlocked, done or released. */
  moment: number;
  easeOut: string;
  easeIn: string;
  easeMove: string;
  /** How far something arriving comes. */
  shift: number;
}

/** The custom properties read, by what they are here. */
export const MOTION_PROPERTIES: Record<keyof Motion, string> = {
  press: '--t-press',
  quick: '--t-quick',
  move: '--t-move',
  slow: '--t-slow',
  wave: '--t-wave',
  moment: '--t-moment',
  easeOut: '--ease-out',
  easeIn: '--ease-in',
  easeMove: '--ease-move',
  shift: '--shift',
};

/** `220ms`, `0.2s` or `12px` as a number (seconds as ms); anything else 0. */
export function cssNumber(value: string): number {
  const match = /^\s*(-?\d*\.?\d+)(ms|s|px)?\s*$/.exec(value);
  if (!match) return 0;
  return Number(match[1]) * (match[2] === 's' ? 1000 : 1);
}

/** The motion as [css] has it (a custom property's value by its name); a missing curve is linear. */
export function readMotion(css: (name: string) => string): Motion {
  const time = (key: keyof Motion) => cssNumber(css(MOTION_PROPERTIES[key]));
  const curve = (key: keyof Motion) => css(MOTION_PROPERTIES[key]).trim() || 'linear';
  return {
    press: time('press'),
    quick: time('quick'),
    move: time('move'),
    slow: time('slow'),
    wave: time('wave'),
    moment: time('moment'),
    easeOut: curve('easeOut'),
    easeIn: curve('easeIn'),
    easeMove: curve('easeMove'),
    shift: time('shift'),
  };
}

const NONE: Motion = readMotion(() => '');
let read: Motion | null = null;
let watching = false;

/** The page's motion: read once, and again when the device's reduced-motion setting changes. */
export function motion(): Motion {
  if (typeof document === 'undefined') return NONE;
  if (!watching) {
    watching = true;
    window.matchMedia?.('(prefers-reduced-motion: reduce)').addEventListener?.('change', () => (read = null));
  }
  if (!read) {
    const style = getComputedStyle(document.documentElement);
    read = readMotion((name) => style.getPropertyValue(name));
  }
  return read;
}

/** Nothing is animated: reduced motion (no timings), or nobody sees the tab. */
export function still(): boolean {
  return typeof document === 'undefined' || document.visibilityState === 'hidden' || motion().move === 0;
}

/** A CSS curve as a function of 0 … 1 (the browser's own reading of it); no curve: linear. */
export function curveOf(easing: string): (t: number) => number {
  let effect: KeyframeEffect;
  try {
    effect = new KeyframeEffect(null, null, { duration: 1000, easing, fill: 'both' });
  } catch {
    return (t) => t;
  }
  const animation = new Animation(effect, null);
  return (t) => {
    animation.currentTime = t * 1000;
    return effect.getComputedTiming().progress ?? t;
  };
}

/** Where a view comes from: `below` (a page loading), or the side a view change heads to. */
export type Heading = 'below' | 'forward' | 'back';

let heading: Heading = 'below';
/** A view change is under way since [heads], until the page has been drawn anew. */
let changing = false;

/**
 * A view change from a view [from] levels deep to one [to] deep (the sessions 0, a dashboard 1, …): deeper comes from
 * the right, back from the left, the same depth from below.
 */
export function heads(from: number, to: number) {
  heading = to > from ? 'forward' : to < from ? 'back' : 'below';
  if (changing || typeof window === 'undefined') return;
  changing = true;
  // After the change is drawn (Svelte's updates are microtasks)
  setTimeout(() => (changing = false));
}

/** The offset something arriving starts at, by where the view change heads. */
function offset(m: Motion): [number, number] {
  return (
    heading === 'forward' ? [m.shift, 0]
    : heading === 'back' ? [-m.shift, 0]
    : [0, m.shift]
  );
}

/** What an animation of [arrive] is called (`Animation.id`): a page can tell them from others. */
export const ARRIVAL = 'arrive';
/** A bar filling ([fills]). */
export const FILLING = 'fill';

const arriving = new WeakMap<Element, Animation>();

/**
 * [node] arrives: fades in while it comes [x], [y] px to its place, after [delay] ms. Its place and size are its own
 * from the start. Once more on the same node starts anew. The answer is its animation (none while nothing moves).
 */
export function arrive(
  node: Element,
  { x = 0, y = 0, delay = 0 }: { x?: number; y?: number; delay?: number } = {},
): Animation | null {
  if (still()) return null;
  const m = motion();
  arriving.get(node)?.cancel();
  // One keyframe: to the element's own opacity and place, whatever they are
  const animation = node.animate([{ offset: 0, opacity: 0, translate: `${x}px ${y}px` }], {
    duration: m.move,
    delay,
    easing: m.easeOut,
    fill: 'backwards',
  });
  animation.id = ARRIVAL;
  arriving.set(node, animation);
  return animation;
}

/** At most this many parts of one container build up one by one; the rest is there at once. */
const MOST = 24;
/** A part at the window's right starts this much of the wave later than one at its left. */
const ACROSS = 0.5;

const unit = (value: number) => Math.min(1, Math.max(0, value));

/**
 * How long after the build-up's start each of [parts] arrives, by where it is now; `null`: it is out of sight
 * ([reach]: more than that many window heights down).
 */
function wave(parts: Element[], m: Motion, reach = 1): (number | null)[] {
  const high = window.innerHeight;
  const wide = window.innerWidth;
  return parts.map((node) => {
    const box = node.getBoundingClientRect();
    if (box.width === 0 || box.height === 0 || box.bottom <= 0 || box.top >= high * reach) return null;
    return m.wave * (unit(box.top / high) + ACROSS * unit(box.left / wide));
  });
}

/** Parts this many window heights down count at first: the layout settling may bring them into sight. */
const NEAR = 1.5;

/**
 * [root]'s parts (its children in sight, at most [MOST]) arrive one after the other, by where they are: from the
 * window's top to its bottom, a little later to the right. Not those in [seen] (they arrived before); what it finds
 * is put there. Their places are taken again once the first picture is drawn: a part that measures its own width
 * (a grid's columns) has its layout only then.
 */
export function build(root: Element, seen: WeakSet<Element> = new WeakSet()) {
  const fresh = Array.from(root.children).filter((node) => !seen.has(node));
  for (const node of fresh) seen.add(node);
  if (still()) return;
  const m = motion();
  const [x, y] = offset(m);
  // All measured, then all animated: one layout
  const parts: Element[] = [];
  const going: (Animation | null)[] = [];
  wave(fresh, m, NEAR).forEach((delay, at) => {
    if (delay === null || parts.length === MOST) return;
    parts.push(fresh[at]!);
    going.push(arrive(fresh[at]!, { x, y, delay }));
  });
  // The second frame: the first one's callbacks run before its layout
  requestAnimationFrame(() =>
    requestAnimationFrame(() => {
      wave(parts, m).forEach((delay, at) => {
        const animation = going[at];
        if (!animation || animation.playState !== 'running') return;
        if (delay === null) animation.cancel();
        else animation.effect?.updateTiming({ delay });
      });
    }),
  );
}

/**
 * An attachment: the element's children build up ([build]) when it shows, and what is new of them whenever [key]
 * changes to another value (`null`, `undefined` or `false`: nothing to build yet). The same data asked for again is
 * the same key: no build-up. [late]: children that come in while the page still builds up (their data was still on its
 * way) arrive too.
 */
export function builds(key: () => unknown = () => true, { late = false } = {}): Attachment<Element> {
  let built: unknown = null;
  const seen = new WeakSet<Element>();
  return (node) => {
    const now = key();
    if (now == null || now === false || now === built) return;
    built = now;
    build(node, seen);
    if (!late || still()) return;
    const observer = new MutationObserver(() => build(node, seen));
    observer.observe(node, { childList: true });
    const timer = setTimeout(() => observer.disconnect(), motion().wave + motion().slow);
    return () => {
      clearTimeout(timer);
      observer.disconnect();
    };
  };
}

/**
 * An attachment: the element shakes its head once whenever [key] changes to another value that says something (a
 * refusal's text).
 */
export function refuses(key: () => unknown): Attachment<Element> {
  let said: unknown;
  let first = true;
  return (node) => {
    const now = key();
    const changed = !first && now !== said;
    first = false;
    said = now;
    if (!changed || now == null || now === '' || now === false || still()) return;
    const m = motion();
    const far = m.shift / 2;
    node.animate(
      { translate: ['0px', `${-far}px`, `${far * 0.8}px`, `${-far * 0.5}px`, '0px'] },
      { duration: m.move * 1.5, easing: m.easeMove },
    );
  };
}

/**
 * An attachment: the element itself arrives whenever [key] changes to another value after it first showed (what
 * shows then is its page's build-up), from the side [from] says (1: the right, -1: the left, 0: below).
 */
export function arrives(key: () => unknown, from: () => number = () => 0): Attachment<Element> {
  let shown: unknown;
  let first = true;
  return (node) => {
    const now = key();
    if (first) {
      first = false;
      shown = now;
      return;
    }
    if (now == null || now === false || now === shown) {
      shown = now;
      return;
    }
    shown = now;
    const side = from();
    const m = motion();
    arrive(node, side === 0 ? { y: m.shift } : { x: Math.sign(side) * m.shift });
  };
}

/** At most this many elements move at once ([moved]); the rest is in its place at once. */
const MOST_MOVED = 64;
const moving = new WeakMap<Element, Animation>();

/**
 * Elements that changed their places move there: [from] has where each was drawn before the change; those in sight
 * (before or after) start from there.
 */
export function moved(from: Map<Element, DOMRect>) {
  if (still()) return;
  const m = motion();
  const high = window.innerHeight;
  const moves: [Element, number, number][] = [];
  // One still on its way starts anew from where it is drawn
  for (const node of from.keys()) moving.get(node)?.cancel();
  for (const [node, before] of from) {
    if (moves.length === MOST_MOVED) break;
    if (!node.isConnected) continue;
    const now = node.getBoundingClientRect();
    const x = before.left - now.left;
    const y = before.top - now.top;
    if (Math.abs(x) < 1 && Math.abs(y) < 1) continue;
    if ((before.bottom <= 0 || before.top >= high) && (now.bottom <= 0 || now.top >= high)) continue;
    moves.push([node, x, y]);
  }
  for (const [node, x, y] of moves) {
    moving.set(
      node,
      node.animate([{ offset: 0, translate: `${x}px ${y}px` }], { duration: m.move, easing: m.easeMove }),
    );
  }
}

const pushing = new WeakMap<Element, Animation>();

/**
 * Rows came in on top of a list: [list] (what holds its rows) slides down by their height while they ([fresh], its
 * first rows) fade in. Not for more than fit into [room] px (they are just there).
 */
export function pushed(list: Element, fresh: Element[], room: number) {
  if (still() || fresh.length === 0) return;
  const height = fresh.reduce((sum, row) => sum + row.getBoundingClientRect().height, 0);
  if (height <= 0 || height > room) return;
  const m = motion();
  pushing.get(list)?.cancel();
  pushing.set(
    list,
    list.animate([{ offset: 0, translate: `0 ${-height}px` }], { duration: m.move, easing: m.easeOut }),
  );
  for (const row of fresh) row.animate([{ offset: 0, opacity: 0 }], { duration: m.move, easing: m.easeOut });
}

/** At most this many bars start filling in one frame (a large session has hundreds). */
const MOST_BARS = 48;
let bars = 0;

/**
 * An attachment for a bar's filled part: it grows from nothing to its width when it first shows, once the page's
 * build-up is under way.
 */
export const fills: Attachment<Element> = (node) => {
  if (still()) return;
  if (bars === 0) requestAnimationFrame(() => (bars = 0));
  if (bars++ >= MOST_BARS) return;
  const m = motion();
  const animation = node.animate([{ offset: 0, scale: '0 1' }], {
    duration: m.slow,
    delay: m.move,
    easing: m.easeOut,
    fill: 'backwards',
  });
  animation.id = FILLING;
};

/**
 * An attachment: the element pops (a little larger and back) once whenever [key] changes to another value after it
 * first showed: a state that changed.
 */
export function pops(key: () => unknown): Attachment<Element> {
  let shown: unknown;
  let first = true;
  return (node) => {
    const now = key();
    const changed = !first && now !== shown;
    first = false;
    shown = now;
    if (!changed || still()) return;
    const m = motion();
    node.animate({ scale: [1, 1.14, 1] }, { duration: m.move * 1.5, easing: m.easeMove });
  };
}

/** What takes another's place (Svelte's `in:`, an icon in a `{#key}`): it grows into it. */
export function swaps(_node: Element): TransitionConfig {
  const m = motion();
  if (still()) return {};
  return {
    duration: m.move,
    easing: curveOf(m.easeOut),
    css: (t) => `opacity: ${t}; scale: ${0.5 + 0.5 * t}`,
  };
}

/**
 * A notice coming (Svelte's `in:`): fading in, from a little above. Local: only where its own block shows it, not with
 * its page.
 */
export function appears(_node: Element): TransitionConfig {
  const m = motion();
  if (still()) return {};
  return {
    duration: m.move,
    easing: curveOf(m.easeOut),
    css: (t, u) => `opacity: ${t}; translate: 0 ${-u * m.shift * 0.5}px`,
  };
}

/** A notice going (Svelte's `out:`): fading away where it is, then out of the page. */
export function fades(_node: Element): TransitionConfig {
  const m = motion();
  if (still()) return {};
  return { duration: m.quick, css: (t) => `opacity: ${t}` };
}

/**
 * A modal dialog (app.css' `dialog.sheet`) leaving (Svelte's `out:…|global`, and the same as `in:…|global`: it comes
 * back if its owner shows it again meanwhile): kept in the page while it fades away. Its component closes it when
 * this starts (`onoutrostart`: the page is usable and the focus back at once) and shows it again on `onintrostart`.
 * Not kept: one that isn't open, and during a view change (its whole page would be kept with it).
 */
export function leaves(node: HTMLDialogElement, _: unknown, { direction }: { direction: string }): TransitionConfig {
  if (direction !== 'out' || !node.open || changing || still() || !CSS.supports('overlay', 'auto')) return {};
  return { duration: motion().quick };
}

/**
 * Follows a number to where it goes: [show] gets every value from [from] to [to] over the slow time, the last one
 * exactly [to]. The answer stops it.
 */
export function count(from: number, to: number, show: (value: number) => void): () => void {
  if (still() || from === to) {
    show(to);
    return () => {};
  }
  const m = motion();
  const eased = curveOf(m.easeOut);
  const start = performance.now();
  show(from);
  let frame = requestAnimationFrame(function step(now) {
    const t = unit((now - start) / m.slow);
    show(t === 1 ? to : from + (to - from) * eased(t));
    if (t < 1) frame = requestAnimationFrame(step);
  });
  return () => cancelAnimationFrame(frame);
}
