<!--
  One tracker pack (manage/AdminTrackerPacks.kt's PackCard): its name and version (and its zip's size), its game and
  variant as choices (the suggested game shown until one is set: it counts as chosen once the pack is switched on),
  its use, what its maps place of the game's checks, how many items its item grid has, its notes, its deletion (asked
  once more). The rows wrap on a narrow page. [enabled]: nothing else goes on.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { adminTexts, type TrackerPackJs } from '#lib/shared.ts';
  import Check from '#lib/ui/Check.svelte';
  import Confirm from '#lib/ui/Confirm.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import Select from '#lib/ui/Select.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';

  let {
    pack,
    games,
    release,
    enabled,
    onset,
    ondelete,
  }: {
    pack: TrackerPackJs;
    games: string[];
    release: string | null | undefined;
    enabled: boolean;
    onset: (body: string) => void;
    ondelete: () => void;
  } = $props();

  let deleting = $state(false);

  const p = $derived(adminTexts(t()).trackerPacks);
  const card = $derived(pack.card(t(), games, release ?? null));
</script>

<div class="card pack" data-testid="admin-pack">
  <div class="head">
    <span class="name">{card.name}</span>
    <span class="size">{card.size}</span>
    {#if enabled && !deleting}
      <span data-testid="admin-pack-delete">
        <SmallButton onclick={() => (deleting = true)}>{p.delete}</SmallButton>
      </span>
    {/if}
  </div>
  <div class="choices">
    <span class="labeled">
      <span class="label">{p.game}</span>
      {#if card.gameTip != null}<InfoTip text={card.gameTip} />{/if}
      <Select
        options={Array.from(card.games, (option) => ({ value: option.value, label: option.label }))}
        selected={card.game}
        onselect={(chosen) => {
          const body = pack.gameBody(chosen);
          if (enabled && body != null) onset(body);
        }}
        label={p.game}
        minHeight={34}
        maxLabel={220}
        testid="admin-pack-game"
      />
    </span>
    {#if card.suggestedTip != null}
      <span class="suggested">
        <Pill text={p.suggested} color="var(--c-warn)" />
        <InfoTip text={card.suggestedTip} />
      </span>
    {/if}
    {#if card.variants.length > 1}
      <span class="labeled">
        <span class="label">{p.variant}</span>
        <Select
          options={Array.from(card.variants, (option) => ({ value: option.value, label: option.label }))}
          selected={pack.variant}
          onselect={(chosen) => {
            const body = pack.variantBody(chosen);
            if (enabled && body != null) onset(body);
          }}
          label={p.variant}
          minHeight={34}
          maxLabel={180}
          testid="admin-pack-variant"
        />
      </span>
    {/if}
    <span data-testid="admin-pack-in-use">
      <Check
        label={p.inUse}
        checked={pack.inUse}
        tip={p.inUseTip}
        enabled={enabled && card.inUseEnabled}
        controlled
        onchange={(on) => onset(pack.useBody(on))}
      />
    </span>
  </div>
  {#if card.warning != null}<p class="warning">{card.warning}</p>{/if}
  <div class="lines">
    {#each card.lines as line, i (i)}
      <span class="line-row">
        <span class="line" class:strong={line.strong} style:color={line.color}>{line.text}</span>
        {#if line.tip != null}<InfoTip text={line.tip} />{/if}
      </span>
    {/each}
  </div>
  {#if deleting}
    <Confirm
      question={card.deleteQuestion}
      yes={p.yesDelete}
      danger
      onyes={() => {
        deleting = false;
        ondelete();
      }}
      oncancel={() => (deleting = false)}
      testid="admin-pack-delete-question"
    />
  {/if}
</div>

<style>
  .pack {
    display: flex;
    flex-direction: column;
    gap: 8px;
    padding: 12px;
    background-color: var(--c-panel-alt);
  }

  .head {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .name {
    display: -webkit-box;
    flex: 1;
    min-width: 0;
    overflow: hidden;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    line-clamp: 2;
    font-size: calc(14px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .size {
    flex: none;
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }

  .choices {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 6px 12px;
  }

  /* One height for every option, so labels and dropdowns line up in their rows */
  .labeled {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    min-height: var(--field-h);
  }

  .label {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .suggested {
    display: inline-flex;
    align-items: center;
    gap: 4px;
  }

  .warning {
    color: var(--c-warn);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .lines {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 4px 12px;
  }

  .line-row {
    display: inline-flex;
    align-items: center;
    gap: 4px;
    min-width: 0;
  }

  .line {
    overflow: hidden;
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .line.strong {
    font-weight: 600;
  }
</style>
