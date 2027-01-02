// A slot's Map tab in a real browser against a made-up server (page.route): the pack's map with its squares in their
// states, a place's checks in its note, the filter and the legend's counts, zoom and pan, the three sizes (the panel,
// over the window, full screen), the views' tabs (the pack's logic, mixed, generated), the generated map for a slot
// whose game has no pack, the pack's item grid with its note, a new state of the pack's logic picked up by asking
// again, and the share link's map (generated, without the views' tabs); no errors. The maps' pictures and the item
// sheet are small made-up PNGs (server.ts); made-up people only (Alice, Bob, Testplayer).
import { expect, test, type Page } from '@playwright/test';
import { fixture, problems, serve, unexpected } from './server.ts';

/** Opens slot [slot]'s panel ([game] its game in its row) and its Map tab. */
async function openMap(page: Page, slot: number, game: string) {
  await page.getByTestId(`world-${slot}`).getByText(game, { exact: true }).click();
  const panel = page.getByTestId('player-detail');
  await expect(panel).toBeVisible();
  await panel.getByRole('tab', { name: 'Map', exact: true }).click();
  return panel;
}

const place = (scope: ReturnType<Page['getByTestId']>, name: string) =>
  scope.locator(`[data-testid="map-place"][data-place="${name}"]`);

test('the pack\'s map: its squares in their states, a place\'s checks, the filter and the legend', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/Testrun');
  const panel = await openMap(page, 1, 'Hollow Knight');

  // The pack's logic by default, its first map (the one the pack shows), live
  await expect(panel.getByTestId('map-view-PACK_LOGIC')).toHaveAttribute('aria-selected', 'true');
  await expect(panel.getByTestId('map-line')).toContainText('The pack\'s own logic (PopTracker) · live');
  await expect(panel.getByTestId('map-chip-0')).toContainText('Hallownest');
  await expect(place(panel, 'Stag Station')).toHaveAttribute('data-states', 'AVAILABLE CHECKED');
  await expect(place(panel, 'Crystal Peak Chest')).toHaveAttribute('data-states', 'SEQUENCE_BREAK');
  await expect(place(panel, 'Fungal Wastes Grub')).toHaveAttribute('data-states', 'OPEN');
  await expect(panel.getByTestId('map-place')).toHaveCount(3);

  // A click on a place: its checks in its note
  await place(panel, 'Stag Station').click();
  const note = panel.getByTestId('place-note');
  await expect(note).toContainText('Greenpath');
  await expect(note.getByTestId('check-line')).toHaveCount(2);
  await expect(note.locator('[data-testid="check-line"][data-state="AVAILABLE"]')).toContainText('Greenpath Stag');
  await expect(note.locator('[data-testid="check-line"][data-state="CHECKED"]')).toContainText(
    'Mantis Village Chest',
  );

  // The legend: this map's counts
  const legend = panel.getByTestId('map-legend');
  await expect(legend.getByTestId('legend-item')).toHaveCount(4);
  await expect(legend.getByTestId('legend-item').filter({ hasText: 'Checked' })).toContainText('1');
  await expect(legend.getByTestId('legend-item').filter({ hasText: 'Sequence break' })).toContainText('1');

  // The filter: the places with an available check only, then all again
  const filter = panel.getByTestId('map-filter');
  await filter.getByRole('tab').nth(2).click();
  await expect(panel.getByTestId('map-place')).toHaveCount(1);
  await expect(place(panel, 'Stag Station')).toBeVisible();
  await filter.getByRole('tab').nth(0).click();
  await expect(panel.getByTestId('map-place')).toHaveCount(3);

  // The other map: the pack's other place, the check it only shows
  await panel.getByTestId('map-chip-1').click();
  await expect(place(panel, 'King\'s Pass Geo')).toHaveAttribute('data-states', 'INSPECT');

  // The checks on no map, folded
  await panel.getByTestId('unplaced').click();
  await expect(panel.getByTestId('unplaced-list')).toContainText('Dirtmouth Elderbug');
  expect(unexpected(errors)).toEqual([]);
});

