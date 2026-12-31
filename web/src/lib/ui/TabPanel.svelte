<!--
  What one tab of Tabs.svelte shows, in one container: built when its tab ([value] of the tabs called [tabs]) first
  shows, then kept, only hidden, so an upload or a half-filled form outlives a look at another tab. A dialog open in it
  closes with it. Without [tabs] it is a plain container.
-->
<script lang="ts">
  import { type Snippet, untrack } from 'svelte';
  import { tabId, tabPanelId } from './tabs.ts';

  let {
    tabs,
    value,
    active,
    spacing = 16,
    children,
  }: { tabs?: string; value: string; active: boolean; spacing?: number; children: Snippet } = $props();

  let panel: HTMLElement | undefined = $state();
  let shown = $state(untrack(() => active));

  $effect.pre(() => {
    if (active) shown = true;
  });

  // Hidden with its tab, a modal dialog would still keep the page from being used: its owner closes it, as on Escape
  $effect(() => {
    if (active) return;
    for (const dialog of panel?.querySelectorAll('dialog[open]') ?? []) {
      dialog.dispatchEvent(new Event('cancel', { cancelable: true }));
    }
  });
</script>

{#if shown}
  <div
    class="tab-panel"
    bind:this={panel}
    id={tabs && tabPanelId(tabs, value)}
    role={tabs && 'tabpanel'}
    aria-labelledby={tabs && tabId(tabs, value)}
    hidden={!active}
    style:gap="{spacing}px"
  >
    {@render children()}
  </div>
{/if}

<style>
  .tab-panel {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }

  .tab-panel[hidden] {
    display: none;
  }
</style>
