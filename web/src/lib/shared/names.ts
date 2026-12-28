// What a user's name and an e-mail address may be, as the server checks them too
import type { Problem } from './codes.ts';
import { EMAIL_MAX, USER_NAME } from './limits.ts';

/** Names that would pass for Randogeddon itself or for someone with a say here (any case). */
const RESERVED = new Set([
  'hosted', 'admin', 'admins', 'administrator', 'administrators', 'moderator', 'moderators', 'mod', 'mods', 'support',
  'supporter', 'system', 'root', 'staff', 'owner', 'official', 'randogeddon', 'archipelago', 'server', 'everyone',
  'anonymous', 'guest', 'bot', 'null', 'undefined',
]);

/** What's wrong with `name`; `null`: nothing (except maybe being taken). */
export function userNameProblem(name: string): Problem | null {
  if (name.length < USER_NAME.min) return 'NAME_TOO_SHORT';
  if (name.length > USER_NAME.max) return 'NAME_TOO_LONG';
  if (!/^[A-Za-z0-9_]*$/.test(name)) return 'NAME_CHARACTERS';
  if (RESERVED.has(name.toLowerCase())) return 'NAME_RESERVED';
  return null;
}

/** What no part of an address has: an `@` of its own, spaces, control characters, what mails split at. */
const NOT = '@\\s<>,;"\\u0000-\\u001F\\u007F';
const ADDRESS = new RegExp(`^[^${NOT}]+@[^${NOT}]+\\.[^${NOT}.]+$`);

/** An address as it is compared and stored: without spaces around, the domain in small letters. */
export function normalized(email: string): string {
  const address = email.trim();
  const at = address.lastIndexOf('@');
  return at < 0 ? address : address.slice(0, at) + address.slice(at).toLowerCase();
}

/** An address as typed looks like one; whether it works shows when a mail arrives. */
export function emailReady(email: string): boolean {
  const address = email.trim();
  return address.length <= EMAIL_MAX && ADDRESS.test(address);
}
