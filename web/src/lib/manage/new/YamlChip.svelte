<!--
  A chosen YAML, or the seed from elsewhere (manage/SlotRows.kt's YamlChip): its file and its games (`null`: none known
  yet) in the accent on its tint, an × to remove it (a button named [remove] for assistive tools; Tab and Enter).
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';

  let {
    fileName,
    games = null,
    remove,
    onremove,
  }: { fileName: string; games?: string | null; remove: string; onremove: () => void } = $props();
</script>

<span class="chip" data-testid="yaml-chip">
  <span class="file">{fileName}</span>
  {#if games != null}<span class="games">{games}</span>{/if}
  <button type="button" class="cross press hand" aria-label={remove} onclick={onremove}>
    <Icon name="CLOSE" size={10} color="var(--c-accent)" />
  </button>
</span>

<style>
  .chip {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    min-width: 0;
    max-width: 100%;
    padding: 3px 4px 3px 10px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--c-accent) 12%, transparent);
    color: var(--c-accent);
  }

  .file,
  .games {
    overflow: hidden;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .file {
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
  }

  .games {
    color: color-mix(in srgb, var(--c-accent) 80%, transparent);
    font-size: calc(11.5px * var(--font-text-scale));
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
