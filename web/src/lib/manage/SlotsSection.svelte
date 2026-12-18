<!--
  The session's slots (manage/SlotsSection.kt), for its Session-Managers and Administrators: one at a time, picked in
  the heading (*Edit slot:*), in its editor (SlotEditor.svelte: who plays it, or, hosted, gets it; *Open to all*,
  *Hosted*; someone new invited by address). After a save its view is asked for again ([onsaved]). None (no seed yet):
  no section.
-->
<script lang="ts">
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import type { AdminSessionJs, UserRefJs } from '#lib/shared.ts';
  import Select from '#lib/ui/Select.svelte';
  import SlotEditor from './SlotEditor.svelte';

  let {
    app,
    id,
    view,
    onsaved,
  }: { app: Requester; id: string; view: AdminSessionJs | null; onsaved: () => void } = $props();

  let chosen = $state<string | null>(null);
  /** The accounts invited from here, to pick in every slot until the session's people have them. */
  let invited = $state.raw<UserRefJs[]>([]);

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
      {#key slot.key}
        {#if view}
          <SlotEditor
            {app}
            {id}
            {view}
            {slot}
            {invited}
            {onsaved}
            oninvited={(user) => (invited = [...invited.filter((other) => other.id !== user.id), user])}
          />
        {/if}
      {/key}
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
    padding: 16px;
  }
</style>
