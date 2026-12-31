// The moments' sounds, made here (no files): a few soft notes each. A browser lets a page sound only after its first
// click or key; before that a moment stays silent.
import type { MomentKindJs } from '#lib/shared.ts';

/** Notes: when they start (seconds), their pitch (Hz), how long they ring; `to`: they glide there. */
type Note = [at: number, pitch: number, length: number, to?: number];

const CHIMES: Record<MomentKindJs, Note[]> = {
  // The lock clicks twice, then opens
  unlocked: [[0, 1400, 0.04, 500], [0.13, 1700, 0.04, 600], [0.27, 659, 0.35], [0.39, 988, 0.7]],
  goal: [[0, 523, 0.3], [0.13, 659, 0.3], [0.26, 784, 0.8]],
  complete: [[0, 523, 0.25], [0.11, 659, 0.25], [0.22, 784, 0.25], [0.33, 1047, 1], [0.33, 784, 1]],
  // Everything flies out
  released: [[0, 392, 0.5, 784], [0.16, 494, 0.5, 988], [0.32, 587, 0.8, 1175]],
};
const LOUD = 0.09;

let context: AudioContext | null = null;

export function chime(kind: MomentKindJs) {
  if (!navigator.userActivation?.hasBeenActive || typeof AudioContext === 'undefined') return;
  context ??= new AudioContext();
  if (context.state === 'suspended') void context.resume();
  const start = context.currentTime + 0.03;
  for (const [at, pitch, length, to] of CHIMES[kind]) {
    const tone = context.createOscillator();
    const gain = context.createGain();
    const from = start + at;
    tone.type = 'triangle';
    tone.frequency.setValueAtTime(pitch, from);
    if (to) tone.frequency.exponentialRampToValueAtTime(to, from + length);
    gain.gain.setValueAtTime(0.0001, from);
    gain.gain.exponentialRampToValueAtTime(LOUD, from + 0.012);
    gain.gain.exponentialRampToValueAtTime(0.0001, from + length);
    tone.connect(gain).connect(context.destination);
    tone.start(from);
    tone.stop(from + length + 0.05);
  }
}
