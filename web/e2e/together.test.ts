// A session its players put together in a real browser against a made-up server: started from the new session's page;
// its card among the sessions; a player's slot set up with the form (a preset, each kind of option) and as a YAML, a
// refused one, leaving with changes; locking in; its manager adding and inviting people, changing and removing a slot,
// only managing (asked where its button is), the slots under who added them, the options in groups that fold, the
// settings saved, the session generated and opened; what others show; one that is over; a phone; no errors.
import { expect, test, type Page } from '@playwright/test';
import { fixture, problems, serve, unexpected, type FakeServer } from './server.ts';
import { DraftsFake } from './server-drafts.ts';
import { newSessionRoutes } from './server-new.ts';

const PATH = '/api/drafts/friday-chaos';
const ME = '0123456789abcdef';

async function open(page: Page, as: 'draft' | 'draft-player', setup: (drafts: DraftsFake) => void = () => {}) {
  await page.addInitScript(() => {
    Object.defineProperty(window, 'showOpenFilePicker', { value: undefined, configurable: true });
  });
  const drafts = new DraftsFake(as);
  setup(drafts);
  const server = await serve(page, (s) => {
    s.manage = fixture('new-overview.json');
    s.use(drafts.routes);
    s.use(newSessionRoutes(s));
  });
  await page.goto('./#/together/friday-chaos');
  await expect(page.getByTestId('draft-state')).toBeVisible();
  return { server, drafts };
}

const sent = (server: FakeServer, key: string) => server.bodies(key).at(-1);
const button = (page: Page, testid: string) => page.getByTestId(testid).getByRole('button');
const option = (page: Page, name: string) => page.locator(`[data-option="${name}"]`);

async function pickIn(page: Page, trigger: ReturnType<Page['locator']>, name: string | RegExp) {
  await trigger.click();
  await page.getByRole('option', { name }).click();
}

