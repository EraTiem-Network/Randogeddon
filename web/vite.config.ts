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
     * The web app: static files the tracker serves at `/` (`/next/` leads there). Hash routes (`/#/kit`), the form of
     * the links the server writes into mails; one index.html, no server of its own.
     */
    sveltekit({
      preprocess: vitePreprocess(),
      adapter: adapter({ pages: 'build', assets: 'build', fallback: 'index.html', strict: true }),
      paths: { base: '' },
      router: { type: 'hash' },
      // No asking for a new build by the hour (SvelteKit 3's default): it still asks when the tab comes back
      version: { pollInterval: 0 },
    }),
    {
      // `vite preview`, so the browser tests: under the tracker's policy for styles
      name: 'page-styles',
      configurePreviewServer({ middlewares }) {
        const headers = readFileSync(
          '../elixir/apps/tracker/lib/randogeddon/tracker/security_headers.ex',
          'utf8',
        );
        const styles = /@page_styles "([^"]*)"/.exec(headers)![1]!;
        middlewares.use((_request, response, next) => {
          response.setHeader('Content-Security-Policy', styles);
          next();
        });
      },
    },
  ],
  build: {
    // Every asset a file of its own: the page's content policy allows no `data:` URLs (Vite inlines small ones)
    assetsInlineLimit: 0,
  },
  test: {
    include: ['src/**/*.test.ts'],
    environment: 'node',
  },
});
