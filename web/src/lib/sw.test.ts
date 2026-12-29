// static/sw.js as a browser runs it, with a made-up `self`, `caches` and network: which files it keeps (the app's own,
// never the API, a stream, a download, a query or `no-store`), network first, the kept copy offline, earlier versions'
// caches dropped, and an older build's `_app/immutable/` files gone once a newer page is kept.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

const source = readFileSync(fileURLToPath(new URL('../../static/sw.js', import.meta.url)), 'utf8');

const SCOPE = 'https://example.org/';

/** sw.js' own functions, as its file declares them. */
interface Worker {
  below(url: URL, scope: string): string | null;
  kept(path: string | null, search: string): boolean;
  isPage(path: string): boolean;
  storable(response: Response): boolean;
  named(html: string): string[];
  buildOf(html: string): string;
  toDrop(entries: { path: string; build: string }[], builds: string[], names: string[]): string[];
  CACHE: string;
}

const key = (request: Request | string) => (typeof request === 'string' ? request : request.url);

/** A cache: its answers by address, in the order they were put (a put again goes last, as the browser's). */
class FakeCache {
  readonly entries = new Map<string, Response>();

  async match(request: Request | string) {
    return this.entries.get(key(request))?.clone();
  }

  async put(request: Request | string, response: Response) {
    this.entries.delete(key(request));
    this.entries.set(key(request), response);
  }

  async keys() {
    return [...this.entries.keys()].map((url) => new Request(url));
  }

  async delete(request: Request | string) {
    return this.entries.delete(key(request));
  }

  /** The kept paths below the scope. */
  paths() {
    return [...this.entries.keys()].map((url) => url.slice(SCOPE.length));
  }
}

class FakeCaches {
  readonly caches = new Map<string, FakeCache>();

  async open(name: string) {
    if (!this.caches.has(name)) this.caches.set(name, new FakeCache());
    return this.caches.get(name)!;
  }

  async keys() {
    return [...this.caches.keys()];
  }

  async delete(name: string) {
    return this.caches.delete(name);
  }
}

/** A network answer as the browser gives the worker one: of this origin (`basic`). */
function answer(body: string | null, init: { status?: number; headers?: Record<string, string>; type?: string } = {}) {
  const response = new Response(body, { status: init.status ?? 200, headers: init.headers ?? {} });
  Object.defineProperty(response, 'type', { value: init.type ?? 'basic' });
  return response;
}

/** A page that names [files] (below the scope) as SvelteKit's index.html does. */
function page(...files: string[]) {
  const links = files.map((file) => `<link rel="modulepreload" href="./${file}">`).join('\n');
  const imports = files.map((file) => `import("./${file}")`).join(', ');
  return `<!doctype html><html><head>${links}</head><body><script>Promise.all([${imports}])</script></body></html>`;
}

/**
 * sw.js started with [caches] (a new set unless given: a worker started again keeps its caches) and a network that
 * answers by [network] (`null`: offline). `ask` dispatches a fetch: the answer, or `null` where the worker leaves the
 * request alone; whatever it keeps is kept by then.
 */
function start(caches = new FakeCaches()) {
  const listeners = new Map<string, (event: unknown) => void>();
  const calls: string[] = [];
  const self = {
    registration: { scope: SCOPE },
    addEventListener: (type: string, listener: (event: unknown) => void) => listeners.set(type, listener),
    skipWaiting: () => calls.push('skipWaiting'),
    clients: { claim: async () => void calls.push('claim') },
  };
  const state: { network: (request: Request) => Response | null } = { network: () => null };
  const fetch = async (request: Request) => {
    const response = state.network(request);
    if (!response) throw new TypeError('Failed to fetch');
    return response;
  };
  const worker = new Function(
    'self',
    'caches',
    'fetch',
    `${source}\nreturn { below, kept, isPage, storable, named, buildOf, toDrop, CACHE };`,
  )(self, caches, fetch) as Worker;

  async function ask(path: string, method = 'GET'): Promise<Response | null> {
    const waits: Promise<unknown>[] = [];
    let answered = null as Promise<Response> | null;
    listeners.get('fetch')!({
      request: new Request(SCOPE + path, { method }),
      respondWith: (promise: Promise<Response>) => void (answered = promise),
      waitUntil: (promise: Promise<unknown>) => void waits.push(promise),
    });
    if (!answered) return null;
    const response = await answered;
    await Promise.all(waits);
    return response;
  }

  async function lifecycle(type: string) {
    const waits: Promise<unknown>[] = [];
    listeners.get(type)!({ waitUntil: (promise: Promise<unknown>) => waits.push(promise) });
    await Promise.all(waits);
  }

  return { worker, caches, state, calls, ask, lifecycle, kept: () => caches.caches.get(worker.CACHE) };
}

