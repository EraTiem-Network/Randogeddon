<!--
  One person's panel: their part, how far they are in the session (the session's state, asked for once it opens: until
  then without numbers) and their slots, each with its game, how far and how it stands; another part for them, or taking
  theirs (asked first), where it may change (lib/shared's `choices`: never the last Session-Manager's, one's own only
  for an Administrator; a player keeps their slots). One change at a time; why it wasn't made. Once their part is taken
  they are no longer in the list, and the panel closes.
-->
<script lang="ts">
  import Fact from '#lib/dashboard/Fact.svelte';
  import PillView from '#lib/dashboard/PillView.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import type { PartPanelJs } from '#lib/shared.ts';
  import Avatar from '#lib/ui/Avatar.svelte';
  import Button from '#lib/ui/Button.svelte';
  import Dialog from '#lib/ui/Dialog.svelte';
  import GameChip from '#lib/ui/GameChip.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import ProgressBar from '#lib/ui/ProgressBar.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import type { PeopleState } from './manage.svelte.ts';

  let {
    panel,
    people,
    personId,
    onclose,
  }: { panel: PartPanelJs; people: PeopleState; personId: string; onclose: () => void } = $props();

  let busy = $state(false);
  let confirm = $state(false);
  let problem = $state<string | null>(null);

  const p = $derived(t().people);
  const choices = $derived(people.people?.choices(t(), personId) ?? null);

  async function change(role: string | null) {
    if (busy) return;
    busy = true;
    problem = await people.change(personId, role);
    busy = false;
    confirm = false;
  }
</script>

<Dialog open title={panel.name} {onclose} maxWidth={560}>
  {#snippet head()}
    <Avatar initial={panel.initial} hue={panel.hue} avatar={panel.avatar} size={40} />
    <div class="titles">
      <h2 class="name heading">{panel.name}</h2>
      <span class="role"><Pill text={panel.role} color={panel.roleColor} /></span>
    </div>
    {#if panel.percent}<span class="percent heading">{panel.percent}</span>{/if}
  {/snippet}
  <div class="person" data-testid="person-panel">
    {#if panel.percent}
      <ProgressBar fraction={panel.fraction} />
      <div class="facts">
        {#each panel.facts as fact, i (i)}<Fact {fact} />{/each}
      </div>
    {/if}
    {#if panel.lastSeen}<p class="seen" class:online={panel.online}>{panel.lastSeen}</p>{/if}
    <p class="label">{p.slotsLabel}</p>
    {#if panel.slots.length === 0}<p class="note">{p.noSlots}</p>{/if}
    {#each panel.slots as slot (slot.name)}
      <div class="slot">
        <GameChip
          initials={slot.initials}
          hue={slot.hue}
          game={slot.game || undefined}
          dimmed={slot.locked}
          size={28}
        />
        <div class="slot-main">
          <div class="slot-head">
            <span class="slot-name">{slot.name}</span>
            {#each slot.pills as pill, i (i)}<PillView {pill} />{/each}
          </div>
          {#if slot.line}
            <span class="slot-line">{slot.line}</span>
            <ProgressBar fraction={slot.fraction} height={4} dimmed={slot.locked} />
          {/if}
        </div>
      </div>
    {/each}
    <div class="divider"></div>
    <p class="label">{p.partLabel}</p>
    {#if panel.lastManager}<p class="warn">{panel.lastManager}</p>{/if}
    {#if choices && (choices.roles.length > 0 || choices.remove)}
      <div class="parts" data-testid="person-parts">
        {#each choices.roles as part (part.code)}
          <span data-testid="person-make-{part.code}">
            <SmallButton onclick={() => void change(part.code)}>{part.label}</SmallButton>
          </span>
        {/each}
        {#if choices.remove}
          {#if confirm}
            <span class="question">{choices.takeAway}</span>
            <span data-testid="person-remove-yes">
              <Button danger enabled={!busy} onclick={() => void change(null)}>{p.yes}</Button>
            </span>
            <Button onclick={() => (confirm = false)}>{t().common.cancel}</Button>
          {:else}
            <span data-testid="person-remove">
              <SmallButton onclick={() => (confirm = !busy)}>{choices.remove}</SmallButton>
            </span>
          {/if}
        {/if}
      </div>
    {/if}
    {#if problem}<p class="problem" data-testid="person-problem">{problem}</p>{/if}
  </div>
</Dialog>

<style>
  .titles {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-width: 0;
  }

  .name {
    overflow: hidden;
    font-size: calc(18px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .role {
    display: flex;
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

  .person {
    display: flex;
    flex-direction: column;
    gap: 10px;
    min-width: 0;
  }

  .facts {
    display: flex;
    flex-wrap: wrap;
    gap: 8px;
  }

  .seen {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .seen.online {
    color: var(--c-ok-text);
  }

  .label {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .note {
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .slot {
    display: flex;
    align-items: center;
    gap: 10px;
  }

  .slot-main {
    display: flex;
    flex: 1;
    flex-direction: column;
    gap: 2px;
    min-width: 0;
  }

  .slot-head {
    display: flex;
    align-items: center;
    gap: 6px;
  }

  .slot-name {
    overflow: hidden;
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .slot-line {
    overflow: hidden;
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .parts {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  .question {
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .warn {
    color: var(--c-warn-text);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
