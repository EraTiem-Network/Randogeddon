<!-- A text in the monospace font (ui/Surfaces.kt's Mono): a key, a code; 12.5 px in the text's colour. -->
<script lang="ts">
  let { text, size = 12.5 }: { text: string; size?: number } = $props();
</script>

<span class="mono" style:font-size="{size}px">{text}</span>

<style>
  .mono {
    color: var(--c-text);
    font-family: var(--font-mono);
    line-height: 1.4;
    overflow-wrap: anywhere;
  }
</style>
