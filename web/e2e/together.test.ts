// A session its players put together in a real browser against a made-up server: started from the new session's page;
// its card among the sessions; a player's slot set up with the form (a preset, each kind of option) and as a YAML, a
// refused one, leaving with changes; locking in; its manager adding and inviting people, changing and removing a slot,
// the settings saved, the session generated and opened; what others show; one that is over; a phone; no errors.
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
  await pickIn(page, page.getByTestId('slot-game'), /Hollow Knight/);
  await page.getByTestId('slot-name').getByRole('textbox').fill('Alice-HK');
  await pickIn(page, page.getByTestId('option-preset'), 'Short');
  await expect(option(page, 'goal').getByTestId('option-pick')).toContainText('the_storm');
  await pickIn(page, option(page, 'goal').getByTestId('option-pick'), 'Random');
  // Folded at first, as its world wants it
  await page.getByTestId('option-group').nth(1).getByRole('button').first().click();
  await pickIn(page, option(page, 'flowers').getByTestId('option-pick'), 'Number');
  await expect(option(page, 'flowers').getByTestId('option-number')).toHaveValue('5');
  await option(page, 'flowers').getByTestId('option-number').fill('60');
  await expect(option(page, 'flowers')).toContainText('from 1 to 50');
  await option(page, 'flowers').getByTestId('option-number').fill('12');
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

test("its manager adds and invites people and changes others' slots", async ({ page }) => {
  const { server } = await open(page, 'draft');
  await pickIn(page, page.getByTestId('draft-add-person'), 'Eve');
  await expect(page.locator('[data-person="Eve"]')).toContainText('Still choosing');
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
  await open(page, 'draft');
  const wide = () => page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
  expect(await wide()).toBeLessThanOrEqual(0);
  await page.locator('[data-person="Alice"]').getByTestId('draft-person-more').click();
  await page.getByRole('button', { name: 'Unlock', exact: true }).click();
  await page.getByTestId('own-slots').getByRole('button', { name: 'Edit' }).click();
  await expect(page.getByTestId('form-option').first()).toBeVisible();
  expect(await wide()).toBeLessThanOrEqual(0);
});
