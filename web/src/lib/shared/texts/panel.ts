// The panel (*Manage*): its frame, a session's game server, its log and console
import type { GameServerStatus } from '../codes.ts';

/** The panel (*Manage*): its frame, a session's game server, its log and console. */
export const englishPanel = {
  titleAdministrator: 'Management panel · Administrator',
  /** The server's nightly dump of the database: the last run failed ([last]: the last good one's age), or none ran. */
  backupFailed(last: string | null): string {
    const good = last === null ? 'There is no good one yet' : `The last good one: ${last}`;
    return `Last night's backup of the database failed. ${good}. Why is in the server's log: ` +
      'journalctl -u randogeddon-backup';
  },
  backupLate(last: string): string {
    return `The nightly backup of the database doesn't run any more. The last one: ${last}. ` +
      'On the server: systemctl status randogeddon-backup.timer';
  },
  title: 'Management panel',
  /** Its tabs (Administrators). */
  tabs: 'Management panel',
  sessions: 'Session Management',
  general: 'General',
  /** A session's tabs: their group's name, and each (*Blocked check* as its section, support's *Watchers* too). */
  parts: 'This session',
  part: {
    people: 'People and slots',
    cheats: 'Cheats',
    files: 'Logic and files',
    logs: 'Console and logs',
  },
  server: 'Server',
  gameServer: 'Game server',
  gatewayUnreachable: 'gateway unreachable',
  status(status: GameServerStatus): string {
    switch (status) {
      case 'running':
        return 'running';
      case 'starting':
        return 'starting';
      case 'crashed':
        return 'crashed';
      case 'failed':
        return 'gave up (crashed again and again)';
      case 'idle':
        return 'asleep (starts when a player connects)';
      case 'stopped':
      default:
        return 'stopped';
      case 'no_seed':
        return 'no seed';
    }
  },
  /**
   * In place of `status`'s failed one: it stays stopped because its save can't be read
   * (`GameServerState.saveUnreadable`).
   */
  saveUnreadable: "stopped (its save can't be read)",
  up(duration: string): string {
    return `up ${duration}`;
  },
  seedFile(name: string): string {
    return `seed file ${name}`;
  },
  runByGateway: 'MultiServer, run by the gateway',
  lastExitCode(code: number): string {
    return `last exit code ${code}`;
  },
  /** A game server that stays stopped after failing again and again: its own last line, which says why (`line`). */
  failedBecause(line: string): string {
    return `It stays stopped until it is started again. Its last line says why: ${line}`;
  },
  restarts(n: number): string {
    return `${n} ${n === 1 ? 'restart' : 'restarts'} after crashes`;
  },
  startTip:
    "It serves the session's seed (not a paused or ended one: reopen that first). The gateway restarts a " +
    'crashed one by itself.',
  start: 'Start',
  stopTip:
    "It saves and ends; every player is disconnected. It stays stopped, and the session time doesn't count, " +
    'until started again.',
  stop: 'Stop',
  restartTip: 'Stop and start, e.g. after changing something by hand.',
  restart: 'Restart',
  /** Asked before stopping or restarting (`restart`). */
  confirm(restart: boolean): string {
    return `${restart ? 'Restart' : 'Stop'} the game server? Every player is disconnected.`;
  },
  yes(restart: boolean): string {
    return restart ? 'Yes, restart' : 'Yes, stop';
  },
  log: 'Logs',
  logSubtitle: "the game server's and the session's other logs, newest on top",
  nothingYet: 'Nothing yet.',
  newerLines: 'Newer lines',
  olderLines: 'Older lines',
  console: 'Console',
  consoleSubtitle: 'server commands, e.g. /players, /send <slot> <item>, /hint <slot> <item>',
  consoleTip:
    'Archipelago\'s server console. Its commands say "player" for a slot: /send Alice-HK Mantis Claw gives the ' +
    'slot Alice-HK that item. Names with spaces in quotes (/release and /collect take the rest of the line). ' +
    '/help lists every command; the answers show in the log.',
  send: 'Send',
};

export type PanelTexts = typeof englishPanel;

