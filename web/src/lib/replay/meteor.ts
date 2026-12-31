// The logo's fall on a canvas: a meteor from the window's upper left (its flames point there), faster and larger the
// nearer it is, with fire, smoke and sparks behind it; the impact (a flash, a shaking window, waves over the ground,
// burning debris), then confetti. The logo itself is the page's picture, moved by `place`.

type Point = [number, number];

interface Bit {
  x: number;
  y: number;
  vx: number;
  vy: number;
  /** Its age and its life, in seconds. */
  age: number;
  life: number;
  size: number;
  kind: 'fire' | 'smoke' | 'spark' | 'ember' | 'confetti';
  color: string;
  turn: number;
}

/** How long it falls. */
export const FALL_S = 1.35;
const CONFETTI_S = FALL_S + 0.45;
const BITS = 170;

/** A soft ball of light or smoke, drawn once and then only scaled. */
function ball(color: string, middle: string): HTMLCanvasElement {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = 64;
  const x = canvas.getContext('2d')!;
  const light = x.createRadialGradient(32, 32, 0, 32, 32, 32);
  light.addColorStop(0, middle);
  light.addColorStop(0.35, color);
  light.addColorStop(1, 'rgb(0 0 0 / 0%)');
  x.fillStyle = light;
  x.fillRect(0, 0, 64, 64);
  return canvas;
}

/** How far on its way it is after `t` seconds, 0 to 1: it gets faster. */
export const fallen = (t: number) => Math.min(1, Math.max(0, t / FALL_S)) ** 1.9;

/** The logo's place against where it lands, its size, and how the window shakes, `t` seconds after the start. */
export function place(t: number, distance: number): { x: number; y: number; scale: number; shake: Point } {
  if (t < FALL_S) {
    const left = 1 - fallen(t);
    return { x: -distance * left, y: -distance * left, scale: 1 - 0.62 * left, shake: [0, 0] };
  }
  const since = t - FALL_S;
  const force = 16 * Math.exp(-5 * since);
  // It is pressed flat for a moment and springs back
  const scale = 1 - 0.2 * Math.exp(-7 * since) * Math.cos(22 * since);
  return { x: 0, y: 0, scale, shake: [force * Math.sin(71 * since), force * Math.cos(83 * since)] };
}

export class Meteor {
  private bits: Bit[] = [];
  private last = 0;
  private hit = false;
  private party = false;
  /** Fire is laid along the way it came since the last picture, so a slow browser's trail has no gaps. */
  private due = 0;
  /** The fire as it cools down: white hot, yellow, orange, red. */
  private readonly fire = [
    ball('rgb(255 214 120 / 60%)', 'rgb(255 250 225)'),
    ball('rgb(255 168 50 / 55%)', 'rgb(255 214 110)'),
    ball('rgb(255 98 30 / 50%)', 'rgb(255 140 50)'),
    ball('rgb(170 36 14 / 45%)', 'rgb(200 56 22)'),
  ];
  private readonly smoke = ball('rgb(120 112 128 / 55%)', 'rgb(140 132 148 / 90%)');

  constructor(
    /** Where the logo's middle lands, its size, and how far it comes from. */
    private readonly target: Point,
    private readonly size: number,
    private readonly distance: number,
    private readonly colors: string[],
  ) {}

  draw(x: CanvasRenderingContext2D, width: number, height: number, t: number) {
    const dt = Math.min(0.05, Math.max(0, t - this.last));
    this.trail(this.last, t);
    this.last = t;
    if (!this.hit && t >= FALL_S) this.impact();
    if (!this.party && t >= CONFETTI_S) this.confetti(width);

    x.clearRect(0, 0, width, height);
    this.move(dt);
    // Smoke first, then what glows, each on what is there already
    for (const bit of this.bits) if (bit.kind === 'smoke') this.dot(x, bit);
    if (t < FALL_S) this.glow(x, t);
    else this.afterglow(x, t - FALL_S, width, height);
    x.globalCompositeOperation = 'lighter';
    for (const bit of this.bits) if (bit.kind !== 'smoke' && bit.kind !== 'confetti') this.dot(x, bit);
    x.globalCompositeOperation = 'source-over';
    for (const bit of this.bits) if (bit.kind === 'confetti') this.dot(x, bit);
    x.globalAlpha = 1;
  }

