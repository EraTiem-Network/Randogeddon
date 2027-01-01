// The Blocked check in the Session-Management panel in a real browser against a made-up server: the session's first
// lookup asked first (cancel asks nothing), the answer as a picture and as text, a box kept by a click, its check
// released after a question (cancel sends nothing; busy while it goes), the lookup asked again; the picture over the
// window and back; a full lookup with its time, a refusal's words; an item asked about; support's on their path; no
// errors.
import { expect, test, type Page } from '@playwright/test';
import { problems, serve, unexpected, type FakeServer } from './server.ts';
import { cheatsAndBlocked } from './server-blocked.ts';

const BASE = '/api/sessions/Testrun';
const LOOKUP = `${BASE}/manage/blocked`;

/** The Blocked check's card with Alice's "Fungal Map" picked. */
async function picked(page: Page, card = 'blocked') {
  const blocked = page.getByTestId(card);
  await blocked.getByTestId('blocked-slot').click();
  await page.getByRole('option').filter({ hasText: 'Hollow Knight' }).click();
  await blocked.getByTestId('blocked-check').click();
  await page.getByRole('option', { name: 'Fungal Map' }).click();
  return blocked;
}

const lookups = (server: FakeServer, path = LOOKUP) => server.calls.filter((c) => c.path === path);

test('asks first, draws the answer, keeps a box and releases its check', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => s.use(cheatsAndBlocked()));
  await page.goto('./#/manage/Testrun/blocked');
  const blocked = await picked(page);
  // The session's first lookup: asked first, cancel asks nothing
  await blocked.getByTestId('blocked-ask').getByRole('button').click();
  const confirm = blocked.getByTestId('blocked-confirm');
  await expect(confirm).toContainText('This tells where items of the running session lie.');
  await confirm.getByRole('button', { name: 'Cancel' }).click();
  await expect(confirm).toHaveCount(0);
  expect(lookups(server)).toEqual([]);
  await blocked.getByTestId('blocked-ask').getByRole('button').click();
  await blocked.getByTestId('blocked-confirm-yes').getByRole('button').click();
  const picture = blocked.getByTestId('blocked-picture');
  await expect(picture.getByTestId('blocked-box-name').filter({ hasText: 'Morph Ball Room' })).toHaveCount(1);
  await expect(blocked.getByTestId('blocked-summary')).not.toBeEmpty();
  expect(lookups(server).map((c) => c.query)).toEqual(['?slot=1&location=Fungal%20Map&checks=false&nearest=true']);
  // As text, and back
  await blocked.getByTestId('blocked-view').getByRole('tab', { name: 'Text' }).click();
  await expect(blocked.getByTestId('blocked-line').first()).toContainText('Fungal Map');
  await blocked.getByTestId('blocked-view').getByRole('tab', { name: 'Picture' }).click();
  // A click keeps Bob's box: its check to release
  const box = await picture.getByTestId('blocked-box-name').filter({ hasText: 'Morph Ball Room' }).boundingBox();
  expect(box).not.toBeNull();
  await page.mouse.click(box!.x + 4, box!.y + box!.height / 2);
  await expect(picture.getByTestId('blocked-hot')).toHaveCount(1);
  const button = blocked.getByTestId('blocked-release-card').getByRole('button');
  await expect(button).toHaveText('Release 1 check');
  await button.click();
  const question = blocked.getByTestId('blocked-release-confirm');
  await expect(question).toContainText('Release 1 check: Bob · Morph Ball Room.');
  await question.getByRole('button', { name: 'Cancel' }).click();
  await expect(question).toHaveCount(0);
  expect(server.bodies(`POST ${BASE}/manage/cheat`)).toEqual([]);
  // Released: busy while it goes, then the lookup asked again
  await button.click();
  const release = server.hold(`POST ${BASE}/manage/cheat`);
  await blocked.getByTestId('blocked-release-confirm-yes').getByRole('button').click();
  await expect(button).toHaveText('Releasing…');
  await expect(button).toBeDisabled();
  release();
  await expect(blocked.getByTestId('blocked-released')).toHaveText('Released: 1 check counts as checked.');
  expect(server.bodies(`POST ${BASE}/manage/cheat`)).toEqual([
    {
      action: 'location',
      slot: 'Bob',
      pick: 'random',
      detail: 'slot',
      number: 3,
      picks: [{ value: 'Morph Ball Room', count: 1, slot: 'Bob', number: 3 }],
    },
  ]);
  await expect.poll(() => lookups(server).length).toBe(2);
  expect(unexpected(errors)).toEqual([]);
});

test('asks for the rest once every way is ticked', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => s.use(cheatsAndBlocked()));
  await page.goto('./#/manage/Testrun/blocked');
  const blocked = await picked(page);
  await blocked.getByTestId('blocked-ask').getByRole('button').click();
  await blocked.getByTestId('blocked-confirm-yes').getByRole('button').click();
  await expect(blocked.getByTestId('blocked-picture')).toBeVisible();
  await blocked.getByText('show every way').click();
  await expect.poll(() => lookups(server).map((c) => c.query)).toEqual([
    '?slot=1&location=Fungal%20Map&checks=false&nearest=true',
    '?slot=1&location=Fungal%20Map&checks=false',
  ]);
  await expect(blocked.getByTestId('blocked-asking')).toHaveCount(0);
  await expect(blocked.getByTestId('blocked-picture')).toBeVisible();
  expect(unexpected(errors)).toEqual([]);
});

