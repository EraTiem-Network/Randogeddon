import adapter from '@sveltejs/adapter-static';
import { vitePreprocess } from '@sveltejs/vite-plugin-svelte';

/**
 * The new web app: static files the tracker serves at /next/ beside the old app (later in its place). Hash routes
 * (`/next/#/kit`), as the old app's `#/...` links, so the links the server writes into mails stay valid; one
 * index.html, no server of its own.
 *
 * @type {import('@sveltejs/kit').Config}
 */
const config = {
  preprocess: vitePreprocess(),
  kit: {
    adapter: adapter({ pages: 'build', assets: 'build', fallback: 'index.html', strict: true }),
    paths: { base: '/next' },
    router: { type: 'hash' },
  },
};

export default config;
