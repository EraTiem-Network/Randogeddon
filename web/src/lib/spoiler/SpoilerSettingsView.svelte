<!--
  What the seed was made with (dashboard/SpoilerViews.kt's SpoilerSettingsView): its own settings, each slot's options
  (folded: there are many), and what its worlds wrote into the log besides (a game's prices, its starting items), as
  they wrote it. Its failure where the settings would be; nothing at all for a log without any.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import type { SpoilerOptionJs } from '#lib/shared.ts';
  import FoldRow from '#lib/ui/FoldRow.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import Section from '#lib/ui/Section.svelte';
  import SlotTag from './SlotTag.svelte';
  import { SpoilerSettingsState } from './spoiler.svelte.ts';

  let { app, id, narrow }: { app: Requester; id: string; narrow: boolean } = $props();

  const card = untrack(() => new SpoilerSettingsState(app, id));
  let open = $state<Set<string>>(new Set());

  const s = $derived(t().spoiler);
  const settings = $derived(card.settings);

  $effect(() => {
    void card.load();
  });

  function toggle(key: string) {
    const next = new Set(open);
    if (next.has(key)) next.delete(key);
    else next.add(key);
    open = next;
  }
</script>

{#snippet options(list: SpoilerOptionJs[])}
  <div class="options" class:narrow>
    {#each list as option, j (j)}
      <div class="option" class:odd={j % 2 === 1} class:stacked={narrow}>
        <span class="name">{option.name}</span>
        <span class="value">{option.value}</span>
      </div>
    {/each}
  </div>
{/snippet}

{#if settings === null}
  {#if card.problem}
    <Section title={s.settings} subtitle={s.settingsSubtitle}>
      <p class="problem">{card.problem}</p>
    </Section>
  {/if}
{:else if !settings.empty}
  <Section title={s.settings} subtitle={s.settingsSubtitle}>
    <div class="card list" data-testid="spoiler-settings">
      {#if settings.general.length > 0}
        <FoldRow open={open.has('general')} ontoggle={() => toggle('general')} {narrow} testid="settings-general">
          <span class="title grow">{s.generalSettings}</span>
          <Pill text={s.options(settings.general.length)} color="var(--c-muted)" />
        </FoldRow>
        {#if open.has('general')}{@render options(Array.from(settings.general))}{/if}
      {/if}
      {#each settings.slots as slot, i (slot.number)}
        {#if settings.general.length > 0 || i > 0}<div class="divider"></div>{/if}
        <FoldRow open={open.has(`slot ${slot.number}`)} ontoggle={() => toggle(`slot ${slot.number}`)} {narrow}>
          <SlotTag name={slot.name} hue={slot.hue} />
          <span class="title grow one-line">{slot.game}</span>
          <Pill text={s.options(slot.options.length)} color="var(--c-muted)" />
        </FoldRow>
        {#if open.has(`slot ${slot.number}`)}{@render options(Array.from(slot.options))}{/if}
      {/each}
      {#each settings.sections as section, i (i)}
        {#if settings.general.length > 0 || settings.slots.length > 0 || i > 0}<div class="divider"></div>{/if}
        <FoldRow open={open.has(`section ${i}`)} ontoggle={() => toggle(`section ${i}`)} {narrow}>
          <span class="title grow">{section.title}</span>
        </FoldRow>
        {#if open.has(`section ${i}`)}
          <div class="section-text" class:narrow>
            <pre class="mono">{section.text}</pre>
            {#if section.more}<p class="more">{s.moreInRaw}</p>{/if}
          </div>
        {/if}
      {/each}
    </div>
  </Section>
{/if}

<style>
  .list {
    display: flex;
    flex-direction: column;
  }

  .title {
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-align: left;
  }

  .grow {
    flex: 1;
    min-width: 0;
  }

  .one-line {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .options {
    display: flex;
    flex-direction: column;
    padding: 0 16px 12px 38px;
  }

  .options.narrow {
    padding: 0 8px 12px;
  }

  .option {
    display: flex;
    align-items: flex-start;
    padding: 5px 10px;
    border-radius: var(--r-8);
  }

  .option.odd {
    background-color: var(--c-panel-alt);
  }

  .option.stacked {
    flex-direction: column;
  }

  .name {
    width: 280px;
    flex: none;
    padding-right: 12px;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .stacked .name {
    width: auto;
    padding-right: 0;
    font-size: calc(12px * var(--font-text-scale));
  }

  .value {
    flex: 1;
    min-width: 0;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
    overflow-wrap: anywhere;
  }

  .section-text {
    padding: 0 16px 12px 38px;
  }

  .section-text.narrow {
    padding: 0 16px 12px 12px;
  }

  .mono {
    margin: 0;
    color: var(--c-text);
    font-family: var(--font-mono);
    font-size: 12px;
    line-height: 1.4;
    white-space: pre-wrap;
    overflow-wrap: anywhere;
  }

  .more {
    padding-top: 6px;
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
  }
</style>
