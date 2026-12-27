// The server's refusals: why something failed, as the app words it
import { PROBLEMS } from './codes.ts';
import { decode, nullable, object, oneOf, or, record, string } from './json.ts';
import type { Texts } from './texts/index.ts';

const apiError = object({
  message: string,
  code: nullable(oneOf(PROBLEMS)),
  args: or(record(string), {}),
  /** What another program said, shown as it is. */
  detail: nullable(string),
});

/** By its code in `t`'s language, else as the server worded it; an answer without the server's JSON by its `status`. */
export function errorText(t: Texts, status: number, body: string): string {
  const error = decode(apiError, body);
  if (!error) return t.common.failed(status);
  return error.code ? t.problems.text(error.code, error.args) : error.message;
}

/** A refusal's own words (the login's forms: the server words them in the page's language). */
export function serverMessage(body: string): string | null {
  return decode(apiError, body)?.message ?? null;
}

/** The detail of a refusal, shown under its words. */
export function errorDetail(body: string): string | null {
  return decode(apiError, body)?.detail ?? null;
}

/** A new password the server refused (too short, too simple, the name in it): its field takes the focus again. */
export function passwordRefused(body: string): boolean {
  return decode(apiError, body)?.code?.startsWith('PASSWORD_') ?? false;
}

/**
 * The answer says the login ended (logged out elsewhere, at the provider, expired). Other 401s (a wrong password or
 * code at the login) don't.
 */
export function loginEnded(status: number, body: string): boolean {
  return status === 401 && decode(apiError, body)?.code === 'NOT_LOGGED_IN';
}
