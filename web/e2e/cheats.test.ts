// The cheats in the Session-Management panel (0.25.8; manage/AdminCheats.kt) in a real browser against a made-up
// server: a cheat for several items asked about first (cancel sends nothing), busy while it goes, sent as the old one
// sends it; a hint for one location at once, its refusal's words; "available" narrows the locations; a lock cheat names
// its key; the log opens a cheat for several; support's own (their path, no hints, their spoiler log's button asking
// first); no errors.
import { expect, test } from '@playwright/test';
import { serve, unexpected, problems } from './server.ts';
import { cheatsAndBlocked } from './server-blocked.ts';

const CHEAT = '/api/sessions/Testrun/manage/cheat';

const hash = (url: string) => new URL(url).hash;

test('gives several items after asking, busy while they go, as the old panel sends them', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => s.use(cheatsAndBlocked()));
  await page.goto('./#/manage');
  const cheats = page.getByTestId('cheats');
  await expect(cheats.getByTestId('cheat-log-entry')).toHaveCount(2);
  await cheats.getByTestId('cheat-slot').click();
  await page.getByRole('option', { name: 'Alice', exact: true }).click();
  await expect(cheats.getByTestId('cheat-row')).toHaveCount(3);
  await cheats.getByTestId('cheat-row').filter({ hasText: 'Mantis Claw' }).locator('label').click();
  await cheats.getByTestId('cheat-row').filter({ hasText: 'Simple Key' }).locator('label').click();
  await cheats.getByTestId('cheat-more').click();
  await expect(cheats.getByTestId('cheat-count')).toHaveText('2');
  await expect(cheats.getByTestId('cheat-picked')).toHaveText('2 picked');
  // Two or more: asked first; cancel sends nothing
  await cheats.getByTestId('cheat-send').getByRole('button').click();
  const confirm = cheats.getByTestId('cheat-confirm');
  await expect(confirm).toContainText('Give 3 items to Alice');
  await confirm.getByRole('button', { name: 'Cancel' }).click();
  await expect(confirm).toHaveCount(0);
  expect(server.bodies(`POST ${CHEAT}`)).toEqual([]);
  // Asked again and answered: busy while it goes
  await cheats.getByTestId('cheat-send').getByRole('button').click();
  const release = server.hold(`POST ${CHEAT}`);
  await cheats.getByTestId('cheat-confirm-yes').getByRole('button').click();
  await expect(cheats.getByTestId('cheat-send').getByRole('button')).toHaveText('Sending…');
  await expect(cheats.getByTestId('cheat-send').getByRole('button')).toBeDisabled();
  release();
  await expect(cheats.getByTestId('cheat-outcome')).toHaveText('Done: gave 3 items to Alice');
  expect(server.bodies(`POST ${CHEAT}`)).toEqual([
    {
      action: 'item',
      slot: 'Alice',
      pick: 'random',
      detail: 'slot',
      picks: [
        { value: 'Mantis Claw', count: 1 },
        { value: 'Simple Key', count: 2 },
      ],
    },
  ]);
  await expect(cheats.getByTestId('cheat-picked')).toHaveText('0 picked');
  expect(unexpected(errors)).toEqual([]);
});

test('hints one location at once and says why it was refused', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => s.use(cheatsAndBlocked()));
  server.on(`POST ${CHEAT}`, {
    status: 409,
    body: JSON.stringify({ message: 'The game server isn\'t running.' }),
  });
  await page.goto('./#/manage');
  const cheats = page.getByTestId('cheats');
  await cheats.getByTestId('cheat-action').click();
  await page.getByRole('option', { name: 'Hint a location' }).click();
  await expect(cheats.getByTestId('cheat-send').getByRole('button')).toBeDisabled();
  await cheats.getByTestId('cheat-slot').click();
  await page.getByRole('option', { name: 'Alice', exact: true }).click();
  await cheats.getByTestId('cheat-value').click();
  await page.getByRole('option', { name: 'Greenpath Map' }).click();
  await cheats.getByTestId('cheat-send').getByRole('button').click();
  await expect(cheats.getByTestId('cheat-outcome')).toHaveText('The game server isn\'t running.');
  await expect(cheats.getByTestId('cheat-confirm')).toHaveCount(0);
  expect(server.bodies(`POST ${CHEAT}`)).toEqual([
    { action: 'hint_location', slot: 'Alice', value: 'Greenpath Map', pick: 'random', detail: 'location', picks: [] },
  ]);
  expect(unexpected(errors)).toEqual([]);
});

