<!--
  A player's chip (manage/SlotRows.kt's UserChip): their name (an invited one so marked) in their hue on its tint, as
  high as a form's fields, and an × to take them off (a button named [remove] for assistive tools; Tab and Enter).
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';

  let { text, hue, remove, onremove }: { text: string; hue: string; remove: string; onremove: () => void } = $props();
</script>

<span
  class="chip"
  style:color={hue}
  style:background-color="color-mix(in srgb, {hue} 15%, transparent)"
  data-testid="user-chip"
>
  <span class="text">{text}</span>
  <button type="button" class="cross press hand" aria-label={remove} onclick={onremove}>
    <Icon name="CLOSE" size={10} color={hue} />
  </button>
</span>

<style>
  .chip {
    display: inline-flex;
    align-items: center;
    gap: 4px;
    min-height: 34px;
    padding: 3px 6px 3px 12px;
    border-radius: var(--r-pill);
  }

  .text {
    overflow: hidden;
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .cross {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 18px;
    height: 18px;
    flex: none;
    border-radius: 50%;
  }

  /* Inside the chip, which clips */
  .cross:focus-visible {
    outline-offset: -1px;
  }
</style>
