// The Blocked check of a running session: the slots with checks left and whether the logic runs from the session's
// state (`GET …/state`, every 15 s); a slot's items (`…/manage/blocked/items?slot=`) while an item is asked about; its
// open checks as the cheats get them (by its name, `…/manage/cheat/names` or support's `…/support/names`; where that
// fails, from its details by its number), again when it checked something; the lookup (`…/manage/blocked?…` or
// `…/manage/blocked/item?…`), a full one asked again every 2 s while the tracker works it out (`202`) and the choice is
// still the same or it is stopped (`DELETE …/manage/blocked`); without "every way" only the nearest way is asked for,
// which is there much sooner, and the tick asks for the rest; the checks kept in the picture released in one cheat
// (more in several), the lookup asked again once the tracker knows the last one checked. The session's first lookup in
// this tab asks first. The ticks, the switch and the view are kept in this browser under earlier versions' keys. Paths,
// answers, the picture and the words are lib/shared's.
import { call, unexpected, type Requester } from '#lib/app/call.ts';
import { t } from '#lib/i18n.svelte.ts';
import { browserFullScreen, MapSizing, type FullScreen } from '#lib/maps/maps.svelte.ts';
import {
  blockedDetailPath,
  blockedItemPath,
  blockedItemsPath,
  blockedLimits,
  blockedLogicRunning,
  blockedPath,
  blockedReleaseOutcome,
  blockedSlots,
  blockedStopPath,
  cheatNamesPath,
  cheatPath,
  decodeBlockedItems,
  decodeBlockedReply,
  decodeCheatNames,
  decodeOpenChecks,
  decodeSummary,
  managePath,
  releaseParts,
  type BlockedAnswerJs,
  type BlockedHow,
  type BlockedReplyJs,
  type BlockedSlotJs,
  type PictureCheckJs,
} from '#lib/shared.ts';
import { browserSettings, delay, type Settings } from '../cheats/cheats.svelte.ts';
import { browserPanelDeps, repeat, type PanelDeps } from '../manage.svelte.ts';

export const blockedLimitsShown = blockedLimits();

/**
 * The running sessions whose first lookup was confirmed in this tab: a lookup tells where items lie, so it asks once
 * per session, as the spoiler log's button does, until the page is loaded anew.
 */
const consent = new Set<string>();

/** For the tests: as a page loaded anew. */
export function forgetBlockedConsent() {
  consent.clear();
}

/** Where the question before a release stands: in the card under the picture's line, or in the window's heading. */
export type ReleaseAt = 'card' | 'window';

/** The tracker works a full lookup out: for [seconds] of at most [most]. */
export interface Working {
  seconds: number;
  most: number;
}

/** A lookup's answer, or why not; `null`: given up (another slot, check or item chosen meanwhile). */
type Asked = { answer: BlockedAnswerJs } | { problem: string } | null;

/** The Blocked check of session [id] for its Session-Managers ([support] false) or its support. */
export class BlockedState {
  slots = $state.raw<BlockedSlotJs[] | null>(null);
  logicRunning = $state(false);
  slot = $state<number | null>(null);
  /** The slot's open checks; `null`: not had (yet). */
  locations = $state.raw<string[] | null>(null);
  location = $state<string | null>(null);
  byItem = $state(false);
  items = $state.raw<string[] | null>(null);
  item = $state<string | null>(null);
  withNames = $state(false);
  everyWay = $state(false);
  asText = $state(false);
  full = $state(false);
  asking = $state(false);
  stopping = $state(false);
  askedFor = $state<BlockedHow>('tree');
  working = $state.raw<Working | null>(null);
  /** How far the answer at hand was followed. */
  answered = $state<BlockedHow>('tree');
  confirming = $state(false);
  answer = $state.raw<BlockedAnswerJs | null>(null);
  /** The ways kept in the picture, by their keys: the same in both forms. */
  pins = $state.raw<string[]>([]);
  problem = $state<string | null>(null);
  releaseQuestion = $state<ReleaseAt | null>(null);
  releasing = $state(false);
  releaseOutcome = $state<[boolean, string] | null>(null);
  /** The picture's size, as the map's: in the card, over the window, in full screen. */
  readonly sizing: MapSizing;
  /** The answer that follows a release keeps the picture's size (once). */
  private keepSize = false;
  private running: AbortController | null = null;
  private lookup: AbortController | null = null;
  /** Raised with each slot (and switch): an answer for the one before is dropped. */
  private slotRound = 0;
  /** The checked count of the slot picked when its open checks were asked for last. */
  private openFor: string | null = null;

