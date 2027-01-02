<!--
  The games one can generate with: how to take part with one, a search, and a card each (its icon, its version, whether
  it is an APWorld of its own, what it is); a click opens its page ([game], GamePage.svelte). The list stays had while
  one looks at a game.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { findGames, hue, initials, pickerColumns, worldVersion, type GamePart } from '#lib/shared.ts';
  import FoldRow from '#lib/ui/FoldRow.svelte';
  import GameChip from '#lib/ui/GameChip.svelte';
  import HoverRow from '#lib/ui/HoverRow.svelte';
  import IconButton from '#lib/ui/IconButton.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import { builds } from '#lib/ui/motion.ts';
  import GamePage from './GamePage.svelte';
  import { GamesState } from './games.svelte.ts';

  let {
    app,
    administrator,
    game,
    part,
    ongame,
    onpart,
    onback,
  }: {
    app: Requester;
    /** Adds links to a game. */
    administrator: boolean;
    /** The game shown; `null`: the list. */
    game: string | null;
    part: GamePart;
    /** A game opened; `null`: back to the list. */
    ongame: (game: string | null) => void;
    onpart: (part: GamePart) => void;
    onback: () => void;
  } = $props();

  const games = untrack(() => new GamesState(app));
  let width = $state(0);
  let query = $state('');
  let howTo = $state(false);

  const index = $derived(games.index);
  const found = $derived(index ? findGames(index.games, query) : []);
  const columns = $derived(pickerColumns(width));

  $effect(() => {
    if (game === null) untrack(() => void games.load());
  });
</script>

{#if game !== null}
  {#key game}
    <GamePage {games} {administrator} {game} {part} {onpart} onback={() => ongame(null)} />
  {/key}
{:else}
  <div class="games" bind:clientWidth={width} data-testid="games" {@attach builds(() => (index ? 'games' : 'loading'))}>
    <div class="head">
      <IconButton icon="BACK" label={t().dialogs.back} onclick={onback} testid="games-back" />
      <div class="titles">
        <h1 class="title heading">{t().games.title}</h1>
        {#if index}
          <p class="muted">{t().games.subtitle(t().number(index.games.length), index.release)}</p>
        {/if}
      </div>
    </div>
    {#if index}
      <section class="card">
        <FoldRow open={howTo} ontoggle={() => (howTo = !howTo)} testid="games-how-to">
          <span class="how-to">{t().games.howTo}</span>
        </FoldRow>
        {#if howTo}
          <ol class="steps">
            {#each t().games.steps as [step, text] (step)}
              <li><strong>{step}</strong><span class="muted">{text}</span></li>
            {/each}
          </ol>
        {/if}
      </section>
      <TextField bind:value={query} placeholder={t().games.search} label={t().games.search} clearable minHeight={40} />
      {#if found.length === 0}<p class="muted">{t().games.none}</p>{/if}
      <div class="grid" style:grid-template-columns="repeat({columns}, minmax(0, 1fr))">
        {#each found as entry (entry.game)}
          {@const version = worldVersion(entry.version)}
          <div class="card entry" data-testid="game-card">
            <HoverRow onclick={() => ongame(entry.game)} label={entry.game}>
              <div class="inner">
                <GameChip initials={initials(entry.game)} hue={hue(entry.game)} game={entry.game} size={40} />
                <div class="texts">
                  <span class="name-row">
                    <span class="name">{entry.game}</span>
                    {#if entry.apworld}<Pill text={t().games.apworld} />{/if}
                    {#if entry.needsFile}<Pill text={t().games.needsRom} color="var(--c-warn)" />{/if}
                    {#if version}<span class="muted version">{version}</span>{/if}
                  </span>
                  <span class="muted about">{entry.about}</span>
                </div>
              </div>
            </HoverRow>
          </div>
        {/each}
      </div>
    {:else if games.indexProblem}
      <p class="problem" role="alert">{games.indexProblem}</p>
      <span><SmallButton onclick={() => void games.load()}>{t().games.tryAgain}</SmallButton></span>
    {:else}
      <p class="muted">{t().games.loading}</p>
    {/if}
  </div>
{/if}

<style>
  .games {
    display: flex;
    flex-direction: column;
    gap: 16px;
    min-width: 0;
  }

  .head {
    display: flex;
    align-items: center;
    gap: 10px;
  }

  .titles {
    flex: 1;
    min-width: 0;
  }

  .title {
    font-size: calc(20px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }

  .muted {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.45;
  }

  .problem {
    color: var(--c-trap);
    line-height: 1.4;
  }

  .how-to {
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
  }

  .steps {
    display: flex;
    flex-direction: column;
    gap: 10px;
    margin: 0;
    padding: 4px 20px 16px 40px;
    list-style: decimal;
  }

  .steps li {
    font-size: calc(13.5px * var(--font-text-scale));
    line-height: 1.45;
  }

  .steps .muted {
    display: block;
    max-width: 760px;
  }

  .grid {
    display: grid;
    gap: 12px;
  }

  .entry {
    display: flex;
    flex-direction: column;
    min-width: 0;
    padding: 4px;
  }

  .entry > :global(.hover-row) {
    flex: 1;
    align-items: flex-start;
  }

  .inner {
    display: flex;
    flex: 1;
    gap: 12px;
    min-width: 0;
    padding: 10px;
  }

  .texts {
    display: flex;
    flex: 1;
    flex-direction: column;
    gap: 4px;
    min-width: 0;
  }

  .name-row {
    display: flex;
    align-items: center;
    gap: 8px;
    min-width: 0;
  }

  .name {
    min-width: 0;
    overflow: hidden;
    font-size: calc(14px * var(--font-text-scale));
    font-weight: 700;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .version {
    flex: none;
    margin-left: auto;
    font-size: calc(11.5px * var(--font-text-scale));
  }

  .about {
    display: -webkit-box;
    overflow: hidden;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
  }
</style>