test('narrows to the available locations, names a locked slot\'s key, opens a logged cheat', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => s.use(cheatsAndBlocked()));
  await page.goto('./#/manage');
  const cheats = page.getByTestId('cheats');
  await cheats.getByTestId('cheat-action').click();
  await page.getByRole('option', { name: 'Check a location' }).click();
  await cheats.getByTestId('cheat-slot').click();
  await page.getByRole('option', { name: 'Alice', exact: true }).click();
  await expect(cheats.getByTestId('cheat-row')).toHaveCount(4);
  await cheats.getByTestId('cheat-available').click();
  await expect(cheats.getByTestId('cheat-available')).toHaveAttribute('aria-checked', 'true');
  await expect(cheats.getByTestId('cheat-row')).toHaveCount(2);
  await cheats.getByTestId('cheat-all-shown').getByRole('button').click();
  await expect(cheats.getByTestId('cheat-picked')).toHaveText('2 picked');
  await cheats.getByTestId('cheat-none').getByRole('button').click();
  await expect(cheats.getByTestId('cheat-picked')).toHaveText('0 picked');
  // A lock cheat: the locked slot, where its key lies
  await cheats.getByTestId('cheat-action').click();
  await page.getByRole('option', { name: 'Unlock' }).click();
  await cheats.getByTestId('cheat-slot').click();
  await page.getByRole('option', { name: 'Testplayer' }).click();
  await expect(cheats.getByTestId('cheat-key')).toHaveText('Its key is at King\'s Pass (in Alice)');
  // The log: a cheat for several opens below it
  const several = cheats.getByRole('button', { name: /Bob/ }).and(cheats.getByTestId('cheat-log-entry'));
  await several.click();
  await expect(several).toHaveAttribute('aria-expanded', 'true');
  await expect(cheats.getByText('Mantis Village')).toBeVisible();
  expect(server.bodies(`POST ${CHEAT}`)).toEqual([]);
  expect(unexpected(errors)).toEqual([]);
});

test('gives support their own cheats: their path, no release, their spoiler log asked first', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page, (s) => s.use(cheatsAndBlocked()));
  await page.goto('./#/manage/Helprun');
  const cheats = page.getByTestId('support-cheats');
  await expect(cheats).toBeVisible();
  await cheats.getByTestId('cheat-action').click();
  await expect(page.getByRole('option', { name: 'Release' })).toHaveCount(0);
  await expect(page.getByRole('option', { name: 'Give an item' })).toHaveCount(1);
  await page.keyboard.press('Escape');
  expect(server.calls.some((c) => c.method === 'GET' && c.path === '/api/sessions/Helprun/support')).toBe(true);
  // The spoiler log of a running session: asked first, cancel stays
  await page.getByTestId('cheat-spoiler').getByRole('button').click();
  const confirm = page.getByTestId('cheat-spoiler-confirm');
  await expect(confirm).toBeVisible();
  await confirm.getByRole('button', { name: 'Cancel' }).click();
  await expect(confirm).toHaveCount(0);
  await page.getByTestId('cheat-spoiler').getByRole('button').click();
  await page.getByTestId('cheat-spoiler-confirm-yes').getByRole('button').click();
  await expect.poll(() => hash(page.url())).toBe('#/manage/Helprun/spoiler');
  expect(unexpected(errors)).toEqual([]);
});
