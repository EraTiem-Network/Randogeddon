<!--
  The cheats of a running session (manage/AdminCheats.kt's CheatSection), for its Session-Managers ([support] false)
  and its support: give items, check locations (from the slot or to it), hint, unlock a locked slot or release one,
  each logged with the name of who did it and shown in the live feed. A cheat for several items or locations has a list
  with ticks under the line, and two or more are asked about once more. Support's card has their spoiler log's button
  ([onspoiler]; while the session runs it asks first, [spoilerAsks]). One line (what, the slot, the item or location,
  the button) where there is room, one below the other on a phone. Its state: cheats.svelte.ts.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import {
    cheatFormView,
    cheatLog,
    cheatServerKey,
    cheatTexts,
    type CheatFormJs,
    type GameServerStateJs,
  } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import Confirm from '#lib/ui/Confirm.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import SearchableSelect from '#lib/ui/SearchableSelect.svelte';
  import Section from '#lib/ui/Section.svelte';
  import Select from '#lib/ui/Select.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import type { PanelDeps } from '../manage.svelte.ts';
  import CheatLog from './CheatLog.svelte';
  import { CheatState, type Settings } from './cheats.svelte.ts';
  import PickList from './PickList.svelte';

  /** The old app's field height, and where the line goes one below the other. */
  const CONTROL_HEIGHT = 34;
  const NARROW = 600;

  let {
    app,
    id,
    server = null,
    cache = null,
    support = false,
    onspoiler,
    playthrough = true,
    spoilerAsks = true,
    deps,
    settings,
  }: {
    app: Requester;
    id: string;
    /** The game server's state: another status or seed loads the cheats again. */
    server?: GameServerStateJs | null;
    /** The panel's cache: the last view of a session kept there. */
    cache?: object | null;
    support?: boolean;
    /** Support: their spoiler log (`true`: its question answered here). */
    onspoiler?: (confirmed: boolean) => void;
    /** The spoiler log has its playthrough: an item hint can name the next copy in it. */
    playthrough?: boolean;
    /** The session runs: the spoiler log's button asks first. */
    spoilerAsks?: boolean;
    deps?: PanelDeps;
    settings?: Settings;
  } = $props();

  // One for the card: another session's is another card ({#key} around it)
  const cheats = untrack(() => new CheatState(app, id, support, cache, deps, settings));
  const serverKey = $derived(cheatServerKey(server));

  $effect(() => {
    cheats.start(serverKey);
  });
  $effect(() => () => cheats.stop());

  const c = $derived(cheatTexts(t()));
  const view = $derived(
    cheatFormView(t(), cheats.form, cheats.view, cheats.names, support, playthrough, cheats.busy),
  );
  const log = $derived(cheats.view ? Array.from(cheatLog(t(), cheats.view)) : []);
  const actions = $derived(Array.from(view.actions).map((a) => ({ value: a.value, label: a.label, detail: '' })));
  const slots = $derived(Array.from(view.slots).map((s) => ({ value: s, label: s, detail: '' })));
  const choices = $derived(Array.from(view.choices).map((s) => ({ value: s, label: s, detail: '' })));
  const directions = $derived([
    { value: false, label: c.fromSlot },
    { value: true, label: c.toSlot },
  ]);
  const copies = $derived([
    { value: 'RANDOM', label: c.randomCopy },
    { value: 'NEXT', label: c.nextCopy },
  ]);
  const details = $derived([
    { value: 'SLOT', label: c.onlySlot },
    { value: 'LOCATION', label: c.slotAndLocation },
  ]);

  let width = $state(1000);
  const narrow = $derived(width < NARROW);
  let askingSpoiler = $state(false);

  function onform(next: CheatFormJs) {
    cheats.update(next);
  }
</script>

{#snippet tip()}
  <InfoTip text={support ? c.supportTip : c.cheatsTip} />
  {#if onspoiler}
    <span data-testid="cheat-spoiler">
      <SmallButton onclick={() => (spoilerAsks ? (askingSpoiler = true) : onspoiler(false))}>
        {t().finish.spoilerLog}
      </SmallButton>
    </span>
  {/if}
{/snippet}

{#snippet what(width: number | undefined)}
  <Tip text={view.actionTip}>
    <SearchableSelect
      options={actions}
      selected={cheats.form.action}
      onselect={(code) => onform(cheats.form.withAction(code))}
      label={c.cheat}
      {width}
      minHeight={CONTROL_HEIGHT}
      testid="cheat-action"
    />
  </Tip>
{/snippet}

{#snippet direction()}
  <Select
    options={directions}
    selected={cheats.form.toSlot}
    onselect={(to: boolean) => onform(cheats.form.withDirection(to))}
    label={c.location}
    minHeight={CONTROL_HEIGHT}
    testid="cheat-direction"
  />
{/snippet}

{#snippet copy()}
  <Tip text={c.copyTip}>
    <Select
      options={copies}
      selected={cheats.form.hintPick}
      onselect={(name: string) => cheats.chooseHintPick(name)}
      label={c.copyTip}
      minHeight={CONTROL_HEIGHT}
      testid="cheat-copy"
    />
  </Tip>
{/snippet}

{#snippet detail()}
  <Tip text={c.detailTip}>
    <Select
      options={details}
      selected={cheats.form.hintDetail}
      onselect={(name: string) => cheats.chooseHintDetail(name)}
      label={c.detailTip}
      minHeight={CONTROL_HEIGHT}
      testid="cheat-detail"
    />
  </Tip>
{/snippet}

{#snippet forSlot(width: number | undefined)}
  <SearchableSelect
    options={slots}
    selected={cheats.form.slot ?? ''}
    onselect={(slot) => onform(cheats.form.withSlot(slot || null))}
    label={c.slot}
    placeholder={view.slotPlaceholder}
    {width}
    minHeight={CONTROL_HEIGHT}
    testid="cheat-slot"
  />
{/snippet}

{#snippet which()}
  <SearchableSelect
    options={choices}
    selected={cheats.form.value ?? ''}
    onselect={(value) => onform(cheats.form.withValue(value || null))}
    label={view.valuePlaceholder}
    placeholder={view.valuePlaceholder}
    minHeight={CONTROL_HEIGHT}
    testid="cheat-value"
  />
{/snippet}

{#snippet send()}
  <span class="send" data-testid="cheat-send">
    <Button enabled={view.ready} danger={!support} onclick={() => cheats.press(view.asks, playthrough)}>
      {view.button}
    </Button>
  </span>
{/snippet}

{#snippet question()}
  {#if view.question != null}
    <Confirm
      question={view.question}
      yes={view.questionYes}
      danger={!support}
      onyes={() => void cheats.send(playthrough)}
      oncancel={() => onform(cheats.form.asking(false))}
      testid="cheat-confirm"
    />
  {/if}
{/snippet}

<Section title={support ? c.support : c.cheats} subtitle={c.subtitle(support)} actions={tip}>
  <div class="card cheats" bind:clientWidth={width} data-testid={support ? 'support-cheats' : 'cheats'}>
    {#if askingSpoiler && onspoiler}
      <Confirm
        question={t().sessionAdmin.confirmSpoiler}
        yes={t().sessionAdmin.showIt}
        danger
        onyes={() => {
          askingSpoiler = false;
          onspoiler(true);
        }}
        oncancel={() => (askingSpoiler = false)}
        testid="cheat-spoiler-confirm"
      />
    {/if}
    {#if cheats.loadProblem}<p class="problem" data-testid="cheat-load-problem">{cheats.loadProblem}</p>{/if}
    {#if view.stage === 'loading'}
      <p class="muted">…</p>
    {:else if view.stage === 'done'}
      <p class="quiet" data-testid="cheat-stage">{c.everyCheckDone}</p>
    {:else if view.stage === 'no_slots'}
      <p class="quiet" data-testid="cheat-stage">{c.noSlots}</p>
    {:else}
      {#if view.notice}<p class="notice" data-testid="cheat-notice">{view.notice}</p>{/if}
      {#if narrow}
        <div class="column">
          <div class="fill">{@render what(undefined)}</div>
          {#if view.direction}<div class="fill">{@render direction()}</div>{/if}
          {#if view.detail}<div class="fill">{@render detail()}</div>{/if}
          {#if view.copy}<div class="fill">{@render copy()}</div>{/if}
          <div class="fill">{@render forSlot(undefined)}</div>
          {#if view.needsValue}<div class="fill">{@render which()}</div>{/if}
          {#if view.several}
            <PickList {c} form={cheats.form} {view} narrow {onform} />
          {/if}
          {@render send()}
          {@render question()}
        </div>
      {:else}
        <div class="column">
          <div class="line">
            {@render what(170)}
            {#if view.direction}<span class="direction">{@render direction()}</span>{/if}
            {#if view.detail}{@render detail()}{/if}
            {#if view.copy}{@render copy()}{/if}
            {@render forSlot(200)}
            {#if view.needsValue}
              <div class="fill grow">{@render which()}</div>
            {:else}
              <span class="grow"></span>
            {/if}
            {@render send()}
          </div>
          {@render question()}
          {#if view.several}
            <PickList {c} form={cheats.form} {view} narrow={false} {onform} />
          {/if}
        </div>
      {/if}
      {#if view.keyLine !== null}
        <p class="key-line" class:unknown={!view.keyKnown} data-testid="cheat-key">{view.keyLine}</p>
      {/if}
      {#if cheats.outcome}
        <p class="outcome" class:ok={cheats.outcome[0]} data-testid="cheat-outcome">{cheats.outcome[1]}</p>
      {/if}
      {#if log.length > 0}
        <CheatLog {c} lines={log} {support} />
      {/if}
    {/if}
  </div>
</Section>

<style>
  .cheats {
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

  .direction {
    display: flex;
    width: 140px;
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

  .fill :global(.anchor),
  .fill :global(.trigger) {
    flex: 1;
    justify-content: space-between;
  }

  .direction :global(.trigger) {
    flex: 1;
    justify-content: space-between;
  }

  .send {
    display: flex;
    flex: none;
  }

  .muted,
  .quiet {
    color: var(--c-muted);
  }

  .muted {
    line-height: 1.4;
  }

  .quiet {
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .notice,
  .key-line {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .key-line.unknown {
    color: var(--c-trap);
  }

  .problem,
  .outcome {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .outcome.ok {
    color: var(--c-ok);
  }
</style>
