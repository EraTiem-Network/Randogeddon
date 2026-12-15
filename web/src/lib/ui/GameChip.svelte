<!--
  A rounded square for a game (ui/Surfaces.kt's GameChip): its [initials] ("HK") in its [hue] (CSS) on that hue's tint;
  a locked slot's in the locked colour. The games' uploaded icons are for those logged in (`api/gameicons`): where the
  page has none, as on a share link's page, the initials stand in their place, as they do in the old app there.
-->
<script lang="ts">
  let { initials, hue, size = 34, label }: { initials: string; hue: string; size?: number; label?: string } = $props();
</script>

<span
  class="chip"
  role={label ? 'img' : undefined}
  aria-label={label}
  aria-hidden={label ? undefined : 'true'}
  style:--hue={hue}
  style:width="{size}px"
  style:height="{size}px"
>
  {initials}
</span>

<style>
  .chip {
    display: inline-flex;
    flex: none;
    align-items: center;
    justify-content: center;
    overflow: hidden;
    border-radius: var(--r-10);
    background-color: color-mix(in srgb, var(--hue) 16%, transparent);
    color: var(--hue);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 700;
    line-height: 1.4;
    white-space: nowrap;
  }
</style>
