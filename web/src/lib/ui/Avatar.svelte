<!--
  A round avatar with a name's initial (ui/Surfaces.kt's Avatar): in the name's [hue] (CSS, from the library: the same
  for the same name), fading to 70 % across; [size] px. Decoration beside the name, which is what is read.
-->
<script lang="ts">
  let { initial, hue, size = 40 }: { initial: string; hue: string; size?: number } = $props();

  // The initial is 0.42 of the size; from 16 px on it is a heading's (a display font shows there)
  const letter = $derived(size * 0.42);
  const heading = $derived(letter >= 16);
</script>

<span
  class="avatar"
  class:heading
  aria-hidden="true"
  style:--hue={hue}
  style:width="{size}px"
  style:height="{size}px"
  style:font-size="calc({letter}px * var({heading ? '--font-heading-scale' : '--font-text-scale'}))"
  style:line-height="{letter * 1.4}px"
>
  {initial}
</span>

<style>
  .avatar {
    display: inline-flex;
    flex: none;
    align-items: center;
    justify-content: center;
    border-radius: 50%;
    background: linear-gradient(135deg, var(--hue), color-mix(in srgb, var(--hue) 70%, transparent));
    color: var(--c-on-brand);
    font-weight: 700;
  }
</style>
