<!--
  A game's options by their groups: each one's name (and how the YAML calls it), what it does, in its world's words,
  and what it takes, its default marked. A group folds (one its world folds starts folded); a search goes through all.
-->
<script lang="ts">
  import { SvelteSet } from 'svelte/reactivity';
  import { untrack } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { findOptions, optionDefault, optionRange, readNote, type GameGuideJs } from '#lib/shared.ts';
  import FoldRow from '#lib/ui/FoldRow.svelte';
  import Mono from '#lib/ui/Mono.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import Markdown from './Markdown.svelte';

  let { groups }: { groups: GameGuideJs['groups'] } = $props();

  let query = $state('');
  const folded = new SvelteSet(untrack(() => groups.filter(({ collapsed }) => collapsed).map(({ name }) => name)));
  const found = $derived(findOptions(groups, query));
  const searching = $derived(query.trim() !== '');
</script>

{#if groups.length === 0}
  <p class="muted">{t().games.noOptions}</p>
{:else}
  <TextField
    bind:value={query}
    placeholder={t().games.findOption}
    label={t().games.findOption}
    clearable
    minHeight={40}
  />
  {#if found.length === 0}<p class="muted">{t().common.nothingFound}</p>{/if}
  {#each found as group (group.name)}
    {@const open = searching || !folded.has(group.name)}
    <section class="card" data-testid="option-group">
      <FoldRow
        {open}
        ontoggle={() => {
          if (!folded.delete(group.name)) folded.add(group.name);
        }}
      >
        <span class="group">{group.name}</span>
        <span class="muted">{t().number(group.options.length)}</span>
      </FoldRow>
      {#if open}
        <div class="options">
          {#each group.options as option (option.name)}
            {@const range = optionRange(t(), option)}
            {@const standard = optionDefault(option)}
            <div class="option" data-testid="game-option">
              <div class="name-row">
                <span class="name">{option.label}</span>
                <span class="muted"><Mono text={option.name} size={11.5} /></span>
              </div>
              {#if option.text}<Markdown blocks={readNote(option.text)} base={null} testid="option-text" />{/if}
              {#if option.values.length > 0}
                <div class="values">
                  {#each option.values as value (value)}
                    <span class="value" class:standard={value === standard}>{value}</span>
                  {/each}
                </div>
              {/if}
              {#if range || (standard !== null && !option.values.includes(standard))}
                <p class="muted">
                  {[range, standard !== null ? `${t().games.default}: ${standard}` : ''].filter(Boolean).join(' · ')}
                </p>
              {/if}
            </div>
          {/each}
        </div>
      {/if}
    </section>
  {/each}
{/if}

<style>
  .group {
    font-size: calc(14px * var(--font-text-scale));
    font-weight: 700;
  }

  .muted {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.45;
    overflow-wrap: anywhere;
  }

  .options {
    display: flex;
    flex-direction: column;
    padding: 0 16px 8px;
  }

  .option {
    display: flex;
    flex-direction: column;
    gap: 6px;
    padding: 12px 0;
    border-top: 1px solid var(--c-border);
    user-select: text;
  }

  .name-row {
    display: flex;
    flex-wrap: wrap;
    align-items: baseline;
    gap: 2px 10px;
  }

  .name {
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
  }

  .values {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }

  .value {
    padding: 2px 8px;
    border-radius: var(--r-pill);
    background-color: var(--c-panel-alt);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    overflow-wrap: anywhere;
  }

  .value.standard {
    background-color: color-mix(in srgb, var(--c-accent) 18%, transparent);
    color: var(--c-accent);
    font-weight: 600;
  }
</style>
