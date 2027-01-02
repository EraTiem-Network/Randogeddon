// A new session in a real browser against a made-up server: the switch's button opens #/manage/new (marked, no session
// picked; it draws the eye while none runs); the ID suggested, typed as a subdomain allows, a taken one and one the
// server refuses said; YAMLs uploaded (the plain file dialog) and checked, one that isn't a player YAML refused, a game
// without an APWorld waiting (a non-Administrator asked to ask an Administrator); all removed after a question (cancel
// sends nothing); players picked and invited, Hosted asked first, the locks checked again with the YAMLs; the options
// in groups that fold, each with what is set in it; the session generated (its body, the steps, the stage, then the
// sessions asked for again and its page); a refused, a failed (its log, back to the form) and a cancelled generation;
// one running after a reload; an Administrator's seed from elsewhere, refused and taken; no errors.
import { expect, test, type Page } from '@playwright/test';
import { fixture, problems, serve, unexpected, type FakeServer } from './server.ts';
import { adminSections } from './server-admin.ts';
import { newSessionFake, newSessionRoutes, OLDER_CELESTE } from './server-new.ts';

const INSPECT = 'POST /api/sessions/new/inspect';
const CREATE = 'POST /api/sessions';
const CREATION = '/api/sessions/new/creation/friday-chaos';

/** A made-up player YAML (`<name>.yaml`); its game "Missing Game" has no APWorld. */
const yaml = (name: string, game = 'Hollow Knight', text = `name: ${name}\ngame: ${game}\n`) => ({
  name: `${name.toLowerCase()}.yaml`,
  mimeType: 'application/x-yaml',
  buffer: Buffer.from(text),
});

/** The new session's page with the plain file dialog (as Firefox's); [setup] before it opens. */
async function open(page: Page, setup: (server: FakeServer) => void = () => {}): Promise<FakeServer> {
  await page.addInitScript(() => {
    Object.defineProperty(window, 'showOpenFilePicker', { value: undefined, configurable: true });
  });
  const server = await serve(page, (s) => {
    s.manage = fixture('new-overview.json');
    s.use(newSessionRoutes(s));
    setup(s);
  });
  await page.goto('./#/manage/new');
  await expect(page.getByTestId('new-id').getByRole('textbox')).toHaveValue('friday-chaos');
  return server;
}

/** Files picked with a button ([testid]) through the file dialog. */
async function pick(page: Page, testid: string, files: ReturnType<typeof yaml>[]) {
  const chooser = page.waitForEvent('filechooser');
  await page.getByTestId(testid).getByRole('button').click();
  await (await chooser).setFiles(files);
}

/** Alice's and Bob's YAMLs uploaded and checked, each slot played by its own. */
async function filled(page: Page) {
  await pick(page, 'new-add-yamls', [yaml('Alice'), yaml('Bob', 'Celeste')]);
  for (const name of ['Alice', 'Bob']) {
    const slot = page.locator(`[data-testid="new-slot"][data-slot="${name}"]`);
    await slot.getByTestId('slot-picker').click();
    await page.getByRole('option', { name }).click();
    await expect(slot.getByTestId('user-chip')).toHaveText([name]);
  }
}

const generate = (page: Page) => page.getByTestId('new-generate').getByRole('button');

