import { readFileSync } from 'node:fs';
import adapter from '@sveltejs/adapter-static';
import { sveltekit } from '@sveltejs/kit/vite';
import { vitePreprocess } from '@sveltejs/vite-plugin-svelte';
import { defineConfig } from 'vitest/config';

export default defineConfig({
  // This build's version, the server's (elixir/VERSION)
  define: { __APP_VERSION__: JSON.stringify(readFileSync('../elixir/VERSION', 'utf8').trim()) },
  plugins: [
    /*
     * The web app: static files the tracker serves at `/` (since 0.25.10, in the old app's place; `/next/` leads
     * there). Hash routes (`/#/kit`), as the old app's `#/...` links, so the links the server writes into mails stay
     * valid; one index.html, no server of its own.
     */
    sveltekit({
      preprocess: vitePreprocess(),
      adapter: adapter({ pages: 'build', assets: 'build', fallback: 'index.html', strict: true }),
      paths: { base: '' },
      router: { type: 'hash' },
      // No asking for a new build by the hour (SvelteKit 3's default): it still asks when the tab comes back
      version: { pollInterval: 0 },
    }),
  ],
  build: {
    // Every asset a file of its own: the page's content policy allows no `data:` URLs (Vite inlines small ones)
    assetsInlineLimit: 0,
  },
  server: {
    // `@randogeddon/shared` is a link to the Gradle build's output (`npm install` from `file:`)
    fs: { allow: ['../shared-js/build/web'] },
  },
  test: {
    include: ['src/**/*.test.ts'],
    environment: 'node',
  },
});
