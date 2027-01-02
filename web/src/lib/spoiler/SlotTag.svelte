<!-- A slot in its colour: its name on its hue's tint, round ends, one line. -->
<script lang="ts">
  let { name, hue }: { name: string; hue: string } = $props();
</script>

<span class="tag" style:--hue={hue} style:background-color="color-mix(in srgb, {hue} 14%, transparent)">{name}</span>

<style>
  .tag {
    display: inline-block;
    flex: none;
    max-width: 100%;
    margin-right: 8px;
    padding: 2px 8px;
    overflow: hidden;
    border-radius: var(--r-pill);
    color: color-mix(in srgb, var(--hue) var(--ink), var(--c-text));
    font-size: calc(11.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
</style>