test("is started from the new session's page", async ({ page }) => {
  const errors = problems(page);
  const drafts = new DraftsFake(null);
  const server = await serve(page, (s) => {
    s.manage = fixture('new-overview.json');
    s.use(drafts.routes);
    s.use(newSessionRoutes(s));
  });
  await page.goto('./#/manage/new');
  await page.getByTestId('new-way').getByRole('tab', { name: 'Together online' }).click();
  await expect(page.getByTestId('new-add-yamls')).toHaveCount(0);
  await page.getByRole('radio', { name: "Only who's locked in" }).click();
  await page.getByTestId('start-slots-each').fill('2');
  await button(page, 'start-together').click();
  await expect(page).toHaveURL(/#\/together\/friday-chaos$/);
  expect(sent(server, 'POST /api/drafts')).toEqual({
    id: 'friday-chaos',
    visibility: 'ready',
    slotsEach: 2,
    plays: true,
  });
  await expect(page.getByTestId('own-slots')).toContainText('You have no slot yet');
  expect(unexpected(errors)).toEqual([]);
});

test("is a card among one's sessions", async ({ page }) => {
  await serve(page, (s) => {
    s.sessions = JSON.stringify(JSON.parse(s.sessions).slice(0, 1));
    s.use(new DraftsFake('draft-player').routes);
  });
  await page.goto('./');
  // The only session doesn't open by itself beside it
  await expect(page.getByTestId('draft-card')).toContainText('Your turn');
  await expect(page.getByTestId('draft-card')).toContainText('1 of 3 players locked in');
  await page.getByTestId('draft-card').getByRole('button').click();
  await expect(page).toHaveURL(/#\/together\/friday-chaos$/);
});

test('a player sets up a slot with the form and locks in', async ({ page }) => {
  const errors = problems(page);
  const { server } = await open(page, 'draft-player');
  await expect(page.getByTestId('draft-session')).toHaveCount(0);
  await expect(page.getByTestId('draft-add-person')).toHaveCount(0);
  await button(page, 'add-slot').click();
  await expect(button(page, 'slot-save')).toBeDisabled();
  // A game the server can't generate shows, and can't be picked
  await page.getByTestId('slot-game').click();
  await expect(page.getByRole('option', { name: /Meadow Quest/ })).toBeDisabled();
  await expect(page.getByRole('option', { name: /Meadow Quest/ })).toContainText('ROM missing');
  await page.keyboard.press('Escape');
  await pickIn(page, page.getByTestId('slot-game'), /Hollow Knight/);
  await expect(page.getByTestId('slot-game')).toHaveText(/Hollow Knight\s*$/);
  await expect(page.getByRole('link', { name: 'About this game' })).toHaveAttribute('href', /^#\/games\/Hollow/);
  await page.getByTestId('slot-name').getByRole('textbox').fill('Alice-HK');
  await pickIn(page, page.getByTestId('option-preset'), 'Short');
  await expect(option(page, 'goal').getByTestId('option-pick')).toContainText('the_storm');
  await pickIn(page, option(page, 'goal').getByTestId('option-pick'), 'Random');
  // Folded at first, as its world wants it
  await page.getByTestId('option-group').nth(1).getByRole('button').first().click();
  const flowers = option(page, 'flowers');
  // What it does is in its ⓘ
  await expect(flowers.getByTestId('option-text')).toBeHidden();
  await flowers.getByRole('button', { name: 'i', exact: true }).hover();
  await expect(flowers.getByTestId('option-text')).toBeVisible();
  await page.mouse.move(0, 0);
  await expect(flowers.getByTestId('option-number')).toHaveValue('5');
  await flowers.getByTestId('option-number').fill('60');
  await expect(flowers).toContainText('from 1 to 50');
  await flowers.getByRole('button', { name: 'Random' }).click();
  // Drawn: between two ends, each a knob and a field
  await expect(flowers.getByTestId('option-number')).toHaveCount(0);
  await expect(flowers.getByTestId('option-low')).toHaveValue('1');
  await flowers.getByTestId('option-range').getByRole('slider').first().press('ArrowRight');
  await flowers.getByTestId('option-high').fill('20');
  await flowers.getByRole('button', { name: 'Random, rather low' }).click();
  await expect(flowers.getByTestId('option-low')).toHaveValue('2');
  const range = flowers.getByTestId('option-range');
  await expect(range.locator('.fill')).not.toHaveCSS('background-color', 'rgba(0, 0, 0, 0)');
  const track = (await range.boundingBox())!;
  await page.mouse.click(track.x + track.width - 2, track.y + track.height / 2);
  await expect(flowers.getByTestId('option-high')).toHaveValue('50');
  await flowers.getByTestId('option-low').fill('60');
  await expect(flowers).toContainText('from 1 to 50');
  await flowers.getByRole('button', { name: 'Random, rather low' }).click();
  await flowers.getByTestId('option-slider').press('End');
  await expect(flowers.getByTestId('option-number')).toHaveValue('50');
  await flowers.getByTestId('option-number').fill('11');
  await flowers.getByTestId('option-slider').press('ArrowRight');
  await option(page, 'start_tools').getByText('Spade').click();
  await option(page, 'friendly_bees').getByRole('button', { name: 'Back to default' }).click();
  await button(page, 'slot-save').click();
  await expect(page.getByTestId('own-slots')).toContainText('Alice-HK');
  expect(sent(server, `POST ${PATH}/slots`)).toEqual({
    form: {
      name: 'Alice-HK',
      game: 'Hollow Knight',
      options: { goal: 'random', flowers: 12, start_tools: ['Lamp', 'Spade'] },
    },
  });
  await expect(page.getByTestId('add-slot')).toHaveCount(0);
  await button(page, 'lock-in').click();
  await expect(button(page, 'lock-in')).toHaveText('Change something');
  await expect(page.getByTestId('own-slots').getByRole('button', { name: 'Edit' })).toHaveCount(0);
  expect(sent(server, `PUT ${PATH}/people/${ME}`)).toEqual({ ready: true });
  expect(unexpected(errors)).toEqual([]);
});

const asked = ({ draft }: DraftsFake) =>
  Object.assign(draft!.people.find(({ id }) => id === ME)!, { confirmed: false, addedBy: 'Bob' });

test('who was added agrees first, then sets up their slots', async ({ page }) => {
  const { server } = await open(page, 'draft-player', asked);
  await expect(page.getByTestId('draft-asked')).toContainText('Bob added you to this session.');
  await expect(page.getByTestId('own-slots')).toHaveCount(0);
  await button(page, 'draft-take-part').click();
  await expect(page.getByTestId('own-slots')).toContainText('You have no slot yet');
  expect(sent(server, `PUT ${PATH}/people/${ME}`)).toEqual({ confirmed: true });
});

test('who was added declines, and is off it', async ({ page }) => {
  const { server } = await open(page, 'draft-player', asked);
  const card = page.getByTestId('draft-asked');
  await card.getByRole('button', { name: 'Decline' }).click();
  // Asked in the card, in place of its buttons
  await expect(card.getByTestId('draft-decline-confirm')).toContainText('Decline this session?');
  await expect(button(page, 'draft-take-part')).toHaveCount(0);
  await card.getByRole('button', { name: 'Yes, decline' }).click();
  await expect(page.getByTestId('draft-asked')).toHaveCount(0);
  expect(server.calls.some(({ method, path }) => method === 'DELETE' && path === `${PATH}/people/${ME}`)).toBe(true);
});

test('a slot as a YAML: uploaded, refused, saved; leaving asks first', async ({ page }) => {
  const { server, drafts } = await open(page, 'draft-player');
  await button(page, 'add-slot').click();
  const chooser = page.waitForEvent('filechooser');
  await page.getByRole('button', { name: 'Upload a YAML' }).click();
  const text = 'name: Ali\ngame: Celeste\n';
  await (await chooser).setFiles([{ name: 'ali.yaml', mimeType: 'text/yaml', buffer: Buffer.from(text) }]);
  await expect(page.getByTestId('slot-yaml')).toHaveValue(text);
  await page.getByTestId('slot-back').click();
  await expect(page.getByTestId('slot-discard')).toBeVisible();
  await page.getByTestId('slot-discard').getByRole('button', { name: 'Cancel' }).click();
  drafts.slotRefused = { status: 400, body: JSON.stringify({ message: 'Not like this.' }) };
  await button(page, 'slot-save').click();
  await expect(page.getByTestId('slot-problem')).toHaveText('Not like this.');
  drafts.slotRefused = null;
  await button(page, 'slot-save').click();
  await expect(page.getByTestId('own-slots')).toContainText('own YAML');
  expect(sent(server, `POST ${PATH}/slots`)).toMatchObject({ yaml: text, fileName: 'ali.yaml' });
});

test('the options show an own YAML, and are written into it', async ({ page }) => {
  const { server } = await open(page, 'draft-player');
  await button(page, 'add-slot').click();
  const chooser = page.waitForEvent('filechooser');
  await page.getByRole('button', { name: 'Upload a YAML' }).click();
  const options = 'Hollow Knight:\n  goal: the_storm\n  flowers: {few: 1, 20: 1}\n';
  const text = `name: Ali\ngame: Hollow Knight\n# Mine\n${options}`;
  await (await chooser).setFiles([{ name: 'ali.yaml', mimeType: 'text/yaml', buffer: Buffer.from(text) }]);
  await page.getByTestId('slot-mode').getByRole('tab', { name: 'Options' }).click();
  await expect(option(page, 'goal').getByTestId('option-pick')).toContainText('the_storm');
  await expect(page.getByTestId('slot-unshown')).toContainText('flowers');
  await pickIn(page, option(page, 'goal').getByTestId('option-pick'), 'harvest');
  await page.getByTestId('slot-mode').getByRole('tab', { name: 'YAML' }).click();
  const now = text.replace('the_storm', '"harvest"').replace('name: Ali', 'name: "Ali"');
  await expect(page.getByTestId('slot-yaml')).toHaveValue(now);
  await button(page, 'slot-save').click();
  await expect(page.getByTestId('own-slots')).toContainText('own YAML');
  expect(sent(server, `POST ${PATH}/slots`)).toMatchObject({ yaml: now });
});

test("its manager adds and invites people and changes others' slots", async ({ page }) => {
  const { server } = await open(page, 'draft');
  await pickIn(page, page.getByTestId('draft-add-person'), 'Eve');
  await expect(page.locator('[data-person="Eve"]')).toContainText('Not agreed yet');
  await expect(page.getByTestId('draft-waiting').locator('p')).toHaveText([
    'Not agreed yet: Eve',
    'Not locked in yet: Bob',
  ]);
  expect(sent(server, `POST ${PATH}/people`)).toMatchObject({ userId: 'u-eve', role: 'player' });
  const bob = page.locator('[data-person="Bob"]');
  await bob.getByRole('button', { name: 'Edit' }).click();
  await expect(page.getByTestId('slot-editor')).toContainText('Slot of Bob');
  await page.getByTestId('slot-yaml').fill('name: Bobby\ngame: Celeste\n');
  await button(page, 'slot-save').click();
  await expect(bob).toContainText('Bobby');
  await bob.getByTestId('draft-person-more').click();
  await bob.getByRole('button', { name: 'Make Session-Manager' }).click();
  await expect(bob).toContainText('Session-Manager');
  await bob.getByRole('button', { name: 'Remove Bobby' }).click();
  await button(page, 'draft-slot-confirm-yes').click();
  await expect(bob).toContainText('No slot yet');
  await bob.getByRole('button', { name: 'Remove from the session' }).click();
  await button(page, 'draft-person-confirm-yes').click();
  await expect(bob).toHaveCount(0);
});

const choosing = ({ draft }: DraftsFake) => Object.assign(draft!.people[0]!, { ready: false });

test('Only manage asks once more where its button is, with a slot added', async ({ page }) => {
  const { server } = await open(page, 'draft', choosing);
  const own = page.getByTestId('own-slots');
  const puts = () => server.bodies(`PUT ${PATH}/people/${ME}`).length;
  // As large as Lock in
  const heights = await Promise.all(
    ['lock-in', 'add-slot', 'only-manage'].map(async (one) => (await button(page, one).boundingBox())!.height),
  );
  expect(new Set(heights).size).toBe(1);
  await button(page, 'only-manage').click();
  const confirm = own.getByTestId('draft-only-confirm');
  await expect(confirm).toContainText('Only manage the session? Your slots are removed.');
  await expect(page.getByTestId('draft-confirm')).toHaveCount(0);
  await expect(button(page, 'lock-in')).toHaveCount(0);
  await confirm.getByRole('button', { name: 'Cancel' }).click();
  await expect(button(page, 'only-manage')).toBeVisible();
  expect(puts()).toBe(0);
  await button(page, 'only-manage').click();
  await button(page, 'draft-only-confirm-yes').click();
  await expect(own).toContainText('You only manage this session.');
  expect(sent(server, `PUT ${PATH}/people/${ME}`)).toEqual({ plays: false });
});

test('Only manage asks nothing without a slot', async ({ page }) => {
  const { server } = await open(page, 'draft', (drafts) => Object.assign(choosing(drafts), { slots: [] }));
  await button(page, 'only-manage').click();
  await expect(page.getByTestId('own-slots')).toContainText('You only manage this session.');
  await expect(page.getByTestId('draft-only-confirm')).toHaveCount(0);
  expect(sent(server, `PUT ${PATH}/people/${ME}`)).toEqual({ plays: false });
});

/** Bob with a second slot, Eve added without one yet. */
const several = ({ draft }: DraftsFake) => {
  const slot = { id: 's-bob-2', name: 'Bob-2', game: 'Hollow Knight', yaml: 'name: Bob-2\ngame: Hollow Knight\n' };
  draft!.people[1]!.slots!.push(slot);
  const eve = { id: 'u-eve', name: 'Eve', role: 'player', plays: true, ready: false, invited: false };
  draft!.people.push({ ...eve, confirmed: true, slots: [] });
};

test("the session's slots stand under who added them, an open or hosted one marked", async ({ page }) => {
  const { server } = await open(page, 'draft', several);
  const groups = page.getByTestId('draft-slots-of');
  const of = (name: string) => page.locator(`[data-testid="draft-slots-of"][data-owner="${name}"]`);
  await expect(groups).toHaveCount(3);
  await expect(of('Alice').getByTestId('new-slot')).toHaveCount(1);
  await expect(of('Alice')).toContainText('Locked in');
  await expect(of('Bob').getByTestId('new-slot')).toHaveCount(2);
  const names = (rows: Element[]) => rows.map((row) => row.getAttribute('data-slot'));
  expect(await of('Bob').getByTestId('new-slot').evaluateAll(names)).toEqual(['Bob', 'Bob-2']);
  await expect(of('Bob')).toContainText('Still choosing');
  await expect(of('Eve')).toContainText('No slot yet');
  // Their players are the group's: no chips
  await expect(of('Bob').getByTestId('user-chip')).toHaveCount(0);
  await expect(page.getByTestId('draft-slots')).toContainText('3 slots · no locks · up to 2 slots per player');
  // Hosted (asked first), so open to all: it stays Bob's, marked
  const second = of('Bob').locator('[data-slot="Bob-2"]');
  await second.getByTestId('slot-hosted').locator('label').click();
  await second.getByTestId('slot-hosted-confirm-yes').getByRole('button').click();
  await expect(second.getByTestId('slot-marks')).toHaveText('Open to all Hosted');
  await expect(of('Bob').getByTestId('new-slot')).toHaveCount(2);
  await expect.poll(() => sent(server, `PUT ${PATH}/settings`)).toMatchObject({ hosted: ['Bob-2'] });
  // With the locks: each slot's switch, and what is set in the group's line
  await page.getByTestId('new-locks').locator('label').click();
  await expect(of('Alice').getByTestId('slot-lock')).toBeVisible();
  await expect(page.getByTestId('draft-slots-fold')).toContainText('at least 1 of 3 slots open at the start');
  // Folded, the slots are out of the way
  await page.getByTestId('draft-slots-fold').click();
  await expect(groups).toHaveCount(0);
});

test("the session's options fold by topic, each with what is set in it", async ({ page }) => {
  const { server } = await open(page, 'draft');
  const hints = page.getByTestId('new-group-hints');
  await expect(hints).toContainText('None');
  await expect(page.getByTestId('new-hint-mode')).toHaveCount(0);
  await expect(page.getByTestId('new-group-release')).toContainText('Release auto · Collect auto · Remaining goal');
  await expect(page.getByTestId('new-group-generation')).toContainText('Archipelago 0.6.4');
  await page.getByTestId('new-group-hints-fold').click();
  await page.getByTestId('new-hint-mode').getByRole('tab', { name: 'For points' }).click();
  await expect(hints).toContainText('For points · 10 % a hint, 1 point a check');
  await expect.poll(() => sent(server, `PUT ${PATH}/settings`)).toMatchObject({ options: { pointHints: true } });
  await page.getByTestId('new-group-generation-fold').click();
  await expect(page.getByTestId('new-version')).toHaveText('0.6.4');
  await expect(page.getByTestId('new-game-version')).toHaveText('1.2.0 (newest)');
  await page.getByTestId('new-group-generation').getByTestId('new-check-race').locator('label').click();
  await expect(page.getByTestId('new-group-generation')).toContainText('Race mode');
});

test('generates once everyone is locked in, and opens the session', async ({ page }) => {
  const errors = problems(page);
  const { server } = await open(page, 'draft');
  await expect(page.getByTestId('draft-waiting')).toHaveText('Not locked in yet: Bob');
  await expect(button(page, 'new-generate')).toBeDisabled();
  await page.getByTestId('new-locks').locator('label').click();
  await expect.poll(() => sent(server, `PUT ${PATH}/settings`)).toMatchObject({ locksOn: true });
  const bob = page.locator('[data-person="Bob"]');
  await bob.getByTestId('draft-person-more').click();
  await bob.getByRole('button', { name: 'Lock in for them' }).click();
  await expect(page.getByTestId('draft-waiting')).toHaveCount(0);
  await expect(page.getByTestId('draft-ready')).toHaveText('Everyone is locked in.');
  await expect(button(page, 'new-generate')).toBeEnabled();
  server.sessions = JSON.stringify([
    { ...JSON.parse(server.sessions)[0], id: 'friday-chaos', title: 'friday-chaos' },
    ...JSON.parse(server.sessions),
  ]);
  await button(page, 'new-generate').click();
  await expect.poll(() => sent(server, `POST ${PATH}/generate`)).toMatchObject({
    revision: 4,
    worlds: [
      { name: 'Alice', userIds: [ME] },
      { name: 'Bob', userIds: ['u-bob'] },
    ],
  });
  await expect(page).toHaveURL(/#\/friday-chaos$/, { timeout: 15_000 });
  expect(unexpected(errors)).toEqual([]);
});

test("shows others' changes, and says when it is over", async ({ page }) => {
  const { drafts } = await open(page, 'draft-player');
  const bob = page.locator('[data-person="Bob"]');
  await expect(bob).toContainText('Celeste');
  // Only its game: nothing to look at
  await expect(bob.getByRole('button')).toHaveCount(0);
  drafts.draft!.people[0]!.slots![0]!.yaml = 'name: Bob\ngame: Celeste\n';
  drafts.touch();
  await bob.getByRole('button', { name: 'View' }).click({ timeout: 10_000 });
  await expect(page.getByTestId('draft-slot-yaml')).toContainText('game: Celeste');
  await page.keyboard.press('Escape');
  drafts.draft = null;
  await expect(page.getByTestId('draft-over')).toBeVisible({ timeout: 10_000 });
});

test('fits a phone', async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 740 });
  await open(page, 'draft', several);
  const wide = () => page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
  expect(await wide()).toBeLessThanOrEqual(0);
  // The session's part with everything open, the locks on
  await page.getByTestId('new-locks').locator('label').click();
  for (const group of ['hints', 'release', 'generation']) {
    await page.getByTestId(`new-group-${group}-fold`).click();
  }
  await page.getByTestId('new-hint-mode').getByRole('tab', { name: 'For points' }).click();
  await expect(page.getByTestId('slot-sync').first()).toBeVisible();
  expect(await wide()).toBeLessThanOrEqual(0);
  await page.locator('[data-person="Alice"]').getByTestId('draft-person-more').click();
  await page.getByRole('button', { name: 'Unlock', exact: true }).click();
  await page.getByTestId('own-slots').getByRole('button', { name: 'Edit' }).click();
  await expect(page.getByTestId('form-option').first()).toBeVisible();
  expect(await wide()).toBeLessThanOrEqual(0);
});
