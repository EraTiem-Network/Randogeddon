import { defineConfig, devices } from '@playwright/test';

/**
 * The new app built and served by `vite preview` at /next/ (as the tracker serves it), in Chromium. The browsers come
 * with `npx playwright install chromium`; the tracker's own headers (its content policy) are checked by the server's
 * tests.
 */
export default defineConfig({
  testDir: 'e2e',
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  reporter: process.env.CI ? 'line' : 'list',
  use: {
    baseURL: 'http://localhost:4173/next/',
    locale: 'en-GB',
    trace: 'retain-on-failure',
  },
  projects: [{ name: 'chromium', use: { ...devices['Desktop Chrome'] } }],
  webServer: {
    command: 'npm run build && npm run preview -- --port 4173 --strictPort',
    url: 'http://localhost:4173/next/',
    reuseExistingServer: !process.env.CI,
    timeout: 180_000,
  },
});
