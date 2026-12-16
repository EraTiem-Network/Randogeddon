// A request whose answer the page shows (the old app's `call`): taken (2xx, its text), or what went wrong in the
// language shown: a refusal as the app words it (by its code, else the server's words), no answer at all, a status.
import { t } from '#lib/i18n.svelte.ts';
import { errorText } from '#lib/shared.ts';
import type { Answer } from './http.ts';

/** What makes requests: the app's state (an ended login shows the login), or a fake one in the tests. */
export interface Requester {
  request(method: string, path: string, body?: string | null): Promise<Answer | null>;
}

export type Called = { ok: true; body: string } | { ok: false; message: string };

export async function call(app: Requester, method: string, path: string, body: string | null = null): Promise<Called> {
  const answer = await app.request(method, path, body);
  if (!answer) return { ok: false, message: t().common.serverUnreachable };
  if (answer.status >= 200 && answer.status < 300) return { ok: true, body: answer.body };
  return { ok: false, message: errorText(t(), answer.status, answer.body) };
}

/** A 2xx whose text isn't what was asked for. */
export function unexpected(): string {
  return t().common.unexpectedAnswer;
}
