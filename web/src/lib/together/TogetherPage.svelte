<!--
  A session its players put together: who was added agrees or declines first; then one's own slots and *Lock in*,
  everyone who takes part, and for its managers the session's settings with *Generate*; a slot is set up in place of it
  all (SlotEditor.svelte). What asks once more (leaving, deleting, declining, only managing) asks in place of its
  buttons. Once the session is made, everyone looking is taken to it ([onmade]: whether there is one).
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { browserPanelDeps, type PanelDeps } from '#lib/manage/manage.svelte.ts';
  import { draftQuestions, draftView, type DraftPersonRow, type DraftSlot } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import Confirm from '#lib/ui/Confirm.svelte';
  import IconButton from '#lib/ui/IconButton.svelte';
  import PlayerPicker from '#lib/ui/PlayerPicker.svelte';
  import Section from '#lib/ui/Section.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import { builds } from '#lib/ui/motion.ts';
  import PersonCard from './PersonCard.svelte';
  import SessionSettings from './SessionSettings.svelte';
  import SlotEditor from './SlotEditor.svelte';
  import SlotLine from './SlotLine.svelte';
  import { Together } from './together.svelte.ts';

  let {
    app,
    id,
    administrator,
    onmade,
    onback,
    deps = browserPanelDeps,
  }: {
    app: Requester;
    id: string;
    administrator: boolean;
    /** Goes to session [id] if it is there now. */
    onmade: () => Promise<boolean>;
    onback: () => void;
    deps?: PanelDeps;
  } = $props();

  const together = untrack(() => new Together(app, id, deps));
  let asking = $state<'delete' | 'leave' | 'decline' | 'only' | null>(null);
  let editing = $state.raw<{ slot: DraftSlot | null; owner: DraftPersonRow | null } | null>(null);
  /** It is over, and no session came of it. */
  let over = $state(false);
  /** Its generation shows in the managers' part. */
  let generatesHere = $state(false);

  const w = $derived(t().together);
  const draft = $derived(together.draft);
  const view = $derived(draft && draftView(t(), draft));
  const me = $derived(view?.me ?? null);
  const slots = $derived(me?.slots ?? []);
  const manages = $derived(draft !== null && draft.manager && !draft.generating);

  $effect(() => {
    together.start();
    return () => together.stop();
  });
  $effect(() => {
    if (together.gone) untrack(() => void made());
  });
  $effect(() => {
    if (draft?.manager) untrack(() => void together.loadChoices());
  });

  async function made() {
    if (!(await onmade())) over = true;
  }

  async function answered() {
    const what = asking;
    asking = null;
    if (!me && what !== 'delete') return;
    if (what === 'only') await together.person(me!.id, { plays: false });
    else {
      const problem = await together.change('DELETE', what === 'delete' ? [] : ['people', me!.id]);
      if (problem === null) onback();
    }
  }
</script>

