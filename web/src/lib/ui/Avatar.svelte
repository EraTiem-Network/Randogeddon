<!--
  A round avatar with a name's initial: in the name's [hue] (CSS, from lib/shared: the same for the same name), fading
  to 70 % across; [size] px. Where they have an [avatar] (its hash), the picture instead, unless it doesn't load.
  Decoration beside the name, which is what is read.
-->
<script lang="ts">
  import { avatarPaths } from '#lib/app/avatars.ts';

  let {
    initial,
    hue,
    avatar = null,
    size = 40,
  }: { initial: string; hue: string; avatar?: string | null; size?: number } = $props();

  const path = avatarPaths();
  /** The picture that didn't load: the initial instead. */
  let failed = $state<string | null>(null);
  const shown = $derived(avatar !== null && avatar !== failed ? avatar : null);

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
  {#if shown !== null}
    <img src={path(shown)} alt="" draggable="false" onerror={() => (failed = shown)} data-testid="avatar-picture" />
  {:else}
    {initial}
  {/if}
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
    overflow: hidden;
  }

  img {
    width: 100%;
    height: 100%;
    object-fit: cover;
  }
</style>
