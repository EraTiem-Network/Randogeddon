// What the logged-in frame ((app)/+layout.svelte) gives its pages: the app's state, the session the dashboard
// showed last, and the logouts (once at a time, a failure said under the top card).
import { getContext, setContext } from 'svelte';
import type { Action } from './action.svelte.ts';
import type { AppState } from './app.svelte.ts';

export interface Frame {
  readonly app: AppState;
  /** The dashboard's session (back from *Your account* returns to it); `null`: none. */
  readonly selected: string | null;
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
