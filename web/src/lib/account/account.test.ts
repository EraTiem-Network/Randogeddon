// *Your account* with a made-up server: the account loaded (and why not), a change loading it again, the second
// factor's steps (set up, turned on with its recovery codes, off) and the bridge keys ended one at a time.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { beforeAll, describe, expect, it } from 'vitest';
import type { Requester } from '#lib/app/call.ts';
import { i18n } from '#lib/i18n.svelte.ts';
import { texts } from '#lib/shared.ts';
import { AccountPage, AvatarState, BridgeKeysState, TwoFactorState } from './account.svelte.ts';

const fixture = (name: string) =>
  readFileSync(fileURLToPath(new URL(`../../../e2e/fixtures/${name}`, import.meta.url)), 'utf8');

beforeAll(() => {
  i18n.lang = 'en';
  i18n.t = texts('en');
});

/** Answers by method and path (`null`: none); what was asked, with its body. */
function server(answers: Record<string, { status: number; body: string } | null>) {
  const asked: string[] = [];
  const requester: Requester = {
    request: async (method, path, body) => {
      asked.push(`${method} ${path}${body ? ` ${body}` : ''}`);
      const answer = answers[`${method} ${path}`];
      return answer === undefined ? { status: 404, body: '' } : answer;
    },
  };
  return { requester, asked, answers };
}

describe('your account', () => {
  it('is loaded, or says why not', async () => {
    const s = server({ 'GET /api/account': { status: 200, body: fixture('account.json') } });
    const page = new AccountPage(s.requester);
    await page.load();
    expect(page.account?.name).toBe('Alice');
    expect(page.account?.autoDelete).toBe('3m');
    s.answers['GET /api/account'] = null;
    await page.load();
    expect(page.problem).toBe(texts('en').common.serverUnreachable);
    s.answers['GET /api/account'] = { status: 200, body: '[]' };
    await page.load();
    expect(page.problem).toBe(texts('en').common.unexpectedAnswer);
  });

  it('is loaded again after a change; a refusal is said in the app’s words', async () => {
    const s = server({
      'GET /api/account': { status: 200, body: fixture('account.json') },
      'PUT /api/account/name': { status: 204, body: '' },
    });
    const page = new AccountPage(s.requester);
    expect(await page.change('PUT', '/api/account/name', '{"name":"Alice_2"}')).toBeNull();
    expect(s.asked).toEqual(['PUT /api/account/name {"name":"Alice_2"}', 'GET /api/account']);
    s.answers['PUT /api/account/name'] = {
      status: 409,
      body: JSON.stringify({ message: 'That name is taken.', code: 'NAME_TAKEN' }),
    };
    const refused = await page.change('PUT', '/api/account/name', '{"name":"Bob"}');
    expect(refused).toBeTruthy();
    expect(refused).not.toBe(texts('en').common.failed(409));
  });

  it('sets up the second factor, turns it on with recovery codes, and off', async () => {
    const s = server({
      'GET /api/account': { status: 200, body: fixture('account.json') },
      'POST /api/account/2fa/setup': { status: 200, body: fixture('totp-setup.json') },
      'POST /api/account/2fa/enable': { status: 200, body: fixture('recovery-codes.json') },
      'POST /api/account/2fa/disable': { status: 204, body: '' },
    });
    const page = new AccountPage(s.requester);
    const twoFactor = new TwoFactorState(page, () => 'off now');
    await twoFactor.start();
    expect(twoFactor.setup?.rows.length).toBe(7);
    twoFactor.code = ' 123456 ';
    await twoFactor.send('enable');
    expect(s.asked).toContain('POST /api/account/2fa/enable {"code":"123456"}');
    expect(twoFactor.codes).toHaveLength(8);
    expect(twoFactor.setup).toBeNull();
    twoFactor.saved();
    twoFactor.code = '654321';
    await twoFactor.send('disable');
    expect(twoFactor.codes).toBeNull();
    expect(twoFactor.state).toBe('off now');
  });

  it('ends a bridge key and loads them again', async () => {
    const s = server({ 'GET /api/account/bridge-keys': { status: 200, body: fixture('bridge-keys.json') } });
    const keys = new BridgeKeysState(s.requester);
    await keys.load();
    expect(keys.keys.map((k) => k.id)).toEqual(['Bridgekey-0123456789', 'Bridgekey-9876543210']);
    s.answers['DELETE /api/account/bridge-keys/Bridgekey-0123456789'] = { status: 204, body: '' };
    await keys.end('Bridgekey-0123456789');
    expect(s.asked.at(-2)).toBe('DELETE /api/account/bridge-keys/Bridgekey-0123456789');
    expect(s.asked.at(-1)).toBe('GET /api/account/bridge-keys');
  });
});

describe('the avatar', () => {
  const answers = () => ({ 'GET /api/account': { status: 200, body: fixture('account.json') } });

  it('is uploaded and removed, the account loaded again each time', async () => {
    const s = server({
      ...answers(),
      'POST /api/account/avatar': { status: 200, body: '{"avatar":"a1"}' },
      'DELETE /api/account/avatar': { status: 204, body: '' },
    });
    let changes = 0;
    const avatar = new AvatarState(new AccountPage(s.requester), () => changes++);
    expect(await avatar.upload('QQ==')).toBe(true);
    expect(avatar.said).toEqual({ ok: true, text: texts('en').account.avatarSaved });
    await avatar.remove();
    expect(avatar.said).toEqual({ ok: true, text: texts('en').account.avatarRemoved });
    expect(changes).toBe(2);
    expect(s.asked).toEqual([
      'POST /api/account/avatar {"base64":"QQ=="}',
      'GET /api/account',
      'DELETE /api/account/avatar',
      'GET /api/account',
    ]);
  });

  it('is not taken without the words why', async () => {
    const refused = JSON.stringify({ message: 'x', code: 'AVATAR_REFUSED', args: { reasons: 'other' } });
    const s = server({ ...answers(), 'POST /api/account/avatar': { status: 422, body: refused } });
    const avatar = new AvatarState(new AccountPage(s.requester), () => {
      throw new Error('nothing changed');
    });
    expect(await avatar.upload('QQ==')).toBe(false);
    expect(avatar.problem).toBe("This picture can't be your avatar. Please choose another one");
    s.answers['POST /api/account/avatar'] = { status: 200, body: '{}' };
    expect(await avatar.upload('QQ==')).toBe(false);
    expect(avatar.problem).toBe(texts('en').common.unexpectedAnswer);
  });
});
