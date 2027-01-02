// A session's spoiler log in a real browser against a made-up server: a finished session's at once (its settings
// folded, where every item lies with its search and slot, the playthrough sphere by sphere with its search, slot and
// folding, the paths, the log as text with the server's search and its steps), a running one's only after its warning
// (cancelled: back to its dashboard), back from it without loading the app again, no errors.
import { expect, test } from '@playwright/test';
import { problems, serve, unexpected } from './server.ts';

const hash = (url: string) => new URL(url).hash;

test('shows a finished session’s log at once: its settings and where every item lies', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  await page.goto('./#/Fridayrun/spoiler');
  await expect(page.getByTestId('spoiler')).toBeVisible();
  await expect(page.getByTestId('spoiler-question')).toHaveCount(0);
  // Opened by its link: the top card follows its session too
  await expect(page.getByTestId('hero')).toContainText('checks done');
  await expect(page.getByTestId('spoiler-subtitle')).toContainText('12345678901234567890');
  await expect(page.getByRole('tab')).toHaveText(['Everything', 'Playthrough', 'Paths', 'Text']);
  // The settings: folded, each slot with its options
  const settings = page.getByTestId('spoiler-settings');
  await expect(settings).toContainText('The seed');
  await expect(settings).toContainText('Hollow Knight');
  await expect(settings).not.toContainText('Mother Brain');
  await settings.getByRole('button', { name: /Super Metroid/ }).click();
  await expect(settings).toContainText('Mother Brain');
  // Every placement, then narrowed by the search (a moment after the last key) and by the slot
  const placements = page.getByTestId('placements');
  await expect(placements.getByTestId('step')).toHaveCount(3);
  await expect(placements.getByTestId('step').first()).toContainText('Moon Pearl');
  await expect(placements.getByTestId('step-checked')).toHaveCount(2);
  await page.getByTestId('placements-search').getByRole('textbox').fill('Hook');
  await expect(placements.getByTestId('step')).toHaveCount(1);
  await expect(placements.getByTestId('step')).toContainText('Tower: Top');
  await page.getByTestId('placements-search').getByRole('textbox').fill('');
  await expect(placements.getByTestId('step')).toHaveCount(3);
  await page.getByTestId('placements-search-slot').click();
  await page.getByRole('option', { name: 'Alice' }).click();
  await expect(placements.getByTestId('step')).toHaveCount(2);
  expect(server.calls.some((c) => c.path.endsWith('/spoiler/placements') && c.query.includes('slot=Alice'))).toBe(
    true,
  );
  expect(unexpected(errors)).toEqual([]);
});

test('shows the playthrough sphere by sphere, searched, by slot, folded and unfolded', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/Fridayrun/spoiler');
  await page.getByRole('tab', { name: 'Playthrough' }).click();
  const playthrough = page.getByTestId('playthrough');
  await expect(playthrough.getByTestId('sphere')).toHaveCount(3);
  await expect(playthrough.getByTestId('step')).toHaveCount(0);
  await page.getByTestId('fold-all').click();
  await expect(playthrough.getByTestId('step')).toHaveCount(5);
  await expect(page.getByTestId('fold-all')).toHaveText('Collapse all');
  await page.getByTestId('fold-all').click();
  await expect(playthrough.getByTestId('step')).toHaveCount(0);
  // A search unfolds what it leaves
  await page.getByTestId('playthrough-search').getByRole('textbox').fill('flippers');
  await expect(playthrough.getByTestId('sphere')).toHaveCount(1);
  await expect(playthrough.getByTestId('step')).toHaveCount(1);
  await expect(playthrough.getByTestId('step')).toContainText('Lake: Shore');
  await page.getByTestId('playthrough-search').getByRole('textbox').fill('nothing like it');
  await expect(playthrough).toContainText('No step matches “nothing like it”.');
  await page.getByTestId('playthrough-search').getByRole('textbox').fill('');
  await page.getByTestId('playthrough-search-slot').click();
  await page.getByRole('option', { name: 'Bob' }).click();
  await expect(playthrough.getByTestId('sphere')).not.toHaveCount(0);
  await expect(playthrough.getByTestId('step').first()).toContainText('Bob');
  expect(unexpected(errors)).toEqual([]);
});

test('shows the paths, and the log as text with its search', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/Fridayrun/spoiler');
  await page.getByRole('tab', { name: 'Paths' }).click();
  const paths = page.getByTestId('paths');
  await expect(paths.getByTestId('path')).toHaveCount(2);
  await expect(paths.getByTestId('path-regions')).toHaveCount(0);
  await paths.getByTestId('path').first().click();
  await expect(paths.getByTestId('path-regions')).toHaveText(/Menu\s*Overworld\s*Tower/);
  await page.getByTestId('paths-search').getByRole('textbox').fill('Cave');
  await expect(paths.getByTestId('path')).toHaveCount(1);
  // The log as text: its lines by ranges, the server's search counted, stepped round
  await page.getByRole('tab', { name: 'Text' }).click();
  const log = page.getByTestId('full-log');
  await expect(log.getByTestId('log-text-line').first()).toHaveText('Archipelago (0.6.4) Multiworld for 2 players');
  await page.getByTestId('log-search').getByRole('textbox').fill('Moon');
  await expect(page.getByTestId('finding-count')).toHaveText('1 / 4');
  await expect(log.locator('mark')).not.toHaveCount(0);
  await page.getByTestId('finding-next').click();
  await expect(page.getByTestId('finding-count')).toHaveText('2 / 4');
  await expect(log.getByText('Line 13: Moon')).toBeVisible();
  await page.getByTestId('log-search').getByRole('textbox').press('Shift+Enter');
  await page.getByTestId('log-search').getByRole('textbox').press('Shift+Enter');
  await expect(page.getByTestId('finding-count')).toHaveText('4 / 4');
  await page.getByTestId('log-search').getByRole('textbox').fill('Sun');
  await expect(page.getByTestId('finding-count')).toHaveText('none');
  expect(unexpected(errors)).toEqual([]);
});

test('asks first for a running session’s log, and goes back to its dashboard', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  let loads = 0;
  page.on('request', (request) => {
    if (request.resourceType() === 'document') loads++;
  });
  await page.goto('./#/Testrun/spoiler');
  await expect(page.getByTestId('spoiler-question')).toBeVisible();
  expect(server.calls.some((c) => c.path === '/api/sessions/Testrun/spoiler')).toBe(false);
  await page.getByRole('button', { name: 'Cancel' }).click();
  await expect.poll(() => hash(page.url())).toBe('#/Testrun');
  await page.goBack();
  await expect.poll(() => hash(page.url())).toBe('#/Testrun/spoiler');
  await page.getByTestId('spoiler-show').getByRole('button').click();
  await expect(page.getByTestId('placements').getByTestId('step')).toHaveCount(3);
  // What is checked and what isn't; the slot a World Key opens
  await expect(page.getByTestId('step-checked')).toHaveCount(2);
  await expect(page.getByTestId('step-unchecked')).toHaveCount(1);
  await expect(page.getByTestId('step-opens')).toContainText('Bob');
  // Answered for the tab: back and here again, it doesn't ask
  await page.getByTestId('spoiler-back').click();
  await expect.poll(() => hash(page.url())).toBe('#/Testrun');
  await page.goBack();
  await expect(page.getByTestId('placements')).toBeVisible();
  await expect(page.getByTestId('spoiler-question')).toHaveCount(0);
  expect(loads).toBe(1);
  expect(unexpected(errors)).toEqual([]);
});
