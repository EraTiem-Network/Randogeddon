<!--
  A map's size buttons (dashboard/PackMap.kt's SizeButtons): a step larger (its panel, the window, full screen) and a
  step back, 30 px each.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { mapSizeLarger, mapSizeSmaller } from '#lib/shared.ts';
  import IconButton from '#lib/ui/IconButton.svelte';

  let { size, onsize }: { size: string; onsize: (size: string) => void } = $props();
  const d = $derived(t().dialogs);
</script>

{#if size !== 'FULL_SCREEN'}
  <IconButton
    icon="EXPAND"
    label={size === 'PANEL' ? d.mapToWindow : d.mapToFullScreen}
    size={30}
    testid="map-larger"
    onclick={() => onsize(mapSizeLarger(size))}
  />
{/if}
{#if size !== 'PANEL'}
  <IconButton
    icon="SHRINK"
    label={d.mapSmaller}
    size={30}
    testid="map-smaller"
    onclick={() => onsize(mapSizeSmaller(size))}
  />
{/if}