{#snippet confirm(testid: string)}
  {#if asking}
    {@const question = draftQuestions[asking](t())}
    <Confirm
      question={question.text}
      yes={question.yes}
      danger={question.danger}
      onyes={() => void answered()}
      oncancel={() => (asking = null)}
      {testid}
    />
  {/if}
{/snippet}

{#if over}
  <p class="muted" data-testid="draft-over">{w.gone}</p>
  <span><SmallButton onclick={onback}>{w.toSessions}</SmallButton></span>
{:else if editing}
  <SlotEditor {app} {together} slot={editing.slot} owner={editing.owner} onclose={() => (editing = null)} />
{:else}
  <div class="together" data-testid="together" {@attach builds(() => (view ? 'draft' : 'loading'))}>
    <div class="head">
      <IconButton icon="BACK" label={t().dialogs.back} onclick={onback} testid="together-back" />
      <div class="titles">
        <h1 class="title heading">{id}</h1>
        {#if view}<p class="muted" data-testid="draft-state">{w.title} · {view.subtitle}</p>{/if}
      </div>
      {#if draft && asking !== 'leave' && asking !== 'delete' && !draft.generating}
        {#if me && !view?.asked}<SmallButton onclick={() => (asking = 'leave')}>{w.leave}</SmallButton>{/if}
        {#if draft.manager}<SmallButton onclick={() => (asking = 'delete')}>{w.delete}</SmallButton>{/if}
      {/if}
    </div>
    {#if asking === 'leave' || asking === 'delete'}{@render confirm('draft-confirm')}{/if}
    {#if together.refused}<p class="problem" role="alert" data-testid="draft-refused">{together.refused}</p>{/if}
    {#if together.problem}<p class="problem" role="alert">{together.problem}</p>{/if}
    {#if draft && view}
      {#if draft.generating && !generatesHere}
        <p class="note card" data-testid="draft-generating">{w.generating}</p>
      {/if}
      {#if me && view.asked}
        <div class="card own" data-testid="draft-asked">
          <p class="asked">{view.asked}</p>
          <p class="muted">{w.askedNote}</p>
          {#if asking === 'decline'}
            {@render confirm('draft-decline-confirm')}
          {:else if !draft.generating}
            <div class="buttons">
              <span data-testid="draft-take-part">
                <Button enabled={!together.busy} onclick={() => void together.person(me.id, { confirmed: true })}
                  >{w.takePart}</Button
                >
              </span>
              <span data-testid="draft-decline">
                <Button quiet onclick={() => (asking = 'decline')}>{w.decline}</Button>
              </span>
            </div>
          {/if}
        </div>
      {:else if me && !generatesHere}
        <Section title={w.yourSlots} subtitle={w.slotLimit(draft.slotsEach)}>
          <div class="card own" data-testid="own-slots">
            {#each slots as row (row.slot.id)}
              <SlotLine
                {row}
                onedit={me.ready || draft.generating ? undefined : () => (editing = { slot: row.slot, owner: me })}
                onremove={me.ready || draft.generating
                  ? undefined
                  : () => void together.change('DELETE', ['slots', row.slot.id])}
              />
            {:else}
              <p class="muted">{me.plays ? w.noSlotYet : w.notPlaying}</p>
            {/each}
            {#if slots.length > 0}<p class="muted">{me.ready ? w.lockedNote : w.unlockedNote}</p>{/if}
            {#if asking === 'only'}
              {@render confirm('draft-only-confirm')}
            {:else if !draft.generating}
              <div class="buttons">
                {#if slots.length > 0}
                  <span data-testid="lock-in">
                    <Button
                      enabled={!together.busy}
                      onclick={() => void together.person(me.id, { ready: !me.ready })}
                      >{me.ready ? w.unlock : w.lockIn}</Button
                    >
                  </span>
                {/if}
                {#if view.mayAdd}
                  <span data-testid="add-slot">
                    <Button quiet={slots.length > 0} onclick={() => (editing = { slot: null, owner: me })}
                      >{w.addSlot}</Button
                    >
                  </span>
                {/if}
                {#if me.manager && me.plays && !me.ready}
                  <span data-testid="only-manage">
                    <Button
                      quiet
                      onclick={() =>
                        slots.length > 0 ? (asking = 'only') : void together.person(me.id, { plays: false })}
                      >{w.onlyManage}</Button
                    >
                  </span>
                {/if}
              </div>
            {/if}
          </div>
        </Section>
      {/if}
      {#if !generatesHere}
        <Section title={w.people}>
          <div class="card people">
            <p class="muted add" data-testid="draft-sees">{view.sees}</p>
            {#if view.declined}<p class="muted add" data-testid="draft-declined">{view.declined}</p>{/if}
            {#if manages}
              <div class="add">
                <PlayerPicker
                  choices={together.choices}
                  placeholder={w.addPerson}
                  onpick={(user) => void together.add(user)}
                  oninvite={(address) => together.invite(address)}
                  testid="draft-add-person"
                />
              </div>
            {/if}
            {#each view.people as person (person.id)}
              <PersonCard {person} {together} {manages} onslot={(slot) => (editing = { slot, owner: person })} />
            {/each}
          </div>
        </Section>
      {/if}
      {#if draft.manager}
        <Section title={w.session} subtitle={w.sessionSubtitle}>
          <SessionSettings
            {app}
            {together}
            {draft}
            {view}
            {administrator}
            oncreated={() => void made()}
            onbusy={(busy) => (generatesHere = busy)}
            {deps}
          />
        </Section>
      {/if}
    {:else if !together.problem}
      <p class="muted">{t().games.loadingGame}</p>
    {/if}
  </div>
{/if}

<style>
  .together {
    display: flex;
    flex-direction: column;
    gap: 16px;
    min-width: 0;
  }

  .head {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 10px;
  }

  .titles {
    flex: 1;
    min-width: 0;
  }

  .title {
    overflow: hidden;
    font-size: calc(20px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
    text-overflow: ellipsis;
  }

  .muted,
  .problem,
  .note {
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.45;
  }

  .muted {
    color: var(--c-muted);
  }

  .problem {
    color: var(--c-trap);
  }

  .note {
    padding: 12px 16px;
  }

  .own {
    display: flex;
    flex-direction: column;
    gap: 12px;
    padding: 16px;
  }

  .asked {
    font-size: calc(14px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .buttons {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 10px;
  }

  .people {
    display: flex;
    flex-direction: column;
  }

  .people > :global(* + *) {
    border-top: 1px solid var(--c-border);
  }

  .add {
    padding: 12px 16px;
  }
</style>
