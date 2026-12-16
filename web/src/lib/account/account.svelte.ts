// *Your account* (the old app's account/): the account as the server has it, loaded again after each change, and the
// two-factor login's steps. Each request through the app's state (an ended login shows the login); what went wrong
// in the words the app uses.
import { Action } from '#lib/app/action.svelte.ts';
import { call, unexpected, type Requester } from '#lib/app/call.ts';
import {
  codeBody,
  decodeAccount,
  decodeBridgeKeys,
  decodeRecoveryCodes,
  decodeTotpSetup,
  pathSegment,
  type AccountJs,
  type BridgeKeyJs,
  type TotpSetupJs,
} from '#lib/shared.ts';

export class AccountPage {
  /** The account; `null` until loaded. */
  account = $state.raw<AccountJs | null>(null);
  /** Why it couldn't be loaded. */
  problem = $state<string | null>(null);

  constructor(readonly app: Requester) {}

  async load() {
    const answer = await call(this.app, 'GET', '/api/account');
    if (!answer.ok) {
      this.problem = answer.message;
      return;
    }
    const account = decodeAccount(answer.body);
    if (!account) {
      this.problem = unexpected();
      return;
    }
    this.account = account;
    this.problem = null;
  }

  /**
   * A change ([method] [path] with [body]): the account again once it is taken; the answer is what went wrong
   * (`null`: nothing).
   */
  async change(method: string, path: string, body: string | null): Promise<string | null> {
    const answer = await call(this.app, method, path, body);
    if (!answer.ok) return answer.message;
    await this.load();
    return null;
  }
}

/**
 * Two-factor login (account/TwoFactor.kt): off, set it up (the QR code and the key, confirmed with a first code); on,
 * new recovery codes or off, each with a code. The recovery codes show once, right after. One request at a time.
 */
export class TwoFactorState {
  setup = $state.raw<TotpSetupJs | null>(null);
  code = $state('');
  /** The new recovery codes, until they are saved. */
  codes = $state.raw<string[] | null>(null);
  /** What happened last (off now, or what went wrong). */
  state = $state<string | null>(null);
  readonly action = new Action();

  constructor(
    private readonly page: AccountPage,
    private readonly offText: () => string,
  ) {}

  async start() {
    await this.action.run(async () => {
      const answer = await call(this.page.app, 'POST', '/api/account/2fa/setup');
      if (!answer.ok) {
        this.state = answer.message;
        return null;
      }
      const setup = decodeTotpSetup(answer.body);
      if (!setup) this.state = unexpected();
      else {
        this.setup = setup;
        this.state = null;
      }
      return null;
    });
  }

  cancel() {
    this.setup = null;
    this.code = '';
  }

  /** Turns it on (the setup's first code), gives new recovery codes, or turns it off. */
  async send(what: 'enable' | 'codes' | 'disable') {
    await this.action.run(async () => {
      const answer = await call(this.page.app, 'POST', `/api/account/2fa/${what}`, codeBody(this.code.trim(), null));
      if (!answer.ok) {
        this.state = answer.message;
        return null;
      }
      const codes = what === 'disable' ? [] : decodeRecoveryCodes(answer.body);
      if (codes === null || codes === undefined) {
        this.state = unexpected();
        return null;
      }
      this.code = '';
      this.setup = null;
      this.codes = what === 'disable' ? null : Array.from(codes);
      this.state = what === 'disable' ? this.offText() : null;
      void this.page.load();
      return null;
    });
  }

  saved() {
    this.codes = null;
  }
}

/** Randogeddon Bridge's keys (account/BridgeKeys.kt): each can be ended; a second click while one goes is dropped. */
export class BridgeKeysState {
  keys = $state.raw<BridgeKeyJs[]>([]);
  problem = $state<string | null>(null);
  readonly ending = new Action();

  constructor(private readonly app: Requester) {}

  async load() {
    const answer = await call(this.app, 'GET', '/api/account/bridge-keys');
    if (!answer.ok) {
      this.problem = answer.message;
      return;
    }
    const keys = decodeBridgeKeys(answer.body);
    if (keys) this.keys = Array.from(keys);
    else this.problem = unexpected();
  }

  async end(id: string) {
    await this.ending.run(async () => {
      const answer = await call(this.app, 'DELETE', `/api/account/bridge-keys/${pathSegment(id)}`);
      if (answer.ok) await this.load();
      else this.problem = answer.message;
      return null;
    });
  }
}
