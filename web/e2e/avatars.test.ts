// The avatars in a real browser against a made-up server: one's own picked, cropped (dragged, zoomed, by the keys),
// uploaded as a square, refused, removed; not offered or switched off; everyone's on the dashboard, on a share link's
// page through its link, and the initial where a picture doesn't load; an Administrator's removal and block. The
// pictures are made by code.
import { expect, type Page, test } from '@playwright/test';
import { adminSections } from './server-admin.ts';
import {
  avatarAnswer,
  AVATARS,
  DASHBOARD_SUMMARY,
  fixture,
  png,
  problems,
  serve,
  unexpected,
  withAvatars,
} from './server.ts';

const UPLOAD = 'POST /api/account/avatar';

/** A picture 600 by 400: a red left, a green middle, a blue right. */
const STRIPES = png(600, 400, (x) => (x < 200 ? [220, 40, 40] : x < 400 ? [40, 180, 70] : [50, 80, 220]));

async function pick(page: Page, buffer: Buffer = STRIPES, name = 'me.png') {
  await page.getByTestId('avatar-file').setInputFiles({ name, mimeType: 'image/png', buffer });
}

/** Where the cropped square lies: its middle and its side, in the picture's pixels. */
async function crop(page: Page): Promise<number[]> {
  return (await page.getByTestId('avatar-stage').getAttribute('data-crop'))!.split(',').map(Number);
}

/** The colour in the middle of a sent picture, as the browser reads it, and its size. */
function sent(page: Page, base64: string) {
  return page.evaluate(async (data) => {
    const bytes = Uint8Array.from(atob(data), (c) => c.charCodeAt(0));
    const bitmap = await createImageBitmap(new Blob([bytes]));
    const canvas = document.createElement('canvas');
    canvas.width = canvas.height = 1;
    const context = canvas.getContext('2d')!;
    context.drawImage(bitmap, bitmap.width / 2, bitmap.height / 2, 1, 1, 0, 0, 1, 1);
    return { size: [bitmap.width, bitmap.height], colour: [...context.getImageData(0, 0, 1, 1).data] };
  }, base64);
}

test('a picture is cropped, uploaded as a square and shows; then it is removed', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  await page.goto('./#/settings');
  const own = page.getByTestId('avatar');
  await expect(own).toContainText('A');
  await expect(own.getByTestId('avatar-remove')).toHaveCount(0);
  await pick(page);
  await expect(page.getByTestId('avatar-cropper')).toBeVisible();
  // The largest square in the middle; dragged to the right end
  expect(await crop(page)).toEqual([300, 200, 400]);
  const stage = page.getByTestId('avatar-stage');
  await stage.hover();
  const box = (await stage.boundingBox())!;
  await page.mouse.move(box.x + box.width - 20, box.y + 100);
  await page.mouse.down();
  await page.mouse.move(box.x + 10, box.y + 100, { steps: 5 });
  await page.mouse.up();
  await expect.poll(() => crop(page)).toEqual([400, 200, 400]);
  // Closer by the wheel, the slider and the keys, moved by the arrows: always inside the picture
  await stage.hover();
  await page.mouse.wheel(0, -300);
  await expect.poll(async () => (await crop(page))[2]).toBeLessThan(400);
  const wheeled = (await crop(page))[2]!;
  await page.getByTestId('avatar-zoom').press('End');
  expect((await crop(page))[2]).toBe(50);
  await stage.press('-');
  expect((await crop(page))[2]).toBeGreaterThan(50);
  expect((await crop(page))[2]).toBeLessThan(wheeled);
  for (let i = 0; i < 120; i++) await stage.press('ArrowRight');
  const [x, , side] = await crop(page);
  expect(Math.abs(x! + side! / 2 - 600)).toBeLessThanOrEqual(1);
  const release = server.hold(UPLOAD);
  await page.getByTestId('avatar-save').getByRole('button').click();
  await expect(page.getByTestId('avatar-save').getByRole('button', { name: 'Checking…' })).toBeDisabled();
  release();
  await expect(page.getByTestId('avatar-cropper')).toHaveCount(0);
  await expect(page.getByTestId('avatar-said')).toHaveText('Saved: everyone sees your new avatar.');
  const [body] = server.bodies(UPLOAD) as { base64: string }[];
  const { size, colour } = await sent(page, body!.base64);
  expect(size).toEqual([512, 512]);
  expect(colour[2]).toBeGreaterThan(180);
  expect(colour[0]).toBeLessThan(90);
  // Here and on the top card's button
  await expect(own.getByTestId('avatar-picture')).toHaveAttribute('src', `api/avatars/${AVATARS.alice}`);
  await expect(page.getByTestId('hero-settings').getByTestId('avatar-picture')).toBeVisible();
  await own.getByTestId('avatar-remove').getByRole('button').click();
  await expect(page.getByTestId('avatar-said')).toHaveText('Removed: your initial shows again.');
  await expect(page.getByTestId('avatar-picture')).toHaveCount(0);
  expect(server.bodies('DELETE /api/account/avatar')).toHaveLength(1);
  expect(unexpected(errors)).toEqual([]);
});

