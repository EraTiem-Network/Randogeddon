<!--
  The panel's first line while it changes nothing (the user's choice of 2026-12-16): what it is, and the old panel at
  the same page to change something there (a page of its own: the old app is another app at `/`, a full load).
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { oldPanelUrl } from '#lib/shared.ts';

  let { page }: { page: string | null } = $props();

  // This page's address without its hash; the library takes the new app's `next/` off
  const href = $derived(
    typeof window === 'undefined' ? null : oldPanelUrl(window.location.origin + window.location.pathname, page),
  );
</script>

<div class="note" data-testid="old-panel-note">
  <span class="text">{t().next.panelReadOnly}</span>
  <a class="open press hand" {href} data-sveltekit-reload data-testid="old-panel-link">{t().next.openOldPanel}</a>
</div>

<style>
  .note {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px 12px;
    padding: 10px 14px;
    border: 1px solid color-mix(in srgb, var(--c-accent) 30%, transparent);
    border-radius: var(--r-12);
    background-color: color-mix(in srgb, var(--c-accent) 8%, transparent);
  }

  .text {
    flex: 1;
    min-width: 200px;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  /* As a small button (ui/Icons.kt's SmallButton): the accent's text on its tint, round ends */
  .open {
    display: inline-block;
    flex: none;
    padding: 4px 10px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--c-accent) 10%, transparent);
    color: var(--c-accent);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-decoration: none;
    white-space: nowrap;
  }
</style>
