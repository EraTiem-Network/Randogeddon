// The login and its forms
import type { AutoDelete } from '../codes.ts';

/**
 * The login and its forms, before the app: the login with the two-factor code or its setup, the sign-up of an
 * invitation, a new password from *Your account*, a forgotten password and its link.
 */
export const englishLogin = {
  nameOrEmail: 'Name or e-mail',
  password: 'Password',
  logIn: 'Log in',
  // The second factor
  yourCode: 'Your code',
  code: 'Code',
  codeHint: 'The 6 digits your authenticator app shows for Randogeddon, or one of your recovery codes.',
  twoFactor: 'Two-factor login',
  turnItOn: 'Turn it on',
  setupHint:
    'Administrators log in with a second factor. Scan this with an authenticator app (any TOTP app), or type ' +
    'the key in, then enter the code it shows.',
  recoveryCodes: 'Recovery codes',
  copy: 'Copy',
  savedThem: 'I have saved them',
  recoveryHint:
    'Each works once, in place of a code, if you lose your authenticator. Keep them somewhere safe: they are ' +
    'shown only now.',
  // The sign-up
  welcome: 'Welcome to Randogeddon',
  name: 'Name',
  passwordAgain: 'Password again',
  deleteByItself: 'Delete my account by itself',
  /** A choice of `deleteByItself`: `2 weeks after my last session`, …, `Never`. */
  autoDelete(period: AutoDelete): string {
    switch (period) {
      case '2w':
        return '2 weeks after my last session';
      case '4w':
        return '4 weeks after my last session';
      case '3m':
        return '3 months after my last session';
      case '6m':
        return '6 months after my last session';
      case '1y':
        return '1 year after my last session';
      case 'never':
      default:
        return 'Never';
    }
  },
  signUp: 'Sign up',
  /** The sign-up's greeting: the invitation went to `address`. */
  invited(address: string): string {
    return `You're invited as ${address}. Choose the name the others see, and your password.`;
  },
  invitedTo(session: string, by: string | null): string {
    const who = by === null ? 'You are asked' : `${by} asks you`;
    return `${who} to take part in the session ${session}. Signing up means you're in.`;
  },
  decline: 'Decline the invitation',
  declineQuestion: 'Decline? No account is made, and this link stops working.',
  yesDecline: 'Yes, decline',
  declined: 'You declined the invitation. No account was made.',
  // A new password (from *Your account*)
  newPassword: 'New password',
  currentPassword: 'Current password',
  newPasswordAgain: 'New password again',
  otherLoginsEnd: 'Your other logins end; this one stays.',
  changePassword: 'Change password',
  cancel: 'Cancel',
  // What went wrong
  tooMany: 'Too many attempts. Please wait a minute.',
  failed(status: number): string {
    return `That didn't work (${status}).`;
  },
  didntWork: "That didn't work.",
  unreachable: "The server can't be reached.",
  differ: 'The two passwords differ.',
  copied: 'Copied.',
  /** The provider's button: Administrators log in with `provider`. */
  sso(provider: string): string {
    return `Administrators: log in with ${provider}`;
  },
  /** A password field's eye. */
  show: 'Show password',
  hide: 'Hide password',
  passwordRules:
    'At least 12 characters; not your name, a repeated pattern or a common password. A few unrelated words or a ' +
    "password manager's work best.",
  // A forgotten password
  forgot: 'Forgot your password?',
  forgotTitle: 'Forgot your password?',
  forgotHint: "Your account's name or e-mail address. A link to set a new password goes to the account's address.",
  next: 'Next',
  backToLogin: 'Back to the login',
  verifyTitle: 'Your e-mail address',
  email: 'E-mail address',
  /** The account's `address`, partly hidden. */
  verifyHint(address: string): string {
    return `The account's address is ${address}. Type it in full: if it is the account's, a link to set a new ` +
      'password goes there.';
  },
  sendLink: 'Send the link',
  sentTitle: 'Check your mail',
  sentHint:
    "If that is the account's address, a mail with a link is on its way. The link works for 15 minutes, once. " +
    'Nothing there after a few minutes? Look in the spam folder, or ask again.',
  /** The reset link's greeting: the account `name`. */
  resetFor(name: string): string {
    return `For ${name}: choose your new password.`;
  },
  allLoginsEnd: 'Every login of your account ends; a two-factor login stays on.',
  setPassword: 'Set the password',
  goneTitle: 'This link no longer works',
  goneHint: 'A link works for 15 minutes and once, and a newer mail replaces it. Ask for a new one.',
  askAgain: 'Ask for a new link',
  passwordSet: 'Your password is set',
  passwordSetHint: 'Every login of your account has ended. Log in with your new password.',
  toLogin: 'To the login',
};

export type LoginTexts = typeof englishLogin;

