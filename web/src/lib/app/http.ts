// The server's API as the old app asks it (its Platform.request): the origin's paths (`/api/…`: the app is under
// /next/), nothing from the cache, JSON's type only with a body, no other header; the session cookie goes along by
// itself (same origin). An answer is its status and text; `null`: none (the network, the server away).

export interface Answer {
  status: number;
  body: string;
}

export type Fetcher = (url: string, init: RequestInit) => Promise<Response>;

export async function send(
  fetcher: Fetcher,
  method: string,
  path: string,
  body: string | null = null,
): Promise<Answer | null> {
  const init: RequestInit = { method, cache: 'no-store' };
  if (body !== null) {
    init.body = body;
    init.headers = { 'Content-Type': 'application/json' };
  }
  try {
    const response = await fetcher(path, init);
    return { status: response.status, body: await response.text() };
  } catch {
    return null;
  }
}

/** The answer took it (2xx). */
export function ok(answer: Answer | null): answer is Answer {
  return answer !== null && answer.status >= 200 && answer.status < 300;
}

/** The browser's own fetch (bound: called detached from `window` it throws). */
export const browserFetch: Fetcher = (url, init) => fetch(url, init);
