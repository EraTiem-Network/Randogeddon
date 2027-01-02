// The login and its forms: the name and password, then the authenticator's code, or an Administrator's two-factor setup
// and its recovery codes; the sign-up from an invitation's link (#/invite/<token>); a forgotten password (the account,
// its address, the mail's link #/reset/<token>, the new password); the host's CLI login link (#/login/<token>); the
// provider's way back without a login (#/login-problem, its reason in a cookie). One form shows at a time, with its
// message. The links' tokens go out of the address bar and the history at once; a password stays in its field only
// until it is sent.
import {
  codeBody,
  decodeForgotHint,
  decodeInvitation,
  decodeLoginOptions,
  decodeLoginStep,
  decodeRecoveryCodes,
  decodeResetName,
  decodeTotpSetup,
  forgotBody,
  forgotSendBody,
  linkBody,
  loginBody,
  type InvitationJs,
  passwordRefused,
  pendingBody,
  resetBody,
  serverMessage,
  signupBody,
  type Texts,
  type TotpSetupJs,
} from '#lib/shared.ts';
import { send, type Answer, type Fetcher } from '#lib/app/http.ts';

export type FormName =
  | 'login'
  | 'code'
  | 'setup'
  | 'codes'
  | 'signup'
  | 'forgot'
  | 'verify'
  | 'sent'
  | 'reset'
  | 'gone'
  | 'resetDone';

/** What the forms take from the browser: replaced in the tests. */
export interface LoginDeps {
  fetch: Fetcher;
  /** The URL's hash now. */
  hash: () => string;
  /** `#/` in place of the hash, the history's entry replaced. */
  leaveLink: () => void;
  /** The page's cookies (`document.cookie`), and one set or cleared. */
  cookies: () => string;
  setCookie: (cookie: string) => void;
  /** Over HTTPS (the cookie's `__Host-` name). */
  secure: () => boolean;
  /** Copies to the clipboard; `null`: there is none (no HTTPS). */
  copy: (text: string) => Promise<void> | null;
  texts: () => Texts;
}

/** A refusal as the forms say it: too many attempts, the server's words, else the status. */
export function refusal(t: Texts, answer: Answer): string {
  if (answer.status === 429) return t.login.tooMany;
  return serverMessage(answer.body) ?? t.login.failed(answer.status);
}

/** A token of a link that is one (a broken `%` escape goes nowhere). */
function decoded(part: string | undefined): string | null {
  if (part === undefined) return null;
  try {
    return decodeURIComponent(part);
  } catch {
    return null;
  }
}

const PROBLEM_COOKIE = /(?:^|; )(?:__Host-)?randogeddon_login_problem=([^;]*)/;

export class LoginFlow {
  /** The form that shows. */
  form = $state<FormName>('login');
  /** What it says under its fields (a refusal, *copied*). */
  message = $state('');
  /** A request goes: the form's button waits. */
  busy = $state(false);
  /** The field to focus (by its `data-field`); [at] moves with each request, so the same field again counts. */
  focus = $state({ field: '', at: 0 });
  /** Moves with each form opened and sent: the password fields hide what was typed again. */
  hides = $state(0);

  // The login
  username = $state('');
  password = $state('');
  // The second factor
  code = $state('');
  setup = $state.raw<TotpSetupJs | null>(null);
  setupCode = $state('');
  codes = $state.raw<string[]>([]);
  // The sign-up
  signupName = $state('');
  signupPassword = $state('');
  signupRepeat = $state('');
  signupDelete = $state('never');
  signupEmail = $state('');
  /** The invited address the hint names. */
  invitedAs = $state<string | null>(null);
  /** The sessions the invitation asks to take part in. */
  invitedTo = $state.raw<InvitationJs['sessions']>([]);
  /** Declining is asked. */
  declining = $state(false);
  // A forgotten password
  forgotAccount = $state('');
  verifyEmail = $state('');
  /** The account's address, partly hidden. */
  hiddenAddress = $state<string | null>(null);
  /** The account a reset link is for. */
  resetName = $state<string | null>(null);
  resetPassword = $state('');
  resetRepeat = $state('');
  // What the server offers
  provider = $state<string | null>(null);
  resetOffered = $state(false);
  private optionsKnown = false;
  /** The login shows (a link in the address bar takes effect at once only then). */
  shown = $state(false);

