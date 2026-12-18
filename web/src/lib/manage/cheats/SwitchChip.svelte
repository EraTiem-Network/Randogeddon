<!--
  A small button that stays pressed (manage/AdminCheats.kt's SwitchChip): filled in the accent while [on], faint while
  off (as SmallButton); grey and not pressable while not [enabled]. Space or Enter turns it too.
-->
<script lang="ts">
  let {
    text,
    on,
    enabled = true,
    onchange,
    testid,
  }: { text: string; on: boolean; enabled?: boolean; onchange: (on: boolean) => void; testid?: string } = $props();
</script>

<button
  type="button"
  role="switch"
  aria-checked={on}
  class="switch-chip"
  class:press={enabled}
  class:hand={enabled}
  class:on
  disabled={!enabled}
  data-testid={testid}
  onclick={() => onchange(!on)}
>
  {text}
</button>

<style>
  .switch-chip {
    display: inline-block;
    flex: none;
    padding: 4px 10px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--c-accent) 10%, transparent);
    color: var(--c-accent);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }

  .switch-chip.on {
    background-color: var(--c-accent);
    color: var(--c-on-brand);
  }

  .switch-chip:disabled {
    background-color: color-mix(in srgb, var(--c-muted) 12%, transparent);
    color: var(--c-muted);
  }
</style>
