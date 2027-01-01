<!--
  Someone who takes part: who they are, whether they are ready, their slots as far as one sees them; for managers
  ([manages]) behind the gear what they can do with them, and every slot to change. One's own slots are on top of the
  page.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { draftQuestions, type DraftPersonRow, type DraftSlot } from '#lib/shared.ts';
  import Avatar from '#lib/ui/Avatar.svelte';
  import Confirm from '#lib/ui/Confirm.svelte';
  import IconButton from '#lib/ui/IconButton.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import SlotLine from './SlotLine.svelte';
  import type { Together } from './together.svelte.ts';

  let {
    person,
    together,
    manages,
    onslot,
  }: {
    person: DraftPersonRow;
    together: Together;
    manages: boolean;
    /** A slot of theirs to change; `null`: a new one. */
    onslot: (slot: DraftSlot | null) => void;
  } = $props();

  let more = $state(false);
  let asking = $state(false);

  const w = $derived(t().together);
  const question = $derived(draftQuestions.person(t(), person.name));
  const slots = $derived(person.slots ?? []);
</script>

<div class="person" data-testid="draft-person" data-person={person.name}>
  <div class="head">
    <Avatar initial={person.initial} hue={person.hue} avatar={person.avatar} size={30} />
    <span class="name">{person.name}{person.you ? ` (${w.you})` : ''}</span>
    {#if person.manager}<Pill text={w.manager} />{/if}
    <Pill text={person.state} color={person.stateColor} icon={person.ready ? 'CHECK' : undefined} />
    {#if manages}
      <IconButton
        icon="ADMIN"
        size={28}
        label={w.more(person.name)}
        onclick={() => (more = !more)}
        testid="draft-person-more"
      />
    {/if}
  </div>
  {#if more && manages}
    {#if asking}
      <Confirm
        question={question.text}
        yes={question.yes}
        danger={question.danger}
        onyes={() => {
          asking = false;
          void together.change('DELETE', ['people', person.id]);
        }}
        oncancel={() => (asking = false)}
        testid="draft-person-confirm"
      />
    {:else}
      <div class="actions" data-testid="draft-person-actions">
        {#if person.confirmed && person.plays && slots.length > 0}
          <SmallButton onclick={() => void together.person(person.id, { ready: !person.ready })}>
            {person.ready ? w.unlockFor : w.lockInFor}
          </SmallButton>
        {/if}
        {#if !person.you}<SmallButton onclick={() => onslot(null)}>{w.addSlot}</SmallButton>{/if}
        <SmallButton
          onclick={() => void together.person(person.id, { role: person.manager ? 'player' : 'manager' })}
        >
          {person.manager ? w.makePlayer : w.makeManager}
        </SmallButton>
        {#if !person.you}<SmallButton onclick={() => (asking = true)}>{w.removePerson}</SmallButton>{/if}
      </div>
    {/if}
  {/if}
  {#if !person.you && person.slots !== null && person.plays}
    {#each slots as row (row.slot.id)}
      <SlotLine
        {row}
        onedit={manages ? () => onslot(row.slot) : undefined}
        onremove={manages ? () => void together.change('DELETE', ['slots', row.slot.id]) : undefined}
      />
    {:else}
      <p class="muted">{w.noSlots}</p>
    {/each}
  {/if}
</div>

<style>
  .person {
    display: flex;
    flex-direction: column;
    gap: 10px;
    min-width: 0;
    padding: 12px 16px;
  }

  .head {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  .name {
    flex: 1 1 90px;
    min-width: 0;
    overflow: hidden;
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
  }

  .actions {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }

  .muted {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
