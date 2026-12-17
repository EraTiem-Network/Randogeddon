<!--
  Someone as a pill (ui/Dialogs.kt's AvatarPill): their avatar ([initial] in [hue]), then [children] (their name, what
  they are), on [background] with a 1 px [border] (none: without); a click, Enter or Space opens their panel
  ([onclick]). [label]: who it is, for assistive tools.
-->
<script lang="ts">
  import type { Snippet } from 'svelte';
  import Avatar from './Avatar.svelte';

  let {
    initial,
    hue,
    label,
    background = 'var(--c-panel-alt)',
    border = 'var(--c-border)',
    onclick,
    testid,
    children,
  }: {
    initial: string;
    hue: string;
    label: string;
    background?: string;
    border?: string | null;
    onclick: () => void;
    testid?: string;
    children: Snippet;
  } = $props();
</script>

<button
  type="button"
  class="avatar-pill press hand fades"
  aria-label={label}
  style:background-color={background}
  style:box-shadow={border ? `inset 0 0 0 1px ${border}` : undefined}
  {onclick}
  data-testid={testid}
>
  <Avatar {initial} {hue} size={22} />
  {@render children()}
</button>

<style>
  .avatar-pill {
    display: inline-flex;
    flex: none;
    align-items: center;
    gap: 6px;
    max-width: 100%;
    padding: 4px 10px 4px 4px;
    border-radius: var(--r-pill);
  }
</style>
