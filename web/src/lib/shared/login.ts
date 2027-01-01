// The login: its answers and its requests, an invitation, a forgotten password
import { AUTO_DELETES } from './codes.ts';
import { autoDeleteOf } from './account.ts';
import { body, boolean, decode, type Decoded, list, nullable, object, oneOf, or, string } from './json.ts';
import { EMAIL_MAX, PASSWORD, USER_NAME } from './limits.ts';
import type { Option } from './option.ts';
import type { Texts } from './texts/index.ts';

const loginStep = object({
  /** A code from the authenticator, or (an Administrator without one) setting it up first. */
  next: oneOf(['code', 'setup']),
  /** The pending login, for the next step. */
  pending: string,
});
/** What comes after the right password. */
export type LoginStep = Decoded<typeof loginStep>;

export function decodeLoginStep(json: string): LoginStep | null {
  return decode(loginStep, json);
}

const loginOptions = object({
  /** The provider Administrators log in through (its name). */
  singleSignOn: nullable(string),
  /** A forgotten password can be reset by mail. */
  passwordReset: or(boolean, false),
});
export type LoginOptions = Decoded<typeof loginOptions>;

/** What the login offers; anything else (a refusal, nothing): none of it. */
export function decodeLoginOptions(json: string): LoginOptions {
  return decode(loginOptions, json) ?? { singleSignOn: null, passwordReset: false };
}

const invitation = object({
  valid: boolean,
  email: nullable(string),
  suggestedName: nullable(string),
  /** The sessions being put together that signing up takes part in, and who asks. */
  sessions: or(list(object({ id: string, by: nullable(string) })), []),
  /** Why the link doesn't work, in the server's words. */
  problem: nullable(string),
});
export type Invitation = Decoded<typeof invitation>;

export function decodeInvitation(json: string): Invitation | null {
  return decode(invitation, json);
}

/** A forgotten password's account's address, partly hidden. */
export function decodeForgotHint(json: string): string | null {
  return decode(object({ address: string }), json)?.address ?? null;
}

/** The name of the account a reset link is for. */
export function decodeResetName(json: string): string | null {
  return decode(object({ name: string }), json)?.name ?? null;
}

/** A new two-factor secret: its QR code's rows of `0`/`1`, and the key to type in, in groups of four. */
export interface TotpSetup {
  rows: string[];
  secret: string;
}

export function decodeTotpSetup(json: string): TotpSetup | null {
  const setup = decode(object({ secret: string, rows: or(list(string), []) }), json);
  return setup && { rows: setup.rows, secret: setup.secret.replace(/(.{4})(?=.)/g, '$1 ') };
}

/** The recovery codes, shown only this once. */
export function decodeRecoveryCodes(json: string): string[] | null {
  return decode(object({ codes: list(string) }), json)?.codes ?? null;
}

/** The address a confirmation link confirmed. */
export function decodeConfirmedEmail(json: string): string | null {
  return decode(object({ email: string }), json)?.email ?? null;
}

/** When an account deletes itself, as the sign-up offers it. */
export function signupDeleteChoices(t: Texts): Option[] {
  return AUTO_DELETES.map((code) => ({ value: code, label: t.login.autoDelete(code) }));
}

export const passwordMinLength = () => PASSWORD.min;
export const nameMinLength = () => USER_NAME.min;
export const nameMaxLength = () => USER_NAME.max;
export const accountMaxLength = () => EMAIL_MAX;

export const loginBody = (username: string, password: string) => body({ username, password });
export const codeBody = (code: string, pending: string | null) => body({ code, pending });
export const pendingBody = (pending: string) => body({ pending });
export const linkBody = (token: string) => body({ token });
export const tokenBody = (token: string) => body({ token });
export const signupBody = (token: string, name: string, password: string, autoDelete: string, sessions: string[]) =>
  body({ token, name, password, autoDelete: autoDeleteOf(autoDelete), sessions });
export const forgotBody = (account: string) => body({ account });
export const forgotSendBody = (account: string, email: string) => body({ account, email });
export const resetBody = (token: string, password: string) => body({ token, password });
