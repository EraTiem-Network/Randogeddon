<!--
  A new session: in a card under its heading (how many game servers there are), a session just created (its game server
  starts; the slots that start locked) until *Done*; unless it generates, what stops a new one (every game server in
  use, the user's own limit reached) or how many more the user may create, and the session's ID (a free one suggested to
  start with, kept for this form; typed as a subdomain allows; checked as it is typed, by the server a moment after the
  last key; Enter generates as the form's button does, while it may); then where the slots come from: the form
  (CreateForm.svelte), once the panel's [overview] is there, or the players (StartTogether.svelte; [ontogether]: one
  was started). A session made: [oncreated] with its ID (the panel asks for its sessions again and shows
  it). Only an [administrator] gets a seed from elsewhere and a Minecraft server run here, and is told to upload a
  missing APWorld rather than to ask for one.
-->
<script lang="ts">
  import { tick, untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import {
    createdLines,
    newSessionHead,
    newSessionTexts,
    newSessionTips,
    newSessionView,
    sessionIdChosen,
    sessionIdProblem,
    sessionIdTyped,
    type AdminOverviewJs,
    type CreationJs,
  } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Section from '#lib/ui/Section.svelte';
  import Segments from '#lib/ui/Segments.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import StartTogether from '#lib/together/StartTogether.svelte';
  import { browserPanelDeps, type PanelDeps } from '../manage.svelte.ts';
  import CreateForm from './CreateForm.svelte';
  import { IdCheck, NewSession } from './newsession.svelte.ts';

  /** How often the generation's time is counted again. */
  const TICK_MS = 1000;

  let {
    app,
    overview,
    administrator,
    oncreated,
    ontogether,
    deps = browserPanelDeps,
  }: {
    app: Requester;
    overview: AdminOverviewJs | null;
    administrator: boolean;
    oncreated: (id: string) => void;
    ontogether: (id: string) => void;
    deps?: PanelDeps;
  } = $props();

  const session = untrack(() => new NewSession(app, deps, created));
  const idCheck = untrack(() => new IdCheck(app, deps));
  /** The ID as typed (a hyphen at its end while the next word comes); `null`: the suggestion. */
  let typed = $state<string | null>(null);
  /** The lines of a session just created, until *Done*. */
  let createdText = $state.raw<string[] | null>(null);
  let way = $state<'yamls' | 'together'>('yamls');
  let card: HTMLElement | undefined = $state();
  let now = $state(untrack(() => deps.now()));

  const n = $derived(newSessionTexts(t()));
  const tips = $derived(newSessionTips(t()));
  const head = $derived(newSessionHead(t(), overview));
  const shown = $derived(typed ?? session.suggested);
  const chosen = $derived(sessionIdChosen(shown));
  const formProblem = $derived(sessionIdProblem(t(), chosen, overview) ?? null);
  const idProblem = $derived(formProblem ?? idCheck.refused);
  const ready = $derived(idProblem == null && chosen !== '' && !head.full && !head.atLimit);
  const view = $derived(newSessionView(t(), session.form, overview, administrator, ready));

  $effect(() => {
    const loaded = overview;
    if (loaded) untrack(() => session.begin(loaded));
  });

  $effect(() => {
    const id = chosen;
    const problem = formProblem;
    untrack(() => idCheck.follow(id, problem));
  });

  $effect(() => {
    const shownNow = view;
    untrack(() => session.follow(shownNow));
  });

  // While it generates: its time counted each second; the page goes back up to the card, which shrank to the bar
  $effect(() => {
    if (!session.busy) return;
    now = deps.now();
    const timer = setInterval(() => (now = deps.now()), TICK_MS);
    void tick().then(() => card?.scrollIntoView?.({ block: 'nearest' }));
    return () => clearInterval(timer);
  });

  $effect(() => () => {
    session.stop();
    idCheck.stop();
  });

  function created(creation: CreationJs) {
    createdText = Array.from(createdLines(t(), creation.locked));
    typed = null;
    session.restart(overview);
    if (creation.createdId != null) oncreated(creation.createdId);
  }

  /** Enter in the ID's field: generates, while the form may. */
  function submit() {
    if (way === 'yamls' && !session.busy && view.slots.length > 0 && view.canGenerate) void session.generate(chosen);
  }
</script>

<Section title={n.newSession} subtitle={head.subtitle}>
  <div class="card form" bind:this={card} data-testid="new-session">
    {#if createdText}
      <div class="created" data-testid="new-created">
        {#each createdText as line, i (i)}<p class:first={i === 0}>{line}</p>{/each}
        <span><Button onclick={() => (createdText = null)}>{n.done}</Button></span>
      </div>
    {/if}
    {#if !session.busy}
      {#if head.full}<p class="trap" data-testid="new-full">{n.everyServerInUse}</p>{/if}
      {#if head.atLimit}<p class="trap" data-testid="new-at-limit">{n.atLimit}</p>{/if}
      {#if head.mayCreate != null}<p class="muted" data-testid="new-may-create">{head.mayCreate}</p>{/if}
      <div class="id">
        <span class="id-line">
          <span class="label">{n.sessionId}</span>
          <InfoTip text={tips.sessionId} />
          <span class="field" data-testid="new-id">
            <TextField
              bind:value={() => shown, (text) => (typed = sessionIdTyped(text))}
              placeholder="friday-chaos"
              label={n.sessionId}
              minHeight={34}
              onsubmit={submit}
            />
          </span>
        </span>
        {#if idProblem != null}<span class="trap" data-testid="new-id-problem">{idProblem}</span>{/if}
      </div>
      {#if overview}
        <div class="id">
          <Segments
            options={[
              { value: 'yamls' as const, label: t().together.withYamls },
              { value: 'together' as const, label: t().together.onWebsite },
            ]}
            selected={way}
            onselect={(to) => (way = to)}
            label={t().together.how}
            testid="new-way"
          />
          <InfoTip text={t().together.howTip} />
        </div>
      {/if}
    {/if}
    {#if overview && way === 'together' && !session.busy}
      <StartTogether
        {app}
        id={chosen}
        ready={idProblem == null && chosen !== ''}
        onstarted={() => ontogether(chosen)}
      />
    {:else if overview}
      <CreateForm {session} {view} id={chosen} {now} />
    {/if}
  </div>
</Section>

<style>
  .form {
    display: flex;
    flex-direction: column;
    gap: 12px;
    min-width: 0;
    padding: 16px;
  }

  .created {
    display: flex;
    flex-direction: column;
    gap: 8px;
    padding: 12px;
    border-radius: var(--r-12);
    background-color: color-mix(in srgb, var(--c-ok) 10%, transparent);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .created .first {
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
  }

  .id {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  .label {
    flex: none;
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  /* The label, its tip and the field on one line: at a phone's width the field takes what is left (220 px at most)
     instead of going below its label */
  .id-line {
    display: flex;
    align-items: center;
    gap: 8px;
    min-width: 0;
  }

  .field {
    display: flex;
    flex: 0 1 220px;
    min-width: 0;
  }

  .field > :global(*) {
    flex: 1;
    min-width: 0;
  }

  .muted,
  .trap {
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .muted {
    color: var(--c-muted);
  }

  .trap {
    color: var(--c-trap);
  }
</style>
