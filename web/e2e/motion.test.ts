// The app's motion (ui/motion.ts, app.css) in a real browser, with the motion on (the other tests run with reduced
// motion): a page builds up from its top and ends with everything in its place; the same session's data asked for
// again builds nothing up; a view change comes in from the side it heads to (a dialog open then goes with its view),
// and quick changes end on the last view; a dialog arrives, is closed at once and gone after its fade, and comes
// back if it is opened again meanwhile; a dropdown fades away, the cards it sorts move; tabs switched back and forth
// quickly end right, their marker on the tab shown; a slot's panel glides to its
// new size; reduced motion animates nothing; and all of it runs under the
// tracker's content policy. No waits: an animation's end is the browser's own (`finished`).
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { expect, test, type Page } from '@playwright/test';
import { DASHBOARD_UPDATED, problems, serve, unexpected } from './server.ts';
import { adminSections } from './server-admin.ts';

test.use({ reducedMotion: 'no-preference' });

interface Started {
  /** `arrive`, `fill` (motion.ts' names), or none. */
  id: string;
  /** The test ID of what it is on, else of the first thing in it that has one. */
  on: string | null;
  delay: number;
  /** Where it starts from (`18px`: from the right; `0px 18px`: from below). */
  from: string | null;
}

/**
 * Keeps every animation the page starts by script from now on (`Element.animate`), and what the browser complains
 * of without an exception (a ResizeObserver going round in circles).
 */
async function record(page: Page) {
  await page.addInitScript(() => {
    const kept: { animation: Animation; on: Element }[] = [];
    (window as unknown as { started: typeof kept }).started = kept;
    const complaints: string[] = [];
    (window as unknown as { complaints: string[] }).complaints = complaints;
    addEventListener('error', (event) => complaints.push(event.message));
    const animate = Element.prototype.animate;
    Element.prototype.animate = function (...parameters) {
      const animation = animate.apply(this, parameters);
      kept.push({ animation, on: this });
      return animation;
    };
  });
}

/** The animations kept so far, in their order; [forget]: they are dropped then. */
function started(page: Page, forget = false): Promise<Started[]> {
  return page.evaluate((drop) => {
    const kept = (window as unknown as { started: { animation: Animation; on: Element }[] }).started;
    const all = kept.map(({ animation, on }) => {
      const effect = animation.effect as KeyframeEffect | null;
      const first = effect?.getKeyframes()[0] as { translate?: string } | undefined;
      const within = on.getAttribute('data-testid') ?? on.querySelector('[data-testid]')?.getAttribute('data-testid');
      return {
        id: animation.id,
        on: within ?? null,
        delay: effect?.getTiming().delay ?? 0,
        from: first?.translate ?? null,
      };
    });
    if (drop) kept.length = 0;
    return all;
  }, forget);
}

const complaints = (page: Page) =>
  page.evaluate(() => (window as unknown as { complaints: string[] }).complaints);

/** Waits until nothing moves any more (what never ends, a spinner, aside). */
function settled(page: Page): Promise<void> {
  return page.evaluate(async () => {
    const running = () =>
      document
        .getAnimations()
        .filter((one) => one.playState !== 'finished' && one.effect?.getComputedTiming().endTime !== Infinity);
    for (let now = running(); now.length > 0; now = running()) {
      await Promise.allSettled(now.map((one) => one.finished));
    }
  });
}

/** What isn't in its place at full strength: every card and every part of the page that is still faded or moved. */
function unsettled(page: Page): Promise<string[]> {
  const parts = 'main > *, main .card:not([popover]), main section, main .masonry > *, dialog[open]';
  return page.evaluate((selector) =>
    Array.from(document.querySelectorAll(selector))
      .filter((one) => {
        const style = getComputedStyle(one);
        return style.translate !== 'none' || style.opacity !== '1';
      })
      .map((one) => `${one.tagName} ${one.className}`),
    parts,
  );
}

