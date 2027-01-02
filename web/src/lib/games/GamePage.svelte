<!--
  A game's page: its name and version, its links (its own page, its options and its bug tracker on the web, then those
  Administrators added: GameLinks.svelte) and its APWorld to download; by tabs what it is, its setup guides, its
  options, and the YAML template with its presets. The texts are its world's own, in the language shown where there is
  one, else in English; another one can be picked.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { download, saveText } from '#lib/app/download.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import {
    docBase,
    docsOf,
    docTitle,
    GAME_PARTS,
    gameApworldPath,
    gameLinks,
    hue,
    initials,
    readMarkdown,
    readNote,
    worldVersion,
    yamlName,
    type GameDocJs,
    type GamePart,
  } from '#lib/shared.ts';
  import CopyTextButton from '#lib/ui/CopyTextButton.svelte';
  import GameChip from '#lib/ui/GameChip.svelte';
  import IconButton from '#lib/ui/IconButton.svelte';
  import Select from '#lib/ui/Select.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import TabPanel from '#lib/ui/TabPanel.svelte';
  import Tabs from '#lib/ui/Tabs.svelte';
  import { builds } from '#lib/ui/motion.ts';
  import GameLinks from './GameLinks.svelte';
  import Markdown from './Markdown.svelte';
  import OptionList from './OptionList.svelte';
  import type { GamesState } from './games.svelte.ts';

  let {
    games,
    administrator,
    game,
    part,
    onpart,
    onback,
  }: {
    games: GamesState;
    administrator: boolean;
    game: string;
    part: GamePart;
    onpart: (part: GamePart) => void;
    onback: () => void;
  } = $props();

  const tabs = $props.id();
  let info = $state(0);
  let manual = $state(0);
  /** The preset whose YAML shows; -1: the template. */
  let preset = $state(-1);
  let editing = $state(false);

  const guide = $derived(games.guide?.game === game ? games.guide : null);
  const version = $derived(guide ? worldVersion(guide.version) : null);
  const infos = $derived(guide ? docsOf(guide, 'info', t().language) : []);
  const manuals = $derived(guide ? docsOf(guide, 'guide', t().language) : []);
  const yaml = $derived(guide ? (guide.presets[preset]?.template ?? guide.template) : '');

  $effect(() => untrack(() => void games.open(game)));
</script>