test("the switch's New session opens its page, marked, with no session picked", async ({ page }) => {
  const errors = problems(page);
  await serve(page, (s) => s.use(newSessionRoutes(s)));
  await page.goto('./#/manage');
  const button = page.getByTestId('new-session-button').getByRole('tab');
  await expect(button).toHaveText('New session');
  await expect(button).toHaveAttribute('aria-selected', 'false');
  await expect(page.getByTestId('manage-switch')).toContainText('Testrun');
  await button.click();
  await expect(page).toHaveURL(/#\/manage\/new$/);
  await expect(button).toHaveAttribute('aria-selected', 'true');
  await expect(page.getByTestId('new-session')).toBeVisible();
  await expect(page.getByTestId('manage-switch')).toContainText('pick one…');
  // The switch's pick goes back to a session
  await page.getByTestId('manage-switch').click();
  await page.getByRole('option').filter({ hasText: 'Testrun' }).first().click();
  await expect(page).toHaveURL(/#\/manage\/Testrun$/);
  await expect(page.getByTestId('new-session')).toHaveCount(0);
  expect(unexpected(errors)).toEqual([]);
});

test('draws the eye while no session runs, not on its own page', async ({ page }) => {
  await serve(page, (s) => {
    s.manage = JSON.stringify({ ...JSON.parse(fixture('new-overview.json')), sessions: [] });
    s.use(newSessionRoutes(s));
  });
  await page.goto('./#/manage');
  await expect(page.getByTestId('none-running')).toBeVisible();
  const button = page.getByTestId('new-session-button').getByRole('tab');
  await expect(button).toHaveClass(/attention/);
  // It breathes: still, under reduced motion, for the click
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await button.click();
  await expect(button).not.toHaveClass(/attention/);
});

test("keeps the ID's field beside its label at a phone's width", async ({ page }) => {
  const errors = problems(page);
  await page.setViewportSize({ width: 390, height: 900 });
  await open(page);
  const label = await page.getByTestId('new-id').locator('xpath=..').locator('.label').boundingBox();
  const field = await page.getByTestId('new-id').getByRole('textbox').boundingBox();
  expect(label).not.toBeNull();
  expect(field).not.toBeNull();
  // On one line: the field's middle at the label's, and to its right
  expect(Math.abs(label!.y + label!.height / 2 - (field!.y + field!.height / 2))).toBeLessThan(3);
  expect(field!.x).toBeGreaterThan(label!.x + label!.width);
  expect(field!.x + field!.width).toBeLessThanOrEqual(390);
  expect(unexpected(errors)).toEqual([]);
});

test('suggests an ID, takes it as a subdomain allows and says what is wrong with it', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  await expect(page.getByTestId('new-may-create')).toHaveText('You may create 2 more running sessions.');
  const field = page.getByTestId('new-id').getByRole('textbox');
  await field.fill('Hidden Run');
  await expect(field).toHaveValue('hidden-run');
  await expect(page.getByTestId('new-id-problem')).toHaveText('Taken');
  await field.fill('Nasty word');
  await expect(field).toHaveValue('nasty-word');
  await expect(page.getByTestId('new-id-problem')).toHaveText('Nobody wants that word in an ID.');
  // Asked a moment after the last key, only while its form is fine (a taken one isn't asked about)
  const asked = server.calls.filter((c) => c.path === '/api/sessions/new/id').map((c) => c.query);
  expect(asked).toContain('?id=nasty-word');
  expect(asked).not.toContain('?id=hidden-run');
  expect(asked).not.toContain('?id=nasty');
  await field.fill('friday-chaos');
  await expect(page.getByTestId('new-id-problem')).toHaveCount(0);
  expect(unexpected(errors)).toEqual([]);
});

test('checks the YAMLs as they come, refuses what is no player YAML, waits for a missing APWorld', async ({
  page,
}) => {
  const errors = problems(page);
  const server = await open(page);
  await pick(page, 'new-add-yamls', [yaml('Alice'), yaml('Bob', 'Celeste')]);
  await expect(page.getByTestId('yaml-chip')).toHaveCount(2);
  expect(server.bodies(INSPECT)).toEqual([
    {
      yamls: [
        { fileName: 'alice.yaml', content: 'name: Alice\ngame: Hollow Knight\n' },
        { fileName: 'bob.yaml', content: 'name: Bob\ngame: Celeste\n' },
      ],
      apVersion: '0.6.4',
      locks: false,
    },
  ]);
  await expect(page.getByTestId('new-slot')).toHaveCount(2);
  await expect(page.getByTestId('new-unplayed')).toHaveText(
    'Every slot needs a player or must be hosted: Alice, Bob',
  );
  await expect(generate(page)).toBeDisabled();
  // Not a player YAML: left out, the others checked again without it
  await pick(page, 'new-add-yamls', [yaml('Notes', 'x', 'just some notes\n')]);
  await expect(page.getByTestId('new-refused')).toHaveCount(1);
  await expect(page.getByTestId('yaml-chip')).toHaveCount(2);
  expect((server.bodies(INSPECT).at(-1) as { yamls: unknown[] }).yamls).toHaveLength(2);
  // A game without an APWorld: its YAML waits; a non-Administrator asks an Administrator
  await pick(page, 'new-add-yamls', [yaml('Testplayer', 'Missing Game')]);
  await expect(page.getByTestId('new-missing')).toContainText('Ask an Administrator to upload them.');
  await expect(page.getByTestId('new-slot')).toHaveCount(2);
  expect(unexpected(errors)).toEqual([]);
});

test('removes all YAMLs only after its question, a cancel sends nothing', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  await pick(page, 'new-add-yamls', [yaml('Alice'), yaml('Bob', 'Celeste')]);
  await expect(page.getByTestId('new-slot')).toHaveCount(2);
  const checks = server.bodies(INSPECT).length;
  await page.getByTestId('new-clear-all').getByRole('button').click();
  const question = page.getByTestId('new-remove-confirm');
  await expect(question).toContainText('Remove all 2 YAMLs?');
  await question.getByRole('button', { name: 'Cancel' }).click();
  await expect(page.getByTestId('yaml-chip')).toHaveCount(2);
  await page.getByTestId('new-clear-all').getByRole('button').click();
  await page.getByTestId('new-remove-confirm-yes').getByRole('button').click();
  await expect(page.getByTestId('yaml-chip')).toHaveCount(0);
  await expect(page.getByTestId('new-slot')).toHaveCount(0);
  expect(server.bodies(INSPECT)).toHaveLength(checks);
  // One of them: the other checked again
  await pick(page, 'new-add-yamls', [yaml('Alice'), yaml('Bob', 'Celeste')]);
  await page.getByTestId('yaml-chip').filter({ hasText: 'bob.yaml' }).getByRole('button').click();
  await expect(question).toContainText('Remove bob.yaml?');
  await page.getByTestId('new-remove-confirm-yes').getByRole('button').click();
  await expect(page.getByTestId('yaml-chip')).toHaveText([/alice\.yaml/]);
  await expect
    .poll(() => (server.bodies(INSPECT).at(-1) as { yamls: { fileName: string }[] }).yamls.map((y) => y.fileName))
    .toEqual(['alice.yaml']);
  expect(unexpected(errors)).toEqual([]);
});

