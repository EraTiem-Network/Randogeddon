// What the logged-in frame ((app)/+layout.svelte) gives its pages: the app's state, the session the dashboard
// showed last and its repository (its summary is the top card's too), the page's width, and the logouts (once at a
// time, a failure said under the top card).
import { getContext, setContext } from 'svelte';
import type { SessionRepository } from '#lib/session/session.svelte.ts';
import type { Action } from './action.svelte.ts';
import type { AppState } from './app.svelte.ts';

export interface Frame {
  readonly app: AppState;
  /** The dashboard's session (back from *Your account* returns to it); `null`: none. */
  readonly selected: string | null;
  /** The [selected] session's summary, stream, connection and files; `null` while there is none. */
  readonly session: SessionRepository | null;
  /** The page's width (px; 0 before it is measured). */
  readonly width: number;
  readonly leaving: Action;
  /** Logs out; the next login starts at the sessions' page. */
  logOut(): void;
  /** Logs out to use the reset link [hash], which the login takes then. */
  logOutToReset(hash: string): void;
}

const KEY = Symbol('frame');

export function setFrame(frame: Frame) {
  setContext(KEY, frame);
}

export function frame(): Frame {
  return getContext<Frame>(KEY);
}
