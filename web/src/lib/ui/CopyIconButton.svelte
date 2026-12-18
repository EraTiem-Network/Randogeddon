<!--
  Copy as an icon (ui/Copy.kt's CopyIconButton): its two pages, then a tick in the success colour for a moment after
  each copy the browser took. [text]: what it copies, read at the click; or [onclick] instead (a menu that copies for
  it, with the same [copying]).
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { Copying } from './copying.svelte.ts';
  import IconButton from './IconButton.svelte';

  let {
    text,
    onclick,
    copying = new Copying(),
    testid,
  }: { text?: () => string; onclick?: () => void; copying?: Copying; testid?: string } = $props();

  $effect(() => () => copying.dispose());
</script>

<IconButton
  icon={copying.copied ? 'CHECK' : 'COPY'}
  label={copying.copied ? t().common.copied : t().common.copy}
  onclick={onclick ?? (() => void copying.copy(text?.() ?? ''))}
  size={28}
  tint={copying.copied ? 'var(--c-ok)' : undefined}
  {testid}
/>
