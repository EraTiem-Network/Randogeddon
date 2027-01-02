// The login's forms with a made-up server: a login with and without the second factor, a wrong
// password, an Administrator's setup and its recovery codes, the sign-up from an invitation, a forgotten password and
// the reset link, the CLI's login link, the provider's problem from its cookie; what each sends, and that a password
// doesn't stay once it is sent.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { texts } from '#lib/shared.ts';
import { LoginFlow, type LoginDeps } from './login.svelte.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../e2e/fixtures/${name}`, import.meta.url)), 'utf8');

const settle = () => new Promise((resolve) => setTimeout(resolve, 0));
const TOKEN = 'Testtoken-0123456789';
const en = texts('en');

/** A server answering by method and path; what was sent; the hash and the cookies of a made-up page. */
function page(hash = '#/') {
  const answers = new Map<string, { status: number; body: string } | null>();
  const sent: { key: string; body: unknown; headers: unknown }[] = [];
  const cookies: string[] = [];
  const asked = { count: 0 };
  const state = { hash, cookie: '', loggedIn: 0, secure: false };
  const deps: LoginDeps = {
    fetch: async (url, init) => {
      const key = `${init.method} ${url}`;
      if (key === 'GET /api/login/options') asked.count++;
      else sent.push({ key, body: init.body ? JSON.parse(init.body as string) : null, headers: init.headers ?? null });
      const answer = answers.get(key);
      if (answer === null) throw new TypeError('Failed to fetch');
      const found = answer ?? { status: 404, body: '' };
      return new Response(found.status === 204 ? null : found.body, { status: found.status });
    },
    hash: () => state.hash,
    leaveLink: () => (state.hash = '#/'),
    cookies: () => state.cookie,
    setCookie: (cookie) => cookies.push(cookie),
    secure: () => state.secure,
    copy: () => null,
    texts: () => en,
  };
  const flow = new LoginFlow(deps, () => state.loggedIn++);
  return {
    flow,
    sent,
    asked,
    cookies,
    state,
    answer(key: string, answer: { status: number; body: string } | null) {
      answers.set(key, answer);
    },
  };
}

describe('the login', () => {
  it('logs in with the name and password, and keeps no password', async () => {
    const p = page();
    p.answer('POST /api/login', { status: 204, body: '' });
    p.flow.show(null);
    expect(p.flow.form).toBe('login');
    expect(p.flow.focus.field).toBe('username');
    p.flow.username = 'Alice';
    p.flow.password = 'a long enough password';
    await p.flow.logIn();
    expect(p.sent[0]).toEqual({
      key: 'POST /api/login',
      body: { username: 'Alice', password: 'a long enough password' },
      headers: { 'Content-Type': 'application/json' },
    });
    expect(p.flow.password).toBe('');
    expect(p.state.loggedIn).toBe(1);
  });

  it('says a wrong password as the server words it, too many attempts in its own words', async () => {
    const p = page();
    p.answer('POST /api/login', { status: 401, body: '{"message":"Wrong name or password.","code":"WRONG_LOGIN"}' });
    p.flow.show(null);
    await p.flow.logIn();
    expect(p.flow.message).toBe('Wrong name or password.');
    expect(p.state.loggedIn).toBe(0);
    p.answer('POST /api/login', { status: 429, body: '' });
    await p.flow.logIn();
    expect(p.flow.message).toBe(en.login.tooMany);
    p.answer('POST /api/login', null);
    await p.flow.logIn();
    expect(p.flow.message).toBe(en.login.unreachable);
    p.answer('POST /api/login', { status: 502, body: '<html>' });
    await p.flow.logIn();
    expect(p.flow.message).toBe(en.login.failed(502));
  });

  it('asks for the code after the password, with the pending login', async () => {
    const p = page();
    p.answer('POST /api/login', { status: 200, body: fixture('login-step-code.json') });
    p.answer('POST /api/login/code', { status: 204, body: '' });
    p.flow.show(null);
    p.flow.username = 'Bob';
    p.flow.password = 'a long enough password';
    await p.flow.logIn();
    expect(p.flow.form).toBe('code');
    expect(p.flow.password).toBe('');
    p.flow.code = '123456';
    await p.flow.sendCode();
    expect(p.sent[1]?.body).toEqual({ code: '123456', pending: 'Pendinglogin-0123456789' });
    expect(p.flow.code).toBe('');
    expect(p.state.loggedIn).toBe(1);
  });

  it('sets up an Administrator’s second factor, then shows the recovery codes once', async () => {
    const p = page();
    p.answer('POST /api/login', { status: 200, body: fixture('login-step-setup.json') });
    p.answer('POST /api/login/setup', { status: 200, body: fixture('totp-setup.json') });
    p.answer('POST /api/login/setup/confirm', { status: 200, body: fixture('recovery-codes.json') });
    p.flow.show(null);
    await p.flow.logIn();
    await settle();
    expect(p.flow.form).toBe('setup');
    expect(p.sent[1]?.body).toEqual({ pending: 'Pendinglogin-9876543210' });
    expect(p.flow.setup?.secret).toBe('JBSW Y3DP EHPK 3PXP JBSW Y3DP EHPK 3PXP');
    p.flow.setupCode = '654321';
    await p.flow.confirmSetup();
    expect(p.flow.form).toBe('codes');
    expect(p.flow.codes).toHaveLength(8);
    expect(p.state.loggedIn).toBe(0);
    p.flow.savedCodes();
    expect(p.flow.codes).toEqual([]);
    expect(p.state.loggedIn).toBe(1);
  });
});