test('players picked and invited, Hosted asked first, the locks checked with the YAMLs', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page);
  await filled(page);
  // An address invited from a slot's picker
  const alice = page.locator('[data-testid="new-slot"][data-slot="Alice"]');
  await alice.getByTestId('slot-picker').click();
  await page.locator('[popover]:popover-open').getByRole('textbox').fill('erin@example.org');
  await page.getByRole('button', { name: 'Invite erin@example.org' }).click();
  await expect(alice.getByTestId('user-chip')).toHaveText(['Alice', 'erin@example.org (invited)']);
  expect(server.bodies('POST /api/sessions/new/invite')).toEqual([{ email: 'erin@example.org' }]);
  // Hosted: asked first; cancelled, nothing changes
  const bob = page.locator('[data-testid="new-slot"][data-slot="Bob"]');
  await bob.getByTestId('slot-hosted').locator('label').click();
  const hosted = bob.getByTestId('slot-hosted-confirm');
  await expect(hosted).toContainText('Make this slot hosted?');
  await hosted.getByRole('button', { name: 'Cancel' }).click();
  await expect(bob.getByTestId('user-chip')).toHaveText(['Bob']);
  await bob.getByTestId('slot-hosted').locator('label').click();
  await bob.getByTestId('slot-hosted-confirm-yes').getByRole('button').click();
  await expect(bob.getByTestId('slot-hosted').getByRole('checkbox')).toBeChecked();
  await expect(bob.getByTestId('slot-picker')).toHaveCount(0);
  // The locks: the YAMLs checked again with them, the bar of how many start open
  const checks = server.bodies(INSPECT).length;
  await page.getByTestId('new-locks').locator('label').click();
  await expect.poll(() => server.bodies(INSPECT).length).toBe(checks + 1);
  expect((server.bodies(INSPECT).at(-1) as { locks: boolean }).locks).toBe(true);
  await expect(page.getByTestId('new-open-count')).toHaveText('1 of 2 slots');
  await expect(alice.getByTestId('slot-lock')).toBeVisible();
  expect(unexpected(errors)).toEqual([]);
});