test('the pack\'s map zooms and moves', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/Testrun');
  const panel = await openMap(page, 1, 'Hollow Knight');
  const frame = panel.getByTestId('map-image-frame');
  await expect(place(panel, 'Stag Station')).toBeVisible();
  const fitted = Number(await frame.getAttribute('data-scale'));
  expect(fitted).toBeGreaterThan(0);

  await panel.getByTestId('map-zoom-in').click();
  await expect.poll(async () => Number(await frame.getAttribute('data-scale'))).toBeGreaterThan(fitted);

  // Dragged up: the picture follows (zoomed once it is as wide as the frame, taller than it: kept inside it, it
  // moves up and down only)
  const y = Number(await frame.getAttribute('data-y'));
  const box = (await frame.boundingBox())!;
  await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2 - 40, { steps: 5 });
  await page.mouse.up();
  await expect.poll(async () => Number(await frame.getAttribute('data-y'))).toBeLessThan(y);

  // The wheel zooms in too; the whole map again
  const zoomed = Number(await frame.getAttribute('data-scale'));
  await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
  await page.mouse.wheel(0, -300);
  await expect.poll(async () => Number(await frame.getAttribute('data-scale'))).toBeGreaterThan(zoomed);
  await panel.getByTestId('map-fit').click();
  await expect.poll(async () => Number(await frame.getAttribute('data-scale'))).toBeCloseTo(fitted, 3);
  expect(unexpected(errors)).toEqual([]);
});

test('the map\'s three sizes: the panel, over the window, full screen, and back', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/Testrun');
  const panel = await openMap(page, 1, 'Hollow Knight');
  await expect(panel.getByTestId('slot-map')).toHaveAttribute('data-size', 'PANEL');

  await panel.getByTestId('map-larger').click();
  const window = page.getByTestId('map-window');
  await expect(window).toBeVisible();
  await expect(window).toContainText('Alice');
  await expect(window.getByTestId('slot-map')).toHaveAttribute('data-size', 'WINDOW');
  await expect(place(window, 'Stag Station')).toBeVisible();
  // Over the window the item grid beside (or below) the map, and its button
  await expect(window.getByTestId('item-grid')).toBeVisible();
  await window.getByTestId('map-items').click();
  await expect(window.getByTestId('item-grid')).toHaveCount(0);
  await window.getByTestId('map-items').click();
  await expect(window.getByTestId('item-grid')).toBeVisible();

  await window.getByTestId('map-larger').click();
  await expect(window.getByTestId('slot-map')).toHaveAttribute('data-size', 'FULL_SCREEN');
  await window.getByTestId('map-smaller').click();
  await expect(window.getByTestId('slot-map')).toHaveAttribute('data-size', 'WINDOW');
  await window.getByTestId('map-smaller').click();
  await expect(window).toBeHidden();

  // Escape takes it back to the panel, which stays open
  await panel.getByTestId('map-larger').click();
  await expect(window).toBeVisible();
  await page.keyboard.press('Escape');
  await expect(window).toBeHidden();
  await expect(panel).toBeVisible();
  expect(unexpected(errors)).toEqual([]);
});

test('the views\' tabs: mixed by the session\'s logic, generated, the pack\'s logic again', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/Testrun');
  const panel = await openMap(page, 1, 'Hollow Knight');
  await expect(panel.getByTestId('item-grid')).toBeVisible();

  await panel.getByTestId('map-view-MIXED').click();
  await expect(panel.getByTestId('map-line')).toContainText('The game\'s map, coloured by the session\'s logic');
  // By the session's logic: Greenpath Stag available, the Grub and the Chest open
  await expect(place(panel, 'Stag Station')).toHaveAttribute('data-states', 'AVAILABLE CHECKED');
  await expect(place(panel, 'Crystal Peak Chest')).toHaveAttribute('data-states', 'OPEN');

  await panel.getByTestId('map-view-GENERATED').click();
  await expect(panel.getByTestId('map-line')).toContainText('Made from the session\'s logic');
  await expect(panel.getByTestId('world-map')).toBeVisible();
  await expect(panel.getByTestId('pack-picture')).toHaveCount(0);
  await expect(panel.getByTestId('item-grid')).toHaveCount(0);

  // Kept after a reload, then back
  await page.reload();
  const again = await openMap(page, 1, 'Hollow Knight');
  await expect(again.getByTestId('map-view-GENERATED')).toHaveAttribute('aria-selected', 'true');
  await again.getByTestId('map-view-PACK_LOGIC').click();
  await expect(place(again, 'Stag Station')).toBeVisible();
  expect(unexpected(errors)).toEqual([]);
});

