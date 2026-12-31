<!--
  A person's card: a head that opens their panel (their avatar with an online dot, their name with their account as its
  tip, their pills, their share in the brand's gradient), their bars, then their slots, each opening that slot. The
  online dot comes and goes softly.
-->
<script lang="ts">
  import type { PersonCardJs } from '#lib/shared.ts';
  import Avatar from '#lib/ui/Avatar.svelte';
  import Dot from '#lib/ui/Dot.svelte';
  import HoverRow from '#lib/ui/HoverRow.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import { builds, fades, swaps } from '#lib/ui/motion.ts';
  import Bars from './Bars.svelte';
  import Pills from './Pills.svelte';
  import WorldRow from './WorldRow.svelte';

  let {
    person,
    onopen,
    onopenperson,
  }: { person: PersonCardJs; onopen: (slot: number) => void; onopenperson: (name: string) => void } = $props();
</script>

<div class="card person" data-testid="person-{person.name}" {@attach builds()}>
  <HoverRow onclick={() => onopenperson(person.name)}>
    <div class="head">
      <span class="avatar">
        <Avatar initial={person.initial} hue={person.hue} avatar={person.avatar} />
        {#if person.online}
          <span class="online" in:swaps out:fades><Dot color="var(--c-ok)" size={9} /></span>
        {/if}
      </span>
      <div class="titles">
        {#if person.accountTip}
          <Tip text={person.accountTip}>
            <span class="name heading" class:deleted={person.deleted}>{person.shownName}</span>
          </Tip>
        {:else}
          <span class="name heading">{person.shownName}</span>
        {/if}
        {#if person.lastOnline}<span class="seen" data-testid="last-online">{person.lastOnline}</span>{/if}
        <Pills pills={person.pills} />
      </div>
      <span class="percent heading">{person.percent}</span>
    </div>
  </HoverRow>
  <div class="bars"><Bars bars={person.bars} height={6} /></div>
  {#each person.worlds as world (world.slot)}
    <WorldRow {world} {onopen} />
  {/each}
</div>

<style>
  .person {
    display: flex;
    flex-direction: column;
    min-width: 0;
    padding: 8px;
  }

  .head {
    display: flex;
    flex: 1;
    align-items: center;
    gap: 12px;
    min-width: 0;
    padding: 6px;
  }

  .avatar {
    position: relative;
    display: inline-flex;
    flex: none;
  }

  .online {
    position: absolute;
    right: 0;
    bottom: 0;
    display: flex;
    align-items: center;
    justify-content: center;
    width: 13px;
    height: 13px;
    border-radius: 50%;
    background-color: var(--c-panel);
  }

  .titles {
    display: flex;
    flex: 1;
    flex-direction: column;
    align-items: flex-start;
    gap: 4px;
    min-width: 0;
  }

  .name {
    display: block;
    max-width: 100%;
    overflow: hidden;
    font-size: calc(16px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .name.deleted {
    color: var(--c-muted);
  }

  .seen {
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .percent {
    flex: none;
    background: linear-gradient(135deg, var(--c-brand-start), var(--c-brand-end));
    background-clip: text;
    -webkit-background-clip: text;
    color: transparent;
    font-size: calc(18px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }

  .bars {
    padding: 4px 6px 6px;
  }
</style>
