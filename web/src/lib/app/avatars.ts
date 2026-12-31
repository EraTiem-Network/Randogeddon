// Where the avatars are served: every answer that names a person has only their picture's hash. For those logged in
// all of them (`api/avatars/`), on a share link's page the session's own, under its link.
import { getContext, setContext } from 'svelte';
import { pathSegment } from '#lib/shared.ts';

const KEY = Symbol('avatars');

/** The avatars below are `base`'s (`/api/watch/<token>/avatars/`; asked each time: the link can change). */
export function setAvatars(base: () => string) {
  setContext(KEY, base);
}

/** The path of the avatar `hash`. */
export function avatarPaths(): (hash: string) => string {
  const base = getContext<(() => string) | undefined>(KEY);
  return (hash) => `${base?.() ?? 'api/avatars/'}${pathSegment(hash)}`;
}
