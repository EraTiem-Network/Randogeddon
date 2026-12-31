// What the refusals' texts name by a code: roles and cheats, in the text's language
import { CHEAT_ACTIONS, SESSION_ROLES, type CheatAction } from '../codes.ts';
import type { CheatTexts } from './cheats.ts';
import type { PeopleTexts } from './people.ts';

/** Roles named in a list (`manager,support`), worded by `people`; unknown ones left out. */
export function roles(people: PeopleTexts, codes: string, or: string): string {
  return codes
    .split(',')
    .flatMap((code) => SESSION_ROLES.filter((role) => role === code))
    .map((role) => people.role(role))
    .join(` ${or} `);
}

/** A cheat by the server's name for it (`KEY_HINT`); an unknown one as it is. */
export function action(cheats: CheatTexts, name: string): string {
  const code = CHEAT_ACTIONS.find((one): one is CheatAction => one === name.toLowerCase());
  return code && name === name.toUpperCase() ? cheats.action(code) : name;
}

/** What may show in a refused avatar: said before it, its reasons' words, the word between two. */
interface Seen {
  before: string;
  words: Record<string, string>;
  and: string;
}

export const SEEN_ENGLISH: Seen = {
  before: 'it may show',
  words: { sexual: 'nudity', violence: 'violence', hate: 'hate symbols' },
  and: 'and',
};

export const SEEN_GERMAN: Seen = {
  before: 'es könnte zeigen:',
  words: { sexual: 'Nacktheit', violence: 'Gewalt', hate: 'Hasssymbole' },
  and: 'und',
};

/** An avatar's `reasons` (`sexual,hate`) in brackets; nothing for the ones without a word (`other`). */
export function seen({ before, words, and }: Seen, reasons: string): string {
  const named = reasons.split(',').flatMap((reason) => (Object.hasOwn(words, reason) ? [words[reason]] : []));
  return named.length === 0 ? '' : ` (${before} ${named.join(` ${and} `)})`;
}
