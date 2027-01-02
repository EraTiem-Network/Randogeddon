<!--
  The frame of a page: one column as wide as the window less its margins (2 % at each side, at least 16 px), 16 px from
  the top and the bottom, its parts [spacing] apart. The page's colour and its tint are the body's (app.css). Its
  parts build up when it shows.
-->
<script lang="ts">
  import type { Snippet } from 'svelte';
  import { builds } from './motion.ts';

  let { spacing = 16, children }: { spacing?: number; children: Snippet } = $props();
</script>

<main class="frame" style:gap="{spacing}px" {@attach builds()}>
  {@render children()}
</main>

<style>
  .frame {
    display: flex;
    flex-direction: column;
    min-height: 100vh;
    padding: 16px max(16px, 2vw);
    /* What comes in from the side doesn't widen the page */
    overflow-x: clip;
  }
</style>
