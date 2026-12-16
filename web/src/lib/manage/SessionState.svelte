<!--
  A session's *State and Control*, read-only (manage/RunningSession.kt's SessionSection and SessionSummary, Admin.kt's
  ServerControls): how it stands (its first line set apart), how it ends or ended, its dashboard and its spoiler log (a
  running session's asks first: it spoils the seed), and its game server: its state and uptime, what it runs, why it
  failed or can't be reached. Its actions (finish, reopen, keep, delete, start and stop) are the old panel's still.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import {
    adminSessionDetails,
    serverView,
    type AdminSessionJs,
    type GameServerStateJs,
    type LogJs,
  } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import Section from '#lib/ui/Section.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import Tip from '#lib/ui/Tip.svelte';

  let {
    view,
    problem,
    lines,
    running,
    server,
    serverProblem,
    log,
    now,
    onspoiler,
    ondashboard,
  }: {
    /** The session as its Session-Managers see it; `null`: not had yet. */
    view: AdminSessionJs | null;
    problem: string | null;
    /** How it stands: the overview's lines. */
    lines: string[];
    /** Not finished: its spoiler log asks first. */
    running: boolean;
    server: GameServerStateJs | null;
    serverProblem: string | null;
    log: LogJs;
    now: number;
    /** Opens the spoiler log; `true`: its question was answered yes. */
    onspoiler: (confirmed: boolean) => void;
    ondashboard: () => void;
  } = $props();

  let asking = $state(false);

  const s = $derived(t().sessionAdmin);
  const sentence = $derived(view?.sentence(t(), now) ?? null);
  const shown = $derived(serverView(t(), server, serverProblem, now, log));
</script>

{#snippet links()}
  <div class="links">
    <Tip text={t().tips.dashboard}>
      <span data-testid="session-dashboard"><SmallButton onclick={ondashboard}>{s.dashboard}</SmallButton></span>
    </Tip>
    <Tip text={t().tips.spoiler}>
      <span data-testid="session-spoiler">
        <SmallButton onclick={() => (running ? (asking = true) : onspoiler(false))}>{s.spoilerLog}</SmallButton>
      </span>
    </Tip>
  </div>
{/snippet}

<Section title={s.stateAndControl} subtitle={adminSessionDetails(t(), view)}>
  <div class="card state" data-testid="session-state">
    <div class="lines">
      {#each lines as line, i (i)}
        <p class={i === 0 ? 'first' : 'more'}>{line}</p>
      {/each}
    </div>
    {#if problem}<p class="problem">{problem}</p>{/if}
    {#if view === null}
      <p class="muted">…</p>
    {:else if !view.known}
      <p class="muted">{s.deleted}</p>
    {:else}
      {#if sentence}<p class="sentence" data-testid="session-sentence">{sentence}</p>{/if}
      {#if asking}
        <div class="question" data-testid="spoiler-confirm">
          <span class="question-text">{s.confirmSpoiler}</span>
          <span data-testid="spoiler-confirm-yes">
            <Button
              danger
              onclick={() => {
                asking = false;
                onspoiler(true);
              }}
            >
              {s.showIt}
            </Button>
          </span>
          <Button onclick={() => (asking = false)}>{t().common.cancel}</Button>
        </div>
      {:else}
        {@render links()}
      {/if}
    {/if}
    {#if view?.known !== false}
      <div class="divider"></div>
      <div class="server" data-testid="game-server">
        <div class="server-head">
          <span class="server-title">{t().panel.gameServer}</span>
          <span data-testid="game-server-state"><Pill text={shown.pill} color={shown.pillColor} /></span>
          {#if shown.uptime}<Pill text={shown.uptime} color="var(--c-muted)" />{/if}
        </div>
        <p class="details">{shown.details}</p>
        {#if shown.problem}<p class="problem" data-testid="game-server-problem">{shown.problem}</p>{/if}
        {#if shown.failedBecause}<p class="problem" data-testid="game-server-failed">{shown.failedBecause}</p>{/if}
      </div>
    {/if}
  </div>
</Section>

<style>
  .state {
    display: flex;
    flex-direction: column;
    gap: 12px;
    padding: 16px;
  }

  .lines {
    display: flex;
    flex-direction: column;
    gap: 2px;
  }

  .first {
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .more {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }

  .sentence {
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .links {
    display: flex;
    flex-wrap: wrap;
    justify-content: flex-end;
    gap: 8px;
  }

  .question {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  .question-text {
    flex: 1;
    min-width: 200px;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .server {
    display: flex;
    flex-direction: column;
    gap: 12px;
  }

  .server-head {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 4px 8px;
  }

  .server-title {
    font-size: calc(14px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .details {
    display: -webkit-box;
    overflow: hidden;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }

  .muted {
    color: var(--c-muted);
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
