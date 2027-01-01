// A session's dashboard for the logged-in user (#/<id>) in a real browser against a made-up server: the top card's
// summary, the tiles, *Your connection*, the players, the hints and the feed; a state pushed by the stream changes it;
// a dropped stream comes back (the login asked again, the connection loaded again); the feed hidden, placed and kept
// after a reload; the connection card (the server's copy menu, the password, a file's link, a bridge key and the
// downloads); the person's and the slot's panel with the available-by choice and the map; a watcher's
// session; a session that is no longer the user's; the pinned feed (folded, moved, kept after a reload, over
// *Your account*, unpinned); the games' uploaded icons; the players' Watchers card with its share link; no errors.
import { expect, test } from '@playwright/test';
import { DASHBOARD_UPDATED, GAME_ICON_PATH, fixture, problems, serve, unexpected } from './server.ts';

const hash = (url: string) => new URL(url).hash;

test('shows the session: the top card, the tiles, the connection, the players, the hints and the feed', async ({
  page,
}) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/Testrun');
  const hero = page.getByTestId('hero');
  await expect(hero).toContainText('Seed 12345678901234567890');
  await expect(hero).toContainText('AP 0.6.4');
  await expect(page.getByTestId('hero-progress')).toContainText('30.0%');
  await expect(page.getByTestId('hero-progress')).toContainText('60 of 200 checks done');
  // Live while the stream is open; the made-up stream ends after each state, and is opened again
  await expect(page.getByTestId('hero-pill').filter({ hasText: /Game server: (live|reconnecting…)/ })).toBeVisible();
  await expect(page.getByTestId('hero-pill').filter({ hasText: 'Logic: running' })).toBeVisible();
  await expect(page.getByRole('heading', { name: 'Overview' })).toBeVisible();
  await expect(page.getByRole('heading', { name: 'Your connection' })).toBeVisible();
  await expect(page.getByTestId('connection')).toContainText('testrun.example.org:443');
  for (const name of ['Alice', 'Bob', 'Testplayer']) await expect(page.getByTestId(`person-${name}`)).toBeVisible();
  await expect(page.getByTestId('hints')).toContainText('Crystal Heart');
  await expect(page.getByTestId('feed')).toContainText('Mothwing Cloak');
  // The date above the newest one (not today's) and where another day begins
  await expect(page.getByTestId('feed-day')).toHaveText(['Mon, 15 Dec 2025', 'Sun, 14 Dec 2025']);
  // Offline: the last check and connection of the slot, the player's last connection
  await expect(page.getByTestId('world-3')).toContainText(/last check \d+d ago · last online \d+d ago/);
  await expect(page.getByTestId('person-Bob').getByTestId('last-online')).toHaveText(/^last online \d+d ago$/);
  await expect(page.getByTestId('person-Alice').getByTestId('last-online')).toHaveCount(0);
  expect(unexpected(errors)).toEqual([]);
});

test('picks a hint of their own, where the session has them', async ({ page }) => {
  const errors = problems(page);
  const open = [{ slot: 'Alice', item: 'Crystal Heart', finder: 'Bob' }];
  const slots = [{ name: 'Alice', locked: false }];
  const hints = { max: 2, open: [] as typeof open, slots };
  const server = await serve(page, (s) => {
    const summary = JSON.parse(s.summary);
    summary.hintSettings = { pointHints: false, autoHints: false, picks: 2 };
    s.summary = JSON.stringify(summary);
    s.on('GET /api/sessions/Testrun/hints', () => ({ status: 200, body: JSON.stringify(hints) }));
    s.on('GET /api/sessions/Testrun/hints/items', {
      status: 200,
      body: JSON.stringify({ known: true, locked: false, items: ['Crystal Heart', 'Mothwing Cloak'] }),
    });
    s.on('POST /api/sessions/Testrun/hints', () => {
      hints.open = open;
      return { status: 204 };
    });
  });
  await page.goto('./#/Testrun');
  await page.getByTestId('pick-hint').getByRole('button').click();
  const pick = page.getByTestId('own-hint-pick').getByRole('button');
  await expect(page.getByTestId('own-hints-used')).toHaveText('0 of 2 hints open');
  await expect(pick).toBeDisabled();
  await page.getByTestId('own-hint-item').click();
  await page.getByRole('option', { name: 'Crystal Heart' }).click();
  await pick.click();
  await expect(page.getByTestId('own-hint')).toHaveText("Alice: Crystal Heart · somewhere in Bob's world");
  expect(server.bodies('POST /api/sessions/Testrun/hints')).toEqual([{ slot: 'Alice', item: 'Crystal Heart' }]);
  expect(unexpected(errors)).toEqual([]);
});

