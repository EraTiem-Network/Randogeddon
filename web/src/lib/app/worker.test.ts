// The service worker's registration with a made-up window: `sw.js` once the page has loaded, nowhere without service
// workers or when turned off, a refusal ignored.
import { describe, expect, it } from 'vitest';
import { registerWorker, type WorkerHost } from './worker.ts';

function host(readyState: string, workers: boolean, refuse = false) {
  const registered: string[] = [];
  const listeners: (() => void)[] = [];
  const page: WorkerHost = {
    navigator: workers
      ? {
          serviceWorker: {
            register: (url: string) => {
              registered.push(url);
              return refuse ? Promise.reject(new Error('refused')) : Promise.resolve({});
            },
          },
        }
      : {},
    document: { readyState },
    addEventListener: (type, listener, options) => {
      expect(type).toBe('load');
      expect(options).toEqual({ once: true });
      listeners.push(listener);
    },
  };
  return { page, registered, load: () => listeners.forEach((listener) => listener()) };
}

describe('registerWorker', () => {
  it('registers sw.js next to the page once it has loaded', () => {
    const { page, registered, load } = host('interactive', true);
    registerWorker(page, true);
    expect(registered).toEqual([]);
    load();
    expect(registered).toEqual(['sw.js']);
  });

  it('registers at once on a page that has loaded', () => {
    const { page, registered } = host('complete', true);
    registerWorker(page, true);
    expect(registered).toEqual(['sw.js']);
  });

  it('does nothing without service workers or when turned off', () => {
    const without = host('complete', false);
    registerWorker(without.page, true);
    const off = host('complete', true);
    registerWorker(off.page, false);
    off.load();
    expect(off.registered).toEqual([]);
  });

  it('ignores a refusal', async () => {
    const { page, registered } = host('complete', true, true);
    expect(() => registerWorker(page, true)).not.toThrow();
    await Promise.resolve();
    expect(registered).toEqual(['sw.js']);
  });
});