describe('sw.js', () => {
  const { worker } = start();

  it('takes the path below its scope, nothing outside it', () => {
    expect(worker.below(new URL('https://example.org/'), SCOPE)).toBe('');
    expect(worker.below(new URL('https://example.org/_app/immutable/entry/start.Ab.js'), SCOPE)).toBe(
      '_app/immutable/entry/start.Ab.js',
    );
    expect(worker.below(new URL('https://elsewhere.example/app.css'), SCOPE)).toBeNull();
    expect(worker.below(new URL('https://example.org/other/app.css'), 'https://example.org/app/')).toBeNull();
  });

  it('keeps only the app’s own files', () => {
    const own = [
      '',
      'index.html',
      'manifest.webmanifest',
      'app.css',
      'theme-head.js',
      'favicon.svg',
      '_app/immutable/entry/start.Ab12.js',
      '_app/immutable/assets/0.Cd34.css',
      '_app/version.json',
      'shared/themes.css',
      'shared/fonts.css',
      'shared/fonts/some-font.woff2',
      'fonts/roboto-regular.ttf',
      'icons/icon-192.png',
      'icons/apple-touch-icon.png',
    ];
    for (const path of own) expect(worker.kept(path, ''), path).toBe(true);
    const others = [
      'api/me',
      'api/sessions/Testrun/stream',
      'api/sessions/Testrun/player/1/pack/maps/0',
      'api/gameicons/1a2b3c4d',
      'downloads/Testrun.zip',
      'bridge/connect',
      'health',
      'sw.js',
      'next/',
      'page.js',
      'Testrun.wasm',
      'composeResources/strings.xml',
    ];
    for (const path of others) expect(worker.kept(path, ''), path).toBe(false);
    expect(worker.kept(null, '')).toBe(false);
    expect(worker.kept('', '?share=1')).toBe(false);
    expect(worker.kept('app.css', '?v=2')).toBe(false);
  });

  it('keeps only whole answers of its origin that may be stored', () => {
    expect(worker.storable(answer('x'))).toBe(true);
    expect(worker.storable(answer('x', { headers: { 'Cache-Control': 'public, max-age=31536000' } }))).toBe(true);
    expect(worker.storable(answer('x', { headers: { 'Cache-Control': 'private, no-store' } }))).toBe(false);
    expect(worker.storable(answer(null, { status: 304 }))).toBe(false);
    expect(worker.storable(answer('x', { status: 206 }))).toBe(false);
    expect(worker.storable(answer('x', { type: 'opaque' }))).toBe(false);
    expect(worker.storable(answer('x', { status: 404 }))).toBe(false);
  });

  it('reads the files a page names and its build from them', () => {
    const html = page('_app/immutable/entry/start.B2.js', '_app/immutable/entry/app.A1.js');
    expect(worker.named(html)).toEqual(['_app/immutable/entry/app.A1.js', '_app/immutable/entry/start.B2.js']);
    expect(worker.buildOf(html)).toMatch(/^[0-9a-f]{8}$/);
    // The same files: the same build, however the page is written around them
    expect(worker.buildOf(`<!-- another comment -->${html}`)).toBe(worker.buildOf(html));
    expect(worker.buildOf(page('_app/immutable/entry/start.C3.js'))).not.toBe(worker.buildOf(html));
    // A page that names none: by its own text
    expect(worker.named('<p>Randogeddon</p>')).toEqual([]);
    expect(worker.buildOf('<p>Randogeddon</p>')).not.toBe(worker.buildOf('<p>Another</p>'));
  });

  it('drops the files of other builds that the new page doesn’t name', () => {
    const entries = [
      { path: '_app/immutable/entry/start.A.js', build: 'a' },
      { path: '_app/immutable/entry/start.B.js', build: 'b' },
      { path: '_app/immutable/entry/start.C.js', build: 'c' },
      { path: '_app/immutable/chunks/kept.K.js', build: 'a' },
      { path: '_app/immutable/chunks/unknown.U.js', build: '' },
      { path: 'app.css', build: '' },
    ];
    expect(worker.toDrop(entries, ['b', 'c'], ['_app/immutable/chunks/kept.K.js'])).toEqual([
      '_app/immutable/entry/start.A.js',
      '_app/immutable/chunks/unknown.U.js',
    ]);
  });

  it('takes over at once and drops every other cache', async () => {
    const caches = new FakeCaches();
    await (await caches.open('randogeddon-v2')).put(SCOPE + 'Testrun.wasm', answer('old'));
    await caches.open('ap-tracker-v1');
    await (await caches.open('randogeddon-v3')).put(SCOPE + 'app.css', answer('kept'));
    const sw = start(caches);
    await sw.lifecycle('install');
    expect(sw.calls).toEqual(['skipWaiting']);
    await sw.lifecycle('activate');
    expect(await caches.keys()).toEqual(['randogeddon-v3']);
    expect(sw.calls).toEqual(['skipWaiting', 'claim']);
  });

  it('asks the network first and keeps the app’s files, nothing else', async () => {
    const sw = start();
    let build = 'one';
    sw.state.network = (request) => {
      const path = request.url.slice(SCOPE.length);
      if (path === 'app.css') return answer(`/* ${build} */`);
      if (path === 'private.css') return answer('x', { headers: { 'Cache-Control': 'no-store' } });
      return answer('{}');
    };
    expect(await (await sw.ask('app.css'))!.text()).toBe('/* one */');
    build = 'two';
    expect(await (await sw.ask('app.css'))!.text()).toBe('/* two */');
    expect(await (await sw.kept()!.match(SCOPE + 'app.css'))!.text()).toBe('/* two */');

    // Left to the browser: the API, a stream, a download, a query, another method
    expect(await sw.ask('api/me')).toBeNull();
    expect(await sw.ask('api/sessions/Testrun/stream')).toBeNull();
    expect(await sw.ask('downloads/Testrun.zip')).toBeNull();
    expect(await sw.ask('app.css?v=3')).toBeNull();
    expect(await sw.ask('app.css', 'POST')).toBeNull();
    expect(await sw.ask('index.html', 'HEAD')).toBeNull();
    expect(sw.kept()!.paths()).toEqual(['app.css']);
  });

  it('keeps no answer that says no-store, nor a failed one', async () => {
    const sw = start();
    sw.state.network = (request) =>
      request.url.endsWith('app.css')
        ? answer('x', { headers: { 'Cache-Control': 'no-store' } })
        : answer('missing', { status: 404 });
    expect((await sw.ask('app.css'))!.status).toBe(200);
    expect((await sw.ask('icons/none.png'))!.status).toBe(404);
    expect(sw.caches.caches.get(sw.worker.CACHE)?.paths() ?? []).toEqual([]);
  });

  it('answers with the kept copy offline, the page by either address', async () => {
    const sw = start();
    const html = page('_app/immutable/entry/start.A.js');
    sw.state.network = (request) =>
      request.url === SCOPE ? answer(html) : answer(`file ${request.url.slice(SCOPE.length)}`);
    await sw.ask('');
    await sw.ask('_app/immutable/entry/start.A.js');
    await sw.ask('manifest.webmanifest');

    sw.state.network = () => null;
    expect(await (await sw.ask(''))!.text()).toBe(html);
    expect(await (await sw.ask('index.html'))!.text()).toBe(html);
    const script = '_app/immutable/entry/start.A.js';
    expect(await (await sw.ask(script))!.text()).toBe(`file ${script}`);
    expect(await (await sw.ask('manifest.webmanifest'))!.text()).toBe('file manifest.webmanifest');
    // Never kept: the network's failure
    expect((await sw.ask('icons/icon-512.png'))!.type).toBe('error');
    // The API offline: the browser's own failure, not the worker's
    expect(await sw.ask('api/me')).toBeNull();
  });

  it('lets an older build’s files go once a newer page is kept', async () => {
    const caches = new FakeCaches();
    let sw = start(caches);
    const shared = '_app/immutable/chunks/shared.S.js';
    const lib = '_app/immutable/chunks/lib.L.js';
    const files: Record<string, string> = {
      a: page('_app/immutable/entry/start.A.js', shared, lib),
      b: page('_app/immutable/entry/start.B.js', shared),
      c: page('_app/immutable/entry/start.C.js', shared, lib),
    };
    let build = 'a';
    const network = (request: Request) =>
      request.url === SCOPE ? answer(files[build]!) : answer(`file ${request.url.slice(SCOPE.length)}`);
    sw.state.network = network;

    // Build A: its page, its files, a page's own file loaded later (a route's)
    await sw.ask('');
    await sw.ask('_app/immutable/entry/start.A.js');
    await sw.ask('_app/immutable/chunks/shared.S.js');
    await sw.ask('_app/immutable/chunks/lib.L.js');
    await sw.ask('_app/immutable/nodes/2.A.js');
    await sw.ask('app.css');

    // Build B: A's files stay (a tab may still run it)
    build = 'b';
    await sw.ask('');
    await sw.ask('_app/immutable/entry/start.B.js');
    await sw.ask('_app/immutable/chunks/shared.S.js');
    expect(sw.kept()!.paths()).toEqual(
      expect.arrayContaining(['_app/immutable/entry/start.A.js', '_app/immutable/nodes/2.A.js']),
    );

    // The worker stopped and started again: it reads the kept page's build from the cache
    sw = start(caches);
    sw.state.network = network;

    // Build C: A's files go, but the one C names again; B's stay; the files that aren't a build's stay
    build = 'c';
    await sw.ask('');
    expect(sw.kept()!.paths().sort()).toEqual(
      [
        '',
        '_app/immutable/chunks/lib.L.js',
        '_app/immutable/chunks/shared.S.js',
        '_app/immutable/entry/start.B.js',
        'app.css',
      ].sort(),
    );

    // Offline, C's page finds what it names that was kept
    await sw.ask('_app/immutable/entry/start.C.js');
    sw.state.network = () => null;
    expect(await (await sw.ask(''))!.text()).toBe(files.c);
    for (const file of sw.worker.named(files.c!)) expect((await sw.ask(file))!.status, file).toBe(200);
  });
});
