<!--
  One line of the Blocked check's chain (manage/BlockedSection.kt's BlockedRow): indented by its depth, with a small
  elbow on the levels below the check asked about, its parts wrapping where the line is too narrow. A slot is its
  game's small icon (where it has one) and its name; "lies in" points on with a chevron turned to the right.
-->
<script lang="ts">
  import { gameIcons } from '#lib/app/gameicons.svelte.ts';
  import Icon from '#lib/icons/Icon.svelte';
  import type { BlockedLineJs } from '#lib/shared.ts';

  let { line }: { line: BlockedLineJs } = $props();

  const icons = gameIcons();
  const parts = $derived(Array.from(line.parts));

  $effect(() => {
    if (parts.some((p) => p.game)) icons?.ensure();
  });
</script>

{#snippet gameIcon(game: string | null | undefined)}
  {@const path = icons?.path(game) ?? null}
  {#if path}<img class="icon" src={path} alt="" draggable="false" />{/if}
{/snippet}

<div class="row" style:padding-left="{line.indent}px" data-testid="blocked-line">
  {#if line.elbow}
    <svg class="elbow" width="10" height="18" aria-hidden="true">
      <path d="M1.5 0V10.8H10" fill="none" style:stroke="var(--c-muted)" stroke-width="1.5" stroke-linecap="round" />
    </svg>
  {/if}
  <div class="parts">
    {#each parts as part, i (i)}
      {#if part.kind === 'slot'}
        <span class="slot">
          {@render gameIcon(part.game)}
          <span class="words" style:font-weight={part.weight}>{part.text}</span>
        </span>
      {:else if part.kind === 'icon'}
        {@render gameIcon(part.game)}
      {:else if part.kind === 'arrow'}
        <span class="arrow"><Icon name="CHEVRON" size={12} color={part.color} /></span>
      {:else if part.kind === 'mark'}
        <Icon name="CHECK" size={14} color={part.color} />
      {:else}
        <span class="words" style:color={part.color} style:font-weight={part.weight}>{part.text}</span>
      {/if}
    {/each}
  </div>
</div>

<style>
  .row {
    display: flex;
    gap: 6px;
  }

  .elbow {
    flex: none;
  }

  .parts {
    display: flex;
    flex: 1;
    flex-wrap: wrap;
    align-items: center;
    gap: 2px 5px;
    min-width: 0;
  }

  .slot {
    display: inline-flex;
    align-items: center;
    gap: 5px;
  }

  .words {
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .icon {
    display: block;
    flex: none;
    width: 14px;
    height: 14px;
    object-fit: contain;
  }

  .arrow {
    display: inline-flex;
    transform: rotate(-90deg);
  }
</style>