test('a slot whose game has no pack: the generated map alone, its regions and their notes', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  await page.goto('./#/Testrun');
  const panel = await openMap(page, 3, 'Super Metroid');
  const world = panel.getByTestId('world-map');
  await expect(world).toBeVisible();
  // No views to choose: the generated map is all there is
  await expect(panel.getByTestId('map-view-PACK_LOGIC')).toHaveCount(0);
  await expect(panel.getByTestId('map-line')).toContainText('Made from the session\'s logic');
  for (const name of ['King\'s Pass', 'Greenpath', 'Fungal Wastes', 'Crystal Peak']) {
    await expect(world.locator(`[data-testid="world-node"][data-name="${name}"]`).first()).toBeVisible();
  }
  await expect(panel.getByTestId('map-legend').getByTestId('legend-item').first()).toBeVisible();

  // A region's note: its checks
  const region = (await world.locator('[data-testid="world-node"][data-name="Greenpath"]').first().boundingBox())!;
  await page.mouse.move(region.x + region.width / 2, region.y + region.height / 2);
  await page.mouse.move(region.x + region.width / 2 + 1, region.y + region.height / 2);
  await expect(panel.getByTestId('world-note')).toContainText('Greenpath');
  // Its name is text to mark; a press beside it lets go
  const name = world.locator('[data-testid="world-node"][data-name="Greenpath"] .name').first();
  await name.dblclick({ position: { x: 20, y: 6 } });
  expect(await page.evaluate(() => getSelection()!.toString().trim())).toBe('Greenpath');
  await page.mouse.click(region.x + 4, region.y + region.height + 6);
  expect(await page.evaluate(() => getSelection()!.toString())).toBe('');
  // The pack's logic is never asked for
  expect(server.calls.filter((c) => c.path.includes('/pack/logic'))).toEqual([]);
  expect(unexpected(errors)).toEqual([]);
});

test('the pack\'s item grid: its items as PopTracker has them, a note, its two layouts', async ({ page }) => {
  const errors = problems(page);
  await serve(page);
  await page.goto('./#/Testrun');
  const panel = await openMap(page, 1, 'Hollow Knight');
  const grid = panel.getByTestId('item-grid');
  await expect(grid).toBeVisible();
  const cells = grid.getByTestId('item-cells').first();
  await expect(cells).toBeVisible();
  const box = (await cells.boundingBox())!;
  expect(box.width).toBeGreaterThan(0);

  // The first cell (the cloak), then the second (the geo with its count)
  await cells.hover({ position: { x: box.width * 0.25, y: box.height / 2 } });
  await expect(page.getByTestId('item-note')).toContainText('Mothwing Cloak');
  await cells.hover({ position: { x: box.width * 0.75, y: box.height / 2 } });
  await expect(page.getByTestId('item-note')).toContainText('Geo');
  await expect(page.getByTestId('item-note')).toContainText('3 of 999');

  // The pack's whole layout: its tabs
  await grid.getByRole('tab', { name: 'All', exact: true }).click();
  await expect(grid.getByTestId('item-tab')).toHaveCount(2);
  await grid.getByTestId('item-tab').nth(1).click();
  await expect(grid.getByTestId('item-tab').nth(1)).toHaveAttribute('aria-selected', 'true');
  await grid.getByRole('tab', { name: 'Compact', exact: true }).click();
  await expect(grid.getByTestId('item-tab')).toHaveCount(0);
  expect(unexpected(errors)).toEqual([]);
});

test('the pack\'s logic is asked for again and a new state is picked up', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  await page.goto('./#/Testrun');
  const panel = await openMap(page, 1, 'Hollow Knight');
  await expect(place(panel, 'Fungal Wastes Grub')).toHaveAttribute('data-states', 'OPEN');
  // With the item grid's states while it shows
  const logic = server.calls.filter((c) => c.path === '/api/sessions/Testrun/player/1/pack/logic');
  expect(logic.length).toBeGreaterThan(0);
  expect(logic.every((c) => c.query === '?items=true')).toBe(true);

  server.packLogic = fixture('pack-logic-2.json');
  await expect(place(panel, 'Fungal Wastes Grub')).toHaveAttribute('data-states', 'AVAILABLE', { timeout: 10_000 });

  // The panel closed: no more asking
  await page.keyboard.press('Escape');
  await expect(panel).toBeHidden();
  const asked = server.calls.filter((c) => c.path.endsWith('/pack/logic')).length;
  await page.waitForTimeout(3_500);
  expect(server.calls.filter((c) => c.path.endsWith('/pack/logic')).length).toBe(asked);
  expect(unexpected(errors)).toEqual([]);
});
