// The top card's summary of a session, the notices under it and the finish banner
import type { LogicStatus } from '../codes.ts';
import { colour, type ColourName } from '../colours.ts';
import { pathSegment } from '../requests.ts';
import type { Texts } from '../texts/index.ts';
import type { SummaryData } from './models.ts';
import { everySlotDone } from './people.ts';
import type { Summary } from './summary.ts';

/** A pill of the top card: its text and tip, after a dot in `dot` (CSS; `null`: none) or an arc going round. */
export interface HeroPill {
  text: string;
  tip: string | null;
  dot: string | null;
  working: boolean;
}

/** The lines under the heading, the pills, the progress (number, words, bar). */
export interface HeroSummary {
  meta: string[];
  pills: HeroPill[];
  percent: string;
  checks: string;
  fraction: number;
}

/** A session's progress as the top card writes it: `12.3%`. */
export function heroPercent(t: Texts, percent: number): string {
  return `${t.decimal(percent)}%`;
}

/** The top card's summary (the stream `streamOpen`, or reconnecting). */
export function heroSummary({ data }: Summary, t: Texts, streamOpen: boolean): HeroSummary {
  const { seedName, serverVersion, hintSettings, totals } = data;
  const f = t.frame;
  const { pointHints, costPercent, autoHints, picks } = hintSettings;
  return {
    meta: [
      ...(seedName === null ? [] : [f.seed(seedName)]),
      ...(serverVersion === null ? [] : [f.archipelago(serverVersion)]),
      f.hintMode(pointHints, costPercent, autoHints, picks),
    ],
    pills: data.finishedAt === null ? heroPills(data, t, streamOpen) : [],
    percent: heroPercent(t, totals.percent),
    checks: f.ofChecksDone(t.number(totals.checked), t.number(totals.total)),
    fraction: Math.min(Math.max(totals.percent / 100, 0), 1),
  };
}

/** The top card's lines while a session is shown whose summary isn't there yet. */
export function heroConnecting(t: Texts): string[] {
  return [t.frame.connecting];
}

const LOGIC_DOTS: Record<LogicStatus, ColourName | null> = {
  starting: null, running: 'liveDot', stopped: 'offlineDot', failed: 'trap',
};

/** Its spoiler log still being completed, the game server's state, its logic's. */
function heroPills(data: SummaryData, t: Texts, streamOpen: boolean): HeroPill[] {
  const d = t.dashboard;
  const { connected, serverAsleep, spoilerCompleting, logic } = data;
  const heroPill = (text: string, tip: string | null, dot: ColourName | null, working = false): HeroPill => ({
    text, tip, dot: dot && colour(dot), working,
  });
  let state = serverAsleep ? d.pillAsleep : d.pillOffline;
  if (!streamOpen) state = d.pillReconnecting;
  else if (connected) state = d.pillLive;

  const pills: HeroPill[] = [];
  if (spoilerCompleting) pills.push(heroPill(t.frame.spoilerCompleting, t.frame.spoilerCompletingTip, null, true));
  pills.push(heroPill(d.statusPill(d.gameServer, state), null, streamOpen && connected ? 'liveDot' : 'offlineDot'));
  if (logic) {
    const { status } = logic;
    const text = d.statusPill(d.logic, d.logicShort(status));
    pills.push(heroPill(text, d.logicTip(status), LOGIC_DOTS[status], status === 'starting'));
  }
  return pills;
}

/** Under the top card: its game server sleeps, or the tracker can't follow it; a Session-Manager can't act for now. */
export function dashboardNotices({ data }: Summary, t: Texts): string[] {
  const { finishedAt, serverAsleep, connected, error, errorRefused, managerUnavailable } = data;
  const notices: string[] = [];
  if (finishedAt === null) {
    if (serverAsleep) notices.push(t.dashboard.serverAsleep);
    else if (!connected && error !== null) notices.push(t.problems.trackerError(errorRefused, error));
  }
  if (managerUnavailable) notices.push(t.dashboard.managerUnavailable);
  return notices;
}

/** The finish banner: finished (its spoiler log can be read), or ending by itself soon. */
export interface FinishBanner {
  finished: boolean;
  /** It has a finishing animation: every slot was done. */
  finale: boolean;
  title: string;
  /** With the countdown in `m:ss`. */
  line: string;
  color: string;
  /** The viewer may end it now or cancel that. */
  endable: boolean;
}

/** The finish banner at `now` (`admin`: an Administrator or its Session-Manager); `null`: none. */
export function finishBanner({ data }: Summary, t: Texts, now: number, admin: boolean): FinishBanner | null {
  const f = t.finish;
  const { finishedAt, finishesAt, totals } = data;
  if (finishedAt !== null) {
    const ended = totals.percent >= 100;
    const line = f.finishedAt(ended, t.date(finishedAt));
    return { finished: true, finale: everySlotDone(data), title: ended ? f.ended : f.paused, line, color: colour('ok'), endable: false };
  }
  if (finishesAt === null) return null;
  const left = Math.max(0, Math.trunc((finishesAt - now) / 1000));
  const line = f.endsIn(`${Math.trunc(left / 60)}:${String(left % 60).padStart(2, '0')}`);
  return { finished: false, finale: false, title: f.everySlotDone, line, color: colour('key'), endable: admin };
}

/** The request that ends session `id` now (`end`), or cancels its end (`cancel`). */
export function finishPath(id: string, action: string): string {
  return `/api/sessions/${pathSegment(id)}/manage/finish${action === 'cancel' ? '/cancel' : ''}`;
}
