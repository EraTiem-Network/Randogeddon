// What the panel's sections share: how often they ask, their requests' paths, a question asked first
import { pathSegment } from '../requests.ts';

/** How often the panel asks for what (ms), how many lines its logs keep and what their search takes, their order. */
const LIMITS = {
  pollMs: 15_000,
  serverLogLines: 10_000,
  runLogLines: 20_000,
  askMs: 3_000,
  askNoneMs: 60_000,
  mismatchesMs: 15_000,
  minQuery: 2,
  maxQuery: 100,
  orderGameServer: 0,
  orderSpoiler: 1,
  orderLogic: 2,
  orderMinecraft: 10,
};

export function panelLimits(): typeof LIMITS {
  return LIMITS;
}

/** The panel's requests under session `id`: `manage`, `manage/stream`, `people`, `files`, … */
export function managePath(id: string, rest: string): string {
  return `/api/sessions/${pathSegment(id)}/${rest}`;
}

/** A question asked in place of the buttons before something is done: its words, its yes (red where `danger`). */
export interface Question {
  text: string;
  yes: string;
  danger: boolean;
}

export function question(text: string, yes: string, danger = true): Question {
  return { text, yes, danger };
}