  /** A login whose password was right, waiting for its code (or the setup). */
  private pending: string | null = null;
  private token: string | null = null;
  private resetToken: string | null = null;
  private forgotFor = '';

  constructor(
    private readonly deps: LoginDeps,
    private readonly onLoggedIn: () => void,
  ) {}

  private get t(): Texts {
    return this.deps.texts();
  }

  private focusOn(field: string) {
    this.focus = { field, at: this.focus.at + 1 };
  }

  private open(form: FormName, text: string | null = '') {
    this.hides++;
    this.form = form;
    this.message = text ?? '';
  }

  private done() {
    this.shown = false;
    this.onLoggedIn();
  }

  /** What the server offers the login: the provider's login, a forgotten password's way back; an error keeps both. */
  async loadOptions() {
    const answer = await send(this.deps.fetch, 'GET', '/api/login/options');
    if (!answer || answer.status < 200 || answer.status >= 300) return;
    const options = decodeLoginOptions(answer.body);
    this.optionsKnown = true;
    this.resetOffered = options.passwordReset;
    this.provider = options.singleSignOn ?? null;
  }

  /** Shows the login, saying [text] (`null`: nothing); a link in the address bar opens its form instead. */
  show(text: string | null) {
    this.shown = true;
    if (!this.optionsKnown) void this.loadOptions();
    if (this.followLink()) return;
    let said = text;
    // Back from the provider without a login: why, from the cookie the server set (never from the link, which could
    // carry anyone's words); its `__Host-` name over HTTPS, the plain one in the local demo
    if (/^#\/login-problem/.test(this.deps.hash())) {
      this.deps.leaveLink();
      const problem = PROBLEM_COOKIE.exec(this.deps.cookies());
      this.deps.setCookie('randogeddon_login_problem=; Max-Age=0; path=/');
      if (this.deps.secure()) this.deps.setCookie('__Host-randogeddon_login_problem=; Max-Age=0; path=/; secure');
      if (problem?.[1] !== undefined) said = decoded(problem[1].replace(/\+/g, ' ')) ?? said;
    }
    this.open('login', said);
    this.focusOn(this.username ? 'password' : 'username');
  }

  /** The hash changed while the login shows: a link opens its form. */
  hashChanged() {
    if (this.shown) this.followLink();
  }

  /**
   * The link in the address bar, if it is an invitation's, the CLI's login or a forgotten password's: its form, and
   * `true`. A broken one of them goes out of the address bar; any other hash leaves the form that is open.
   */
  followLink(): boolean {
    const hash = this.deps.hash();
    const invitation = /^#\/invite\/([^/]+)/.exec(hash);
    const invited = invitation && decoded(invitation[1]);
    if (invited) {
      void this.showSignup(invited);
      return true;
    }
    const link = /^#\/login\/([^/]+)/.exec(hash);
    const linked = link && decoded(link[1]);
    if (linked) {
      void this.useLink(linked);
      return true;
    }
    const reset = /^#\/reset\/([^/]+)/.exec(hash);
    const resetting = reset && decoded(reset[1]);
    if (resetting) {
      void this.showReset(resetting);
      return true;
    }
    if (invitation || link || reset) this.deps.leaveLink();
    return false;
  }

  /**
   * Sends a form's request: [onOk] with the answer's text, or the refusal said (unless [onRefused] takes it by its
   * status). A new password the server refuses goes back to its field, which keeps what was typed.
   */
  private async submit(
    method: string,
    path: string,
    body: string | null,
    onOk: (text: string) => void,
    options: { onRefused?: (status: number) => boolean; newPassword?: string } = {},
  ) {
    if (this.busy) return;
    this.hides++;
    this.busy = true;
    this.message = '';
    try {
      const answer = await send(this.deps.fetch, method, path, body);
      if (!answer) {
        this.message = this.t.login.unreachable;
        return;
      }
      if (answer.status >= 200 && answer.status < 300) {
        onOk(answer.body);
        return;
      }
      if (options.onRefused?.(answer.status)) return;
      this.message = refusal(this.t, answer);
      if (options.newPassword && answer.status !== 429 && passwordRefused(answer.body)) {
        this.focusOn(options.newPassword);
      }
    } finally {
      this.busy = false;
    }
  }