  private middle(t: number): [number, number, number] {
    const { x, y, scale } = place(t, this.distance);
    return [this.target[0] + x, this.target[1] + y, scale];
  }

  private trail(from: number, to: number) {
    if (from >= FALL_S) return;
    this.due += (Math.min(to, FALL_S) - from) * 620;
    const count = Math.floor(this.due);
    this.due -= count;
    for (let i = 0; i < count; i++) {
      const t = from + ((Math.min(to, FALL_S) - from) * (i + 1)) / count;
      const [mx, my, scale] = this.middle(t);
      const wide = this.size * scale * 0.34;
      // Behind it, across its way
      const across = (Math.random() - 0.5) * 2 * wide;
      const back = this.size * scale * 0.12;
      const speed = 40 + Math.random() * 130;
      const kind = i % 11 === 0 ? 'spark' : i % 6 === 0 ? 'smoke' : 'fire';
      this.bits.push({
        x: mx - back + across * 0.7,
        y: my - back - across * 0.7,
        vx: -speed + (Math.random() - 0.5) * 70,
        vy: -speed + (Math.random() - 0.5) * 70,
        age: 0,
        life: kind === 'smoke' ? 1.1 + Math.random() : 0.35 + Math.random() * 0.75,
        size: kind === 'spark' ? 1.6 : wide * (0.5 + Math.random() * 0.6),
        kind,
        color: '#ffd451',
        turn: 0,
      });
    }
  }

  private impact() {
    this.hit = true;
    const [tx, ty] = this.target;
    for (let i = 0; i < 130; i++) {
      // Most of it goes on the way the meteor came: down and to the right
      const angle = -Math.PI * Math.random() * 1.15 + 0.25;
      const speed = 160 + Math.random() * 760;
      this.bits.push({
        x: tx, y: ty + this.size * 0.3, vx: Math.cos(angle) * speed + 90, vy: Math.sin(angle) * speed, age: 0,
        life: 0.7 + Math.random() * 1.3, size: 1.5 + Math.random() * 3.5, kind: 'ember', color: '#ff7a2a', turn: 0,
      });
    }
    for (let i = 0; i < 26; i++) {
      const side = Math.random() < 0.5 ? -1 : 1;
      this.bits.push({
        x: tx, y: ty + this.size * 0.42, vx: side * (80 + Math.random() * 420), vy: -20 - Math.random() * 60, age: 0,
        life: 1 + Math.random(), size: 26 + Math.random() * 40, kind: 'smoke', color: '', turn: 0,
      });
    }
  }

  private confetti(width: number) {
    this.party = true;
    for (let i = 0; i < BITS; i++) {
      const spread = Math.min(width, 1100);
      this.bits.push({
        x: this.target[0], y: this.target[1], vx: (Math.random() - 0.5) * spread * 1.3,
        vy: -Math.random() * 620 - 120, age: 0, life: 4 + Math.random() * 2, size: 5 + Math.random() * 6,
        kind: 'confetti', color: this.colors[i % this.colors.length]!, turn: Math.random() * 7,
      });
    }
  }

  private move(dt: number) {
    for (const bit of this.bits) {
      bit.age += dt;
      bit.x += bit.vx * dt;
      bit.y += bit.vy * dt;
      if (bit.kind === 'ember') bit.vy += 720 * dt;
      if (bit.kind === 'confetti') {
        bit.vy += 330 * dt;
        bit.vx *= 1 - 0.9 * dt;
        bit.turn += 5 * dt;
      }
      if (bit.kind === 'smoke') {
        bit.vx *= 1 - 2.2 * dt;
        bit.vy *= 1 - 2.2 * dt;
        bit.size += 34 * dt;
      }
    }
    this.bits = this.bits.filter(({ age, life }) => age < life);
  }

