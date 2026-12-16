<!--
  The steps' table's columns (dashboard/Playthrough.kt's StepHeader): whose item, the item, the slot and the check it
  lies at.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';

  const s = $derived(t().spoiler);
</script>

<div class="header">
  <span class="slot">{s.slot}</span>
  <span class="item">{s.item}</span>
  <span class="arrow"></span>
  <span class="slot">{s.slot}</span>
  <span class="check">{s.check}</span>
  <span class="checked"></span>
</div>

<style>
  .header {
    display: flex;
    align-items: center;
    padding: 4px 10px;
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .slot {
    width: 150px;
    flex: none;
  }

  .item {
    flex: 1 1 0;
    min-width: 0;
  }

  .arrow {
    width: 28px;
    flex: none;
  }

  .check {
    flex: 1.2 1 0;
    min-width: 0;
  }

  .checked {
    width: 22px;
    flex: none;
  }
</style>