test('the players sorted as chosen, oneself first where wanted, both kept after a reload', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/Testrun');
  const names = () => page.locator('.card.person').evaluateAll((cards) => cards.map((card) => card.dataset.testid));
  await expect.poll(names).toEqual(['person-Alice', 'person-Bob', 'person-Testplayer']);
  await page.getByTestId('people-sort').click();
  await page.getByRole('option', { name: 'Sort: slot progress' }).click();
  await expect.poll(names).toEqual(['person-Bob', 'person-Alice', 'person-Testplayer']);
  await page.getByTestId('people-me-first').click();
  await expect.poll(names).toEqual(['person-Alice', 'person-Bob', 'person-Testplayer']);
  await page.reload();
  await expect(page.getByTestId('people-sort')).toContainText('Sort: slot progress');
  await expect.poll(names).toEqual(['person-Alice', 'person-Bob', 'person-Testplayer']);
  await page.getByTestId('people-me-first').click();
  await expect.poll(names).toEqual(['person-Bob', 'person-Alice', 'person-Testplayer']);
  expect(unexpected(errors)).toEqual([]);
});

test('a state pushed by the stream changes the dashboard', async ({ page }) => {
  const errors = problems(page);
  let release = () => {};
  const released = new Promise<void>((done) => (release = done));
  await serve(page, (s) => {
    s.streamed = DASHBOARD_UPDATED;
    s.release = released;
  });
  await page.goto('./#/Testrun');
  const progress = page.getByTestId('hero-progress');
  await expect(progress).toContainText('30.0%');
  release();
  await expect(progress).toContainText('30.5%');
  await expect(page.getByTestId('world-3')).toContainText('25 / 40');
  expect(unexpected(errors)).toEqual([]);
});

test('a dropped stream comes back: the login asked again, the connection loaded again', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => {
    s.drops = 1;
    s.streamed = DASHBOARD_UPDATED;
  });
  await page.goto('./#/Testrun');
  await expect(page.getByTestId('hero-progress')).toContainText('30.0%');
  await expect(page.getByTestId('hero-progress')).toContainText('30.5%', { timeout: 10_000 });
  const asked = (key: string) => server.calls.filter((c) => `${c.method} ${c.path}` === key).length;
  expect(asked('GET /api/me')).toBeGreaterThanOrEqual(2);
  await expect.poll(() => asked('GET /api/sessions/Testrun/connection')).toBeGreaterThanOrEqual(2);
  expect(unexpected(errors)).toEqual([]);
});

test('the feed hides, moves below and stays so after a reload', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/Testrun');
  const feed = page.getByTestId('feed');
  await expect(feed).toBeVisible();
  // The top card's button hides and shows it
  await page.getByTestId('hero-feed').click();
  await expect(feed).toBeHidden();
  await page.getByTestId('hero-feed').click();
  await expect(feed).toBeVisible();
  // Below everything: after the hints
  await page.getByTestId('feed-position').click();
  await page.getByRole('option', { name: 'Below' }).click();
  await expect(page.getByTestId('feed-position')).toContainText('Below');
  const below = async () => {
    const hints = await page.getByTestId('hints').boundingBox();
    const box = await feed.boundingBox();
    return hints !== null && box !== null && box.y > hints.y + hints.height;
  };
  await expect.poll(below).toBe(true);
  await page.reload();
  await expect(page.getByTestId('feed-position')).toContainText('Below');
  await expect.poll(below).toBe(true);
  // Hidden by its own button: still hidden after a reload
  await page.getByTestId('feed-hide').click();
  await expect(feed).toBeHidden();
  expect(await page.evaluate(() => localStorage.getItem('ap-feed-visible'))).toBe('false');
  await page.reload();
  await expect(page.getByTestId('connection')).toBeVisible();
  await expect(feed).toBeHidden();
  expect(unexpected(errors)).toEqual([]);
});

