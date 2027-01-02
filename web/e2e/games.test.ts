// The games' pages in a real browser against a made-up server: the list and its search, a game's guides, options, YAML
// and links, an Administrator's own links, the server away; no errors.
import { readFileSync } from 'node:fs';
import { expect, test } from '@playwright/test';
import { fixture, problems, serve, unexpected } from './server.ts';

const administrator = JSON.stringify({ ...JSON.parse(fixture('me.json')), administrator: true });

test('the games from the top card, found by name, one opened and back', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/settings');
  await page.getByTestId('hero-games').click();
  await expect(page).toHaveURL(/#\/games$/);
  await expect(page.getByTestId('game-card')).toHaveCount(3);
  await expect(page.getByTestId('games')).toContainText('3 games with Archipelago 0.6.8');
  // Only the one the server lacks the ROM of
  await expect(page.getByTestId('game-card').filter({ hasText: 'ROM missing' })).toContainText('Meadow Quest');
  await page.getByTestId('games-how-to').click();
  await expect(page.getByText('Make your YAML')).toBeVisible();
  await page.getByRole('textbox', { name: 'Search a game…' }).fill('hollow');
  await expect(page.getByTestId('game-card')).toHaveCount(1);
  await page.getByRole('button', { name: 'Hollow Knight' }).click();
  await expect(page).toHaveURL(/#\/games\/Hollow%20Knight$/);
  await expect(page.getByTestId('game-page')).toContainText('Version 1.2.0 · Archipelago 0.6.8');
  // Back to what was searched
  await page.getByTestId('game-back').click();
  await expect(page.getByTestId('game-card')).toHaveCount(1);
  await page.goBack();
  await expect(page.getByRole('heading', { name: 'Hollow Knight', level: 1 })).toBeVisible();
  expect(unexpected(errors)).toEqual([]);
});

test("a game's guides: drawn from its Markdown, no HTML of theirs, in another language", async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/games/Hollow%20Knight');
  const text = page.getByTestId('guide-text').filter({ visible: true });
  await expect(text.getByRole('listitem')).toHaveText(['Charms', 'Relics']);
  // An APWorld's page links to nothing at archipelago.gg
  await expect(text.getByRole('link')).toHaveText(['the site']);
  await expect(text.getByRole('link')).toHaveAttribute('rel', 'noreferrer');
  await page.getByRole('tab', { name: 'Setup' }).click();
  await expect(page).toHaveURL(/Hollow%20Knight\/guide$/);
  await expect(text.getByRole('heading', { name: 'Setup' })).toBeVisible();
  await expect(text).toContainText('mod <script>alert(1)</script>');
  await expect(text.locator('script')).toHaveCount(0);
  await expect(text.getByRole('cell')).toHaveText(['F1', 'Help']);
  await expect(text.getByText('Done.')).not.toBeInViewport();
  await text.getByRole('button', { name: 'the end' }).click();
  await expect(text.getByText('Done.')).toBeInViewport();
  await expect(page).toHaveURL(/Hollow%20Knight\/guide$/);
  await page.getByTestId('game-document').click();
  await page.getByRole('option', { name: 'Einrichtung · German' }).click();
  await expect(text).toContainText('Installiere die Mod.');
  expect(unexpected(errors)).toEqual([]);
});

test("a game's options by groups, and its YAML with a preset, saved", async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/games/Hollow%20Knight/options');
  await expect(page.getByTestId('game-option')).toHaveCount(2);
  await page.getByRole('button', { name: /^Harvest/ }).click();
  await expect(page.getByTestId('game-option')).toHaveCount(4);
  await page.getByRole('textbox', { name: 'Search an option…' }).fill('flowers');
  await expect(page.getByTestId('game-option')).toHaveCount(1);
  await expect(page.getByTestId('game-option')).toContainText('1 to 50 · few = 5 · Default: 10');
  await page.getByRole('tab', { name: 'YAML' }).click();
  await expect(page.getByTestId('game-yaml')).toHaveText('game: Meadow Quest');
  await page.getByTestId('game-preset').click();
  await page.getByRole('option', { name: 'Short' }).click();
  const saved = page.waitForEvent('download');
  await page.getByRole('button', { name: 'Download', exact: true }).click();
  const file = await saved;
  expect(file.suggestedFilename()).toBe('Hollow Knight - Short.yaml');
  expect(readFileSync(await file.path(), 'utf8')).toBe('# Short\ngame: Meadow Quest\n');
  expect(unexpected(errors)).toEqual([]);
});

test('an Administrator adds and removes links; nobody else can', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  await page.goto('./#/games/Hollow%20Knight');
  const links = page.getByTestId('game-links');
  await expect(links.getByRole('link')).toHaveText(['Report a bug', 'Wiki']);
  await expect(links.getByRole('button', { name: 'Download the APWorld' })).toBeVisible();
  await expect(links.getByRole('button', { name: 'Edit links' })).toHaveCount(0);
  server.me = administrator;
  await page.reload();
  await links.getByRole('button', { name: 'Edit links' }).click();
  await links.getByRole('button', { name: 'Remove this link' }).click();
  await links.getByRole('button', { name: 'Add a link' }).click();
  await links.getByRole('textbox', { name: 'Title' }).fill('Forum');
  await links.getByRole('textbox', { name: 'https://…' }).fill('example.org');
  await expect(links.getByRole('button', { name: 'Save' })).toBeDisabled();
  await links.getByRole('textbox', { name: 'https://…' }).fill('https://example.org/forum');
  await links.getByRole('button', { name: 'Save' }).click();
  await expect(links.getByRole('link')).toHaveText(['Report a bug', 'Forum']);
  expect(server.calls.find(({ path }) => path === '/api/admin/games/links')).toMatchObject({
    method: 'PUT',
    body: { game: 'Hollow Knight', links: [{ title: 'Forum', url: 'https://example.org/forum' }] },
  });
  expect(unexpected(errors)).toEqual([]);
});

test('an unknown game, and the gateway away, are said; asked again on a click', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  await page.goto('./#/games/Nothing');
  await expect(page.getByRole('alert')).toContainText('no such game');
  let away = true;
  server.on('GET /api/games', () =>
    away
      ? { status: 503, body: JSON.stringify({ message: 'x', code: 'GATEWAY_UNREACHABLE' }) }
      : { status: 200, body: fixture('games.json') },
  );
  await page.getByTestId('game-back').click();
  await expect(page.getByRole('alert')).toBeVisible();
  away = false;
  await page.getByRole('button', { name: 'Try again' }).click();
  await expect(page.getByTestId('game-card')).toHaveCount(3);
  expect(unexpected(errors)).toEqual([]);
});
