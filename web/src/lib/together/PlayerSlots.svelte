<!--
  Someone's slots in the session's settings: who they are and whether they are ready, below them each slot's row of the
  form (its lock, *Open to all*, *Hosted*), the ones the form doesn't have yet as they are; no [person]: the form's
  slots that are nobody's.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import type { NewSession } from '#lib/manage/new/newsession.svelte.ts';
  import SlotRow from '#lib/manage/new/SlotRow.svelte';
  import type { SlotGroup, SlotRowJs } from '#lib/shared.ts';
  import Avatar from '#lib/ui/Avatar.svelte';
  import GameChip from '#lib/ui/GameChip.svelte';
  import Pill from '#lib/ui/Pill.svelte';

  let { group, session }: { group: SlotGroup<SlotRowJs>; session: NewSession } = $props();

  const w = $derived(t().together);
  const person = $derived(group.person);
</script>

<div class="player" data-testid="draft-slots-of" data-owner={person?.name ?? ''}>
  <div class="who">
    {#if person}
      <Avatar initial={person.initial} hue={person.hue} avatar={person.avatar} size={26} />
      <span class="name">{person.name}{person.you ? ` (${w.you})` : ''}</span>
      <Pill text={person.state} color={person.stateColor} icon={person.ready ? 'CHECK' : undefined} />
    {:else}
      <span class="name">{w.otherSlots}</span>
    {/if}
  </div>
  <div class="slots" class:rail={person !== null}>
    {#each group.rows as row (row.name)}
      <SlotRow {row} {session} grouped />
    {/each}
    {#each group.unchecked as slot (slot.slot.id)}
      <div class="unchecked" data-testid="draft-slot-unchecked">
        <GameChip initials={slot.initials} hue={slot.hue} game={slot.game} label={slot.game} />
        <div class="texts">
          <span class="slot-name">{slot.name}</span>
          <span class="muted">{slot.game} · {w.slotChecked}</span>
        </div>
      </div>
    {/each}
    {#if group.rows.length + group.unchecked.length === 0}<p class="muted">{w.noSlots}</p>{/if}
  </div>
</div>

<style>
  .player {
    display: flex;
    flex-direction: column;
    gap: 10px;
    min-width: 0;
  }

  .who {
    display: flex;
    align-items: center;
    gap: 8px;
    min-width: 0;
  }

  .name {
    min-width: 0;
    overflow: hidden;
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 700;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .slots {
    display: flex;
    flex-direction: column;
    gap: 12px;
    min-width: 0;
  }

  /* Their slots hang below the avatar's middle */
  .rail {
    margin-left: 12px;
    padding: 2px 0 2px 20px;
    border-left: 2px solid color-mix(in srgb, var(--c-border) 70%, transparent);
  }

  @media (max-width: 600px) {
    .rail {
      margin-left: 4px;
      padding-left: 10px;
    }
  }

  .unchecked {
    display: flex;
    align-items: center;
    gap: 10px;
    min-width: 0;
  }

  .texts {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }

  .slot-name {
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .muted {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