test('the options fold by topic, each with what is set in it', async ({ page }) => {
  const server = await open(page, (s) => (newSessionFake(s).ending = 'running'));
  await filled(page);
  const group = (name: string) => page.getByTestId(`new-group-${name}`);
  const [hints, release, generation] = [group('hints'), group('release'), group('generation')];
  // Folded: nothing of them to set, what is set said
  await expect(page.getByTestId('new-hint-mode')).toHaveCount(0);
  await expect(hints).toContainText('None');
  await expect(release).toContainText('Release auto · Collect auto · Remaining goal');
  await expect(generation).toContainText('Archipelago 0.6.4 · Plando: bosses, connections, texts, items');
  await page.getByTestId('new-group-hints-fold').click();
  // The ways to get hints, each with what it means
  await hints.getByRole('button', { name: 'i', exact: true }).first().hover();
  const ways = page.getByRole('tooltip').filter({ hasText: 'How players get hints' });
  await expect(ways.locator('.name')).toHaveText(['For points', 'Own picks', 'None']);
  await page.getByTestId('new-hint-mode').getByRole('tab', { name: 'Own picks' }).click();
  await page.getByTestId('new-number-hintPicks').getByRole('textbox').fill('3');
  await hints.getByTestId('new-check-autoHints').locator('label').click();
  await expect(hints).toContainText('Own picks · 3 at a time · Automatic hints');
  await page.getByTestId('new-group-release-fold').click();
  await page.getByTestId('new-select-releaseMode').click();
  await page.getByRole('option', { name: 'goal', exact: true }).click();
  await expect(release).toContainText('Release goal');
  // Own picks can't be in a race: said in its group, which stays open
  await page.getByTestId('new-group-generation-fold').click();
  await generation.getByTestId('new-check-race').locator('label').click();
  await expect(page.getByTestId('new-hint-problem')).toContainText('Own picks need the spoiler log');
  await expect(generate(page)).toBeDisabled();
  await page.getByTestId('new-group-hints-fold').click();
  await expect(page.getByTestId('new-hint-problem')).toBeVisible();
  await generation.getByTestId('new-check-race').locator('label').click();
  await expect(page.getByTestId('new-hint-mode')).toHaveCount(0);
  await generate(page).click();
  await expect.poll(() => server.bodies(CREATE).length).toBe(1);
  expect((server.bodies(CREATE)[0] as { options: object }).options).toMatchObject({
    pointHints: false,
    hintPicks: 3,
    autoHints: true,
    releaseMode: 'goal',
    race: false,
  });
});

