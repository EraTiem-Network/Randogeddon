// The app's service worker at /sw.js, the address the old app registered its own at (scope `/`): a browser that has
// the old one takes this one in its place, and a phone or desktop that installed the dashboard keeps it as an app.
// It makes the app installable and lets it open offline with the last loaded app. Network first: a new build is
// always used when the server answers. Only the app's own files are kept (its page, the manifest, `_app/…`, its
// styles, theme-head.js, the themes and fonts, the icons), never the API, a live stream, a download, anything with a
// query, nor an answer that says `no-store`; offline the kept copy answers. An older build's `_app/immutable/` files
// go once a newer page is kept: those of the build before it stay (a tab still open on it), as do the files the kept
// page names.
// v3: the new app; activating drops every other cache (the old app's v2 with its .wasm files).
// A plain script (no module: browsers register it as the old one was); its choices are tested by sw.test.ts, which
// runs this file with made-up `self`, `caches` and `fetch`.
const CACHE = 'randogeddon-v3';

// The app's files, by their path below the worker's scope ('' is the page itself)
const SHELL =
  /^(?:|index\.html|manifest\.webmanifest|app\.css|theme-head\.js|favicon\.svg|(?:_app|shared|fonts|icons)\/.+)$/;
// A build's files, named after their content: each build brings new ones
const IMMUTABLE = /^_app\/immutable\//;
// The page's files as its HTML names them (`./_app/immutable/entry/start.Ab12.js`)
const NAMED = /_app\/immutable\/[^"'`\s<>()?#]+/g;
// The build a kept `_app/immutable/` file came with ([buildOf] of the page kept then)
const BUILD_HEADER = 'X-Randogeddon-Build';

/** [url]'s path below [scope] (the worker's, an address); `null`: outside it (another origin, or above it). */
function below(url, scope) {
  const base = new URL(scope);
  if (url.origin !== base.origin || !url.pathname.startsWith(base.pathname)) return null;
  return url.pathname.slice(base.pathname.length);
}

/** Whether [path] (below the scope; `null`: outside) with [search] (the query, `?` and all) is an app's file. */
function kept(path, search) {
  return path !== null && !search && !path.startsWith('api/') && SHELL.test(path);
}

/** Whether [path] is the page itself. */
function isPage(path) {
  return path === '' || path === 'index.html';
}

/** Whether [response] may be kept: a whole answer of this origin, and not one that says `no-store`. */
function storable(response) {
  return response.status === 200 && response.type === 'basic' &&
    !/no-store/i.test(response.headers.get('Cache-Control') || '');
}

/** The `_app/immutable/` files a page's [html] names, below the scope, each once, sorted. */
function named(html) {
  return Array.from(new Set(html.match(NAMED) || [])).sort();
}

/** A page's build: a short hash of the files it names (of the whole page if it names none). */
function buildOf(html) {
  const files = named(html);
  const text = files.length > 0 ? files.join('\n') : html;
  // FNV-1a, 32 bits
  let hash = 0x811c9dc5;
  for (let i = 0; i < text.length; i++) {
    hash ^= text.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash.toString(16).padStart(8, '0');
}

/**
 * The kept `_app/immutable/` files that go: [entries] (`{ path, build }`) whose build isn't one of [builds] (the new
 * page's and the one before it) and that the new page doesn't name ([names]).
 */
function toDrop(entries, builds, names) {
  return entries
    .filter((entry) => IMMUTABLE.test(entry.path) && !builds.includes(entry.build) && !names.includes(entry.path))
    .map((entry) => entry.path);
}

// The kept page's build, once known (the worker may be stopped and started again: then read from the kept page)
let current = null;

async function keptPage(cache) {
  const scope = self.registration.scope;
  return (await cache.match(scope)) || (await cache.match(new URL('index.html', scope).href)) || null;
}

async function keptBuild(cache) {
  if (current !== null) return current;
  const page = await keptPage(cache);
  return page ? buildOf(await page.text()) : null;
}

/** [response] with the build it came with, for [trim]. */
async function stamped(response, build) {
  const headers = new Headers(response.headers);
  headers.set(BUILD_HEADER, build);
  return new Response(await response.blob(), { status: response.status, statusText: response.statusText, headers });
}

/** The older builds' files out, once the page of [build] is kept after one of [before]. */
async function trim(cache, before, build, html) {
  const scope = self.registration.scope;
  const entries = [];
  for (const request of await cache.keys()) {
    const path = below(new URL(request.url), scope);
    if (path === null || !IMMUTABLE.test(path)) continue;
    const response = await cache.match(request);
    entries.push({ path, build: (response && response.headers.get(BUILD_HEADER)) || '' });
  }
  const drop = new Set(toDrop(entries, [before, build], named(html)));
  for (const request of await cache.keys()) {
    if (drop.has(below(new URL(request.url), scope))) await cache.delete(request);
  }
}

/** Keeps [response] (the network's answer to [request], at [path]). */
async function keep(request, path, response) {
  const cache = await caches.open(CACHE);
  if (isPage(path)) {
    const html = await response.clone().text();
    const build = buildOf(html);
    const before = await keptBuild(cache);
    await cache.put(request, response);
    current = build;
    if (before !== null && before !== build) await trim(cache, before, build, html);
  } else if (IMMUTABLE.test(path)) {
    await cache.put(request, await stamped(response, (await keptBuild(cache)) || ''));
  } else {
    await cache.put(request, response);
  }
}

/** The kept answer to [request] (the page also by its other address), or none. */
async function offline(request, path) {
  const cache = await caches.open(CACHE);
  const found = (await cache.match(request)) || (isPage(path) ? await keptPage(cache) : null);
  return found || Response.error();
}

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(
  caches.keys()
    .then((keys) => Promise.all(keys.filter((key) => key !== CACHE).map((key) => caches.delete(key))))
    .then(() => self.clients.claim())
));

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;
  const url = new URL(request.url);
  const path = below(url, self.registration.scope);
  // The API, the live streams, downloads, the bridge, the health check, anything with a query: not touched
  if (!kept(path, url.search)) return;
  event.respondWith(
    fetch(request).then(
      (response) => {
        if (storable(response)) {
          const keeping = keep(request, path, response.clone()).catch(() => {});
          try {
            event.waitUntil(keeping);
          } catch (e) {
            // The event is through: kept as long as the worker runs, the answer goes out all the same
          }
        }
        return response;
      },
      () => offline(request, path),
    ),
  );
});
