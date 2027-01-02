<!-- A fact of a panel: its label above its value, on the panel's second colour. -->
<script lang="ts">
  import type { FactJs } from '#lib/shared.ts';

  let { fact }: { fact: FactJs } = $props();
</script>

<div class="fact">
  <span class="label">{fact.label}</span>
  <span class="value heading" style:--fact={fact.color}>{fact.value}</span>
</div>

<style>
  .fact {
    display: flex;
    flex: 1 1 0;
    flex-direction: column;
    min-width: 0;
    padding: 8px 12px;
    border-radius: var(--r-12);
    background-color: var(--c-panel-alt);
  }

  /* A phone: two in a row */
  @media (width < 500px) {
    .fact {
      flex-basis: 40%;
    }
  }

  .label,
  .value {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .label {
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .value {
    color: color-mix(in srgb, var(--fact, var(--c-text)) var(--ink), var(--c-text));
    font-size: calc(16px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }
</style>
