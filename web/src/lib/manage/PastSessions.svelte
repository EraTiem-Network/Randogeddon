<!--
  The finished sessions, the newest first (manage/PastSessionsAdmin.kt): each with its state, when and by whom it
  finished, how far it got and when it goes; a click shows its overview (how it went, what happens to it, who played),
  and its spoiler log opens at once (it is finished); reopening while it can be, its auto-deletion (asked first) and
  deleting it (asked first), each question in place of that session's buttons. One action at a time; why the last one
  went wrong on top ([actions]). A phone (under 600 px): the line, then the buttons below it.
-->
<script lang="ts">
  import Fact from '#lib/dashboard/Fact.svelte';
  import Icon from '#lib/icons/Icon.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import type { ManageEntryJs } from '#lib/shared.ts';
  import Avatar from '#lib/ui/Avatar.svelte';
  import Confirm from '#lib/ui/Confirm.svelte';
  import Dialog from '#lib/ui/Dialog.svelte';
  import HoverRow from '#lib/ui/HoverRow.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import ProgressBar from '#lib/ui/ProgressBar.svelte';
  import Section from '#lib/ui/Section.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import type { PastActions } from './actions.svelte.ts';

  /** Narrower than this: a phone's layout. */
  const NARROW = 600;

  let {
    sessions,
    now,
    actions,
    onspoiler,
  }: { sessions: ManageEntryJs[]; now: number; actions: PastActions; onspoiler: (id: string) => void } = $props();

  let open = $state<string | null>(null);
  /** The session whose question shows in place of its buttons, and which one. */
  let pending = $state<{ id: string; ask: 'delete' | 'keep' } | null>(null);
  let width = $state(0);

  const s = $derived(t().sessionAdmin);
  const stacked = $derived(width > 0 && width < NARROW);
  const shown = $derived(sessions.find((past) => past.id === open) ?? null);
</script>