test('generates, shows how far, then the session', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, (s) => (newSessionFake(s).ending = 'running'));
  await filled(page);
  const version = page.getByTestId('new-game-version');
  await page.getByTestId('new-group-generation-fold').click();
  await expect(version).toHaveText('1.2.0 (newest)');
  await version.click();
  await page.getByRole('option', { name: '1.1.0' }).click();
  await expect(version).toHaveText('1.1.0');
  const release = server.hold(`GET ${CREATION}`);
  await generate(page).click();
  // At once: the form gives way to the generation
  await expect(page.getByTestId('new-generating-id')).toHaveText('friday-chaos');
  await expect(page.getByTestId('new-steps').locator('[data-state="current"]')).toHaveText('1. Check');
  await expect(page.getByTestId('new-id')).toHaveCount(0);
  await expect.poll(() => server.bodies(CREATE).length).toBe(1);
  const sent = server.bodies(CREATE)[0] as {
    id: string;
    yamls: { fileName: string }[];
    worlds: { name: string; userIds: string[]; locked: boolean; random: boolean; hosted: boolean; open: boolean }[];
    options: { pointHints: boolean; autoHints: boolean; openSlots?: number | null };
    apVersion: string;
    versions: Record<string, string>;
  };
  expect(sent.id).toBe('friday-chaos');
  expect(sent.yamls.map((y) => y.fileName)).toEqual(['alice.yaml', 'bob.yaml']);
  expect(sent.worlds.map((w) => [w.name, w.userIds, w.locked, w.random, w.hosted, w.open])).toEqual([
    ['Alice', ['u-alice'], false, false, false, false],
    ['Bob', ['u-bob'], false, false, false, false],
  ]);
  expect([sent.options.pointHints, sent.options.autoHints, sent.options.openSlots ?? null]).toEqual([
    false,
    false,
    null,
  ]);
  expect(sent.apVersion).toBe('0.6.4');
  expect(sent.versions).toEqual({ Celeste: OLDER_CELESTE });
  release();
  await expect(page.getByTestId('new-stage')).toHaveText('Filling the items… 40 %');
  await expect(page.getByTestId('new-liveness')).toContainText('working · 98 % CPU');
  await expect(page.getByTestId('new-log').getByTestId('log-line')).toHaveCount(3);
  newSessionFake(server).ending = 'done';
  // Done: the creation forgotten, the sessions asked for again, the session's page
  await expect(page).toHaveURL(/#\/manage\/friday-chaos$/);
  expect(server.calls.filter((c) => c.method === 'DELETE' && c.path === CREATION)).toHaveLength(1);
  await expect(page.getByTestId('manage-switch')).toContainText('friday-chaos');
  expect(unexpected(errors)).toEqual([]);
});

test("a session made while *General* shows waits in its tab, its reader isn't taken away", async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, (s) => {
    s.me = JSON.stringify({ ...JSON.parse(fixture('me.json')), administrator: true });
    s.use(adminSections());
  });
  await filled(page);
  await generate(page).click();
  await expect(page.getByTestId('new-generating-id')).toHaveText('friday-chaos');
  const lists = () => server.calls.filter((c) => c.path === '/api/manage').length;
  const before = lists();
  await page.getByRole('tab', { name: 'General' }).click();
  // Made: its lines are in the form behind the other tab, the sessions asked for again
  await expect(page.getByTestId('new-created')).toHaveCount(1, { timeout: 15_000 });
  await expect.poll(lists).toBeGreaterThan(before);
  await expect(page).toHaveURL(/#\/manage\/\+general$/);
  await expect(page.getByTestId('admin-users')).toBeVisible();
  await page.getByRole('tab', { name: 'Session Management' }).click();
  await expect(page).toHaveURL(/#\/manage\/friday-chaos$/);
  await expect(page.getByTestId('manage-switch')).toContainText('friday-chaos');
  expect(unexpected(errors)).toEqual([]);
});

test('says why the server refused it, under the form', async ({ page }) => {
  const errors = problems(page);
  await open(page, (s) => {
    newSessionFake(s).createRefused = {
      status: 409,
      body: JSON.stringify({ message: 'Every game server is in use.' }),
    };
  });
  await filled(page);
  await generate(page).click();
  await expect(page.getByTestId('new-error')).toHaveText('Every game server is in use.');
  await expect(generate(page)).toBeEnabled();
  expect(unexpected(errors)).toEqual([]);
});

test('a failed generation keeps its log to read and download, then goes back to the form', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, (s) => (newSessionFake(s).ending = 'failed'));
  await filled(page);
  await generate(page).click();
  await expect(page.getByTestId('new-error')).toContainText('No location left for the Moon Key');
  await expect(page.getByTestId('new-log').getByTestId('log-line')).toHaveCount(3);
  const download = page.waitForEvent('download');
  await page.getByTestId('new-download-log').getByRole('button').click();
  expect((await download).url()).toMatch(/\/api\/sessions\/new\/creation\/friday-chaos\/log\.txt$/);
  await page.getByTestId('new-back').getByRole('button').click();
  await expect(page.getByTestId('new-error')).toHaveCount(0);
  await expect.poll(() => server.calls.filter((c) => c.method === 'DELETE' && c.path === CREATION).length).toBe(1);
  await expect(page.getByTestId('new-slot')).toHaveCount(2);
  expect(unexpected(errors)).toEqual([]);
});