describe('the links', () => {
  it('signs up from an invitation, the name suggested, the passwords twice alike', async () => {
    const p = page(`#/invite/${TOKEN}`);
    p.answer(`GET /api/invitations/${TOKEN}`, { status: 200, body: fixture('invitation.json') });
    p.answer('POST /api/signup', { status: 204, body: '' });
    p.flow.show(null);
    await settle();
    expect(p.flow.form).toBe('signup');
    expect(p.flow.signupName).toBe('Testplayer');
    expect(p.flow.invitedAs).toBe('testplayer@example.org');
    p.flow.signupPassword = 'a long enough password';
    p.flow.signupRepeat = 'another one';
    await p.flow.signUp();
    expect(p.flow.message).toBe(en.login.differ);
    expect(p.sent).toHaveLength(1);
    p.flow.signupRepeat = 'a long enough password';
    p.flow.signupDelete = '3m';
    await p.flow.signUp();
    expect(p.sent[1]?.body).toEqual({
      token: TOKEN,
      name: 'Testplayer',
      password: 'a long enough password',
      autoDelete: '3m',
      sessions: ['friday-chaos'],
    });
    expect(p.flow.signupPassword).toBe('');
    expect(p.state.hash).toBe('#/');
    expect(p.state.loggedIn).toBe(1);
  });

  it('declines an invitation: no account, back at the login', async () => {
    const p = page(`#/invite/${TOKEN}`);
    p.answer(`GET /api/invitations/${TOKEN}`, { status: 200, body: fixture('invitation.json') });
    p.answer(`DELETE /api/invitations/${TOKEN}`, { status: 204, body: '' });
    p.flow.show(null);
    await settle();
    expect(p.flow.invitedTo).toEqual([{ id: 'friday-chaos', by: 'Alice' }]);
    await p.flow.decline();
    expect([p.flow.form, p.flow.message]).toEqual(['login', en.login.declined]);
    expect(p.state.hash).toBe('#/');
    expect(p.state.loggedIn).toBe(0);
  });

  it('says why an invitation doesn’t work, out of the address bar', async () => {
    const p = page(`#/invite/${TOKEN}`);
    const used = { valid: false, problem: 'This invitation was used already.' };
    p.answer(`GET /api/invitations/${TOKEN}`, { status: 410, body: JSON.stringify(used) });
    p.flow.show(null);
    await settle();
    expect(p.flow.form).toBe('login');
    expect(p.flow.message).toBe('This invitation was used already.');
    expect(p.state.hash).toBe('#/');
  });

  it('walks a forgotten password to the mail, the same answer whatever the address', async () => {
    const p = page();
    p.answer('POST /api/login/forgot', { status: 200, body: fixture('forgot-hint.json') });
    p.answer('POST /api/login/forgot/send', { status: 204, body: '' });
    p.flow.show(null);
    p.flow.username = 'Bob ';
    p.flow.showForgot();
    expect(p.flow.forgotAccount).toBe('Bob');
    await p.flow.forgot();
    expect(p.flow.form).toBe('verify');
    expect(p.flow.hiddenAddress).toBe('a•••@e•••.org');
    p.flow.verifyEmail = ' bob@example.org ';
    await p.flow.verify();
    expect(p.sent[1]?.body).toEqual({ account: 'Bob', email: 'bob@example.org' });
    expect(p.flow.form).toBe('sent');
  });

  it('sets a new password from the reset link, then goes to the login with the name', async () => {
    const p = page(`#/reset/${TOKEN}`);
    p.answer(`GET /api/login/reset/${TOKEN}`, { status: 200, body: fixture('reset-view.json') });
    p.answer('POST /api/login/reset', { status: 204, body: '' });
    p.flow.show(null);
    expect(p.state.hash).toBe('#/');
    await settle();
    expect(p.flow.form).toBe('reset');
    expect(p.flow.resetName).toBe('Bob');
    p.flow.resetPassword = p.flow.resetRepeat = 'a new long password';
    await p.flow.reset();
    expect(p.sent[1]?.body).toEqual({ token: TOKEN, password: 'a new long password' });
    expect(p.flow.form).toBe('resetDone');
    expect(p.flow.resetPassword).toBe('');
    p.flow.toLogin();
    expect(p.flow.form).toBe('login');
    expect(p.flow.username).toBe('Bob');
    expect(p.flow.focus.field).toBe('password');
  });

  it('says a reset link no longer works', async () => {
    const p = page(`#/reset/${TOKEN}`);
    p.answer(`GET /api/login/reset/${TOKEN}`, { status: 404, body: '' });
    p.flow.show(null);
    await settle();
    expect(p.flow.form).toBe('gone');
  });

  it('logs in with the CLI’s link, out of the address bar', async () => {
    const p = page(`#/login/${TOKEN}`);
    p.answer('POST /api/login/link', { status: 204, body: '' });
    p.flow.show(null);
    expect(p.state.hash).toBe('#/');
    await settle();
    expect(p.sent[0]).toMatchObject({ key: 'POST /api/login/link', body: { token: TOKEN } });
    expect(p.state.loggedIn).toBe(1);
  });

  it('says why the provider’s login didn’t work, from its cookie, and clears it', () => {
    const p = page('#/login-problem');
    p.state.secure = true;
    p.state.cookie = 'other=1; __Host-randogeddon_login_problem=Your+account+is+not+an%20Administrator.';
    p.flow.show(null);
    expect(p.flow.message).toBe('Your account is not an Administrator.');
    expect(p.state.hash).toBe('#/');
    expect(p.cookies).toEqual([
      'randogeddon_login_problem=; Max-Age=0; path=/',
      '__Host-randogeddon_login_problem=; Max-Age=0; path=/; secure',
    ]);
  });

  it('offers the provider and a forgotten password as the server says', async () => {
    const p = page();
    p.answer('GET /api/login/options', { status: 200, body: fixture('login-options.json') });
    await p.flow.loadOptions();
    expect(p.flow.provider).toBe('Testprovider');
    expect(p.flow.resetOffered).toBe(true);
  });

  it('asks what it offers once it shows, again only after an error, which takes nothing away', async () => {
    const p = page();
    expect(p.asked.count).toBe(0);
    p.answer('GET /api/login/options', { status: 429, body: '' });
    p.flow.show(null);
    await settle();
    p.answer('GET /api/login/options', { status: 200, body: fixture('login-options.json') });
    p.flow.show(null);
    await settle();
    p.flow.show(null);
    p.answer('GET /api/login/options', { status: 429, body: '' });
    await p.flow.loadOptions();
    expect(p.asked.count).toBe(3);
    expect(p.flow.resetOffered).toBe(true);
  });
});
