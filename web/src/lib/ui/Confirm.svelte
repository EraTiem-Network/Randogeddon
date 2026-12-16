<!--
  A question before something is done, in place of the buttons (manage/Fields.kt's Confirm): its words, Yes (red if
  [danger]) and Cancel. It takes the focus when it appears (unseen, and not a stop of Tab's after that), so Enter says
  yes and Escape cancels while it or one of its buttons has the focus (Enter on its Cancel is that button's). Where the
  line is too narrow, the buttons go below the question. [testid] marks it, `<testid>-yes` its Yes.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import Button from './Button.svelte';

  let {
    question,
    yes,
    danger = false,
    onyes,
    oncancel,
    testid,
  }: {
    question: string;
    yes: string;
    danger?: boolean;
    onyes: () => void;
    oncancel: () => void;
    testid?: string;
  } = $props();

  let row: HTMLElement | undefined = $state();

  $effect(() => {
    row?.focus();
  });

  // Listened to here rather than in the markup: a group with a key listener is no control of its own
  $effect(() => {
    const at = row;
    if (!at) return;
    at.addEventListener('keydown', key);
    return () => at.removeEventListener('keydown', key);
  });

  function key(event: KeyboardEvent) {
    if (event.key === 'Escape') {
      event.preventDefault();
      event.stopPropagation();
      oncancel();
    } else if (event.key === 'Enter' && event.target === row && !event.repeat) {
      event.preventDefault();
      onyes();
    }
  }
</script>

<!-- svelte-ignore a11y_no_noninteractive_tabindex -->
<div
  class="confirm"
  role="group"
  aria-label={question}
  tabindex="-1"
  bind:this={row}
  data-testid={testid}
>
  <span class="question">{question}</span>
  <span class="buttons">
    <span data-testid={testid ? `${testid}-yes` : undefined}><Button {danger} onclick={onyes}>{yes}</Button></span>
    <Button onclick={oncancel}>{t().common.cancel}</Button>
  </span>
</div>

<style>
  .confirm {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  /* It has the focus only to take Enter and Escape: no ring */
  .confirm:focus {
    outline: none;
  }

  .question {
    flex: 1;
    min-width: 200px;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .buttons {
    display: flex;
    gap: 8px;
  }
</style>