test('your connection: the server copied by its parts, the password, a file, a bridge key', async ({
  page,
  context,
}) => {
  const errors = problems(page);
  await context.grantPermissions(['clipboard-read', 'clipboard-write']);
  const server = await serve(page);
  await page.goto('./#/Testrun');
  const card = page.getByTestId('connection');
  await expect(card).toContainText('testrun.example.org:443');

  // The copy button's menu: the host alone
  await page.getByTestId('copy-server').click();
  const menu = page.getByTestId('copy-menu');
  await expect(menu).toContainText('wss://testrun.example.org:443');
  await menu.getByRole('button', { name: /Host/ }).click();
  await expect(menu).toBeHidden();
  expect(await page.evaluate(() => navigator.clipboard.readText())).toBe('testrun.example.org');

  // Alice plays now: her slot, its password hidden until shown
  const password = page.getByTestId('password');
  await expect(password).not.toContainText('Testpassword-1');
  await page.getByTestId('show-password').click();
  await expect(password).toContainText('Testpassword-1');

  // The other slot: its file to download
  await page.getByTestId('connection-slot').click();
  await page.getByRole('option', { name: /A Link to the Past/ }).click();
  await expect(password).not.toContainText('Testpassword-2');
  const file = page.getByTestId('slot-file');
  await expect(file).toContainText('1.0 MB');
  await expect(file.getByRole('link', { name: 'Download' })).toHaveAttribute(
    'href',
    '/api/sessions/Testrun/files/AP_12345678901234567890_P2_Alice-2%2Eaplttp',
  );

  // The bridge: its downloads, a new key shown once
  await expect(card.getByTestId('bridge-system').first()).toContainText('Windows');
  await card.getByRole('button', { name: 'Create key' }).click();
  await expect(card.getByTestId('bridge-key')).toBeVisible();
  expect(server.bodies('POST /api/account/bridge-keys')).toHaveLength(1);
  await card.getByTestId('bridge-key').getByRole('button', { name: 'Show' }).click();
  await expect(card.getByTestId('bridge-key')).toContainText('Testbridgekey-0123456789');
  // Folded, kept in this browser
  await page.getByTestId('bridge-fold').click();
  await expect(card.getByTestId('bridge-system')).toHaveCount(0);
  expect(await page.evaluate(() => localStorage.getItem('ap-bridge'))).toBe('folded');
  expect(unexpected(errors)).toEqual([]);
});

test('a person\'s and a slot\'s panel, the slot\'s available-by choice and the map', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  server.on('PUT /api/sessions/Testrun/player/1/available-by', (body) => {
    server.player = JSON.stringify({ ...JSON.parse(server.player), availableBy: (body as { by: string }).by });
    return { status: 204 };
  });
  await page.goto('./#/Testrun');

  await page.getByTestId('person-Alice').getByText('Alice', { exact: true }).click();
  const person = page.getByTestId('person-detail');
  await expect(person).toContainText('A Link to the Past');
  await person.getByText('Hollow Knight', { exact: true }).click();
  const slot = page.getByTestId('player-detail');
  await expect(slot).toContainText('Greenpath Stag');

  // By the pack's logic; then by ours, for everyone
  const choice = slot.getByTestId('available-by');
  await expect(choice.getByRole('tab', { name: 'Pack' })).toHaveAttribute('aria-selected', 'true');
  await choice.getByRole('tab', { name: 'Ours' }).click();
  await expect.poll(() => server.bodies('PUT /api/sessions/Testrun/player/1/available-by')).toEqual([{ by: 'OURS' }]);
  await expect(choice.getByRole('tab', { name: 'Ours' })).toHaveAttribute('aria-selected', 'true');

  // The map: the pack's (maps.test.ts has the rest)
  await page.getByRole('tab', { name: 'Map', exact: true }).click();
  await expect(slot.getByTestId('pack-picture')).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(slot).toBeHidden();
  expect(unexpected(errors)).toEqual([]);
});

