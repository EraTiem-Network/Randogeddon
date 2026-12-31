// The replay's orbit on a canvas: every slot a planet with its progress as a ring, every item a comet from its finder
// to its receiver, a goal and a slot that opens as waves
import { REPLAY, type ReplayJs, type ReplayStateJs } from '#lib/shared.ts';

/** The theme's colours, read for the canvas. */
export interface Palette {
  text: string;
  muted: string;
  panel: string;
  ring: string;
  ok: string;
  key: string;
  progression: string;
  useful: string;
  trap: string;
  hues: string[];
  font: string;
}

type Point = [number, number];
interface Flight {
  by: number;
  to: number;
  kind: number;
  at: number;
}
interface Wave {
  slot: number;
  goal: boolean;
  at: number;
}

const FLIGHT_MS = 900;
const WAVE_MS = 1600;
/** With this many on their way, only progression flies too. */
const MOST_FLIGHTS = 90;
/** And never more than this many at once (a release sends hundreds). */
const MOST_AT_ALL = 260;

export class Orbit {
  private flights: Flight[] = [];
  private waves: Wave[] = [];

  constructor(
    private readonly replay: ReplayJs,
    /** Without movement: the planets and their rings only. */
    private readonly still: boolean,
  ) {}

  /** The events `from` to before `to` happen at `now`. */
  hear(from: number, to: number, now: number) {
    if (this.still) return;
    for (let i = from; i < to; i++) {
      const { kind, by, to: receiver } = this.replay.row(i);
      if (kind === REPLAY.goal || kind === REPLAY.open) {
        if (by >= 0) this.waves.push({ slot: by, goal: kind === REPLAY.goal, at: now });
      } else if (kind < REPLAY.goal && (by >= 0 || receiver >= 0)) {
        const most = kind === REPLAY.progression ? MOST_AT_ALL : MOST_FLIGHTS;
        if (this.flights.length < most) this.flights.push({ by, to: receiver, kind, at: now });
      }
    }
  }

  clear() {
    this.flights = [];
    this.waves = [];
  }