test('two fingers zoom it', async ({ page }) => {
  await serve(page);
  await page.goto('./#/settings');
  await pick(page);
  const stage = page.getByTestId('avatar-stage');
  await expect(stage).toBeVisible();
  await stage.evaluate((canvas) => {
    const { left, top, width } = canvas.getBoundingClientRect();
    canvas.setPointerCapture = () => {};
    const send = (type: string, pointerId: number, x: number) => {
      const at = { clientX: left + x * width, clientY: top + width / 2 };
      canvas.dispatchEvent(new PointerEvent(type, { ...at, pointerId, button: 0, bubbles: true }));
    };
    send('pointerdown', 1, 0.4);
    send('pointerdown', 2, 0.6);
    send('pointermove', 1, 0.3);
    send('pointermove', 2, 0.7);
    send('pointerup', 1, 0.3);
    send('pointerup', 2, 0.7);
  });
  // Twice as far apart: half the square, still in the middle
  await expect.poll(() => crop(page)).toEqual([300, 200, 200]);
});

test('a refused picture says why, and another one can be taken; an unreadable file too', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  const refusal = { message: 'x', code: 'AVATAR_REFUSED', args: { reasons: 'violence,hate' } };
  server.on(UPLOAD, { status: 422, body: JSON.stringify(refusal) });
  await page.goto('./#/settings');
  await pick(page, Buffer.from('<svg xmlns="http://www.w3.org/2000/svg"/>'), 'me.svg.png');
  await expect(page.getByTestId('avatar-said')).toHaveText("This picture can't be read: choose another one.");
  await pick(page);
  await page.getByTestId('avatar-save').getByRole('button').click();
  const problem = page.getByTestId('avatar-problem');
  await expect(problem).toHaveText(
    "This picture can't be your avatar (it may show violence and hate symbols). Please choose another one",
  );
  server.on(UPLOAD, { status: 503, body: JSON.stringify({ message: 'x', code: 'AVATAR_CHECK_FAILED' }) });
  await page.getByTestId('avatar-save').getByRole('button').click();
  await expect(problem).toHaveText("The picture can't be checked right now: try again later");
  // Another picture instead starts anew
  await pick(page, png(100, 300, () => [0, 0, 0]));
  await expect(problem).toHaveCount(0);
  expect(await crop(page)).toEqual([50, 150, 100]);
  await page.getByRole('button', { name: 'Cancel' }).click();
  await expect(page.getByTestId('avatar')).toContainText('A');
  expect(unexpected(errors)).toEqual([]);
});

test('no upload where the server has none, or an Administrator switched it off', async ({ page }) => {
  const server = await serve(page);
  const account = JSON.parse(server.account) as Record<string, unknown>;
  server.account = JSON.stringify({ ...account, avatarUpload: 'off' });
  await page.goto('./#/settings');
  await expect(page.getByTestId('email')).toBeVisible();
  await expect(page.getByTestId('avatar')).toHaveCount(0);
  // The one from before can still be taken away
  server.account = JSON.stringify({ ...account, avatarUpload: 'off', avatar: AVATARS.alice });
  await page.reload();
  await expect(page.getByTestId('avatar-remove')).toBeVisible();
  await expect(page.getByTestId('avatar-pick')).toHaveCount(0);
  server.account = JSON.stringify({ ...account, avatarUpload: 'blocked' });
  await page.reload();
  await expect(page.getByTestId('avatar')).toContainText('An Administrator has switched avatars off');
  await expect(page.getByTestId('avatar-pick')).toHaveCount(0);
});

