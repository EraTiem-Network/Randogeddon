<!--
  One step: Slot · Item @ Slot · Check, the check's mark where it is checked already (the column stays for the others);
  sphere 0's have no check (there from the start). Every other one ([odd]) shaded. [narrow] (a phone): two lines, Slot ·
  Item and below it @ Slot · Check. Below a World Key the slots it opens.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import type { SpoilerStepJs } from '#lib/shared.ts';
  import Tip from '#lib/ui/Tip.svelte';
  import SlotTag from './SlotTag.svelte';

  let {
    step,
    odd,
    narrow = false,
    unchecked = false,
  }: {
    step: SpoilerStepJs;
    odd: boolean;
    narrow?: boolean;
    /** Marked too while it isn't checked. */
    unchecked?: boolean;
  } = $props();
</script>

{#snippet mark()}
  {#if step.checked}
    <Tip text={t().spoiler.checkedTip}>
      <span class="mark" data-testid="step-checked"><Icon name="CHECK" size={14} color="var(--c-ok)" /></span>
    </Tip>
  {:else if unchecked}
    <Tip text={t().spoiler.uncheckedTip}>
      <span class="mark" data-testid="step-unchecked"><Icon name="CIRCLE" size={12} color="var(--c-muted)" /></span>
    </Tip>
  {/if}
{/snippet}

{#snippet opens()}
  {#if step.opens.length > 0}
    <span class="opens" data-testid="step-opens">
      <Icon name="KEY" size={12} color="var(--c-key)" />
      <span class="word">{t().spoiler.opens}</span>
      {#each step.opens as { slot, hue } (slot)}<SlotTag name={slot} {hue} />{/each}
    </span>
  {/if}
{/snippet}

{#if narrow}
  <div class="card-row" class:odd data-testid="step">
    <div class="line">
      {#if step.itemSlot && step.itemHue}<SlotTag name={step.itemSlot} hue={step.itemHue} />{/if}
      <span class="item">{step.item}</span>
      <span class="checked">{@render mark()}</span>
    </div>
    {@render opens()}
    {#if step.location}
      <div class="line">
        <span class="at">@&nbsp;</span>
        {#if step.locationSlot && step.locationHue}<SlotTag name={step.locationSlot} hue={step.locationHue} />{/if}
        <span class="location">{step.location}</span>
      </div>
    {/if}
  </div>
{:else}
  <div class="row" class:odd data-testid="step">
    <span class="slot">
      {#if step.itemSlot && step.itemHue}<SlotTag name={step.itemSlot} hue={step.itemHue} />{/if}
    </span>
    <span class="grow"><span class="item">{step.item}</span>{@render opens()}</span>
    <span class="at arrow">{step.location ? '@' : ''}</span>
    <span class="slot">
      {#if step.locationSlot && step.locationHue}<SlotTag name={step.locationSlot} hue={step.locationHue} />{/if}
    </span>
    <span class="location grow-more">{step.location ?? ''}</span>
    <span class="checked">{@render mark()}</span>
  </div>
{/if}

<style>
  .row {
    display: flex;
    align-items: center;
    padding: 6px 10px;
    border-radius: var(--r-8);
  }

  .card-row {
    display: flex;
    flex-direction: column;
    gap: 3px;
    padding: 6px 8px;
    border-radius: var(--r-8);
  }

  .odd {
    background-color: var(--c-panel-alt);
  }

  .line {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    row-gap: 2px;
  }

  .slot {
    display: flex;
    width: 150px;
    flex: none;
    min-width: 0;
  }

  .item {
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  /* The columns share the room evenly: the padding is inside, so CSS doesn't count it first */
  .grow {
    flex: 1 1 0;
    min-width: 0;
  }

  .grow .item {
    display: block;
    padding-right: 8px;
  }

  .opens {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 2px 5px;
    padding-top: 2px;
  }

  .word {
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .at,
  .location {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .arrow {
    width: 28px;
    flex: none;
    font-size: calc(13px * var(--font-text-scale));
  }

  .grow-more {
    flex: 1.2 1 0;
    min-width: 0;
  }

  .checked {
    display: flex;
    width: 22px;
    flex: none;
    justify-content: flex-end;
  }

  .mark {
    display: inline-flex;
  }
</style>
