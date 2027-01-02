<!--
  What blocks a check of a running session, for its Session-Managers, its support ([support]) and Administrators: pick a
  slot (one with checks left) and one of its open checks, or one of its items (Check | Item), and the session's logic
  tells which items it waits for, where they lie and what those wait for in turn. The checks' names along the chain,
  every way (else only the nearest is worked out), and a lookup resolved fully only with their ticks (kept in this
  browser). The session's first lookup in this tab asks first; only while its logic runs. The answer as a
  picture (BlockedPicture.svelte, the map's sizes: in the card, over the window, in full screen) or as the text chain
  (Picture | Text, kept), with the summary under it; the checks kept in the picture can be released (asked first). Its state: blocked.svelte.ts.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { gameIcons } from '#lib/app/gameicons.svelte.ts';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import SizeButtons from '#lib/maps/SizeButtons.svelte';
  import type { FullScreen } from '#lib/maps/maps.svelte.ts';
  import { blockedMinutes, blockedReleaseQuestion, blockedTexts, type BlockedLineJs } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import Check from '#lib/ui/Check.svelte';
  import Confirm from '#lib/ui/Confirm.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import SearchableSelect from '#lib/ui/SearchableSelect.svelte';
  import Section from '#lib/ui/Section.svelte';
  import Segments from '#lib/ui/Segments.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import Spinner from '#lib/ui/Spinner.svelte';
  import WindowedColumn from '#lib/ui/WindowedColumn.svelte';
  import type { Settings } from '../cheats/cheats.svelte.ts';
  import type { PanelDeps } from '../manage.svelte.ts';
  import { blockedLimitsShown, BlockedState, type ReleaseAt } from './blocked.svelte.ts';
  import BlockedPicture from './BlockedPicture.svelte';
  import BlockedRow from './BlockedRow.svelte';
  import BlockedWindow from './BlockedWindow.svelte';

  /** The fields' height, and where the form goes one below the other. */
  const CONTROL_HEIGHT = 34;
  const NARROW = 600;

  let {
    app,
    id,
    support = false,
    deps,
    settings,
    screen,
  }: {
    app: Requester;
    id: string;
    support?: boolean;
    deps?: PanelDeps;
    settings?: Settings;
    screen?: FullScreen;
  } = $props();

  // One for the card: another session's is another card ({#key} around it)
  const blocked = untrack(() => new BlockedState(app, id, support, deps, settings, screen));
  $effect(() => {
    blocked.start();
    return () => blocked.stop();
  });

  const icons = gameIcons();
  const b = $derived(blockedTexts(t()));
  const s = $derived(t().sessionAdmin);
  let width = $state(1000);
  const narrow = $derived(width < NARROW);

  const slotOptions = $derived(
    (blocked.slots ?? []).map((slot) => ({
      value: String(slot.slot),
      label: slot.name,
      detail: slot.game,
      chip: { initials: slot.initials, hue: slot.hue, game: slot.game },
    })),
  );
  const checkOptions = $derived((blocked.locations ?? []).map((l) => ({ value: l, label: l, detail: '' })));
  const itemOptions = $derived((blocked.items ?? []).map((i) => ({ value: i, label: i, detail: '' })));
  const checkPlaceholder = $derived(
    blocked.slot === null
      ? b.blockedPickSlotFirst
      : blocked.locations === null
        ? '…'
        : blocked.locations.length === 0
          ? b.blockedNoChecks
          : b.blockedCheck,
  );
  const itemPlaceholder = $derived(
    blocked.slot === null
      ? b.blockedPickSlotFirst
      : blocked.items === null
        ? '…'
        : blocked.items.length === 0
          ? b.blockedNoItems
          : b.blockedPickItem,
  );

  // The answer at hand: its picture, its lines and its summary, in the form chosen; one asked fully with more of them
  const picture = $derived(blocked.answer?.picture(t(), blocked.showsEveryWay, blocked.answeredFully) ?? null);
  const lines = $derived<BlockedLineJs[]>(
    blocked.answer ? Array.from(blocked.answer.lines(t(), blocked.showsEveryWay, blocked.answeredFully)) : [],
  );
  const summary = $derived(blocked.answer?.summary(t()) ?? '');
  const toRelease = $derived(picture ? Array.from(picture.toRelease(blocked.pins)) : []);
  const panel = $derived(blocked.sizing.size === 'PANEL');
  const asking = $derived(
    blocked.askingFully
      ? b.blockedAskingFully(
          blockedMinutes(blocked.working?.seconds ?? 0),
          blockedMinutes(blocked.working?.most ?? blockedLimitsShown.fullMostSeconds),
        )
      : b.blockedAsking,
  );
  const answer = $derived(blocked.answer);
</script>

{#snippet tip()}
  <InfoTip text={b.blockedTip} />
{/snippet}

{#snippet forSlot(width: number | undefined)}
  <SearchableSelect
    options={slotOptions}
    selected={blocked.slot === null ? '' : String(blocked.slot)}
    onselect={(value) => blocked.chooseSlot(value ? Number(value) : null)}
    label={b.blockedSlot}
    placeholder={blocked.slots === null ? '…' : b.blockedSlot}
    {width}
    minHeight={CONTROL_HEIGHT}
    testid="blocked-slot"
  />
{/snippet}

{#snippet forWhat()}
  {#if blocked.byItem}
    <SearchableSelect
      options={itemOptions}
      selected={blocked.item ?? ''}
      onselect={(value) => blocked.chooseItem(value || null)}
      label={b.blockedItem}
      placeholder={itemPlaceholder}
      minHeight={CONTROL_HEIGHT}
      testid="blocked-item-pick"
    />
  {:else}
    <SearchableSelect
      options={checkOptions}
      selected={blocked.location ?? ''}
      onselect={(value) => blocked.chooseLocation(value || null)}
      label={b.blockedCheck}
      placeholder={checkPlaceholder}
      minHeight={CONTROL_HEIGHT}
      testid="blocked-check"
    />
  {/if}
{/snippet}

{#snippet what()}
  <Segments
    options={[
      { value: false, label: b.blockedCheck },
      { value: true, label: b.blockedItem },
    ]}
    selected={blocked.byItem}
    onselect={(on: boolean) => blocked.chooseByItem(on)}
    label={`${b.blockedCheck} | ${b.blockedItem}`}
    small
    testid="blocked-what"
  />
{/snippet}

{#snippet ticks()}
  <div class="ticks">
    <Check
      label={b.blockedWithNames}
      checked={blocked.withNames}
      controlled
      tip={b.blockedWithNamesTip}
      onchange={(on) => blocked.chooseWithNames(on)}
    />
    <Check
      label={b.blockedEveryWay}
      checked={blocked.everyWay}
      controlled
      tip={b.blockedEveryWayTip}
      onchange={(on) => blocked.chooseEveryWay(on)}
    />
    <Check
      label={b.blockedFull}
      checked={blocked.full}
      controlled
      tip={b.blockedFullTip}
      onchange={(on) => blocked.chooseFull(on)}
    />
  </div>
{/snippet}

{#snippet ask()}
  <span class="ask" data-testid="blocked-ask">
    <Button enabled={blocked.ready} onclick={() => blocked.ask()}>
      {blocked.byItem ? b.blockedAskItem : b.blockedAsk}
    </Button>
  </span>
{/snippet}

{#snippet askingLine()}
  {#if blocked.asking}
    <div class="asking" data-testid="blocked-asking">
      <Spinner size={12} color="var(--c-accent)" />
      <span class="muted-line">{asking}</span>
      {#if blocked.askingFully}
        <span data-testid="blocked-stop">
          <SmallButton onclick={() => void blocked.stopFull()}>{b.blockedStop}</SmallButton>
        </span>
      {/if}
    </div>
  {/if}
{/snippet}

{#snippet released()}
  {#if blocked.releaseOutcome}
    <p class="outcome" class:ok={blocked.releaseOutcome[0]} data-testid="blocked-released">
      {blocked.releaseOutcome[1]}
    </p>
  {/if}
{/snippet}

<!-- The kept checks released: the button with their count, coloured as the cheats' send button for the viewer -->
{#snippet releaseButton(at: ReleaseAt)}
  {#if toRelease.length > 0}
    <span class="release" data-testid="blocked-release-{at}">
      <Button enabled={!blocked.releasing && !blocked.asking} danger={!support} onclick={() => blocked.askRelease(at)}>
        {blocked.releasing ? b.blockedReleasing : b.blockedRelease(toRelease.length)}
      </Button>
    </span>
  {/if}
{/snippet}

{#snippet releaseConfirm(at: ReleaseAt)}
  {#if blocked.releaseQuestion === at && toRelease.length > 0 && !blocked.releasing}
    {@const checks = toRelease}
    <Confirm
      question={blockedReleaseQuestion(t(), checks, support)}
      yes={b.blockedReleaseYes}
      danger
      onyes={() => void blocked.release(checks)}
      oncancel={() => blocked.cancelRelease()}
      testid="blocked-release-confirm"
    />
  {/if}
{/snippet}

{#snippet slotName(name: string, game: string)}
  {@const path = icons?.path(game) ?? null}
  {#if path}<img class="icon" src={path} alt="" draggable="false" />{/if}
  <span class="slot-name">{name}</span>
{/snippet}

<Section title={b.blockedSection} subtitle={b.blockedSectionSubtitle} actions={tip}>
  <div class="card blocked" bind:clientWidth={width} data-testid={support ? 'support-blocked' : 'blocked'}>
    {#if narrow}
      <div class="column">
        <div class="fill">{@render forSlot(undefined)}</div>
        {@render what()}
        <div class="fill">{@render forWhat()}</div>
        {@render ticks()}
        {@render ask()}
      </div>
    {:else}
      <div class="column">
        <div class="line">
          <span class="label">{b.blockedSlot}</span>
          {@render forSlot(220)}
          {@render what()}
        </div>
        <div class="line">
          <span class="label">{blocked.byItem ? b.blockedItem : b.blockedCheck}</span>
          <div class="fill grow">{@render forWhat()}</div>
        </div>
        <div class="line">
          {@render ticks()}
          <span class="grow"></span>
          {@render ask()}
        </div>
      </div>
    {/if}
    {#if blocked.slots !== null && !blocked.logicRunning}
      <p class="muted-line" data-testid="blocked-not-running">{b.blockedNotRunning}</p>
    {/if}
    {#if blocked.confirming}
      <Confirm
        question={b.blockedConfirm}
        yes={s.showIt}
        danger
        onyes={() => blocked.confirm()}
        oncancel={() => blocked.cancelConfirm()}
        testid="blocked-confirm"
      />
    {/if}
    {@render askingLine()}
    {#if blocked.problem}<p class="problem" data-testid="blocked-problem">{blocked.problem}</p>{/if}
    {@render released()}
    {#if picture && answer}
      <div class="divider"></div>
      <div class="line">
        <Segments
          options={[
            { value: false, label: b.blockedPicture },
            { value: true, label: b.blockedText },
          ]}
          selected={blocked.asText}
          onselect={(on: boolean) => blocked.chooseText(on)}
          label={`${b.blockedPicture} | ${b.blockedText}`}
          small
          testid="blocked-view"
        />
        {#if !blocked.asText}
          <InfoTip text={b.blockedPictureTip} />
          <span class="grow"></span>
          {@render releaseButton('card')}
          <SizeButtons size={blocked.sizing.size} onsize={(to) => blocked.size(to)} />
        {/if}
      </div>
      {#if !blocked.asText}{@render releaseConfirm('card')}{/if}
      {#if blocked.asText}
        <WindowedColumn items={lines} windowed maxHeight={blockedLimitsShown.textMost}>
          {#snippet row(line: BlockedLineJs)}
            <div class="text-row"><BlockedRow {line} /></div>
          {/snippet}
        </WindowedColumn>
      {:else}
        <!-- An item's own line above its picture (the picture starts at its pill) -->
        {#if answer.isItem && lines[0]}<BlockedRow line={lines[0]} />{/if}
        <!-- Over the window its frame stays here empty, so the card keeps its height -->
        {#key picture}
          <BlockedPicture {picture} pins={blocked.pins} onpins={(pins) => blocked.setPins(pins)} away={!panel} />
        {/key}
        {#if picture.cut}<p class="muted-line">{b.blockedCut}</p>{/if}
        {#if !panel}
          <BlockedWindow label={b.blockedSection} onclose={() => blocked.size('PANEL')}>
            <div class="line">
              {#if !answer.isItem}
                <div class="heading">
                  {@render slotName(answer.slotName, answer.game)}
                  <span class="words">·</span>
                  <span class="check">{answer.location ?? ''}</span>
                </div>
              {:else}
                <div class="grow">{#if lines[0]}<BlockedRow line={lines[0]} />{/if}</div>
              {/if}
              {@render releaseButton('window')}
              <InfoTip text={b.blockedPictureTip} />
              <SizeButtons size={blocked.sizing.size} onsize={(to) => blocked.size(to)} />
            </div>
            {@render releaseConfirm('window')}
            {@render released()}
            {@render askingLine()}
            <div class="window-picture">
              {#key picture}
                <BlockedPicture
                  {picture}
                  pins={blocked.pins}
                  onpins={(pins) => blocked.setPins(pins)}
                  fill
                  testid="blocked-window-picture"
                />
              {/key}
            </div>
            {#if picture.cut}<p class="muted-line">{b.blockedCut}</p>{/if}
            <p class="summary">{summary}</p>
          </BlockedWindow>
        {/if}
      {/if}
      <p class="summary" data-testid="blocked-summary">{summary}</p>
    {/if}
  </div>
</Section>

<style>
  .blocked {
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

  .line {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .label {
    flex: none;
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .grow {
    flex: 1;
    min-width: 0;
  }

  /* A dropdown as wide as its place */
  .fill {
    display: flex;
    min-width: 0;
  }

  .fill :global(.trigger) {
    flex: 1;
    justify-content: space-between;
  }

  /* Side by side; on a phone one below the other where they don't fit */
  .ticks {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 4px 14px;
  }

  .ask,
  .release {
    display: flex;
    flex: none;
  }

  .asking {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .muted-line {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .problem,
  .outcome {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .outcome.ok {
    color: var(--c-ok-text);
  }

  .text-row {
    padding: 2px 0;
  }

  .summary {
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .heading {
    display: flex;
    flex: 1;
    align-items: center;
    gap: 5px;
    min-width: 0;
  }

  .icon {
    display: block;
    flex: none;
    width: 14px;
    height: 14px;
    object-fit: contain;
  }

  .slot-name {
    flex: none;
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }

  .words {
    color: var(--c-muted);
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .check {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 700;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .window-picture {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-height: 0;
  }
</style>