test('a page builds up from its top and ends with everything in its place', async ({ page }) => {
  const errors = problems(page);
  // High enough for the players' cards: only what is in sight builds up
  await page.setViewportSize({ width: 1280, height: 1600 });
  await record(page);
  await serve(page);
  await page.goto('./#/Testrun');
  await expect(page.getByTestId('person-Alice')).toBeVisible();
  await expect(page.getByTestId('feed')).toContainText('Mothwing Cloak');
  const all = await started(page);
  const arrived = all.filter((one) => one.id === 'arrive');
  const delay = (on: string) => arrived.find((one) => one.on === on)?.delay;
  // The top card, then the dashboard's parts, the players' cards among them: later the further down, from below
  expect(arrived.map((one) => one.on)).toEqual(expect.arrayContaining(['hero', 'person-Alice']));
  expect(delay('hero')!).toBeLessThan(delay('person-Alice')!);
  expect(new Set(arrived.map((one) => one.from))).toEqual(new Set(['0px 18px']));
  // Never long: the whole wave within its time
  expect(Math.max(...arrived.map((one) => one.delay))).toBeLessThanOrEqual(1350);
  // The bars fill
  expect(all.some((one) => one.id === 'fill')).toBe(true);
  await settled(page);
  expect(await unsettled(page)).toEqual([]);
  await expect(page.getByTestId('hero-progress')).toContainText('30.0%');
  // Usable all the while: a card opens its panel
  await page.getByTestId('person-Alice').getByText('Alice', { exact: true }).click();
  await expect(page.getByTestId('person-detail')).toBeVisible();
  expect(unexpected(errors)).toEqual([]);
});

test('the same session asked for again builds nothing up', async ({ page }) => {
  const errors = problems(page);
  let release = () => {};
  const released = new Promise<void>((done) => (release = done));
  await record(page);
  await serve(page, (s) => {
    s.streamed = DASHBOARD_UPDATED;
    s.release = released;
  });
  await page.goto('./#/Testrun');
  const progress = page.getByTestId('hero-progress');
  await expect(page.getByTestId('person-Alice')).toBeVisible();
  await settled(page);
  await expect(progress).toContainText('30.0%');
  expect((await started(page, true)).some((one) => one.id === 'arrive')).toBe(true);
  // The stream's next state: the numbers and the bars move, nothing arrives or fills again
  release();
  await expect(progress).toContainText('30.5%');
  await expect(page.getByTestId('world-3')).toContainText('25 / 40');
  await settled(page);
  expect((await started(page)).filter((one) => one.id === 'arrive' || one.id === 'fill')).toEqual([]);
  expect(await unsettled(page)).toEqual([]);
  expect(unexpected(errors)).toEqual([]);
});

