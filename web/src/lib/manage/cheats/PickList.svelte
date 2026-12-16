<!--
  The list with ticks of a cheat for several (manage/AdminCheats.kt's pickList): its search, how many are picked,
  "available" (check a location from the slot: only its locations the logic reaches now; where the logic can't say,
  why, not pressable), "all shown" and "none", a divider, then the rows the search shows (a windowed list about eight
  rows high) or a note instead. A ticked item given more than once has its copies' "-" and "+". [narrow]: the search
  above the buttons. Ticks no more than one cheat takes. As wide as the card.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import type { CheatFormJs, CheatFormViewJs, CheatTextsJs, PickRowJs } from '#lib/shared.ts';
  import Check from '#lib/ui/Check.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import WindowedColumn from '#lib/ui/WindowedColumn.svelte';
  import { cheatLimitsShown } from './cheats.svelte.ts';
  import SwitchChip from './SwitchChip.svelte';

  /** The old app's field height, the list's height, a row's height and the room kept for the list's scroll bar. */
  const CONTROL_HEIGHT = 34;
  const LIST_HEIGHT = 230;
  const ROW_HEIGHT = 28;
  const BAR_ROOM = 16;

  let {
    c,
    form,
    view,
    narrow,
    onform,
  }: {
    c: CheatTextsJs;
    form: CheatFormJs;
    view: CheatFormViewJs;
    narrow: boolean;
    onform: (next: CheatFormJs) => void;
  } = $props();

  const rows = $derived(Array.from(view.rows));
</script>

{#snippet buttons()}
  <span class="picked" data-testid="cheat-picked">{view.picked}</span>
  {#if view.switchable}
    <Tip text={view.availableTip}>
      <SwitchChip
        text={c.available}
        on={view.narrowed}
        enabled={view.availableKnown}
        testid="cheat-available"
        onchange={(on) => onform(form.withOnlyAvailable(on))}
      />
    </Tip>
  {/if}
  <span data-testid="cheat-all-shown">
    <SmallButton onclick={() => onform(form.withAllShown(view))}>{c.allShown}</SmallButton>
  </span>
  <span data-testid="cheat-none"><SmallButton onclick={() => onform(form.withNone())}>{c.none}</SmallButton></span>
{/snippet}

<div class="pick-list" data-testid="cheat-pick-list">
  {#if narrow}
    <TextField
      value={form.query}
      oninput={(query) => onform(form.withQuery(query))}
      placeholder={t().common.search}
      label={t().common.search}
      clearable
      minHeight={CONTROL_HEIGHT}
    />
    <div class="buttons">{@render buttons()}</div>
  {:else}
    <div class="buttons">
      <span class="search">
        <TextField
          value={form.query}
          oninput={(query) => onform(form.withQuery(query))}
          placeholder={t().common.search}
          label={t().common.search}
          clearable
          minHeight={CONTROL_HEIGHT}
        />
      </span>
      {@render buttons()}
    </div>
  {/if}
  <div class="divider"></div>
  {#if view.note !== null}
    <p class="note" data-testid="cheat-note">{view.note}</p>
  {:else}
    <WindowedColumn items={rows} windowed key={(row: PickRowJs) => row.key} maxHeight={LIST_HEIGHT}>
      {#snippet row(row: PickRowJs)}
        {@const count = form.count(row.key)}
        <div class="row" style:min-height="{ROW_HEIGHT}px" style:padding-right="{BAR_ROOM}px" data-testid="cheat-row">
          <span class="grow">
            <Check
              label={row.label}
              checked={count > 0}
              controlled
              enabled={count > 0 || form.pickCount < cheatLimitsShown.maxPicks}
              onchange={(on) => onform(form.withTick(row.key, on))}
            />
          </span>
          {#if count > 0 && row.countable}
            <span data-testid="cheat-less">
              <SmallButton onclick={() => onform(form.withCount(row.key, -1))}>-</SmallButton>
            </span>
            <span class="count" data-testid="cheat-count">{count}</span>
            <span data-testid="cheat-more">
              <SmallButton onclick={() => onform(form.withCount(row.key, 1))}>+</SmallButton>
            </span>
          {/if}
        </div>
      {/snippet}
    </WindowedColumn>
  {/if}
</div>

<style>
  .pick-list {
    display: flex;
    flex-direction: column;
    gap: 6px;
    padding: 8px;
    border-radius: var(--r-10);
    box-shadow: inset 0 0 0 1px var(--c-border);
  }

  .buttons {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .search {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-width: 0;
  }

  .picked {
    flex: none;
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }

  .note {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .row {
    display: flex;
    align-items: center;
    gap: 6px;
  }

  .grow {
    flex: 1;
    min-width: 0;
  }

  .count {
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }
</style>
