// Plays a replay: where it is, how fast it goes, and the slots at that moment
import type { ReplayJs, ReplayStateJs } from '#lib/shared.ts';

/** How often what is shown beside the moving picture changes. */
const SHOWN_MS = 100;

export class ReplayPlayer {
  /** From 0 to 1. */
  position = $state(0);
  playing = $state(false);
  /** How long the whole session takes. */
  seconds = $state(180);
  /** The slots now, renewed ten times a second (and at once after a jump). */
  shown = $state.raw<ReplayStateJs>(null!);
  /** Raised by every jump: what was on its way is gone. */
  jumps = $state(0);

  private state: ReplayStateJs;
  private shownFor = 0;

  constructor(
    readonly replay: ReplayJs,
    /** Played to its end (not jumped there). */
    private readonly onend: () => void = () => {},
  ) {
    this.state = replay.state(replay.heard(0));
    this.show();
  }

  /** `ms` later: the events heard meanwhile, from the first to before the last. */
  tick(ms: number): [number, number] {
    const before = this.state.rows;
    if (!this.playing) return [before, before];
    this.position = Math.min(1, this.position + ms / 1000 / this.seconds);
    this.state = this.replay.state(this.replay.heard(this.position), this.state);
    this.shownFor += ms;
    const ended = this.position >= 1;
    if (this.shownFor >= SHOWN_MS || ended) this.show();
    if (ended) {
      this.playing = false;
      this.onend();
    }
    return [before, this.state.rows];
  }

  /** Plays on, from the start where it is at its end; or stops. */
  toggle() {
    if (!this.playing && this.position >= 1) this.seek(0);
    this.playing = !this.playing;
  }

  restart() {
    this.seek(0);
    this.playing = true;
  }

  seek(position: number) {
    this.position = Math.min(1, Math.max(0, position));
    this.state = this.replay.state(this.replay.heard(this.position), this.state);
    this.jumps++;
    this.show();
  }

  private show() {
    this.shownFor = 0;
    const { rows, checked, goal, released, open } = this.state;
    this.shown = { rows, checked: [...checked], goal: [...goal], released: [...released], open: [...open] };
  }
}