  /** Both new passwords alike; else says so at the second. */
  private sameTwice(password: string, repeat: string, field: string): boolean {
    if (password === repeat) return true;
    this.message = this.t.login.differ;
    this.focusOn(field);
    return false;
  }

  async logIn() {
    await this.submit('POST', '/api/login', loginBody(this.username, this.password), (text) => {
      this.password = '';
      // No step (204): logged in
      if (text.trim() === '') {
        this.done();
        return;
      }
      const step = decodeLoginStep(text);
      if (!step) {
        this.open('login', this.t.login.didntWork);
        return;
      }
      this.pending = step.pending;
      if (step.next === 'code') {
        this.code = '';
        this.open('code');
        this.focusOn('code');
      } else {
        void this.startSetup();
      }
    });
  }

  async sendCode() {
    await this.submit('POST', '/api/login/code', codeBody(this.code, this.pending), () => {
      this.code = '';
      this.pending = null;
      this.done();
    });
  }

  /** An Administrator without two-factor login sets it up first: the QR code and the key. */
  private async startSetup() {
    const answer = await send(this.deps.fetch, 'POST', '/api/login/setup', pendingBody(this.pending ?? ''));
    if (!answer) {
      this.open('login', this.t.login.unreachable);
      return;
    }
    if (answer.status < 200 || answer.status > 299) {
      this.open('login', refusal(this.t, answer));
      return;
    }
    const setup = decodeTotpSetup(answer.body);
    if (!setup) {
      this.open('login', this.t.login.didntWork);
      return;
    }
    this.setup = setup;
    this.setupCode = '';
    this.open('setup');
    this.focusOn('setupCode');
  }

  async confirmSetup() {
    await this.submit(
      'POST',
      '/api/login/setup/confirm',
      codeBody(this.setupCode, this.pending),
      (text) => {
        this.pending = null;
        this.setup = null;
        this.setupCode = '';
        const codes = decodeRecoveryCodes(text);
        if (!codes) {
          this.open('login', this.t.login.didntWork);
          return;
        }
        this.codes = Array.from(codes);
        this.open('codes');
      },
    );
  }

  /** The recovery codes to the clipboard (without HTTPS there is none: they are copied by hand). */
  async copyCodes() {
    const copying = this.deps.copy(this.codes.join('\n'));
    if (!copying) return;
    try {
      await copying;
      this.message = this.t.login.copied;
    } catch {
      // Not allowed: copied by hand
    }
  }

  savedCodes() {
    this.codes = [];
    this.done();
  }

  // The sign-up

  private async showSignup(invitation: string) {
    this.token = invitation;
    const answer = await send(this.deps.fetch, 'GET', `/api/invitations/${encodeURIComponent(invitation)}`);
    if (!answer) {
      this.open('login', this.t.login.unreachable);
      return;
    }
    // An answer without the server's JSON (too many attempts, a proxy's error page) says so
    const info = decodeInvitation(answer.body);
    if (!info?.valid) {
      this.token = null;
      this.deps.leaveLink();
      const problem = info
        ? (info.problem ?? '')
        : answer.status === 429
          ? this.t.login.tooMany
          : this.t.login.failed(answer.status);
      this.open('login', problem);
      this.focusOn('username');
      return;
    }
    this.signupEmail = info.email ?? '';
    this.invitedAs = info.email ?? null;
    this.invitedTo = info.sessions;
    if (!this.signupName) this.signupName = info.suggestedName ?? '';
    this.open('signup');
    this.focusOn(this.signupName ? 'signupPassword' : 'signupName');
  }

  async signUp() {
    if (!this.sameTwice(this.signupPassword, this.signupRepeat, 'signupRepeat')) return;
    const sessions = this.invitedTo.map(({ id }) => id);
    const name = this.signupName.trim();
    const body = signupBody(this.token ?? '', name, this.signupPassword, this.signupDelete, sessions);
    await this.submit(
      'POST',
      '/api/signup',
      body,
      () => {
        this.signupPassword = '';
        this.signupRepeat = '';
        this.token = null;
        this.deps.leaveLink();
        this.done();
      },
      { newPassword: 'signupPassword' },
    );
  }

  /** No account is made of the invitation. */
  async decline() {
    this.declining = false;
    const path = `/api/invitations/${encodeURIComponent(this.token ?? '')}`;
    await this.submit('DELETE', path, null, () => {
      this.token = null;
      this.deps.leaveLink();
      this.open('login', this.t.login.declined);
    });
  }

