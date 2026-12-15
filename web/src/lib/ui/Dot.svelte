<!-- A round dot of [color] (CSS), [size] px (ui/Surfaces.kt's Dot). -->
<script lang="ts">
  let { color, size = 8 }: { color: string; size?: number } = $props();
</script>

<span class="dot" style:width="{size}px" style:height="{size}px" style:background-color={color}></span>

<style>
  .dot {
    display: block;
    flex: none;
    border-radius: 50%;
  }
</style>