  constructor(
    private readonly app: Requester,
    readonly id: string,
    readonly support: boolean,
    private readonly deps: PanelDeps = browserPanelDeps,
    private readonly settings: Settings = browserSettings,
    screen: FullScreen = browserFullScreen,
  ) {
    const l = blockedLimitsShown;
    this.byItem = settings.load(l.whatKey) === 'item';
    this.withNames = settings.load(l.checkNamesKey) === 'true';
    this.everyWay = settings.load(l.everyWayKey) === 'true';
    this.asText = settings.load(l.viewKey) === 'text';
    this.full = settings.load(l.fullKey) === 'true';
    this.sizing = new MapSizing(screen);
  }

  get askingFully(): boolean {
    return this.askedFor === 'full';
  }

  /** The slot picked, as the list has it; `null`: none, or not one any more. */
  get picked(): BlockedSlotJs | null {
    return this.slots?.find((s) => s.slot === this.slot) ?? null;
  }

  get answeredFully(): boolean {
    return this.answered === 'full';
  }

  /** Every way is shown: ticked, and the answer at hand has them. */
  get showsEveryWay(): boolean {
    return this.everyWay && this.answered !== 'nearest';
  }

  /** The ask button can be pressed. */
  get ready(): boolean {
    const chosen = this.byItem ? this.item !== null : this.location !== null;
    return this.slot !== null && chosen && !this.asking && !this.stopping && !this.confirming && this.logicRunning;
  }

  /** Reads the session's state every 15 s while the section is shown. */
  start() {
    if (this.running) return;
    const running = new AbortController();
    this.running = running;
    repeat(this.deps, running.signal, async () => {
      await this.loadState();
      return blockedLimitsShown.stateAskMs;
    });
  }

  stop() {
    this.running?.abort();
    this.running = null;
    this.lookup?.abort();
    this.lookup = null;
    this.sizing.dispose();
  }

  /** The slots with checks left and whether the logic runs; a failure leaves them as they were. */
  async loadState() {
    const answer = await call(this.app, 'GET', managePath(this.id, 'state'));
    if (!answer.ok) return;
    const summary = decodeSummary(answer.body);
    if (!summary) return;
    this.slots = Array.from(blockedSlots(summary));
    this.logicRunning = blockedLogicRunning(summary);
    // A slot done meanwhile isn't one to pick any more; one that checked something has its open checks again
    if (this.slot !== null && !this.picked) this.setSlot(null);
    else this.followOpen();
  }

  /** Another slot, check or item chosen (or the switch between them): a release's outcome goes. */
  private chosen() {
    this.releaseOutcome = null;
  }

  chooseSlot(slot: number | null) {
    this.chosen();
    this.setSlot(slot);
  }

  chooseByItem(on: boolean) {
    if (on === this.byItem) return;
    this.chosen();
    this.byItem = on;
    this.settings.save(blockedLimitsShown.whatKey, on ? 'item' : null);
    this.choiceChanged();
    void this.loadItems();
  }

  chooseLocation(location: string | null) {
    this.chosen();
    if (location === this.location) return;
    this.location = location;
    this.choiceChanged();
  }

  chooseItem(item: string | null) {
    this.chosen();
    if (item === this.item) return;
    this.item = item;
    this.choiceChanged();
  }

  chooseWithNames(on: boolean) {
    this.withNames = on;
    this.settings.save(blockedLimitsShown.checkNamesKey, on ? 'true' : null);
  }

  chooseEveryWay(on: boolean) {
    this.everyWay = on;
    this.settings.save(blockedLimitsShown.everyWayKey, on ? 'true' : null);
    // The nearest way alone is there or asked for: the rest too now. The answer at hand stays until it comes
    const nearest = this.asking ? this.askedFor === 'nearest' : this.answer !== null && this.answered === 'nearest';
    if (on && nearest) this.lookUp(true, 'tree');
  }

  chooseFull(on: boolean) {
    this.full = on;
    this.settings.save(blockedLimitsShown.fullKey, on ? 'true' : null);
  }

  /** The picture or the text chain; the text takes the picture back into the card. */
  chooseText(on: boolean) {
    if (on === this.asText) return;
    this.asText = on;
    this.settings.save(blockedLimitsShown.viewKey, on ? 'text' : null);
    this.releaseQuestion = null;
    this.answerChanged();
  }