test('a view comes in from the side it heads to; quick changes end on the last view', async ({ page }) => {
  const errors = problems(page);
  await record(page);
  await serve(page);
  await page.goto('./#/Testrun');
  await expect(page.getByTestId('person-Alice')).toBeVisible();
  await settled(page);
  await started(page, true);
  const sides = async () =>
    new Set((await started(page, true)).filter((one) => one.id === 'arrive').map((one) => one.from));

  // Deeper (the panel): from the right; the top card stays as it is
  await page.getByTestId('hero-admin').click();
  await expect(page.getByTestId('manage')).toBeVisible();
  await expect(page.getByTestId('manage-frame')).toContainText('Testrun');
  expect(await sides()).toEqual(new Set(['18px']));
  // Back (the dashboard): from the left
  await page.getByTestId('manage-back').click();
  await expect(page.getByTestId('person-Alice')).toBeVisible();
  expect(await sides()).toEqual(new Set(['-18px']));
  await settled(page);
  expect(await unsettled(page)).toEqual([]);

  // A dialog open when the view changes (the browser's back) goes with its view at once, not kept to fade
  await page.getByTestId('person-Alice').getByText('Alice', { exact: true }).click();
  await expect(page.getByTestId('person-detail')).toBeVisible();
  const kept = await page.evaluate(async () => {
    const changed = new Promise((done) => addEventListener('popstate', done, { once: true }));
    history.back();
    await changed;
    // The page's own update first
    await new Promise((done) => setTimeout(done));
    return document.querySelectorAll('dialog.sheet').length;
  });
  expect(kept).toBe(0);
  await expect(page.getByTestId('manage')).toBeVisible();
  await page.getByTestId('manage-back').click();
  await expect(page.getByTestId('person-Alice')).toBeVisible();
  await settled(page);
  await started(page, true);

  // One change after the other, a picture apart (the top card's buttons: the panel, the settings, and so on): the
  // last one shows, alone and whole
  await page.evaluate(async () => {
    for (let times = 0; times < 3; times++) {
      for (const testid of ['hero-admin', 'hero-settings']) {
        document.querySelector<HTMLElement>(`[data-testid="${testid}"]`)!.click();
        await new Promise(requestAnimationFrame);
      }
    }
  });
  await expect(page.getByTestId('settings')).toBeVisible();
  await expect(page.getByTestId('manage')).toHaveCount(0);
  await expect(page.getByTestId('dashboard')).toHaveCount(0);
  await expect(page).toHaveURL(/#\/settings$/);
  await settled(page);
  expect(await unsettled(page)).toEqual([]);
  // The browser's back, three times as quickly: the panel
  await page.evaluate(() => history.go(-3));
  await expect(page).toHaveURL(/#\/manage\/Testrun$/);
  await expect(page.getByTestId('manage')).toBeVisible();
  await expect(page.getByTestId('settings')).toHaveCount(0);
  await expect(page.getByTestId('dashboard')).toHaveCount(0);
  await settled(page);
  expect(await unsettled(page)).toEqual([]);
  expect(unexpected(errors)).toEqual([]);
});

test('a dialog arrives, is closed at once and gone after its fade; opened again meanwhile it stays', async ({
  page,
}) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/Testrun');
  const opener = page.getByTestId('person-Alice').getByRole('button').first();
  await expect(opener).toBeVisible();
  await settled(page);
  await opener.focus();
  await page.keyboard.press('Enter');
  const open = page.locator('dialog[open]');
  await expect(open).toHaveCount(1);
  await expect(page.getByTestId('person-detail')).toBeVisible();
  // The keyboard is in it
  expect(await page.evaluate(() => document.activeElement?.closest('dialog') !== null)).toBe(true);
  await settled(page);
  expect(await unsettled(page)).toEqual([]);

  // Escape: closed when its fade starts (the page usable, no clicks taken), still drawn; then out of the page
  await page.evaluate(() => {
    const dialog = document.querySelector<HTMLDialogElement>('dialog[open]')!;
    const seen = { closed: false, drawn: false, clicks: '', fading: 0 };
    (window as unknown as { leaving: typeof seen }).leaving = seen;
    dialog.addEventListener('outrostart', () => {
      seen.closed = !dialog.open;
      seen.drawn = dialog.isConnected && getComputedStyle(dialog).display !== 'none';
      seen.clicks = getComputedStyle(dialog).pointerEvents;
      seen.fading = dialog.getAnimations().length;
    });
  });
  await page.keyboard.press('Escape');
  await expect(page.locator('dialog.sheet')).toHaveCount(0);
  const leaving = await page.evaluate(() => (window as unknown as { leaving: unknown }).leaving);
  expect(leaving).toMatchObject({ closed: true, drawn: true, clicks: 'none' });
  expect((leaving as { fading: number }).fading).toBeGreaterThan(0);
  // The focus is back at what opened it
  await expect(opener).toBeFocused();

  // Closed and opened again while it fades: it is there, open, alone
  await page.keyboard.press('Enter');
  await expect(open).toHaveCount(1);
  await page.evaluate(() => {
    const dialog = document.querySelector<HTMLDialogElement>('dialog[open]')!;
    const again = document.querySelector<HTMLElement>('[data-testid="person-Alice"] [role="button"]')!;
    dialog.addEventListener('outrostart', () => again.click(), { once: true });
    dialog.querySelector<HTMLElement>('button[aria-label="Close"]')!.click();
  });
  await expect(page.getByTestId('person-detail')).toBeVisible();
  await settled(page);
  await expect(open).toHaveCount(1);
  await expect(page.locator('dialog.sheet')).toHaveCount(1);
  expect(await unsettled(page)).toEqual([]);
  // And Escape still closes it
  await page.keyboard.press('Escape');
  await expect(page.locator('dialog.sheet')).toHaveCount(0);
  expect(unexpected(errors)).toEqual([]);
});

test('a dropdown fades away without taking clicks and is gone; the cards it sorts move to their places', async ({
  page,
}) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/Testrun');
  const sort = page.getByTestId('people-sort');
  await sort.click();
  const option = page.getByRole('option', { name: 'Sort: slot progress' });
  await expect(option).toBeVisible();
  await settled(page);
  await option.click();
  // Closed: no clicks from the first moment on, then nothing of it left
  expect(await page.evaluate(() => getComputedStyle(document.querySelector('.popup.menu')!).pointerEvents)).toBe(
    'none',
  );
  await expect(sort).toContainText('Sort: slot progress');
  await expect(page.getByRole('option')).toHaveCount(0);
  await expect(page.locator('[popover]:popover-open')).toHaveCount(0);
  // The cards moved to their new places: there, not on the way
  await expect(page.locator('.masonry > *').first()).toContainText('Bob');
  await settled(page);
  expect(await unsettled(page)).toEqual([]);
  expect(unexpected(errors)).toEqual([]);
});

