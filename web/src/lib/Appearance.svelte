<!--
  The theme and the mode (light, dark, automatic) at the page's right edge, as on the old watch page
  (dashboard/Watch.kt's Appearance): kept in this browser (`ap-theme`), so the next visit, and the old app, have them too.
-->
<script lang="ts">
  import { appearance, chooseMode, chooseTheme } from './appearance.svelte.ts';
  import { t } from './i18n.svelte.ts';
  import { nextMode, type ThemeInfo } from './shared.ts';
  import IconButton from './ui/IconButton.svelte';
  import Select from './ui/Select.svelte';
  import type { IconName } from './icons/icons.ts';

  let { themes }: { themes: ThemeInfo[] } = $props();

  const options = $derived(themes.map((theme) => ({ value: theme.id, label: t().account.theme(theme.id) })));
  // As on the top card of the dashboard: light, dark, automatic in turn
  const modeIcon: IconName = $derived(
    appearance.mode === 'light' ? 'SUN'
    : appearance.mode === 'dark' ? 'MOON'
    : 'THEME',
  );
</script>

<div class="appearance">
  <Select
    {options}
    selected={appearance.theme}
    onselect={chooseTheme}
    label={t().account.appearanceTitle}
    minHeight={34}
    maxLabel={140}
    testid="theme"
  />
  <IconButton
    icon={modeIcon}
    label="{t().account.modeLabel}: {t().account.mode(appearance.mode)}"
    onclick={() => chooseMode(nextMode(appearance.mode))}
    testid="mode"
  />
</div>

<style>
  .appearance {
    display: flex;
    align-items: center;
    justify-content: flex-end;
    gap: 8px;
  }
</style>
