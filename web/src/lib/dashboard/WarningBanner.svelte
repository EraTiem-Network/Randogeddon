<!--
  A warning nobody overlooks (dashboard/Players.kt's WarningBanner): in the warning's colour with its sign, [text] on
  as many lines as it needs; e.g. that a slot's available checks and its map may be wrong, above them.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';

  let { text }: { text: string } = $props();
</script>

<div class="banner" role="note">
  <span class="sign"><Icon name="TRAP" size={18} color="var(--c-warn)" /></span>
  <p class="text">{text}</p>
</div>

<style>
  .banner {
    display: flex;
    gap: 10px;
    padding: 10px 14px;
    border-radius: var(--r-12);
    background-color: color-mix(in srgb, var(--c-warn) 18%, transparent);
    box-shadow: inset 0 0 0 1px var(--c-warn);
  }

  .sign {
    display: inline-flex;
    flex: none;
  }

  .text {
    flex: 1;
    min-width: 0;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
    white-space: pre-line;
  }
</style>