test('a watcher\'s session: a note in place of a slot, no bridge, no choice in a slot\'s panel', async ({ page }) => {
  const errors = problems(page);
  await serve(page, (s) => {
    s.on('GET /api/sessions/Watchrun/connection', {
      status: 200,
      body: JSON.stringify({ server: 'watchrun.example.org:443', slots: [] }),
    });
    s.player = JSON.stringify({ ...JSON.parse(fixture('player-1-pack.json')), availableByChangeable: false });
  });
  await page.goto('./#/Watchrun');
  const card = page.getByTestId('connection');
  await expect(card).toContainText('watchrun.example.org:443');
  await expect(card).toContainText('You\'re watching this session');
  await expect(page.getByText('Watching', { exact: true })).toBeVisible();
  await expect(page.getByTestId('password')).toHaveCount(0);
  await expect(card.getByTestId('bridge-fold')).toHaveCount(0);
  await page.getByTestId('world-1').getByText('Hollow Knight', { exact: true }).click();
  await expect(page.getByTestId('player-detail')).toContainText('Greenpath Stag');
  await expect(page.getByTestId('available-by')).toHaveCount(0);
  // The Watchers card is the players'
  await expect(page.getByTestId('watchers')).toHaveCount(0);
  expect(unexpected(errors)).toEqual([]);
});

test('a session that is no longer the user\'s says so once the list no longer has it', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  await page.goto('./#/Testrun');
  await expect(page.getByTestId('connection')).toBeVisible();
  // The next look at who is logged in (each dropped stream asks) brings the list without it
  server.sessions = JSON.stringify(
    (JSON.parse(server.sessions) as { id: string }[]).filter((session) => session.id !== 'Testrun'),
  );
  await expect(page.getByTestId('note')).toHaveText('There is no session Testrun, or you aren\'t part of it.', {
    timeout: 10_000,
  });
  await expect(page.getByTestId('dashboard')).toHaveCount(0);
  expect(hash(page.url())).toBe('#/Testrun');
  expect(unexpected(errors)).toEqual([]);
});

