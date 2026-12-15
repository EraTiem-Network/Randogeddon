import { sveltekit } from '@sveltejs/kit/vite';
import { defineConfig } from 'vitest/config';

export default defineConfig({
  plugins: [sveltekit()],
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
