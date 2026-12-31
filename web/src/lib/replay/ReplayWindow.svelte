<!--
  A finished session played again over the whole window: the day and time above, as an orbit, a race or the dashboard,
  below it the timeline (how much happened when, goals and opened slots marked) and the buttons. It starts by itself.
  Escape or its button closes it ([onclose]); [onend]: it was played to its end. It arrives and leaves as app.css'
  `dialog.sheet`.
-->
<script lang="ts">
  import { onMount } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { decodeReplay, type SummaryJs } from '#lib/shared.ts';
  import type { SessionSource } from '#lib/dashboard/source.ts';
  import IconButton from '#lib/ui/IconButton.svelte';
  import Segments from '#lib/ui/Segments.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import StepSlider from '#lib/ui/StepSlider.svelte';
  import { leaves } from '#lib/ui/motion.ts';
  import BoardView from './BoardView.svelte';
  import OrbitView from './OrbitView.svelte';
  import { ReplayPlayer } from './player.svelte.ts';
  import RaceView from './RaceView.svelte';

  let {
    summary,
    source,
    onclose,
    onend,
  }: {
    summary: SummaryJs;
    source: Pick<SessionSource, 'replay'>;
    onclose: () => void;
    onend: () => void;
  } = $props();

  /** The timeline's steps, and the parts its activity is shown in. */
  const STEPS = 1000;
  const PARTS = 140;

  let dialog: HTMLDialogElement | undefined = $state();
  let orbit: ReturnType<typeof OrbitView> | undefined = $state();
  let player = $state.raw<ReplayPlayer | null>(null);
  let failed = $state(false);
  let view = $state<'orbit' | 'race' | 'dashboard'>('orbit');

  const r = $derived(t().replay);
  const replay = $derived(player?.replay ?? null);
  const activity = $derived(replay?.activity(PARTS) ?? []);
  const at = $derived(player && replay ? replay.time(player.position) : 0);

  /** Shown (again, if its owner wants it back while it leaves). */
  function show() {
    if (dialog && !dialog.open) dialog.showModal();
  }

  $effect(show);

  let closed = false;
  onMount(() => {
    void load();
    return () => (closed = true);
  });

  async function load() {
    failed = false;
    const answer = await source.replay();
    if (closed) return;
    const read = answer === null ? null : decodeReplay(answer, summary);
    failed = read === null;
    if (!read) return;
    player = new ReplayPlayer(read, () => onend());
    player.playing = read.length > 0;
  }

  /** Plays it again from its start (the finishing animation's button). */
  export function restart() {
    player?.restart();
  }

  // Every picture the browser shows: the time since the one before, at most a tenth of a second (a hidden page's stop)
  $effect(() => {
    const playing = player;
    if (!playing) return;
    let last = performance.now();
    let next = requestAnimationFrame(function step(now) {
      const [from, to] = playing.tick(Math.min(100, Math.max(0, now - last)));
      last = now;
      orbit?.frame(from, to, now);
      next = requestAnimationFrame(step);
    });
    return () => cancelAnimationFrame(next);
  });

  function cancel(event: Event) {
    event.preventDefault();
    onclose();
  }
</script>

<dialog
  bind:this={dialog}
  class="window sheet"
  aria-label={r.title}
  oncancel={cancel}
  data-testid="replay"
  in:leaves|global
  out:leaves|global
  onintrostart={show}
  onoutrostart={() => dialog?.close()}
