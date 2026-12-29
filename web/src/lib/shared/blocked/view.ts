// The picture's lines as SVG paths, their corners rounded, and the room beside a box where its lines part
import type { Point } from '../maps/layout.ts';
import type { Layout, Line } from './layout.ts';

const CORNER = 5;
const ARROW = { length: 6, half: 3.5 };
/**
 * "one of" or "all of": from the box's edge on, at most so wide (or not at all), the ground under them beyond them; how
 * far that ends above the line, how tall it is, how far an upright line stays away from it.
 */
export const WORDS = { at: 3, least: 14, most: 52, pad: 2, above: 2, band: 18, clear: 2.5 };

const level = (a: Point, b: Point) => a.x !== b.x;
const lengthOf = (a: Point, b: Point) => Math.abs(b.x - a.x) + Math.abs(b.y - a.y);

/**
 * Each line's radius at each of its points. Lines that run together turn at the same point the same way: there they
 * take the least radius any of them may have, so that their corners lie on each other too.
 */
export function radiiOf(lines: Line[]): number[][] {
  const least = new Map<string, number>();
  const corners = lines.map(({ points }) =>
    points.map((at, i) => {
      const [before, after] = [points[i - 1], points[i + 1]];
      if (!before || !after || level(before, at) === level(at, after)) return null;
      const way = [before, after].map(({ x, y }) => `${Math.sign(x - at.x)},${Math.sign(y - at.y)}`);
      const key = `${at.x},${at.y} ${way.join(' ')}`;
      const own = Math.min(CORNER, lengthOf(before, at) / 2, lengthOf(at, after) / 2);
      least.set(key, Math.min(least.get(key) ?? own, own));
      return key;
    }),
  );
  return corners.map((keys) => keys.map((key) => (key === null ? 0 : least.get(key)!)));
}

/** How wide the words beside box `b` may be, whose lines part there; 0: too little. */
export function wordsRoom({ boxAt, lines }: Layout, b: number): number {
  const { x, width, middle } = boxAt[b]!;
  const from = x + width + WORDS.at;
  const bottom = middle - WORDS.above;
  let room = WORDS.most;
  for (const { points } of lines) {
    points.forEach((at, i) => {
      const before = points[i - 1];
      if (!before || at.x !== before.x || at.x <= x + width) return;
      const beside = Math.min(at.y, before.y) < bottom && Math.max(at.y, before.y) > bottom - WORDS.band;
      if (beside) room = Math.min(room, at.x - WORDS.clear - WORDS.pad - from);
    });
  }
  return room < WORDS.least ? 0 : room;
}

const svg = (value: number) => `${Math.round(value * 100) / 100}`;
const spot = (x: number, y: number) => `${svg(x)} ${svg(y)}`;

/** A line's path; it stops half an arrow head short of its end, which the head covers. */
export function linePath(points: Point[], radii: number[]): string {
  const [first, end, before] = [points[0], points.at(-1), points.at(-2)];
  if (!first || !end || !before) return '';
  let path = `M${spot(first.x, first.y)}`;
  for (let i = 1; i < points.length - 1; i++) {
    const { x, y } = points[i]!;
    const r = radii[i]!;
    const beside = (to: Point) => spot(x + Math.sign(to.x - x) * r, y + Math.sign(to.y - y) * r);
    path += r <= 0 ? `L${spot(x, y)}` : `L${beside(points[i - 1]!)}Q${spot(x, y)} ${beside(points[i + 1]!)}`;
  }
  const straight = end.y === before.y && end.x > before.x;
  const short = straight ? Math.max(Math.min(ARROW.length / 2, end.x - before.x - radii.at(-2)!), 0) : 0;
  return `${path}L${spot(end.x - short, end.y)}`;
}

/** An arrow head to the right with its tip at a point. */
export function arrowPath({ x, y }: Point): string {
  const back = x - ARROW.length;
  return `M${spot(x, y)}L${spot(back, y - ARROW.half)}L${spot(back, y + ARROW.half)}Z`;
}