test('the feed pinned: a window over the page, folded, moved, kept after a reload, unpinned', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.setViewportSize({ width: 1280, height: 800 });
  await page.goto('./#/Testrun');
  await expect(page.getByTestId('feed')).toContainText('Mothwing Cloak');
  await page.getByTestId('feed-pin').click();
  const floating = page.getByTestId('floating-feed');
  await expect(floating).toBeVisible();
  // Out of the dashboard's layout: the one feed is the window's
  await expect(page.getByTestId('feed')).toHaveCount(1);
  await expect(floating.getByTestId('feed')).toContainText('Mothwing Cloak');
  expect(await page.evaluate(() => localStorage.getItem('ap-feed-pinned'))).toBe('true');
  // At the bottom right until it is moved (the window's room without scroll bars)
  const [right, bottom] = await page.evaluate(() => [
    document.documentElement.clientWidth,
    document.documentElement.clientHeight,
  ]);
  const first = (await floating.boundingBox())!;
  expect(Math.round(first.x + first.width)).toBe(right! - 8);
  expect(Math.round(first.y + first.height)).toBe(bottom! - 8);

  // Folded to its head, still at the bottom
  await page.getByTestId('floating-feed-fold').click();
  await expect(floating.getByTestId('feed')).toHaveCount(0);
  expect(await page.evaluate(() => localStorage.getItem('ap-feed-folded'))).toBe('true');
  const folded = (await floating.boundingBox())!;
  expect(folded.height).toBeLessThan(80);
  expect(Math.round(folded.y + folded.height)).toBe(bottom! - 8);

  // Moved by its head (its title, not its buttons)
  const head = (await page.getByTestId('floating-feed-head').boundingBox())!;
  await page.mouse.move(head.x + 30, head.y + head.height / 2);
  await page.mouse.down();
  await page.mouse.move(head.x - 270, head.y + head.height / 2 - 300, { steps: 6 });
  await page.mouse.up();
  const moved = (await floating.boundingBox())!;
  expect(Math.round(moved.x)).toBe(Math.round(folded.x - 300));
  expect(Math.round(moved.y)).toBe(Math.round(folded.y - 300));
  expect(await page.evaluate(() => localStorage.getItem('ap-feed-at'))).toBe(
    `${Math.trunc(moved.x)},${Math.trunc(moved.y)}`,
  );

  // Kept after a reload: pinned, folded, where it was moved to; over *Your account* too
  await page.reload();
  await expect(floating).toBeVisible();
  await expect(floating.getByTestId('feed')).toHaveCount(0);
  const again = (await floating.boundingBox())!;
  expect(Math.round(again.x)).toBe(Math.round(moved.x));
  expect(Math.round(again.y)).toBe(Math.round(moved.y));
  // By the top card's button (a hash typed into the address bar loads the app again, the session not yet picked)
  await page.getByTestId('hero-settings').click();
  await expect(page.getByTestId('settings')).toBeVisible();
  await expect(floating).toBeVisible();
  await page.getByTestId('floating-feed-fold').click();
  await expect(floating.getByTestId('feed')).toContainText('Mothwing Cloak');
  await page.getByTestId('hero-settings').click();
  await expect.poll(() => hash(page.url())).toBe('#/Testrun');

  // Unpinned: back in its place on the dashboard
  await page.getByTestId('floating-feed-unpin').click();
  await expect(floating).toHaveCount(0);
  await expect(page.getByTestId('feed')).toContainText('Mothwing Cloak');
  await expect(page.getByTestId('feed-pin')).toBeVisible();
  expect(await page.evaluate(() => localStorage.getItem('ap-feed-pinned'))).toBe('false');
  expect(unexpected(errors)).toEqual([]);
});

test('the games\' uploaded icons: in a slot\'s chip and the feed\'s lines, initials for the others', async ({
  page,
}) => {
  const errors = problems(page);
  const server = await serve(page);
  await page.goto('./#/Testrun');
  // Hollow Knight has one, A Link to the Past none
  const icon = page.getByTestId('world-1').getByTestId('game-icon');
  await expect(icon).toBeVisible();
  const image = icon.locator('img');
  await expect(image).toHaveAttribute('src', GAME_ICON_PATH);
  await expect.poll(() => image.evaluate((img: HTMLImageElement) => img.complete && img.naturalWidth > 0)).toBe(true);
  await expect(page.getByTestId('world-2').getByTestId('game-icon')).toHaveCount(0);
  await expect(page.getByTestId('world-2')).toContainText('AL');
  // The feed's lines of Hollow Knight's slot (it joined, it found the Mothwing Cloak)
  await expect(page.getByTestId('feed').getByTestId('feed-icon')).toHaveCount(2);
  // In the slot choice of *Your connection* and in a slot's panel too
  await expect(page.getByTestId('connection-slot').getByTestId('game-icon')).toBeVisible();
  await page.getByTestId('world-1').getByText('Hollow Knight', { exact: true }).click();
  // The chip is in the panel's head, beside its name
  await expect(page.getByRole('dialog').getByTestId('game-icon')).toBeVisible();
  // Asked for once
  expect(server.bodies('GET /api/gameicons')).toHaveLength(1);
  expect(unexpected(errors)).toEqual([]);
});