{#snippet keepTip()}<InfoTip text={t().tips.keep} />{/snippet}

{#if shown}
  <Dialog open title={shown.id} onclose={() => (open = null)} maxWidth={520}>
    {#snippet head()}
      <div class="titles">
        <h2 class="name heading">{shown.id}</h2>
        <p class="seed">{shown.seed}</p>
      </div>
      <span class="percent heading">{shown.percent}</span>
    {/snippet}
    <div class="overview" data-testid="past-overview">
      <ProgressBar fraction={shown.fraction} />
      <div class="facts">
        {#each shown.facts as fact, i (i)}<Fact {fact} />{/each}
      </div>
      {#each shown.rows(t(), now) as row (row.label)}
        <div class="row">
          <span class="label">{row.label}</span>
          <span class="value">{row.value}</span>
        </div>
      {/each}
      <p class="heading-small">{s.playersHeading}</p>
      {#if shown.players.length === 0}<p class="note">{s.nobodyWasNamed}</p>{/if}
      <div class="players">
        {#each shown.players as player, i (i)}
          <span class="player">
            <Avatar initial={player.initial} hue={player.hue} size={26} />
            <span class="player-name">{player.name}</span>
          </span>
        {/each}
      </div>
    </div>
  </Dialog>
{/if}

<Section title={s.pastSessions} subtitle={s.pastSubtitle} actions={keepTip}>
  <div class="card past" bind:clientWidth={width} data-testid="past-sessions">
    {#if actions.action.problem}<p class="problem" data-testid="past-problem">{actions.action.problem}</p>{/if}
    {#if sessions.length === 0}<p class="note">{s.noneYet}</p>{/if}
    {#each sessions as past, i (past.id)}
      {#if i > 0}<div class="divider"></div>{/if}
      <div class="entry" class:stacked data-testid="past-session">
        <span class="title-row">
          <HoverRow onclick={() => (open = past.id)} label={past.id}>
            <span class="title">
              <span class="title-main">
                <span class="title-head">
                  <span class="id">{past.id}</span>
                  <Pill text={past.statusText} color={past.statusColor} />
                </span>
                <span class="line" class:clamp-4={stacked}>{past.line}</span>
              </span>
              <span class="arrow"><Icon name="BACK" size={14} color="var(--c-muted)" /></span>
            </span>
          </HoverRow>
        </span>
        {#if pending?.id !== past.id}
          <div class="buttons">
            {#if past.reopenable(now)}
              <Tip text={t().tips.reopen}>
                <span data-testid="past-reopen">
                  <SmallButton onclick={() => void actions.reopen(past.id)}>{s.reopen}</SmallButton>
                </span>
              </Tip>
            {/if}
            <Tip text={t().tips.spoiler}>
              <span data-testid="past-spoiler">
                <SmallButton onclick={() => onspoiler(past.id)}>{t().finish.spoilerLog}</SmallButton>
              </span>
            </Tip>
            <Tip text={t().tips.keep}>
              <span data-testid="past-keep">
                <SmallButton onclick={() => (pending = { id: past.id, ask: 'keep' })}>
                  {past.keepChoice(t()).label}
                </SmallButton>
              </span>
            </Tip>
            <span data-testid="past-delete">
              <SmallButton onclick={() => (pending = { id: past.id, ask: 'delete' })}>{s.delete}</SmallButton>
            </span>
          </div>
        {/if}
      </div>
      {#if pending?.id === past.id}
        {@const ask = pending?.ask ?? 'delete'}
        {@const question = ask === 'keep' ? past.keepChoice(t()).question : past.deleteQuestion(t())}
        <Confirm
          question={question.text}
          yes={question.yes}
          danger={question.danger}
          onyes={() => {
            // What was asked, read before the question goes: `ask` follows `pending`
            const keep = ask === 'keep';
            pending = null;
            if (keep) void actions.keep(past.id, !past.keep);
            else void actions.remove(past.id);
          }}
          oncancel={() => (pending = null)}
          testid="past-{ask}-confirm"
        />
      {/if}
    {/each}
  </div>
</Section>

<style>
  .past {
    display: flex;
    flex-direction: column;
    gap: 10px;
    padding: 16px;
  }

  .entry {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .entry.stacked {
    flex-direction: column;
    align-items: stretch;
    gap: 6px;
  }

  .title-row {
    display: flex;
    flex: 1;
    min-width: 0;
  }

  /* The row takes what the buttons leave, its arrow just before them (the old row's weight) */
  .title-row > :global(.hover-row) {
    flex: 1;
  }

  .title {
    display: flex;
    flex: 1;
    align-items: center;
    min-width: 0;
  }

  .title-main {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-width: 0;
    padding: 4px 6px;
  }

  .title-head {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .id {
    overflow: hidden;
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .line {
    display: -webkit-box;
    overflow: hidden;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }

  .line.clamp-4 {
    -webkit-line-clamp: 4;
    line-clamp: 4;
  }

  .arrow {
    display: inline-flex;
    padding-right: 4px;
    transform: rotate(180deg);
  }

  .buttons {
    display: flex;
    flex-wrap: wrap;
    gap: 6px 8px;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .note {
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .titles {
    flex: 1;
    min-width: 0;
  }

  .name {
    display: -webkit-box;
    overflow: hidden;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
    font-size: calc(18px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }

  .seed {
    overflow: hidden;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .percent {
    flex: none;
    background: linear-gradient(135deg, var(--c-brand-start), var(--c-brand-end));
    background-clip: text;
    -webkit-background-clip: text;
    color: transparent;
    font-size: calc(22px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }

  .overview {
    display: flex;
    flex-direction: column;
    gap: 12px;
  }

  .facts {
    display: flex;
    gap: 8px;
  }

  .row {
    display: flex;
    gap: 10px;
  }

  .label {
    width: 72px;
    flex: none;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .value {
    flex: 1;
    min-width: 0;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .heading-small {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .players {
    display: flex;
    flex-wrap: wrap;
    gap: 8px 10px;
  }

  .player {
    display: flex;
    align-items: center;
    gap: 6px;
  }

  .player-name {
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }
</style>
