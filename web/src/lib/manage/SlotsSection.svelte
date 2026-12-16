<!--
  The session's slots, read-only (manage/SlotsSection.kt): the slot picked in the heading's dropdown, its players as
  chips (an invited one so marked) or open to all, and hosted here, as the old panel's editor shows them. Changing
  them is the old panel's still. None (no seed yet): no section.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import type { AdminSessionJs } from '#lib/shared.ts';
  import Check from '#lib/ui/Check.svelte';
  import Select from '#lib/ui/Select.svelte';

  let { view }: { view: AdminSessionJs | null } = $props();

  let chosen = $state<string | null>(null);

  const s = $derived(t().sessionAdmin);
  const slots = $derived(view ? Array.from(view.slots(t())) : []);
  const slot = $derived(slots.find((plan) => plan.name === chosen) ?? slots[0] ?? null);
</script>

{#if slot}
  <div class="slots" data-testid="slots">
    <div class="head">
      <h2 class="title heading">{s.editSlot}</h2>
      <Select
        options={slots.map((plan) => ({ value: plan.name, label: plan.name }))}
        selected={slot.name}
        onselect={(name) => (chosen = name)}
        label={s.editSlot}
        maxLabel={260}
        testid="slot-pick"
      />
    </div>
    <div class="card slot" data-testid="slot">
      <div class="slot-head">
        <span class="name">{slot.name}</span>
        <Check label={s.openCheck} checked={slot.open} tip={s.openTip} enabled={false} />
        <Check label={s.hostedCheck} checked={slot.hosted} tip={s.hostedTip} enabled={false} />
      </div>
      {#if slot.line}<p class="line">{slot.line}</p>{/if}
      {#if !slot.open && slot.players.length > 0}
        <div class="players">
          {#each slot.players as player, i (i)}
            <span
              class="player"
              style:color={player.hue}
              style:background-color="color-mix(in srgb, {player.hue} 15%, transparent)"
              data-testid="slot-player">{player.text}</span
            >
          {/each}
        </div>
      {/if}
    </div>
  </div>
{/if}

<style>
  .slots {
    display: flex;
    flex-direction: column;
    gap: 10px;
  }

  .head {
    display: flex;
    align-items: center;
    gap: 10px;
    min-height: 34px;
  }

  .title {
    font-size: calc(17px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
    white-space: nowrap;
  }

  .slot {
    display: flex;
    flex-direction: column;
    gap: 6px;
    padding: 16px;
  }

  .slot-head {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .name {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .line {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }

  .players {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }

  .player {
    display: inline-flex;
    align-items: center;
    min-height: 34px;
    padding: 3px 12px;
    border-radius: var(--r-pill);
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }
</style>