/** The panel for an Administrator, at its *General* tab's first section. */
async function general(page: Page) {
  const server = await serve(page, (s) => {
    s.me = JSON.stringify({ ...JSON.parse(s.me), administrator: true });
    s.use(adminSections());
  });
  await page.goto('./#/manage/+general');
  await expect(page.getByTestId('admin-users')).toBeVisible();
  return server;
}

test('tabs switched back and forth quickly end right, the marker on the tab shown', async ({ page }) => {
  const errors = problems(page);
  await record(page);
  await general(page);
  const list = page.getByRole('tablist', { name: 'General' });
  const tabs = list.getByRole('tab');
  await settled(page);
  await started(page, true);
  // To the right: its panel comes in from the right; back: from the left
  await tabs.nth(1).click();
  await expect(page.getByTestId('admin-settings')).toBeVisible();
  const sides = async () =>
    (await started(page, true)).filter((one) => one.id === 'arrive').map((one) => one.from);
  expect(await sides()).toEqual(['18px']);
  await tabs.nth(0).click();
  await expect(page.getByTestId('admin-users')).toBeVisible();
  expect(await sides()).toEqual(['-18px']);

  // Back and forth, a picture apart and less
  await page.evaluate(async () => {
    const all = Array.from(
      document.querySelectorAll<HTMLElement>('[role="tablist"][aria-label="General"] [role="tab"]'),
    );
    for (const at of [1, 0, 3, 1, 0, 4, 1]) {
      all[at]!.click();
      if (at !== 0) await new Promise(requestAnimationFrame);
    }
  });
  await expect(tabs.nth(1)).toHaveAttribute('aria-selected', 'true');
  await expect(page.getByTestId('admin-settings')).toBeVisible();
  await expect(page).toHaveURL(/#\/manage\/\+general\/server$/);
  await settled(page);
  // One panel shows, in its place
  await expect(page.locator('[data-testid="admin-general"] > [role="tabpanel"]:visible')).toHaveCount(1);
  expect(await unsettled(page)).toEqual([]);
  // The marker is the shown tab's filling: on it, exactly
  const places = await list.evaluate((row) => {
    const box = (one: Element) => {
      const { x, y, width, height } = one.getBoundingClientRect();
      return [x, y, width, height].map(Math.round);
    };
    return {
      marker: box(row.querySelector('.marker')!),
      tab: box(row.querySelector('[role="tab"][aria-selected="true"]')!),
    };
  });
  expect(places.marker).toEqual(places.tab);
  // The marker follows its tabs' sizes without going round in circles
  expect(await complaints(page)).toEqual([]);
  expect(unexpected(errors)).toEqual([]);
});

test('reduced motion: nothing arrives, fills or fades, everything is in its place at once', async ({ page }) => {
  const errors = problems(page);
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await record(page);
  await serve(page);
  await page.goto('./#/Testrun');
  await expect(page.getByTestId('person-Alice')).toBeVisible();
  // Nothing started by script, nothing of the stylesheet's running but what never ends
  expect(await started(page)).toEqual([]);
  expect(await unsettled(page)).toEqual([]);
  const moving = () =>
    page.evaluate(() =>
      document
        .getAnimations()
        .filter((one) => one.playState !== 'finished' && one.effect?.getComputedTiming().endTime !== Infinity)
        .map((one) => (one as CSSTransition).transitionProperty ?? (one as CSSAnimation).animationName ?? one.id),
    );
  expect(await moving()).toEqual([]);
  // A dialog is there at once and gone at once
  await page.getByTestId('person-Alice').getByText('Alice', { exact: true }).click();
  await expect(page.getByTestId('person-detail')).toBeVisible();
  expect(await unsettled(page)).toEqual([]);
  expect(await moving()).toEqual([]);
  await page.keyboard.press('Escape');
  await expect(page.locator('dialog.sheet')).toHaveCount(0);
  // A view change too
  await page.getByTestId('hero-settings').click();
  await expect(page.getByTestId('settings')).toBeVisible();
  expect(await started(page)).toEqual([]);
  expect(await moving()).toEqual([]);
  expect(unexpected(errors)).toEqual([]);
});

/**
 * The web app's content policy as the tracker sends it (`SecurityHeaders.page_policy/1`, read from its source), with
 * [html]'s inline scripts allowed by their hashes as `InlineScripts.hashes/1` does.
 */
function pagePolicy(html: string): string {
  const source = readFileSync(
    fileURLToPath(
      new URL('../../elixir/apps/tracker/lib/randogeddon/tracker/security_headers.ex', import.meta.url),
    ),
    'utf8',
  );
  const part = (name: string) => {
    const found = new RegExp(`@${name} "([^"]*)"`).exec(source);
    expect(found, name).not.toBeNull();
    return found![1]!;
  };
  expect(source).toContain(`"default-src 'self'; script-src 'self'#{Enum.map_join(hashes, &" #{&1}")}; "`);
  const hashes = Array.from(html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script\s*>/gi))
    .filter(([, attributes, text]) => !/\bsrc\s*=/i.test(attributes!) && text!.trim() !== '')
    .map(([, , text]) => createHash('sha256').update(text!.replace(/\r\n?/g, '\n')).digest('base64'))
    .map((hash) => ` 'sha256-${hash}'`);
  return (
    `default-src 'self'; script-src 'self'${hashes.join('')}; ` +
    part('page_styles') +
    part('page_files') +
    part('page_workers') +
    part('page_forms')
  );
}

