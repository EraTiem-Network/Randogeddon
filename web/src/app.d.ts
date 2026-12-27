// See https://svelte.dev/docs/kit/types#app.d.ts
import type { ThemeHead } from '#lib/theme-head.ts';

declare global {
  /** This build's version (vite.config.ts). */
  const __APP_VERSION__: string;

  namespace App {
    // interface Error {}
    // interface Locals {}
    // interface PageData {}
    // interface PageState {}
    // interface Platform {}
  }

  interface Window {
    /** static/theme-head.js, loaded in the head before the app. */
    randogeddonTheme?: ThemeHead;
  }
}

export {};
