import { defineConfig, devices } from '@playwright/test';

/**
 * The app built and served by `vite preview` at / (as the tracker serves it), in Chromium. The browsers come with
 * `npx playwright install chromium`; the tracker's own headers (its content policy) are checked by the server's
 * tests. No service worker (sw.js) in the tests: the page's requests would go through it, past what page.route
 * answers; install.test.ts allows it where it is the test. Reduced motion (nothing animates, everything is in its
 * place at once: the tests measure places); motion.test.ts turns the motion on and tests it.
 */
export default defineConfig({
  testDir: 'e2e',
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  reporter: process.env.CI ? 'line' : 'list',
  use: {
    baseURL: 'http://localhost:4173/',
    locale: 'en-GB',
    reducedMotion: 'reduce',
    serviceWorkers: 'block',
    trace: 'retain-on-failure',
  },
  projects: [{ name: 'chromium', use: { ...devices['Desktop Chrome'] } }],
  webServer: {
    command: 'npm run build && npm run preview -- --port 4173 --strictPort',
    url: 'http://localhost:4173/',
    reuseExistingServer: !process.env.CI,
    timeout: 180_000,
  },
});
