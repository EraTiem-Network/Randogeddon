// What every request shares: names as a part of its path, a range of a long list, the wait before another attempt

/**
 * `text` as one segment of a request's path: everything but ASCII letters, digits, `-`, `_` and `~` percent-encoded,
 * so `/`, `?`, `#` and `%` can't change the path. A segment of dots alone (`.`, `..`) is resolved by the browser even
 * encoded: where a name can be that, the caller refuses it instead of sending it.
 */
export function pathSegment(text: string): string {
  return encodeURIComponent(text.toWellFormed()).replace(
    /[.!*'()]/g,
    (c) => `%${c.charCodeAt(0).toString(16).toUpperCase()}`,
  );
}

/** `name` is one the browser resolves away in a path, encoded too: nothing can be asked for by it. */
export function dotSegment(name: string): boolean {
  return name === '.' || name === '..';
}

/**
 * The request of a range of a long list from `path` (maybe with a query of its own already): the rows from `from`, at
 * most `count`, with `q` searched for (blank: none).
 */
export function rangePath(path: string, from: number, count: number, q: string): string {
  const search = q.trim() === '' ? '' : `&q=${pathSegment(q.trim())}`;
  return `${path}${path.includes('?') ? '&' : '?'}from=${from}&count=${count}${search}`;
}

/** The wait before the `failures`th attempt in a row: 2 s, 4 s, 8 s … up to 30 s, and up to 1 s more by chance. */
export function retryDelay(failures: number): number {
  const doubled = 2_000 * 2 ** Math.min(Math.max(failures - 1, 0), 4);
  return Math.min(30_000, doubled) + Math.floor(Math.random() * 1_000);
}

/** A path as the server gives it (without a `/` before it), from the origin. */
export function fromOrigin(path: string): string {
  return path.startsWith('/') || path.includes('://') ? path : `/${path}`;
}