export const germanLogin: LoginTexts = {
  nameOrEmail: 'Name oder E-Mail',
  password: 'Passwort',
  logIn: 'Anmelden',
  yourCode: 'Dein Code',
  code: 'Code',
  codeHint:
    'Die 6 Ziffern, die deine Authenticator-App für Randogeddon zeigt, oder einer deiner ' +
    'Wiederherstellungscodes.',
  twoFactor: 'Zwei-Faktor-Anmeldung',
  turnItOn: 'Einschalten',
  setupHint:
    'Administratoren melden sich mit einem zweiten Faktor an. Scanne das mit einer Authenticator-App (jede ' +
    'TOTP-App) oder tippe den Schlüssel ab, und gib dann den angezeigten Code ein.',
  recoveryCodes: 'Wiederherstellungscodes',
  copy: 'Kopieren',
  savedThem: 'Ich habe sie gespeichert',
  recoveryHint:
    'Jeder funktioniert einmal anstelle eines Codes, falls du deinen Authenticator verlierst. Bewahre sie ' +
    'sicher auf: Sie werden nur jetzt angezeigt.',
  welcome: 'Willkommen bei Randogeddon',
  name: 'Name',
  passwordAgain: 'Passwort wiederholen',
  deleteByItself: 'Mein Konto von selbst löschen',
  autoDelete(period: AutoDelete): string {
    switch (period) {
      case '2w':
        return '2 Wochen nach meiner letzten Session';
      case '4w':
        return '4 Wochen nach meiner letzten Session';
      case '3m':
        return '3 Monate nach meiner letzten Session';
      case '6m':
        return '6 Monate nach meiner letzten Session';
      case '1y':
        return '1 Jahr nach meiner letzten Session';
      case 'never':
      default:
        return 'Nie';
    }
  },
  signUp: 'Registrieren',
  invited(address: string): string {
    return `Du bist als ${address} eingeladen. Wähle den Namen, den die anderen sehen, und dein Passwort.`;
  },
  invitedTo(session: string, by: string | null): string {
    const who = by === null ? 'Du bist gefragt' : `${by} fragt dich`;
    return `${who}, ob du bei der Session ${session} mitmachst. Mit der Registrierung sagst du zu.`;
  },
  decline: 'Einladung ablehnen',
  declineQuestion: 'Ablehnen? Es wird kein Konto angelegt, und dieser Link funktioniert nicht mehr.',
  yesDecline: 'Ja, ablehnen',
  declined: 'Du hast die Einladung abgelehnt. Es wurde kein Konto angelegt.',
  newPassword: 'Neues Passwort',
  currentPassword: 'Aktuelles Passwort',
  newPasswordAgain: 'Neues Passwort wiederholen',
  otherLoginsEnd: 'Deine anderen Anmeldungen enden; diese bleibt.',
  changePassword: 'Passwort ändern',
  cancel: 'Abbrechen',
  tooMany: 'Zu viele Versuche. Bitte warte eine Minute.',
  failed(status: number): string {
    return `Das hat nicht geklappt (${status}).`;
  },
  didntWork: 'Das hat nicht geklappt.',
  unreachable: 'Der Server ist nicht erreichbar.',
  differ: 'Die beiden Passwörter sind verschieden.',
  copied: 'Kopiert.',
  sso(provider: string): string {
    return `Administratoren: mit ${provider} anmelden`;
  },
  show: 'Passwort zeigen',
  hide: 'Passwort verbergen',
  passwordRules:
    'Mindestens 12 Zeichen; nicht dein Name, kein wiederholtes Muster und kein gängiges Passwort. Ein paar ' +
    'Wörter ohne Zusammenhang oder eines vom Passwort-Manager eignen sich am besten.',
  forgot: 'Passwort vergessen?',
  forgotTitle: 'Passwort vergessen?',
  forgotHint:
    'Der Name oder die E-Mail-Adresse deines Kontos. Ein Link, mit dem du ein neues Passwort setzt, geht an die ' +
    'Adresse des Kontos.',
  next: 'Weiter',
  backToLogin: 'Zurück zur Anmeldung',
  verifyTitle: 'Deine E-Mail-Adresse',
  email: 'E-Mail-Adresse',
  verifyHint(address: string): string {
    return `Die Adresse des Kontos ist ${address}. Gib sie vollständig ein: Ist es die des Kontos, geht ein ` +
      'Link für ein neues Passwort dorthin.';
  },
  sendLink: 'Link senden',
  sentTitle: 'Schau in dein Postfach',
  sentHint:
    'Ist das die Adresse des Kontos, ist eine Mail mit einem Link unterwegs. Der Link funktioniert 15 Minuten ' +
    'lang, einmal. Nach ein paar Minuten nichts da? Schau im Spam-Ordner nach oder frag erneut.',
  resetFor(name: string): string {
    return `Für ${name}: Wähle dein neues Passwort.`;
  },
  allLoginsEnd: 'Alle Anmeldungen deines Kontos enden; eine Zwei-Faktor-Anmeldung bleibt eingeschaltet.',
  setPassword: 'Passwort setzen',
  goneTitle: 'Dieser Link funktioniert nicht mehr',
  goneHint:
    'Ein Link funktioniert 15 Minuten lang und einmal, und eine neuere Mail ersetzt ihn. Frag nach einem neuen.',
  askAgain: 'Neuen Link anfordern',
  passwordSet: 'Dein Passwort ist gesetzt',
  passwordSetHint: 'Alle Anmeldungen deines Kontos sind beendet. Melde dich mit deinem neuen Passwort an.',
  toLogin: 'Zur Anmeldung',
};