  /** The picture's size; into the card or out of it, the question before a release goes. */
  size(to: string) {
    const panel = this.sizing.size === 'PANEL';
    this.sizing.change(to);
    if ((to === 'PANEL') !== panel) this.releaseQuestion = null;
  }

  setPins(pins: string[]) {
    if (pins.length === this.pins.length && pins.every((p, i) => p === this.pins[i])) return;
    this.pins = pins;
    this.releaseQuestion = null;
  }

  private setSlot(slot: number | null) {
    if (slot === this.slot) return;
    this.slot = slot;
    this.slotRound++;
    this.locations = null;
    this.location = null;
    this.item = null;
    this.openFor = null;
    this.choiceChanged();
    void this.loadItems();
    this.followOpen();
  }

  /**
   * Another slot, switch, check or item: the chain (or the failure) of the one before goes. A full lookup that is still
   * asked for stops being asked at once (the tracker's work goes on); a normal one's answer is left out when it comes.
   */
  private choiceChanged() {
    if (this.asking && this.askingFully) {
      this.lookup?.abort();
      this.lookup = null;
      this.asking = false;
      this.working = null;
    }
    this.setAnswer(null);
    this.problem = null;
  }

  /** Back in the card when the answer goes or another comes, or the text is chosen; not after a release (once). */
  private answerChanged() {
    if (this.keepSize) this.keepSize = false;
    else this.size('PANEL');
  }

  private setAnswer(answer: BlockedAnswerJs | null) {
    const before = this.answer;
    if (answer === null ? before === null : answer.same(before)) return;
    this.answer = answer;
    this.answerChanged();
  }

  /** The slot's items while an item is asked about; an item no longer among them isn't picked any more. */
  private async loadItems() {
    this.items = null;
    const slot = this.slot;
    if (slot === null || !this.byItem) return;
    const round = this.slotRound;
    const answer = await call(this.app, 'GET', blockedItemsPath(this.id, slot));
    if (round !== this.slotRound || !this.byItem) return;
    if (!answer.ok) {
      this.items = [];
      this.problem = answer.message;
      return;
    }
    const items = decodeBlockedItems(answer.body);
    if (!items) {
      this.items = [];
      this.problem = unexpected();
      return;
    }
    this.items = Array.from(items);
    if (this.item !== null && !this.items.includes(this.item)) {
      this.item = null;
      this.choiceChanged();
    }
  }

  /** The open checks again where the slot picked is another or checked something since they were asked for. */
  private followOpen() {
    const picked = this.picked;
    if (!picked) return;
    const key = `${picked.slot}\u0000${picked.checked}`;
    if (key === this.openFor) return;
    this.openFor = key;
    void this.loadOpen(picked);
  }

  /** The slot's open checks as the cheats get them (by its name); where that fails, from its details by its number. */
  private async loadOpen(picked: BlockedSlotJs) {
    const round = this.slotRound;
    const names = await call(this.app, 'GET', cheatNamesPath(this.id, this.support, picked.name));
    let open: string[] | null = null;
    const decoded = names.ok ? decodeCheatNames(names.body) : null;
    if (decoded) open = Array.from(decoded.locations);
    else {
      const detail = await call(this.app, 'GET', blockedDetailPath(this.id, picked.slot));
      const missing = detail.ok ? decodeOpenChecks(detail.body) : null;
      if (missing) open = Array.from(missing);
    }
    if (round !== this.slotRound) return;
    this.locations = open;
    if (this.location !== null && !open?.includes(this.location)) {
      this.location = null;
      this.choiceChanged();
    }
  }

  /** The ask button: the session's first lookup in this tab asks first. */
  ask() {
    if (!this.ready) return;
    if (consent.has(this.id)) this.lookUp();
    else this.confirming = true;
  }

  confirm() {
    this.confirming = false;
    consent.add(this.id);
    this.lookUp();
  }

  cancelConfirm() {
    this.confirming = false;
  }

  /** The full lookup stopped, for whoever waits for it. */
  async stopFull() {
    if (!this.asking || !this.askingFully || this.stopping) return;
    this.stopping = true;
    const answer = await call(this.app, 'DELETE', blockedStopPath(this.id));
    this.stopping = false;
    if (!answer.ok) {
      if (this.asking && this.askingFully) this.problem = answer.message;
      return;
    }
    if (!this.askingFully) return;
    this.lookup?.abort();
    this.lookup = null;
    this.asking = false;
    this.working = null;
  }

