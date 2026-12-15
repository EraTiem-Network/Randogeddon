<!--
  One of the old app's drawn icons (icons.ts), [size] px square, in the text's colour unless [color] says otherwise.
  Decoration: what it means is said by its button's label or the text beside it.
-->
<script lang="ts">
  import { ICONS, type IconName } from './icons.ts';

  let { name, size = 16, color }: { name: IconName; size?: number; color?: string } = $props();
</script>

<svg
  class="icon"
  viewBox="0 0 100 100"
  width={size}
  height={size}
  aria-hidden="true"
  focusable="false"
  style:color
>
  {@html ICONS[name]}
</svg>

<style>
  .icon {
    display: block;
    flex: none;
    overflow: visible;
  }
</style>