>
  <div class="row">
    <div class="when">
      {#if player && replay && replay.length > 0}
        <p class="date heading">{t().date(at)}</p>
        <p class="day">{r.dayOf(replay.day(player.position), replay.days)} · {summary.name}</p>
      {:else}
        <p class="date heading">{r.title}</p>
      {/if}
    </div>
    <div class="views">
      <Segments
        options={[
          { value: 'orbit' as const, label: r.orbit },
          { value: 'race' as const, label: r.race },
          { value: 'dashboard' as const, label: r.dashboard },
        ]}
        selected={view}
        onselect={(to) => (view = to)}
        label={r.views}
        testid="replay-views"
      />
    </div>
    <IconButton icon="CLOSE" label={r.close} onclick={onclose} testid="replay-close" />
  </div>
  <div class="stage">
    {#if failed}
      <div class="message" role="alert">
        <p>{r.failed}</p>
        <SmallButton onclick={() => void load()}>{r.again}</SmallButton>
      </div>
    {:else if !player || !replay}
      <p class="message">{r.loading}</p>
    {:else if replay.length === 0}
      <p class="message">{r.nothing}</p>
    {:else if view === 'orbit'}
      <OrbitView {player} bind:this={orbit} />
    {:else if view === 'race'}
      <RaceView {player} />
    {:else}
      <BoardView {player} avatars={summary.avatars} />
    {/if}
  </div>
  {#if player && replay && replay.length > 0}
    <div class="timeline">
      <div class="activity" aria-hidden="true">
        {#each activity as share, i (i)}
          <span class:past={i / PARTS < player.position} style:height="{share > 0 ? 8 + share * 92 : 2}%"></span>
        {/each}
      </div>
      <div class="marks" aria-hidden="true">
        {#each replay.marks as mark, i (i)}
          <span class:goal={mark.goal} style:left="{mark.at * 100}%"></span>
        {/each}
      </div>
      <div class="slider">
        <StepSlider
          value={Math.round(player.position * STEPS)}
          first={0}
          last={STEPS}
          label={r.position}
          onchange={(value) => player?.seek(value / STEPS)}
          testid="replay-position"
        />
      </div>
    </div>
    <div class="row">
      <IconButton
        icon={player.playing ? 'PAUSE' : 'PLAY'}
        label={player.playing ? r.pause : r.play}
        onclick={() => player?.toggle()}
        size={40}
        background="var(--c-accent)"
        tint="var(--c-on-brand)"
        testid="replay-play"
      />
      <SmallButton onclick={restart}>{r.restart}</SmallButton>
      <span class="grow"></span>
      <span class="length">{r.length}</span>
      <Segments
        options={[1, 3, 10].map((n) => ({ value: n * 60, label: r.minutes(n) }))}
        selected={player.seconds}
        onselect={(seconds) => player && (player.seconds = seconds)}
        label={r.length}
        small
        testid="replay-length"
      />
    </div>
  {/if}
</dialog>

<style>
  .window {
    width: 100vw;
    max-width: 100vw;
    height: 100dvh;
    max-height: 100dvh;
    margin: 0;
    padding: 14px 16px;
    border: 0;
    background-color: var(--c-panel);
    color: var(--c-text);
  }

  .window[open] {
    display: flex;
    flex-direction: column;
    gap: 12px;
  }

  .row {
    display: flex;
    flex: none;
    flex-wrap: wrap;
    align-items: center;
    gap: 10px;
  }

  .when {
    flex: 1;
    min-width: 170px;
  }

  .date {
    font-size: calc(18px * var(--font-heading-scale));
    font-weight: 700;
    font-variant-numeric: tabular-nums;
  }

  .day {
    margin-top: 7px;
    overflow: hidden;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .stage {
    flex: 1;
    min-height: 0;
  }

  .message {
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 14px;
    padding-top: 80px;
    color: var(--c-muted);
    text-align: center;
  }

  .timeline {
    display: flex;
    flex: none;
    flex-direction: column;
  }

  /* As wide as the slider's track, which starts at its knob's middle */
  .activity,
  .marks {
    margin: 0 10px;
  }

  .activity {
    display: flex;
    align-items: flex-end;
    gap: 1px;
    height: 30px;
  }

  .activity span {
    flex: 1;
    min-width: 0;
    border-radius: 1px;
    background-color: var(--c-bar-background);
  }

  .activity span.past {
    background-color: var(--c-accent);
  }

  .marks {
    position: relative;
    height: 8px;
  }

  .marks span {
    position: absolute;
    top: 2px;
    width: 6px;
    height: 6px;
    margin-left: -3px;
    border-radius: 50%;
    background-color: var(--c-key);
  }

  .marks span.goal {
    background-color: var(--c-ok);
  }

  .slider {
    display: flex;
  }

  .grow {
    flex: 1;
  }

  .length {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
  }

  /* A phone: the views below the day and the close button */
  @media (max-width: 560px) {
    .views {
      order: 1;
      width: 100%;
    }

    .length {
      display: none;
    }
  }
</style>
