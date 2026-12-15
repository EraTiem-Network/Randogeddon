<!--
  Around every page: the language and its texts, and the theme state followed from the head script. Nothing shows
  before the texts are there (they come with the app's code, at once).
-->
<script lang="ts">
  import type { Snippet } from 'svelte';
  import { startAppearance } from '#lib/appearance.svelte.ts';
  import { i18n } from '#lib/i18n.svelte.ts';
  import { pickLanguage } from '#lib/language.ts';
  import { texts, themes } from '#lib/shared.ts';

  let { children }: { children: Snippet } = $props();

  const lang = pickLanguage();
  i18n.lang = lang;
  i18n.t = texts(lang);
  document.documentElement.lang = lang;

  $effect(() => startAppearance(themes()));
</script>

{#if i18n.t}
  {@render children()}
{/if}
