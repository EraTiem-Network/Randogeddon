<!--
  Around every page: the language and its texts (the server's cookie too: it words its answers in it), the theme
  state followed from the head script, and the hash the pages are found by. Nothing shows before the texts are there
  (they come with the app's code, at once).
-->
<script lang="ts">
  import type { Snippet } from 'svelte';
  import { startAppearance } from '#lib/appearance.svelte.ts';
  import { showLanguage } from '#lib/app/locale.ts';
  import { followHash } from '#lib/app/nav.svelte.ts';
  import { i18n } from '#lib/i18n.svelte.ts';
  import { pickLanguage } from '#lib/language.ts';
  import { themes } from '#lib/shared.ts';

  let { children }: { children: Snippet } = $props();

  showLanguage(pickLanguage());

  $effect(() => startAppearance(themes()));
  $effect(() => followHash());
</script>

{#if i18n.t}
  {@render children()}
{/if}
