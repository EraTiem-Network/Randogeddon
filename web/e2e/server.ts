// A made-up Randogeddon server for the logged-in app's tests (page.route on /api/): who is logged in, their sessions
// and account from the fixtures, the login's steps, every request kept with its body. A test changes what it answers
// by [FakeServer.on]. Made-up people only (Alice, Bob, Testplayer).
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import type { Page, Route } from '@playwright/test';

export const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`./fixtures/${name}`, import.meta.url)), 'utf8');

export const TOKEN = 'Testtoken-0123456789';
export const PASSWORD = 'a long enough password';
export const NOT_LOGGED_IN = JSON.stringify({ message: 'Not logged in.', code: 'NOT_LOGGED_IN' });

/** Every console error and uncaught error of [page] from now on. */
export function problems(page: Page): string[] {
  const seen: string[] = [];
  page.on('console', (message) => {
    if (message.type() === 'error') seen.push(message.text());
  });
  page.on('pageerror', (error) => seen.push(error.message));
  return seen;
}

/** The errors but the browser's own note of an answer the test asked for (a 401, a 404, …). */
export function unexpected(errors: string[]): string[] {
  return errors.filter((error) => !/Failed to load resource: the server responded with a status of \d{3}/.test(error));
}

export interface Call {
  method: string;
  path: string;
  body: unknown;
}

export interface Answer {
  status: number;
  body?: string;
}

type Handler = (body: unknown) => Answer;

export class FakeServer {
  /** Someone is logged in. */
  loggedIn = true;
  me = fixture('me.json');
  sessions = fixture('sessions.json');
  account = fixture('account.json');
  calls: Call[] = [];
  private handlers = new Map<string, Handler>();

  /** What `METHOD /path` answers from now on. */
  on(key: string, handler: Handler | Answer) {
    this.handlers.set(key, typeof handler === 'function' ? handler : () => handler);
  }

  /** The requests to `METHOD /path` so far, their bodies. */
  bodies(key: string): unknown[] {
    return this.calls.filter((c) => `${c.method} ${c.path}` === key).map((c) => c.body);
  }

  async attach(page: Page) {
    await page.route('**/api/**', (route) => this.handle(route));
  }

  private async handle(route: Route) {
    const request = route.request();
    const path = new URL(request.url()).pathname;
    const method = request.method();
    const text = request.postData();
    let body: unknown = null;
    try {
      body = text ? JSON.parse(text) : null;
    } catch {
      body = text;
    }
    this.calls.push({ method, path, body });
    const answer = this.handlers.get(`${method} ${path}`)?.(body) ?? this.answer(method, path, body);
    await route.fulfill({
      status: answer.status,
      contentType: 'application/json',
      body: answer.status === 204 ? undefined : (answer.body ?? '{}'),
    });
  }

  private answer(method: string, path: string, body: unknown): Answer {
    const key = `${method} ${path}`;
    const json = (text: string): Answer => ({ status: 200, body: text });
    if (key === 'GET /api/login/options') return json(fixture('login-options.json'));
    if (key === 'POST /api/login') {
      const login = body as { username?: string; password?: string };
      if (login.password !== PASSWORD) {
        return { status: 401, body: JSON.stringify({ message: 'Wrong name or password.', code: 'WRONG_LOGIN' }) };
      }
      this.loggedIn = true;
      return { status: 204 };
    }
    if (!this.loggedIn) return { status: 401, body: NOT_LOGGED_IN };
    switch (key) {
      case 'GET /api/me':
        return json(this.me);
      case 'GET /api/sessions':
        return json(this.sessions);
      case 'POST /api/logout':
        this.loggedIn = false;
        return { status: 204 };
      case 'GET /api/account':
        return json(this.account);
      case 'GET /api/account/bridge-keys':
        return json(fixture('bridge-keys.json'));
      case 'POST /api/account/2fa/setup':
        return json(fixture('totp-setup.json'));
      case 'POST /api/account/2fa/enable':
      case 'POST /api/account/2fa/codes':
        return json(fixture('recovery-codes.json'));
    }
    if (method === 'PUT' || method === 'DELETE' || key === 'POST /api/account/email') return { status: 204 };
    return { status: 404, body: JSON.stringify({ message: 'Not found.' }) };
  }
}

/** A server with [setup] done, attached to [page]. */
export async function serve(page: Page, setup: (server: FakeServer) => void = () => {}): Promise<FakeServer> {
  const server = new FakeServer();
  setup(server);
  await server.attach(page);
  return server;
}
