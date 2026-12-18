<!-- A notice under the top card (dashboard/Header.kt's Banner): on the warning's colour, e.g. a logout that failed. -->
<script lang="ts">
  let { text }: { text: string } = $props();
</script>

<p class="banner" role="alert" data-testid="banner">{text}</p>

<style>
  .banner {
    padding: 10px 14px;
    border-radius: var(--r-12);
    background-color: color-mix(in srgb, var(--c-warn) 15%, transparent);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
    overflow-wrap: anywhere;
  }
</style>
