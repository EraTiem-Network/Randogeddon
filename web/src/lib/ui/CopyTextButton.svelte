<!--
  Copy as a small button with its word (ui/Copy.kt's CopyTextButton): *Copied* for a moment after each copy the
  browser took (one it refuses, as on a page without HTTPS, says nothing). [text]: what it copies, read at the click.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import SmallButton from './SmallButton.svelte';

  let { text }: { text: () => string } = $props();

  /** How long it says that it copied. */
  const COPIED_SHOWN_MS = 1500;

  let copied = $state(false);
  let back: ReturnType<typeof setTimeout> | undefined;

  async function copy() {
    try {
      await navigator.clipboard.writeText(text());
    } catch {
      return;
    }
    copied = true;
    clearTimeout(back);
    back = setTimeout(() => (copied = false), COPIED_SHOWN_MS);
  }

  $effect(() => () => clearTimeout(back));
</script>

<SmallButton onclick={copy}>{copied ? t().common.copied : t().common.copy}</SmallButton>
