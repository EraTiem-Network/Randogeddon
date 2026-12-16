<!--
  The map's filter in the frame's top strip (dashboard/MapViewFrame.kt's FilterChoice), one small control: every
  check, the open ones, those available now.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { mapFilters } from '#lib/shared.ts';
  import Segments from '#lib/ui/Segments.svelte';

  let { filter, onchange }: { filter: string; onchange: (filter: string) => void } = $props();
  const options = $derived(Array.from(mapFilters(t()), (o) => ({ value: o.value, label: o.label })));
</script>

<Segments {options} selected={filter} onselect={onchange} label={t().dialogs.filter} small testid="map-filter" />
