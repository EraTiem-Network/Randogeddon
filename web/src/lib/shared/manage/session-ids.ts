// A session's ID: its address for game clients and in the dashboard's links, so a DNS label that starts with a letter
import type { Problem } from '../codes.ts';
import { SESSION_ID } from '../limits.ts';
import { pathSegment } from '../requests.ts';
import type { Texts } from '../texts/index.ts';
import type { AdminOverview } from './overview.ts';

/** Words the API and the dashboard's links use themselves. */
const RESERVED = new Set([
  'admin', 'api', 'email', 'games', 'inspect', 'invite', 'login', 'login-problem', 'manage', 'new', 'reset', 'sessions',
  'settings', 'together', 'watch', 'www',
]);

/** `text` as typed into the field, kept to what an ID may have; a hyphen at the end stays, the next word needs it. */
export function sessionIdTyped(text: string): string {
  return text
    .trimStart()
    .toLowerCase()
    .replace(/[ _.]/g, '-')
    .replace(/[^a-z0-9-]/g, '')
    .replace(/^[^a-z]+/, '')
    .replace(/-{2,}/g, '-')
    .slice(0, SESSION_ID.max);
}

/** The ID the field's text stands for. */
export function sessionIdChosen(shown: string): string {
  return shown.replace(/-+$/, '');
}

function problemOf(id: string): Problem | null {
  if (id.length < SESSION_ID.min) return 'ID_TOO_SHORT';
  if (id.length > SESSION_ID.max) return 'ID_TOO_LONG';
  if (!/^[a-z]/.test(id)) return 'ID_LETTER_FIRST';
  if (!/^[a-z0-9-]*$/.test(id)) return 'ID_CHARACTERS';
  if (id.endsWith('-')) return 'ID_TRAILING_DASH';
  if (id.includes('--')) return 'ID_DOUBLE_DASH';
  return RESERVED.has(id) ? 'ID_RESERVED' : null;
}

/** What's wrong with `id` before the server is asked; `null`: nothing, or nothing typed. */
export function sessionIdProblem(t: Texts, id: string, overview: AdminOverview | null): string | null {
  if (id === '') return null;
  const problem = problemOf(id);
  if (problem) return t.problems.text(problem, { id });
  const { taken = [], sessions = [] } = overview?.data ?? {};
  return taken.includes(id) || sessions.some((session) => session.id === id) ? t.sessionAdmin.taken : null;
}

/** `GET`: the server's word on it; a refusal says why. */
export function idCheckPath(id: string): string {
  return `/api/sessions/new/id?id=${pathSegment(id)}`;
}
