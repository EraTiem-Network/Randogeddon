<!--
  A dialog: a card at most [maxWidth] wide and as high as the window, 16 px from its edges, its [title] in a row on top
  with the close button, a divider, then [children]. Escape or a click beside the card closes it ([onclose]). The
  keyboard starts in it: the card takes the focus when it opens (unseen), so Tab goes on to its first button or field;
  it stays in the dialog while it is open. [head]: the row's own start in place of the title (a person's avatar and
  name); [back]: shown inside another view, the button goes back to it instead of closing. It arrives and leaves as
  app.css' `dialog.sheet` does: closed at once when its owner drops it (the page usable, the focus back at what opened
  it), and kept only while it fades. [resizes]: its card glides to a new size of its content (resizing.ts).
-->
<script lang="ts">
  import { untrack, type Snippet } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import IconButton from './IconButton.svelte';
  import { leaves } from './motion.ts';
  import { Resizing } from './resizing.ts';

  let {
    open,
    title,
    onclose,
    maxWidth = 520,
    resizes = false,
    header,
    head,
    back,
    children,
  }: {
    open: boolean;
    title: string;
    onclose: () => void;
    maxWidth?: number;
    resizes?: boolean;
    /** More in the header row, after the title (before the close button). */
    header?: Snippet;
    /** The header row's start in place of the title ([title] is then what assistive tools call the dialog). */
    head?: Snippet;
    /** The button goes back (to the view it was opened from) instead of closing. */
    back?: () => void;
    children: Snippet;
  } = $props();

  const titleId = $props.id();
  let dialog: HTMLDialogElement | undefined = $state();
  let card: HTMLElement | undefined = $state();
  let scroller: HTMLElement | undefined = $state();
  let content: HTMLElement | undefined = $state();

  /** Shown (again, if its owner wants it back while it leaves). */
  function show() {
    if (!dialog || !open || dialog.open) return;
    dialog.showModal();
    card?.focus();
  }

  $effect(() => {
    if (!dialog) return;
    if (open) show();
    else if (dialog.open) dialog.close();
  });

  let resizing: Resizing | null = null;
  $effect(() => {
    if (!resizes || !dialog || !card || !scroller || !content) return;
    const own = new Resizing({ dialog, card, scroller, content });
    resizing = own;
    return () => {
      own.stop();
      resizing = null;
    };
  });
  $effect(() => {
    void maxWidth;
    untrack(() => resizing?.follow());
  });

  // Escape: the dialog says it closes; the owner closes it (it holds `open`)
  function cancel(event: Event) {
    event.preventDefault();
    onclose();
  }

  // A press beside the card: on the dialog's own box around it, or its backdrop
  function beside(event: MouseEvent) {
    if (event.target === dialog) onclose();
  }
</script>

<!-- svelte-ignore a11y_click_events_have_key_events a11y_no_noninteractive_element_interactions -->
<dialog
  bind:this={dialog}
  class="dialog sheet"
  style:--dialog-width="{maxWidth}px"
  aria-labelledby={head ? undefined : titleId}
  aria-label={head ? title : undefined}
  oncancel={cancel}
  onclick={beside}
  in:leaves|global
  out:leaves|global
  onintrostart={show}
  onoutrostart={() => dialog?.close()}
>
  <div class="card body" tabindex="-1" bind:this={card}>
    <div class="head">
      {#if head}
        {@render head()}
      {:else}
        <h2 id={titleId} class="title heading">{title}</h2>
      {/if}
      {@render header?.()}
      {#if back}
        <IconButton icon="BACK" label={t().dialogs.back} onclick={back} />
      {:else}
        <IconButton icon="CLOSE" label={t().dialogs.close} onclick={onclose} />
      {/if}
    </div>
    <div class="divider"></div>
    <div class="content" bind:this={scroller}>
      <div bind:this={content}>{@render children()}</div>
    </div>
  </div>
</dialog>

<style>
  .dialog {
    width: min(calc(var(--dialog-width) + 32px), 100vw);
    max-width: 100vw;
    max-height: 100dvh;
    margin: auto;
    padding: 16px;
    border: 0;
    background: transparent;
    color: var(--c-text);
    overflow: visible;
  }

  .dialog::backdrop {
    /* The page dimmed behind it */
    background-color: rgb(0 0 0 / 32%);
  }

  .body {
    display: flex;
    flex-direction: column;
    max-height: calc(100dvh - 32px);
    border-radius: var(--r-20);
    overflow: hidden;
  }

  .body:focus-visible {
    outline: none;
  }

  .head {
    display: flex;
    align-items: center;
    gap: 12px;
    padding: 16px;
  }

  .title {
    flex: 1;
    min-width: 0;
    font-size: calc(17px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }

  .content {
    padding: 16px;
    overflow-y: auto;
  }
</style>