test('the players\' Watchers card: watchers added and removed, the share link made, copied and turned off', async ({
  page,
  context,
}) => {
  const errors = problems(page);
  await context.grantPermissions(['clipboard-read', 'clipboard-write']);
  const server = await serve(page, (s) => {
    // Testrun's player, not its Session-Manager
    s.sessions = JSON.stringify(
      (JSON.parse(s.sessions) as { id: string; myRole?: string }[]).map((session) =>
        session.id === 'Testrun' ? { ...session, myRole: 'player' } : session,
      ),
    );
  });
  await page.goto('./#/Testrun');
  const card = page.getByTestId('watchers');
  await expect(card).toContainText('Bob');
  await expect(card).toContainText('Carol (deleted)');
  await expect(page.getByText('2 watching')).toBeVisible();
  await expect(page.getByTestId('share-line')).toContainText(/^on since .+, created by Alice$/);

  // By name: Dave
  const add = page.getByTestId('watcher-add').getByRole('button');
  await expect(add).toBeDisabled();
  await page.getByTestId('watcher-pick').click();
  await page.getByRole('option', { name: 'Dave' }).click();
  await expect(add).toHaveText('Add');
  await add.click();
  await expect(page.getByTestId('watcher-said')).toHaveText('Dave is watcher now.');
  expect(server.bodies('POST /api/sessions/Testrun/watchers')).toEqual([{ userId: 'user-dave' }]);
  await expect(page.getByTestId('watcher')).toHaveCount(3);
  await expect(page.getByText('3 watching')).toBeVisible();

  // By a new address: an invitation
  await page.getByTestId('watcher-address').getByRole('textbox').fill('frank@Example.org');
  await expect(add).toHaveText('Invite');
  await page.getByTestId('watcher-address').getByRole('textbox').press('Enter');
  await expect(page.getByTestId('watcher-said')).toHaveText(
    'Invited frank@example.org as watcher: the link works for 7 days.',
  );
  expect(server.bodies('POST /api/sessions/Testrun/watchers')[1]).toEqual({ email: 'frank@example.org' });
  await expect(page.getByTestId('watcher')).toHaveCount(4);

  // Bob taken away, after the question
  const bob = page.getByTestId('watcher').filter({ hasText: 'Bob' });
  await bob.getByTestId('watcher-remove').getByRole('button').click();
  await expect(bob).toContainText('Remove the role Watcher?');
  await bob.getByTestId('watcher-remove-yes').getByRole('button').click();
  await expect(page.getByTestId('watcher').filter({ hasText: 'Bob' })).toHaveCount(0);
  expect(server.calls.some((c) => c.method === 'DELETE' && c.path === '/api/sessions/Testrun/watchers/user-bob')).toBe(
    true,
  );

  // A new share link: shown once, copied
  await page.getByTestId('share-make').getByRole('button', { name: 'New link' }).click();
  const url = page.getByTestId('share-url');
  // The site's page: the link opens the app at /
  const expected = `${new URL(page.url()).origin}/#/watch/made-up-share-token`;
  await expect(url).toHaveText(expected);
  await expect(page.getByTestId('share-link')).toContainText('Shown only once');
  await page.getByTestId('share-link').getByRole('button', { name: 'Copy' }).click();
  expect(await page.evaluate(() => navigator.clipboard.readText())).toBe(expected);
  await expect(page.getByTestId('share-line')).toContainText('created by Testplayer');

  // Turned off, after the question
  await page.getByTestId('share-off').getByRole('button').click();
  await page.getByTestId('share-off-yes').getByRole('button').click();
  await expect(page.getByTestId('share-line')).toHaveText('off');
  await expect(url).toHaveCount(0);
  await expect(page.getByTestId('share-make').getByRole('button')).toHaveText('Create link');
  expect(unexpected(errors)).toEqual([]);
});