  draw(
    x: CanvasRenderingContext2D, width: number, height: number, now: number, state: ReplayStateJs, look: Palette,
    /** The middle's two lines. */
    middle: [string, string],
    /** A slot's picture, once there. */
    picture: (slot: number) => CanvasImageSource | null,
    percent: (slot: number) => string,
  ) {
    const { slots } = this.replay;
    const count = slots.length;
    const wide = width > 640;
    const [cx, cy] = [width / 2, height / 2 + 6];
    const ry = Math.min(width * 0.4, height * (wide ? 0.35 : 0.39));
    const rx = wide ? Math.min(width * 0.36, ry * 1.6) : Math.min(ry, width * 0.41);
    // The room each planet has on the way round
    const room = (Math.PI * (3 * (rx + ry) - Math.sqrt((3 * rx + ry) * (rx + 3 * ry)))) / Math.max(1, count);
    const r = Math.max(6, Math.min(30, ry * 0.15, room * 0.36));
    const line = Math.max(2, r / 6);
    const labels = wide && room > 58;
    const place = (slot: number): Point => {
      if (slot < 0) return [cx, cy];
      const angle = -Math.PI / 2 + (slot / count) * 2 * Math.PI;
      return [cx + rx * Math.cos(angle), cy + ry * Math.sin(angle)];
    };
    const text = (words: string, at: Point, size: number, color: string, align: CanvasTextAlign, bold = false) => {
      x.font = `${bold ? '700 ' : ''}${size}px ${look.font}`;
      x.fillStyle = color;
      x.textAlign = align;
      x.textBaseline = 'middle';
      x.fillText(words, at[0], at[1]);
    };
    const circle = ([px, py]: Point, radius: number, share = 1) => {
      x.beginPath();
      x.arc(px, py, radius, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * share);
    };

    x.clearRect(0, 0, width, height);
    x.lineCap = 'round';
    this.flights = this.flights.filter(({ at }) => now - at < FLIGHT_MS);
    for (const flight of this.flights) this.comet(x, flight, now, place, [cx, cy], look);

    slots.forEach((slot, i) => {
      const at = place(i);
      const done = state.goal[i] || state.released[i];
      const color = done ? look.ok : look.hues[i]!;
      const share = this.replay.share(state, i);
      x.globalAlpha = state.open[i] ? 1 : 0.35;
      x.fillStyle = look.panel;
      circle(at, r);
      x.fill();
      x.lineWidth = line;
      x.strokeStyle = look.ring;
      circle(at, r + line);
      x.stroke();
      if (share > 0) {
        x.strokeStyle = color;
        circle(at, r + line, share);
        x.stroke();
      }
      const icon = picture(i);
      if (icon) x.drawImage(icon, at[0] - r * 0.62, at[1] - r * 0.62, r * 1.24, r * 1.24);
      else if (r >= 9) text(slot.initials, at, r * 0.8, color, 'center', true);
      if (labels) {
        const centred = Math.abs(at[0] - cx) < rx * 0.12;
        const right = at[0] > cx;
        const align = centred ? 'center' : right ? 'left' : 'right';
        const lx = centred ? at[0] : at[0] + (right ? 1 : -1) * (r + line * 2 + 6);
        const ly = centred ? at[1] + (at[1] < cy ? -(r + line * 2 + 24) : r + line * 2 + 12) : at[1] - 8;
        const most = centred ? room : right ? width - lx - 6 : lx - 6;
        text(shortened(x, slot.game, most, `700 13px ${look.font}`), [lx, ly], 13, look.text, align, true);
        const below = `${slot.person} · ${percent(i)}`;
        text(shortened(x, below, most, `12px ${look.font}`), [lx, ly + 16], 12, look.muted, align);
      }
      x.globalAlpha = 1;
    });

    this.waves = this.waves.filter(({ at }) => now - at < WAVE_MS);
    for (const { slot, goal, at } of this.waves) {
      x.strokeStyle = goal ? look.ok : look.key;
      x.lineWidth = 3;
      for (let k = 0; k < 3; k++) {
        const p = (now - at) / WAVE_MS - k * 0.12;
        if (p < 0) continue;
        x.globalAlpha = Math.max(0, 1 - p * 1.3);
        circle(place(slot), r + 8 + p * 70);
        x.stroke();
      }
      x.globalAlpha = 1;
    }

    text(middle[0], [cx, cy - 8], wide ? 40 : 30, look.text, 'center', true);
    text(middle[1], [cx, cy + (wide ? 24 : 18)], wide ? 13 : 12, look.muted, 'center');
  }

  private comet(
    x: CanvasRenderingContext2D, { by, to, kind, at }: Flight, now: number, place: (slot: number) => Point,
    [cx, cy]: Point, look: Palette,
  ) {
    const p = (now - at) / FLIGHT_MS;
    const [ax, ay] = place(by);
    const [bx, by_] = place(to);
    // Past the middle, not through it; its own item turns back halfway there
    const own = by === to;
    const mx = own ? (ax + cx) / 2 : cx + (ax + bx - 2 * cx) * 0.16;
    const my = own ? (ay + cy) / 2 : cy + (ay + by_ - 2 * cy) * 0.16;
    const on = (t: number): Point => [
      (1 - t) ** 2 * ax + 2 * t * (1 - t) * mx + t * t * bx,
      (1 - t) ** 2 * ay + 2 * t * (1 - t) * my + t * t * by_,
    ];
    const bright = kind === REPLAY.progression;
    x.strokeStyle = bright
      ? look.progression
      : kind === REPLAY.trap
        ? look.trap
        : kind === REPLAY.useful
          ? look.useful
          : look.muted;
    for (let k = 0; k < 8; k++) {
      const start = Math.max(0, p - k * 0.025);
      x.globalAlpha = (1 - k / 8) * (bright ? 0.9 : 0.4);
      x.lineWidth = (bright ? 3.4 : 1.6) * (1 - k / 9);
      x.beginPath();
      x.moveTo(...on(start));
      x.lineTo(...on(Math.max(0, start - 0.025)));
      x.stroke();
    }
    x.globalAlpha = 1;
    if (bright) {
      x.fillStyle = look.text;
      x.beginPath();
      x.arc(...on(p), 2.4, 0, 2 * Math.PI);
      x.fill();
    }
  }
}

function shortened(x: CanvasRenderingContext2D, words: string, most: number, font: string): string {
  x.font = font;
  let shown = words;
  while (shown.length > 2 && x.measureText(shown).width > most) shown = `${shown.slice(0, -2).trimEnd()}…`;
  return shown;
}
