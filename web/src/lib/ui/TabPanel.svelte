<!--
  What one tab of Tabs.svelte shows, in one container: built when its tab ([value] of the tabs called [tabs]) first
  shows ([ahead]: from the start, hidden), then kept, only hidden, so an upload or a half-filled form outlives a look at
  another tab. A dialog open in it closes with it. Switched to, it comes in from the side its tab is on; what the page
  starts with builds up part by part. Without [tabs] it is a plain container.
-->
<script lang="ts">
  import { type Snippet, untrack } from 'svelte';
  import { arrive, builds, motion } from './motion.ts';
  import { tabId, tabMoves, tabPanelId } from './tabs.ts';

  let {
    tabs,
    value,
    active,
    ahead = false,
    spacing = 16,
    children,
  }: { tabs?: string; value: string; active: boolean; ahead?: boolean; spacing?: number; children: Snippet } = $props();

  let panel: HTMLElement | undefined = $state();
  let shown = $state(untrack(() => active || ahead));
  /** What the page starts with. */
  const first = untrack(() => active);

  $effect.pre(() => {
    if (active) shown = true;
  });

  // Switched to (not what the page starts with: that builds up with it): in from its tab's side, else from below
  let was = untrack(() => active);
  $effect(() => {
    const now = active;
    if (now && !was && panel) {
      const side = tabs ? (tabMoves.get(tabs) ?? 0) : 0;
      const far = motion().shift;
      arrive(panel, side === 0 ? { y: far } : { x: side * far });
    }
    was = now;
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
    {@attach builds(() => first)}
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