test("the tracker's content policy allows all of it", async ({ page }) => {
  const errors = problems(page);
  let policy = '';
  // The page itself with the tracker's whole policy (the tests' server sends its styles' part: vite.config.ts)
  await page.route(
    (url) => url.pathname === '/',
    async (route) => {
      const response = await route.fetch();
      policy = pagePolicy(await response.text());
      await route.fulfill({ response, headers: { ...response.headers(), 'content-security-policy': policy } });
    },
  );
  // What the policy refuses, and the transitions the stylesheet runs on a dialog
  await page.addInitScript(() => {
    const seen = { refused: [] as string[], faded: [] as string[] };
    (window as unknown as { seen: typeof seen }).seen = seen;
    document.addEventListener('securitypolicyviolation', (event) =>
      seen.refused.push(`${event.violatedDirective} ${event.blockedURI}`),
    );
    document.addEventListener('transitionrun', (event) => {
      if (event.target instanceof HTMLDialogElement) seen.faded.push(event.propertyName);
    });
  });
  const seen = () =>
    page.evaluate(() => (window as unknown as { seen: { refused: string[]; faded: string[] } }).seen);
  await record(page);
  await general(page);
  expect(policy).not.toContain('unsafe-inline');
  expect(policy).toMatch(/script-src 'self' 'sha256-[^;]+;/);
  // The policy is in force: an inline script it doesn't name is refused
  await page.evaluate(() => {
    const script = document.createElement('script');
    script.textContent = 'window.inlineRan = true';
    document.head.append(script);
  });
  expect(await page.evaluate(() => (window as unknown as { inlineRan?: boolean }).inlineRan)).toBeUndefined();
  expect((await seen()).refused).toEqual(['script-src-elem inline']);

  // The build-up and the tabs (the Web Animations API, the marker's inline style)
  await page.getByRole('tablist', { name: 'General' }).getByRole('tab').nth(1).click();
  await expect(page.getByTestId('admin-settings')).toBeVisible();
  expect((await started(page)).filter((one) => one.id === 'arrive').length).toBeGreaterThan(1);
  await expect(page.locator('.marker').first()).toHaveAttribute('style', /translate/);
  // A dialog arriving and leaving (the stylesheet's transitions, Svelte's transition keeping it)
  await page.goto('./#/Testrun');
  await expect(page.getByTestId('person-Alice')).toBeVisible();
  await page.getByTestId('person-Alice').getByText('Alice', { exact: true }).click();
  await expect(page.getByTestId('person-detail')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(page.locator('dialog.sheet')).toHaveCount(0);
  await settled(page);
  expect(await unsettled(page)).toEqual([]);
  const end = await seen();
  expect(end.faded).toContain('opacity');
  // Nothing refused but the one inline script above
  expect(end.refused.filter((one) => one !== 'script-src-elem inline')).toEqual([]);
  expect(unexpected(errors).filter((error) => !/inline script/i.test(error))).toEqual([]);
});

test("a slot's panel glides to its new size, its content as wide as it ends up, and lets go of it", async ({ page }) => {
  const errors = problems(page);
  await page.setViewportSize({ width: 1400, height: 900 });
  await record(page);
  await serve(page);
  await page.goto('./#/Testrun');
  await page.getByTestId('world-1').getByText('Hollow Knight', { exact: true }).click();
  const dialog = page.getByRole('dialog');
  await expect(page.getByTestId('player-detail')).toBeVisible();
  await settled(page);
  const size = () => dialog.evaluate((one) => [(one as HTMLElement).offsetWidth, (one as HTMLElement).offsetHeight]);
  const small = await size();
  await started(page, true);
  // Its first picture after the click: still about the size it had
  const first = await dialog.evaluate(async (one) => {
    const tabs = Array.from(one.querySelectorAll<HTMLElement>('[role="tab"]'));
    tabs.find((tab) => tab.textContent?.trim() === 'Map')!.click();
    await new Promise(requestAnimationFrame);
    return (one as HTMLElement).offsetWidth;
  });
  expect(first).toBeLessThan(small[0]! + 150);
  expect((await started(page)).filter((one) => one.id === 'resize').length).toBeGreaterThanOrEqual(2);
  await settled(page);
  expect((await size())[0]).toBeGreaterThan(small[0]! + 300);
  // Quickly through the tabs: it ends where it began, nothing held
  for (const name of ['Connections', 'Transported items', 'Map', 'Checks']) {
    await dialog.getByRole('tab', { name, exact: true }).click();
  }
  await settled(page);
  await expect.poll(size).toEqual(small);
  expect(await dialog.evaluate((one) => one.querySelectorAll('.content[style*="overflow"]').length)).toBe(0);
  expect(await unsettled(page)).toEqual([]);
  expect(unexpected(errors)).toEqual([]);
});