{#snippet documents(docs: GameDocJs[], picked: number, onpick: (at: number) => void, none: string)}
  {@const doc = docs[picked] ?? docs[0]}
  {#if guide && doc}
    <div class="card document">
      {#if docs.length > 1}
        <Select
          options={docs.map((one, at) => ({ value: at, label: docTitle(t(), one) }))}
          selected={docs.indexOf(doc)}
          onselect={onpick}
          label={t().games.document}
          maxLabel={260}
          testid="game-document"
        />
      {/if}
      {#if doc.kind === 'guide'}
        <p class="muted">
          {[doc.description, doc.authors.length > 0 ? t().games.by(doc.authors.join(', ')) : '']
            .filter(Boolean)
            .join(' · ')}
        </p>
      {/if}
      <Markdown blocks={readMarkdown(doc.text)} base={docBase(guide, doc)} />
      <p class="muted">{t().games.fromItsWorld}</p>
    </div>
  {:else}
    <p class="muted">{none}</p>
  {/if}
{/snippet}

<div class="game" data-testid="game-page" {@attach builds(() => (guide ? 'game' : 'loading'))}>
  <div class="head">
    <IconButton icon="BACK" label={t().games.back} onclick={onback} testid="game-back" />
    <GameChip initials={initials(game)} hue={hue(game)} {game} size={40} />
    <div class="titles">
      <h1 class="title heading">{game}</h1>
      {#if guide}
        <p class="muted">
          {[version && t().games.worldVersion(version), t().games.archipelago(guide.release)]
            .filter(Boolean)
            .join(' · ')}
        </p>
      {/if}
    </div>
  </div>
  {#if guide}
    {#if guide.needsFile}<p class="warn" data-testid="game-needs-file">{t().games.needsFile(guide.needsFile)}</p>{/if}
    <section class="card links" data-testid="game-links">
      <div class="row">
        {#if guide.apworld}
          <SmallButton onclick={() => download(gameApworldPath(game))}>{t().games.download}</SmallButton>
        {/if}
        {#each gameLinks(t(), guide) as link, at (at)}
          <a class="link" href={link.url} target="_blank" rel="noreferrer">{link.title}</a>
        {/each}
        {#if administrator && !editing}
          <span class="end"><SmallButton onclick={() => (editing = true)}>{t().games.editLinks}</SmallButton></span>
        {/if}
      </div>
      {#if guide.apworld}<p class="muted">{t().games.downloadNote(guide.apworld)}</p>{/if}
      {#if editing}
        <GameLinks
          links={guide.links}
          onsave={(links) => games.setLinks(game, links)}
          onclose={() => (editing = false)}
        />
      {/if}
    </section>
    <Tabs
      id={tabs}
      label={t().games.parts}
      options={GAME_PARTS.map((value) => ({ value, label: t().games.part[value] }))}
      selected={part}
      onselect={onpart}
    />
    <TabPanel {tabs} value="about" active={part === 'about'}>
      {#if guide.about}<Markdown blocks={readNote(guide.about)} base={null} testid="game-about" />{/if}
      {#if infos.length > 0 || !guide.about}
        {@render documents(infos, info, (at) => (info = at), t().games.noInfo)}
      {/if}
    </TabPanel>
    <TabPanel {tabs} value="guide" active={part === 'guide'}>
      {@render documents(manuals, manual, (at) => (manual = at), t().games.noGuide)}
    </TabPanel>
    <TabPanel {tabs} value="options" active={part === 'options'}>
      <OptionList groups={guide.groups} />
    </TabPanel>
    <TabPanel {tabs} value="yaml" active={part === 'yaml'}>
      {#if yaml}
        <div class="card document">
          <p class="muted">{t().games.yamlNote}</p>
          <div class="row">
            {#if guide.presets.length > 0}
              <Select
                options={[
                  { value: -1, label: t().games.noPreset },
                  ...guide.presets.map(({ name }, at) => ({ value: at, label: name })),
                ]}
                selected={preset}
                onselect={(at) => (preset = at)}
                label={t().games.preset}
                maxLabel={220}
                testid="game-preset"
              />
            {/if}
            <CopyTextButton text={() => yaml} />
            <SmallButton onclick={() => saveText(yamlName(game, guide.presets[preset]?.name ?? null), yaml)}>
              {t().games.saveYaml}
            </SmallButton>
          </div>
          <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
          <pre class="yaml" tabindex="0" data-testid="game-yaml">{yaml}</pre>
        </div>
      {:else}
        <p class="muted">{t().games.noTemplate}</p>
      {/if}
    </TabPanel>
  {:else if games.guideProblem}
    <p class="problem" role="alert">{games.guideProblem}</p>
    <span><SmallButton onclick={() => void games.open(game)}>{t().games.tryAgain}</SmallButton></span>
  {:else}
    <p class="muted">{t().games.loadingGame}</p>
  {/if}
</div>

<style>
  .warn {
    color: var(--c-warn-text);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.45;
  }

  .game {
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
    overflow-wrap: anywhere;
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

  .links,
  .document {
    display: flex;
    flex-direction: column;
    gap: 12px;
    min-width: 0;
    padding: 16px;
  }

  .document > :global(.trigger) {
    align-self: flex-start;
  }

  .row {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px 16px;
  }

  .end {
    margin-left: auto;
  }

  .link {
    color: var(--c-accent);
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    text-decoration: underline;
    text-underline-offset: 2px;
  }

  .yaml {
    max-height: 70vh;
    margin: 0;
    padding: 12px;
    overflow: auto;
    border-radius: var(--r-8);
    background-color: var(--c-panel-alt);
    font-family: var(--font-mono);
    font-size: 12.5px;
    line-height: 1.5;
    user-select: text;
  }
</style>
