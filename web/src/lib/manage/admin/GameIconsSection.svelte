<!--
  The game icons: the games of current and past sessions without one (each with its upload), an upload for a game typed
  in, then every icon (its picture as its chip shows it, its game, its size, its replacement and removal, asked once
  more). A picked picture is compacted in the browser to the icons' edge on its longer side first (a smaller one goes as
  it is); the gateway checks what arrives. Every chip on the page shows a change.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { gameIcons } from '#lib/app/gameicons.svelte.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { adminTexts } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import FilePicker from '#lib/ui/FilePicker.svelte';
  import GameChip from '#lib/ui/GameChip.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Section from '#lib/ui/Section.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import { GameIconsState, limits } from './admin.svelte.ts';
  import type { ImageTools } from './images.ts';

  let { app, images }: { app: Requester; images?: ImageTools } = $props();

  const chips = gameIcons();
  const icons = untrack(() => new GameIconsState(app, () => chips?.forget(), images));
  let picker: FilePicker | undefined = $state();
  /** The game whose picture is being picked. */
  let target: string | null = null;

  $effect(() => {
    void icons.load();
  });

  const g = $derived(adminTexts(t()).gameIcons);
  const idle = $derived(icons.busy === null);

  function upload(game: string) {
    if (icons.busy !== null || game.trim() === '') return;
    target = game;
    picker?.pick();
  }

  function typed(value: string) {
    if (value.length > limits.gameNameMax) icons.other = value.slice(0, limits.gameNameMax);
  }
</script>

<FilePicker
  bind:this={picker}
  kind="gameicon"
  accept=".png,.jpg,.jpeg,.gif,.webp"
  binary
  maxBytes={limits.gameIconBytes}
  onproblem={(file, problem) => icons.pickProblem(file, problem)}
  onpicked={(files) => {
    const file = files[0];
    if (file && target !== null) void icons.upload(target, file);
  }}
  testid="admin-game-icon-file"
/>

<Section title={g.title} subtitle={g.subtitle}>
  {#snippet actions()}<InfoTip text={g.tip} />{/snippet}
  <div class="card icons" data-testid="admin-game-icons">
    {#if icons.problem}<p class="line trap">{icons.problem}</p>{/if}
    {#if icons.busy !== null}<p class="line muted" data-testid="admin-game-icons-busy">{icons.busy}</p>{/if}
    {#if icons.outcome}
      <p class="line" class:ok={icons.outcome.ok} class:trap={!icons.outcome.ok} data-testid="admin-game-icons-said">
        {icons.outcome.text}
      </p>
    {/if}
    {#if icons.removing !== null}
      {@const game = icons.removing}
      <div class="column" data-testid="admin-game-icons-question">
        <p class="text">{g.removeQuestion(game)}</p>
        <div class="row">
          <span data-testid="admin-game-icons-yes-remove">
            <Button danger onclick={() => void icons.remove(game)}>{g.yesRemove}</Button>
          </span>
          <span data-testid="admin-game-icons-cancel">
            <Button onclick={() => (icons.removing = null)}>{t().common.cancel}</Button>
          </span>
        </div>
      </div>
    {/if}
    {#if icons.list === null}
      <p class="text muted">{icons.problem === null ? g.listing : '…'}</p>
    {:else}
      <!-- The games of the sessions still without one -->
      <h3 class="strong">{g.missing}</h3>
      {#if icons.list.missing.length === 0}<p class="line muted">{g.noneMissing}</p>{/if}
      <div class="missing">
        {#each icons.list.missing as row (row.game)}
          <span class="missing-game" data-testid="admin-game-icon-missing">
            <GameChip initials={row.initials} hue={row.hue} size={28} game={row.game} />
            <span class="name">{row.game}</span>
            {#if idle}<SmallButton onclick={() => upload(row.game)}>{g.upload}</SmallButton>{/if}
          </span>
        {/each}
      </div>
      <!-- A game typed in (one no session has yet) -->
      <div class="row center">
        <span class="other">
          <TextField bind:value={icons.other} placeholder={g.gameName} label={g.gameName} oninput={typed} />
        </span>
        {#if idle && icons.other.trim() !== ''}
          <span data-testid="admin-game-icon-other-upload">
            <SmallButton onclick={() => upload(icons.other.trim())}>{g.upload}</SmallButton>
          </span>
        {/if}
      </div>
      {#if icons.list.icons.length === 0}<p class="text muted">{g.noneYet}</p>{/if}
      <div class="grid">
        {#each icons.list.icons as row (row.game)}
          <!-- One icon: its picture as its chip shows it, its game, its size, and its replacement and removal -->
          <div class="icon-row" data-testid="admin-game-icon">
            <GameChip initials={row.initials} hue={row.hue} size={40} game={row.game} />
            <span class="about">
              <span class="game">{row.game}</span>
              {#if row.sized != null}<span class="sized">{row.sized}</span>{/if}
            </span>
            {#if idle}
              <span data-testid="admin-game-icon-replace">
                <SmallButton onclick={() => upload(row.game)}>{g.replace}</SmallButton>
              </span>
              <span data-testid="admin-game-icon-remove">
                <SmallButton onclick={() => (icons.removing = row.game)}>{g.remove}</SmallButton>
              </span>
            {/if}
          </div>
        {/each}
      </div>
    {/if}
  </div>
</Section>

<style>
  .icons {
    display: flex;
    flex-direction: column;
    gap: 12px;
    padding: 16px;
  }

  .column {
    display: flex;
    flex-direction: column;
    gap: 8px;
  }

  .row {
    display: flex;
    gap: 8px;
  }

  .row.center {
    align-items: center;
  }

  .line {
    white-space: pre-line;
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .text {
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .strong {
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .muted {
    color: var(--c-muted);
  }

  .ok {
    color: var(--c-ok-text);
  }

  .trap {
    color: var(--c-trap);
  }

  .missing {
    display: flex;
    flex-wrap: wrap;
    gap: 8px;
  }

  .missing-game {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    min-width: 0;
  }

  .name {
    overflow: hidden;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .other {
    display: flex;
    flex: 0 1 360px;
    flex-direction: column;
    min-width: 0;
  }

  /* As many columns as fit */
  .grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(min(100%, 340px), 1fr));
    gap: 12px 24px;
  }

  .icon-row {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 6px 10px;
    min-width: 0;
  }

  .about {
    display: flex;
    flex: 1 1 120px;
    flex-direction: column;
    min-width: 0;
  }

  .game {
    overflow: hidden;
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .sized {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