test('shows the picture over the window and takes it back', async ({ page }) => {
  const errors = problems(page);
  await serve(page, (s) => s.use(cheatsAndBlocked()));
  await page.goto('./#/manage/Testrun/blocked');
  const blocked = await picked(page);
  await blocked.getByTestId('blocked-ask').getByRole('button').click();
  await blocked.getByTestId('blocked-confirm-yes').getByRole('button').click();
  const names = blocked.getByTestId('blocked-picture').getByTestId('blocked-box-name');
  await expect(names.filter({ hasText: 'Fungal Map' })).toHaveCount(1);
  await blocked.getByTestId('map-larger').click();
  const window = page.getByTestId('blocked-window');
  await expect(window).toBeVisible();
  await expect(window).toContainText('Fungal Map');
  await expect(window.getByTestId('blocked-box-name').filter({ hasText: 'Morph Ball Room' })).toHaveCount(1);
  // Its frame in the card stays, empty
  await expect(names).toHaveCount(0);
  await page.keyboard.press('Escape');
  await expect(window).toHaveCount(0);
  await expect(names.filter({ hasText: 'Fungal Map' })).toHaveCount(1);
  expect(unexpected(errors)).toEqual([]);
});

test('a lookup resolved fully is stopped', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => s.use(cheatsAndBlocked()));
  server.on(`GET ${LOOKUP}`, { status: 202, body: JSON.stringify({ seconds: 12, most: 300 }) });
  server.on(`DELETE ${LOOKUP}`, { status: 204 });
  await page.goto('./#/manage/Testrun/blocked');
  const blocked = await picked(page);
  await blocked.getByText('resolve fully').click();
  await blocked.getByTestId('blocked-ask').getByRole('button').click();
  await blocked.getByTestId('blocked-confirm-yes').getByRole('button').click();
  await blocked.getByTestId('blocked-stop').getByRole('button', { name: 'Stop' }).click();
  await expect(blocked.getByTestId('blocked-asking')).toHaveCount(0);
  await expect(blocked.getByTestId('blocked-ask').getByRole('button')).toBeEnabled();
  expect(server.calls.filter((c) => c.method === 'DELETE').map((c) => c.path)).toEqual([LOOKUP]);
  expect(unexpected(errors)).toEqual([]);
});

test('resolves fully with its time, says why a lookup was refused, asks about an item', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => s.use(cheatsAndBlocked()));
  await page.goto('./#/manage/Testrun/blocked');
  const blocked = await picked(page);
  await blocked.getByText('resolve fully').click();
  await blocked.getByTestId('blocked-ask').getByRole('button').click();
  await blocked.getByTestId('blocked-confirm-yes').getByRole('button').click();
  await expect(blocked.getByTestId('blocked-asking')).toContainText('0:12 of at most 5:00');
  await expect(blocked.getByTestId('blocked-picture')).toBeVisible();
  expect(lookups(server).map((c) => c.query)).toEqual([
    '?slot=1&location=Fungal%20Map&checks=false&full=true',
    '?slot=1&location=Fungal%20Map&checks=false&full=true',
  ]);
  // Refused: the server's words
  server.on(`GET ${LOOKUP}`, { status: 409, body: JSON.stringify({ message: 'The logic isn\'t running.' }) });
  await blocked.getByText('resolve fully').click();
  await blocked.getByTestId('blocked-ask').getByRole('button').click();
  await expect(blocked.getByTestId('blocked-problem')).toHaveText('The logic isn\'t running.');
  // An item: the slot's items, then where it is stuck
  await blocked.getByTestId('blocked-what').getByRole('tab', { name: 'Item' }).click();
  await blocked.getByTestId('blocked-item-pick').click();
  await page.getByRole('option', { name: 'Monarch Wings' }).click();
  await blocked.getByTestId('blocked-ask').getByRole('button').click();
  await expect(blocked.getByTestId('blocked-picture')).toBeVisible();
  expect(lookups(server, `${LOOKUP}/item`).map((c) => c.query)).toEqual([
    '?slot=1&item=Monarch%20Wings&checks=false&nearest=true',
  ]);
  expect(unexpected(errors)).toEqual([]);
});

test('gives support the Blocked check on their path for the open checks', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => s.use(cheatsAndBlocked()));
  await page.goto('./#/manage/Helprun/blocked');
  await picked(page, 'support-blocked');
  expect(server.calls.some((c) => c.path === '/api/sessions/Helprun/support/names' && c.query === '?slot=Alice')).toBe(
    true,
  );
  expect(unexpected(errors)).toEqual([]);
});
