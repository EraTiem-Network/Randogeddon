<!--
  A session's *State and Control*: how it stands (its first line set apart), how it ends or ended, and one line of
  actions: pause or end it (asked first), end one that ends by itself now or not, reopen a finished one while it can be,
  delete it (asked first), an Administrator's *Keep running* for its game server; on the right a finished one's
  auto-deletion (asked first), its dashboard and its spoiler log (a running session's asks first: it spoils the seed). A
  question shows in place of that line. Where the line doesn't fit (under 640 px), the links go on a line of their own.
  Below it its game server: its state and uptime, what it runs, why it failed or can't be reached, start, stop and
  restart (stop and restart asked first: every player is disconnected). A deleted session says so, without its game
  server. The requests: [actions] (actions.svelte.ts).
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import {
    adminSessionDetails,
    serverControls,
    serverQuestion,
    serverView,
    spoilerQuestion,
    type AdminSessionJs,
    type GameServerStateJs,
    type LogJs,
  } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import Check from '#lib/ui/Check.svelte';
  import Confirm from '#lib/ui/Confirm.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import NumberField from '#lib/ui/NumberField.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import Section from '#lib/ui/Section.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import type { SessionActions, ServerAction } from './actions.svelte.ts';

  let {
    actions,
    administrator,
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
    actions: SessionActions;
    administrator: boolean;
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

  /** The question shown in place of the line of actions. */
  let pending = $state<'finish' | 'spoiler' | 'delete' | 'keep' | null>(null);
  /** The game server's: stop or restart asked. */
  let confirm = $state<'stop' | 'restart' | null>(null);

  /** The number of own hints typed, until it is saved. */
  let wanted = $state<string | null>(null);

  const s = $derived(t().sessionAdmin);
  const sentence = $derived(view?.sentence(t(), now) ?? null);
  const shown = $derived(serverView(t(), server, serverProblem, now, log));
  const controls = $derived(view?.controls(t(), now, administrator) ?? null);
  const buttons = $derived(serverControls(server));
  const busy = $derived(actions.action.busy);
  const question = $derived.by(() => {
    if (!controls) return null;
    switch (pending) {
      case 'finish':
        return controls.finishQuestion;
      case 'spoiler':
        return spoilerQuestion(t());
      case 'delete':
        return controls.deleteQuestion;
      case 'keep':
        return controls.keep?.question ?? null;
      default:
        return null;
    }
  });

  function answered() {
    const was = pending;
    pending = null;
    if (was === 'finish') void actions.finish();
    else if (was === 'spoiler') onspoiler(true);
    else if (was === 'delete') void actions.remove();
    else if (was === 'keep' && view) void actions.keep(!view.keep);
  }

  function serverAnswered() {
    const action: ServerAction | null = confirm;
    confirm = null;
    if (action) void actions.server(action);
  }
</script>

{#snippet links()}
  <div class="links">
    {#if controls?.keep}
      {@const keep = controls.keep}
      <Tip text={t().tips.keep}>
        <span data-testid="session-keep">
          <SmallButton onclick={() => (pending = 'keep')}>{keep.label}</SmallButton>
        </span>
      </Tip>
    {/if}
    <Tip text={t().tips.dashboard}>
      <span data-testid="session-dashboard"><SmallButton onclick={ondashboard}>{s.dashboard}</SmallButton></span>
    </Tip>
    <Tip text={t().tips.spoiler}>
      <span data-testid="session-spoiler">
        <SmallButton onclick={() => (running ? (pending = 'spoiler') : onspoiler(false))}>{s.spoilerLog}</SmallButton>
      </span>
    </Tip>
  </div>
{/snippet}

{#snippet acts()}
  <div class="acts">
    {#if controls?.reopen}
      <Tip text={t().tips.reopen}>
        <span data-testid="session-reopen">
          <Button enabled={!busy} onclick={() => void actions.reopen()}>{s.reopen}</Button>
        </span>
      </Tip>
    {:else if controls?.ending}
      <Tip text={t().tips.end}>
        <span data-testid="session-end-now">
          <Button enabled={!busy} onclick={() => void actions.finish()}>{t().finish.endNow}</Button>
        </span>
      </Tip>
      <span data-testid="session-cancel-finish">
        <Button enabled={!busy} onclick={() => void actions.cancelFinish()}>{t().common.cancel}</Button>
      </span>
    {:else if controls?.finish}
      <Tip text={controls.finishTip ?? ''}>
        <span data-testid="session-finish">
          <Button enabled={!busy} onclick={() => (pending = 'finish')}>{controls.finish}</Button>
        </span>
      </Tip>
    {/if}
    <span data-testid="session-delete">
      <Button danger enabled={!busy} onclick={() => (pending = 'delete')}>{s.deleteSession}</Button>
    </span>
    {#if controls && controls.keepRunning !== null && controls.keepRunning !== undefined}
      <span data-testid="session-keep-running">
        <Check
          label={s.keepRunning}
          checked={controls.keepRunning}
          tip={s.keepRunningTip}
          enabled={!busy}
          controlled
          onchange={(keep) => void actions.keepRunning(keep)}
        />
      </span>
    {/if}
  </div>
{/snippet}

{#snippet picks(count: number)}
  <form
    class="picks"
    onsubmit={(event) => {
      event.preventDefault();
      void actions.hintPicks(Number(wanted ?? count)).then(() => (wanted = null));
    }}
    data-testid="session-hint-picks"
  >
    <span class="muted">{s.hintPicks}</span>
    <InfoTip text={t().tips.hintPicks} />
    <NumberField
      value={wanted ?? String(count)}
      min={1}
      max={20}
      minHeight={34}
      label={s.hintPicks}
      onchange={(value) => (wanted = value)}
    />
    {#if wanted !== null && wanted !== String(count)}
      <Button type="submit" enabled={!busy && Number(wanted) >= 1 && Number(wanted) <= 20}>{t().common.save}</Button>
    {/if}
  </form>
{/snippet}

<Section title={s.stateAndControl} subtitle={adminSessionDetails(t(), view)}>
  <div class="card state" data-testid="session-state">
    <div class="lines">
      {#each lines as line, i (i)}
        <p class={i === 0 ? 'first' : 'more'}>{line}</p>
      {/each}
    </div>
    {#if actions.action.problem ?? problem}
      <p class="problem" data-testid="session-problem">{actions.action.problem ?? problem}</p>
    {/if}
    {#if actions.gone}
      <p class="muted" data-testid="session-gone">{s.deleted}</p>
    {:else if view === null}
      <p class="muted">…</p>
    {:else if !view.known}
      <p class="muted">{s.deleted}</p>
    {:else}
      {#if sentence}<p class="sentence" data-testid="session-sentence">{sentence}</p>{/if}
      {#if question}
        <Confirm
          question={question.text}
          yes={question.yes}
          danger={question.danger}
          onyes={answered}
          oncancel={() => (pending = null)}
          testid={pending === 'spoiler' ? 'spoiler-confirm' : `session-${pending}-confirm`}
        />
      {:else}
        <div class="line" data-testid="session-actions">
          {@render acts()}
          {@render links()}
        </div>
      {/if}
      {#if typeof controls?.hintPicks === 'number'}{@render picks(controls.hintPicks)}{/if}
    {/if}
    {#if !actions.gone && view?.known !== false}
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
        {#if confirm}
          {@const asked = serverQuestion(t(), confirm === 'restart')}
          <Confirm
            question={asked.text}
            yes={asked.yes}
            danger={asked.danger}
            onyes={serverAnswered}
            oncancel={() => (confirm = null)}
            testid="server-confirm"
          />
        {:else}
          <div class="server-buttons">
            <Tip text={t().panel.startTip}>
              <span data-testid="server-start">
                <Button enabled={buttons.start && !actions.control.busy} onclick={() => void actions.server('start')}>
                  {t().panel.start}
                </Button>
              </span>
            </Tip>
            <Tip text={t().panel.stopTip}>
              <span data-testid="server-stop">
                <Button enabled={buttons.stop && !actions.control.busy} onclick={() => (confirm = 'stop')}>
                  {t().panel.stop}
                </Button>
              </span>
            </Tip>
            <Tip text={t().panel.restartTip}>
              <span data-testid="server-restart">
                <Button enabled={buttons.stop && !actions.control.busy} onclick={() => (confirm = 'restart')}>
                  {t().panel.restart}
                </Button>
              </span>
            </Tip>
          </div>
        {/if}
        {#if actions.control.problem}
          <p class="problem" data-testid="server-problem">{actions.control.problem}</p>
        {/if}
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

  /* The actions, the links on the right; under 640 px the links on a line of their own below (ActionsLine) */
  .state {
    container-type: inline-size;
  }

  .line {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .acts,
  .links {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .links {
    margin-left: auto;
  }

  @container (width < 640px) {
    .line {
      flex-direction: column;
      align-items: flex-start;
    }

    .acts,
    .links {
      flex-wrap: wrap;
    }

    .links {
      margin-left: 0;
    }
  }

  .picks {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 6px;
    font-size: calc(12.5px * var(--font-text-scale));
  }

  .server-buttons {
    display: flex;
    flex-wrap: wrap;
    gap: 8px;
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