  /** How far a lookup not resolved fully is followed. */
  private get usual(): BlockedHow {
    return this.everyWay ? 'tree' : 'nearest';
  }

  /**
   * The lookup. [keep]: asked again after a release, the answer at hand stays until the new one comes (which keeps the
   * size); [how]: how far it is followed (the ticks'; after a release resolved fully as the answer at hand was).
   */
  lookUp(keep = false, how: BlockedHow = this.full ? 'full' : this.usual) {
    const slot = this.slot;
    const byItem = this.byItem;
    const location = this.location;
    const item = this.item;
    if (slot === null || (byItem ? item === null : location === null)) return;
    this.asking = true;
    this.askedFor = how;
    this.working = null;
    this.problem = null;
    if (!keep) this.setAnswer(null);
    const names = this.withNames;
    const path =
      byItem && item !== null
        ? blockedItemPath(this.id, slot, item, names, how)
        : blockedPath(this.id, slot, location!, names, how);
    const still = () =>
      this.slot === slot && this.byItem === byItem && (byItem ? this.item === item : this.location === location);
    this.lookup?.abort();
    const run = new AbortController();
    this.lookup = run;
    void (async () => {
      const asked = await this.untilAnswered(path, byItem, still, run.signal);
      if (run.signal.aborted) return;
      if (asked && 'answer' in asked) {
        // Only a changed answer moves the size, which takes the flag back
        if (keep && !asked.answer.same(this.answer)) this.keepSize = true;
        this.answered = how;
        this.setAnswer(asked.answer);
        this.setPins([]);
      } else if (asked) this.problem = asked.problem;
      this.asking = false;
      this.working = null;
      if (this.lookup === run) this.lookup = null;
    })();
  }

  /**
   * [path] asked until it has the chain or a refusal: a full lookup is answered `202` while the tracker works it out
   * (its time in [working]) and asked again every 2 s while [still] holds; `null`: given up.
   */
  private async untilAnswered(
    path: string,
    item: boolean,
    still: () => boolean,
    stop: AbortSignal,
  ): Promise<Asked> {
    for (;;) {
      const answer = await call(this.app, 'GET', path);
      if (stop.aborted || !still()) return null;
      if (!answer.ok) return { problem: answer.message };
      const reply: BlockedReplyJs | null | undefined = decodeBlockedReply(answer.body, item);
      if (!reply) return { problem: unexpected() };
      if (reply.answer) return { answer: reply.answer };
      this.working = { seconds: reply.seconds, most: reply.most };
      await delay(this.deps, blockedLimitsShown.fullAskMs, stop);
      if (stop.aborted || !still()) return null;
    }
  }

  /** The question before a release, where it was clicked. */
  askRelease(at: ReleaseAt) {
    this.releaseQuestion = at;
  }

  cancelRelease() {
    this.releaseQuestion = null;
  }

  /**
   * The kept [checks] released in one cheat that checks locations on the viewer's path (more than one takes in
   * several, stopped at the first refusal); then, once the tracker knows the last one released as checked (or after a
   * few seconds), the lookup at hand asked again the way it was asked.
   */
  async release(checks: PictureCheckJs[]) {
    if (this.releasing || checks.length === 0) return;
    this.releaseQuestion = null;
    this.releasing = true;
    this.releaseOutcome = null;
    const path = cheatPath(this.id, this.support);
    let done = 0;
    let refused: string | null = null;
    for (const part of Array.from(releaseParts(checks))) {
      const answer = await call(this.app, 'POST', path, part.body);
      if (!answer.ok) {
        refused = answer.message;
        break;
      }
      done += part.size;
    }
    const outcome = blockedReleaseOutcome(t(), done, checks.length, refused);
    this.releaseOutcome = [outcome.ok, outcome.text];
    const last = done > 0 ? checks[done - 1] : undefined;
    if (last) {
      for (let i = 0; i < blockedLimitsShown.releaseSeenTries; i++) {
        const detail = await call(this.app, 'GET', blockedDetailPath(this.id, last.slot));
        const open = detail.ok ? decodeOpenChecks(detail.body) : null;
        if (open && !Array.from(open).includes(last.check)) break;
        await delay(this.deps, blockedLimitsShown.releaseSeenMs);
      }
    }
    this.releasing = false;
    this.lookUp(true, this.answeredFully ? 'full' : this.usual);
  }
}
