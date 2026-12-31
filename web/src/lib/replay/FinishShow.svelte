<!--
  What a finished session has to show: its finishing animation, by itself the first time this browser sees it ended (at
  once where its dashboard is open), and its replay, which ends with the animation where the session was completed.
  [where]: the session, by its ID or its share link's path. [finale], [replay]: opened by the finish banner's buttons.
-->
<script lang="ts">
  import type { SessionSource } from '#lib/dashboard/source.ts';
  import { finishMark, type SummaryJs } from '#lib/shared.ts';
  import Finale from './Finale.svelte';
  import ReplayWindow from './ReplayWindow.svelte';
  import { finaleSeen, keepFinaleSeen } from './seen.ts';

  let {
    where,
    summary,
    source,
  }: { where: string; summary: SummaryJs; source: Pick<SessionSource, 'replay'> } = $props();

  let finaleOpen = $state(false);
  let replayOpen = $state(false);
  let playing: ReturnType<typeof ReplayWindow> | undefined = $state();
  /** The page is looked at: a hidden tab keeps the animation until it is. */
  let visible = $state(document.visibilityState === 'visible');

  const mark = $derived(finishMark(where, summary));

  $effect(() => {
    if (mark === null || !visible || finaleSeen(mark)) return;
    if (keepFinaleSeen(mark)) finaleOpen = true;
  });

  export function finale() {
    finaleOpen = true;
  }

  export function replay() {
    replayOpen = true;
  }

  function fromFinale() {
    finaleOpen = false;
    if (replayOpen) playing?.restart();
    else replayOpen = true;
  }
</script>

<svelte:document onvisibilitychange={() => (visible = document.visibilityState === 'visible')} />

{#if replayOpen && summary.finished}
  <ReplayWindow
    bind:this={playing}
    {summary}
    {source}
    onclose={() => (replayOpen = false)}
    onend={() => (finaleOpen = mark !== null)}
  />
{/if}
{#if finaleOpen && mark !== null}
  <Finale {summary} onclose={() => (finaleOpen = false)} onreplay={fromFinale} />
{/if}