  // A forgotten password: the account by its name or address, then its address, partly hidden, typed in full. Every
  // input gets a hidden address and every address the same answer: nothing here tells whether an account exists

  backToLogin(name: string | null = null) {
    if (name) this.username = name;
    this.open('login');
    this.focusOn(this.username ? 'password' : 'username');
  }

  showForgot() {
    if (!this.forgotAccount) this.forgotAccount = this.username.trim();
    this.open('forgot');
    this.focusOn('forgotAccount');
  }

  async forgot() {
    const account = this.forgotAccount.trim();
    await this.submit('POST', '/api/login/forgot', forgotBody(account), (text) => {
      this.forgotFor = account;
      this.hiddenAddress = decodeForgotHint(text) ?? null;
      this.verifyEmail = '';
      this.open('verify');
      this.focusOn('verifyEmail');
    });
  }

  async verify() {
    const body = forgotSendBody(this.forgotFor, this.verifyEmail.trim());
    await this.submit('POST', '/api/login/forgot/send', body, () => {
      this.verifyEmail = '';
      this.open('sent');
      this.focusOn('sent');
    });
  }

  // The mail's link: the account's name greets them, then the new password, twice. It doesn't log in

  private showGone() {
    this.resetToken = null;
    this.open('gone');
    this.focusOn(this.resetOffered ? 'askAgain' : 'back');
  }

  private async showReset(token: string) {
    // Out of the address bar and the history at once; the form keeps the token
    this.deps.leaveLink();
    const answer = await send(this.deps.fetch, 'GET', `/api/login/reset/${encodeURIComponent(token)}`);
    if (!answer) {
      this.open('login', this.t.login.unreachable);
      return;
    }
    if (answer.status === 404) {
      this.showGone();
      return;
    }
    if (answer.status < 200 || answer.status > 299) {
      this.open('login', refusal(this.t, answer));
      return;
    }
    const name = decodeResetName(answer.body);
    if (name == null) {
      this.open('login', this.t.login.didntWork);
      return;
    }
    this.resetToken = token;
    this.resetName = name;
    this.resetPassword = '';
    this.resetRepeat = '';
    this.open('reset');
    this.focusOn('resetPassword');
  }

  async reset() {
    if (!this.sameTwice(this.resetPassword, this.resetRepeat, 'resetRepeat')) return;
    await this.submit(
      'POST',
      '/api/login/reset',
      resetBody(this.resetToken ?? '', this.resetPassword),
      () => {
        this.resetPassword = '';
        this.resetRepeat = '';
        this.resetToken = null;
        this.open('resetDone');
        this.focusOn('resetDone');
      },
      {
        newPassword: 'resetPassword',
        onRefused: (status) => {
          if (status !== 404) return false;
          this.resetPassword = '';
          this.resetRepeat = '';
          this.showGone();
          return true;
        },
      },
    );
  }

  /** The new password is set: to the login, with the account's name. */
  toLogin() {
    const name = this.resetName;
    this.resetName = null;
    this.backToLogin(name);
  }

  /** A one-time login link of the host's CLI. */
  private async useLink(token: string) {
    this.deps.leaveLink();
    const answer = await send(this.deps.fetch, 'POST', '/api/login/link', linkBody(token));
    if (!answer) {
      this.open('login', this.t.login.unreachable);
      return;
    }
    if (answer.status >= 200 && answer.status < 300) {
      this.done();
      return;
    }
    this.open('login', serverMessage(answer.body) ?? this.t.login.didntWork);
  }
}

/** The browser's. */
export function browserLoginDeps(fetcher: Fetcher, texts: () => Texts): LoginDeps {
  return {
    fetch: fetcher,
    hash: () => location.hash,
    leaveLink: () => {
      history.replaceState(history.state, '', `${location.pathname}${location.search}#/`);
      window.dispatchEvent(new HashChangeEvent('hashchange'));
    },
    cookies: () => document.cookie,
    setCookie: (cookie) => (document.cookie = cookie),
    secure: () => location.protocol === 'https:',
    copy: (text) => (navigator.clipboard ? navigator.clipboard.writeText(text) : null),
    texts,
  };
}