test('the players show theirs; one that does not load is the initial', async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  const gone = 'c0'.repeat(16);
  server.summary = withAvatars(DASHBOARD_SUMMARY, { Alice: AVATARS.alice, Bob: AVATARS.bob, Testplayer: gone });
  server.watchers = server.watchers.map((one) => (one.name === 'Bob' ? { ...one, avatar: AVATARS.bob } : one));
  await page.goto('./#/Testrun');
  const picture = page.getByTestId('person-Alice').getByTestId('avatar-picture');
  await expect(picture).toHaveAttribute('src', `api/avatars/${AVATARS.alice}`);
  await expect(picture).toHaveAttribute('alt', '');
  await expect.poll(() => picture.evaluate((img: HTMLImageElement) => img.naturalWidth)).toBe(256);
  await expect(page.getByTestId('person-Testplayer').getByTestId('avatar-picture')).toHaveCount(0);
  await expect(page.getByTestId('person-Testplayer').locator('.avatar').first()).toHaveText('T');
  await page.getByTestId('person-Bob').getByText('Bob', { exact: true }).first().click();
  await expect(page.getByRole('dialog').getByTestId('avatar-picture')).toBeVisible();
  expect(unexpected(errors)).toEqual([]);
});

test("a share link's page has them through its link", async ({ page }) => {
  const token = 'Testtoken-0123456789';
  const asked: string[] = [];
  const summary = withAvatars(fixture('summary.json'), { Bob: AVATARS.bob });
  await page.route('**/api/**', async (route) => {
    const path = new URL(route.request().url()).pathname;
    const avatar = avatarAnswer(path);
    if (avatar) {
      asked.push(path);
      return route.fulfill(avatar);
    }
    if (path.endsWith('/state')) return route.fulfill({ status: 200, contentType: 'application/json', body: summary });
    return route.fulfill({ status: 404, contentType: 'application/json', body: '{}' });
  });
  await page.goto(`./#/watch/${token}`);
  await expect(page.getByTestId('person-Bob').getByTestId('avatar-picture')).toBeVisible();
  await expect.poll(() => new Set(asked)).toEqual(new Set([`/api/watch/${token}/avatars/${AVATARS.bob}`]));
});

test("an Administrator removes an account's avatar and switches its uploads off and on", async ({ page }) => {
  const errors = problems(page);
  const server = await serve(page);
  server.me = JSON.stringify({ ...JSON.parse(server.me), administrator: true });
  server.use(adminSections());
  await page.goto('./#/manage/+general');
  const bob = page.getByTestId('admin-user').filter({ hasText: 'Bob' });
  await expect(bob.getByTestId('avatar-picture')).toBeVisible();
  await bob.click();
  const panel = page.getByTestId('admin-user-panel');
  await panel.getByTestId('admin-avatar-remove').getByRole('button').click();
  await expect(panel.getByTestId('admin-user-said')).toHaveText("Bob's avatar is removed.");
  await expect(page.getByTestId('avatar-picture')).toHaveCount(0);
  await expect(panel.getByTestId('admin-avatar-remove')).toHaveCount(0);
  await panel.getByTestId('admin-avatar-block').getByRole('button', { name: 'No more avatars' }).click();
  await expect(panel.getByTestId('admin-user-said')).toHaveText("Bob can't upload avatars any more.");
  const since = panel.getByTestId('admin-user-fact').filter({ hasText: 'uploads switched off since' });
  await expect(since).toContainText('Alice');
  expect(server.bodies('DELETE /api/admin/users/u-bob/avatar')).toHaveLength(1);
  await panel.getByTestId('admin-avatar-block').getByRole('button', { name: 'Allow avatars again' }).click();
  await expect(panel.getByTestId('admin-user-said')).toHaveText('Bob can upload an avatar again.');
  expect(server.bodies('POST /api/admin/users/u-bob/avatar-block')).toHaveLength(1);
  expect(server.bodies('DELETE /api/admin/users/u-bob/avatar-block')).toHaveLength(1);
  expect(unexpected(errors)).toEqual([]);
});