export const germanPanel: PanelTexts = {
  titleAdministrator: 'Verwaltung · Administrator',
  backupFailed(last: string | null): string {
    const good = last === null ? 'Eine gelungene gibt es noch nicht' : `Die letzte gelungene: ${last}`;
    return `Die nächtliche Sicherung der Datenbank ist fehlgeschlagen. ${good}. Warum, steht im Log des Servers: ` +
      'journalctl -u randogeddon-backup';
  },
  backupLate(last: string): string {
    return `Die nächtliche Sicherung der Datenbank läuft nicht mehr. Die letzte: ${last}. ` +
      'Auf dem Server: systemctl status randogeddon-backup.timer';
  },
  title: 'Verwaltung',
  tabs: 'Verwaltung',
  sessions: 'Session-Verwaltung',
  general: 'Allgemein',
  parts: 'Diese Session',
  part: {
    people: 'Leute und Slots',
    cheats: 'Cheats',
    files: 'Logik und Dateien',
    logs: 'Konsole und Logs',
  },
  server: 'Server',
  gameServer: 'Spielserver',
  gatewayUnreachable: 'Gateway nicht erreichbar',
  status(status: GameServerStatus): string {
    switch (status) {
      case 'running':
        return 'läuft';
      case 'starting':
        return 'startet';
      case 'crashed':
        return 'abgestürzt';
      case 'failed':
        return 'aufgegeben (immer wieder abgestürzt)';
      case 'idle':
        return 'schläft (startet, sobald jemand verbindet)';
      case 'stopped':
      default:
        return 'gestoppt';
      case 'no_seed':
        return 'kein Seed';
    }
  },
  saveUnreadable: 'gestoppt (sein Spielstand ist nicht lesbar)',
  up(duration: string): string {
    return `läuft seit ${duration}`;
  },
  seedFile(name: string): string {
    return `Seed-Datei ${name}`;
  },
  runByGateway: 'MultiServer, vom Gateway betrieben',
  lastExitCode(code: number): string {
    return `letzter Exit-Code ${code}`;
  },
  failedBecause(line: string): string {
    return `Er bleibt gestoppt, bis er wieder gestartet wird. Seine letzte Zeile sagt, warum: ${line}`;
  },
  restarts(n: number): string {
    return `${n} ${n === 1 ? 'Neustart' : 'Neustarts'} nach Abstürzen`;
  },
  startTip:
    'Er stellt den Seed der Session bereit (nicht den einer pausierten oder beendeten: Öffne diese zuerst ' +
    'wieder). Einen abgestürzten startet das Gateway von selbst neu.',
  start: 'Starten',
  stopTip:
    'Er speichert und endet; alle Spieler werden getrennt. Er bleibt gestoppt, und die Session-Zeit zählt ' +
    'nicht, bis er wieder gestartet wird.',
  stop: 'Stoppen',
  restartTip: 'Stoppen und starten, z. B. nachdem du etwas von Hand geändert hast.',
  restart: 'Neu starten',
  confirm(restart: boolean): string {
    return `Den Spielserver ${restart ? 'neu starten' : 'stoppen'}? Alle Spieler werden getrennt.`;
  },
  yes(restart: boolean): string {
    return restart ? 'Ja, neu starten' : 'Ja, stoppen';
  },
  log: 'Logs',
  logSubtitle: 'die des Spielservers und die anderen der Session, neueste oben',
  nothingYet: 'Noch nichts.',
  newerLines: 'Neuere Zeilen',
  olderLines: 'Ältere Zeilen',
  console: 'Konsole',
  consoleSubtitle: 'Server-Befehle, z. B. /players, /send <Slot> <Item>, /hint <Slot> <Item>',
  consoleTip:
    'Die Server-Konsole von Archipelago. Ihre Befehle sagen "player" zu einem Slot: /send Alice-HK Mantis Claw ' +
    'gibt dem Slot Alice-HK dieses Item. Namen mit Leerzeichen in Anführungszeichen (/release und /collect ' +
    'nehmen den Rest der Zeile). /help listet alle Befehle; die Antworten erscheinen im Log.',
  send: 'Senden',
};