  private dot(x: CanvasRenderingContext2D, { x: px, y: py, age, life, size, kind, color, turn }: Bit) {
    const old = age / life;
    if (kind === 'confetti') {
      x.globalAlpha = Math.min(1, (1 - old) * 4);
      x.save();
      x.translate(px, py);
      x.rotate(turn);
      x.fillStyle = color;
      x.fillRect(-size / 2, -size / 4, size, size / 2);
      x.restore();
      return;
    }
    if (kind === 'smoke' || kind === 'fire') {
      const radius = kind === 'smoke' ? size * 1.4 : size * (1.25 - old * 0.95);
      const picture = kind === 'smoke' ? this.smoke : this.fire[Math.min(3, Math.floor(old * 4.5))]!;
      x.globalAlpha = (kind === 'smoke' ? 0.22 : 0.2) * (1 - old);
      x.drawImage(picture, px - radius, py - radius, radius * 2, radius * 2);
      return;
    }
    x.globalAlpha = 1 - old;
    x.fillStyle = old < 0.18 ? '#fff3c4' : old < 0.45 ? '#ffb52e' : old < 0.75 ? '#ff6a21' : '#b9260f';
    x.beginPath();
    x.arc(px, py, size, 0, 2 * Math.PI);
    x.fill();
  }

  /** The hot air around it while it falls. */
  private glow(x: CanvasRenderingContext2D, t: number) {
    const [mx, my, scale] = this.middle(t);
    const radius = this.size * scale * 1.5;
    const light = x.createRadialGradient(mx, my, 0, mx, my, radius);
    light.addColorStop(0, 'rgb(255 190 80 / 75%)');
    light.addColorStop(0.4, 'rgb(255 110 40 / 32%)');
    light.addColorStop(1, 'rgb(255 80 30 / 0%)');
    x.globalAlpha = 1;
    x.fillStyle = light;
    x.fillRect(mx - radius, my - radius, radius * 2, radius * 2);
  }

  /** The flash, the waves over the ground, and the ground that glows on. */
  private afterglow(x: CanvasRenderingContext2D, since: number, width: number, height: number) {
    const [tx, ty] = this.target;
    const ground = ty + this.size * 0.42;
    const radius = this.size * 1.7;
    x.save();
    x.translate(tx, ground);
    x.scale(1, 0.3);
    const heat = x.createRadialGradient(0, 0, 0, 0, 0, radius);
    heat.addColorStop(0, 'rgb(255 130 50 / 70%)');
    heat.addColorStop(1, 'rgb(255 80 30 / 0%)');
    x.globalAlpha = 0.35 + 0.65 * Math.exp(-1.4 * since);
    x.fillStyle = heat;
    x.fillRect(-radius, -radius, radius * 2, radius * 2);
    for (let k = 0; k < 3; k++) {
      const age = since - k * 0.1;
      if (age < 0 || age > 0.9) continue;
      x.globalAlpha = (1 - age / 0.9) * 0.8;
      x.strokeStyle = k === 0 ? '#fff3c4' : '#ff8a3c';
      x.lineWidth = 9 * (1 - age / 0.9) + 1;
      x.beginPath();
      x.arc(0, 0, this.size * 0.4 + age * width * 0.62, 0, 2 * Math.PI);
      x.stroke();
    }
    x.restore();
    const flash = Math.exp(-7 * since) * 0.85;
    if (flash > 0.01) {
      x.globalAlpha = flash;
      x.fillStyle = '#fff6df';
      x.fillRect(0, 0, width, height);
    }
  }
}