test('cancels a generation and says so', async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, (s) => (newSessionFake(s).ending = 'running'));
  await filled(page);
  await generate(page).click();
  await expect(page.getByTestId('new-stage')).toHaveText('Filling the items… 40 %');
  await page.getByTestId('new-cancel').getByRole('button').click();
  await expect(page.getByTestId('new-cancelled')).toBeVisible();
  // The cancel, then the ended one forgotten
  await expect.poll(() => server.calls.filter((c) => c.method === 'DELETE' && c.path === CREATION).length).toBe(2);
  await expect(page.getByTestId('new-slot')).toHaveCount(2);
  expect(unexpected(errors)).toEqual([]);
});

test('comes back to a generation that runs after a reload', async ({ page }) => {
  const errors = problems(page);
  await serve(page, (s) => {
    s.manage = fixture('new-overview.json');
    s.use(newSessionRoutes(s));
    const fake = newSessionFake(s);
    fake.ending = 'running';
    fake.own = fixture('new-creation.json');
  });
  await page.goto('./#/manage/new');
  await expect(page.getByTestId('new-generating-id')).toHaveText('friday-chaos');
  await expect(page.getByTestId('new-id')).toHaveCount(0);
  await expect(page.getByTestId('new-liveness')).toContainText('working · 98 % CPU');
  await expect(page.getByTestId('new-log').getByTestId('log-line')).toHaveCount(3);
  expect(unexpected(errors)).toEqual([]);
});

test("an Administrator's seed from elsewhere: refused with the gateway's words, then taken", async ({ page }) => {
  const errors = problems(page);
  const server = await open(page, (s) => {
    s.me = JSON.stringify({ ...JSON.parse(fixture('me.json')), administrator: true });
    newSessionFake(s).seedRefused = {
      status: 422,
      body: JSON.stringify({ message: 'Not a seed.', detail: 'No .archipelago file in it' }),
    };
  });
  const seed = {
    name: 'AP_98765432109876543210.zip',
    mimeType: 'application/zip',
    buffer: Buffer.from([0x50, 0x4b, 0x03, 0x04]),
  };
  const chooser = page.waitForEvent('filechooser');
  await page.getByTestId('new-use-seed').getByRole('button').click();
  await (await chooser).setFiles([seed]);
  await expect(page.getByTestId('new-problem')).toHaveText('Not a seed.: No .archipelago file in it');
  expect(server.bodies('POST /api/sessions/new/seed')).toEqual([
    { fileName: seed.name, base64: seed.buffer.toString('base64'), apVersion: '0.6.4' },
  ]);
  newSessionFake(server).seedRefused = null;
  const again = page.waitForEvent('filechooser');
  await page.getByTestId('new-use-seed').getByRole('button').click();
  await (await again).setFiles([seed]);
  await expect(page.getByTestId('new-seed-found')).toBeVisible();
  await expect(page.getByTestId('new-slot')).toHaveCount(2);
  await expect(page.getByTestId('new-add-yamls')).toHaveCount(0);
  await expect(page.getByTestId('new-generate')).toHaveText('Start with this seed');
  // Its chip's ×: forgotten by the gateway too
  await page.getByTestId('yaml-chip').getByRole('button').click();
  await expect.poll(() => server.calls.filter((c) => c.method === 'DELETE').map((c) => c.path)).toEqual([
    '/api/sessions/new/seed/seed-0123456789',
  ]);
  await expect(page.getByTestId('new-use-seed')).toBeVisible();
  expect(unexpected(errors)).toEqual([]);
});

test('a non-Administrator has no seed from elsewhere', async ({ page }) => {
  await open(page);
  await expect(page.getByTestId('new-add-yamls')).toBeVisible();
  await expect(page.getByTestId('new-use-seed')).toHaveCount(0);
});
