<!--
  A player picks a hint of their own: for which slot, which item (a locked slot: its key). Everyone then learns the slot
  that holds it. On top how many of theirs are open, and which.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { Action } from '#lib/app/action.svelte.ts';
  import { call, unexpected, type Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import {
    decodeOwnHintItems,
    decodeOwnHints,
    ownHintBody,
    ownHintItemsPath,
    ownHintsPath,
    ownHintsView,
    type OwnHintItems,
    type OwnHints,
  } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import Dialog from '#lib/ui/Dialog.svelte';
  import SearchableSelect from '#lib/ui/SearchableSelect.svelte';
  import Select from '#lib/ui/Select.svelte';

  let { app, id, onclose }: { app: Requester; id: string; onclose: () => void } = $props();

  let hints = $state.raw<OwnHints | null>(null);
  let items = $state.raw<OwnHintItems | null>(null);
  let problem = $state<string | null>(null);
  let slot = $state('');
  let item = $state('');
  const picking = new Action();

  const d = $derived(t().dashboard);
  const view = $derived(hints && ownHintsView(t(), hints));
  const ready = $derived(items !== null && items.known && (items.locked || item !== ''));

  async function load() {
    const answer = await call(app, 'GET', ownHintsPath(id));
    hints = (answer.ok ? decodeOwnHints(answer.body) : null) ?? hints;
    problem = answer.ok ? (hints ? null : unexpected()) : answer.message;
    const slots = hints?.slots ?? [];
    await choose(slots.some(({ name }) => name === slot) ? slot : (slots[0]?.name ?? ''));
  }

  async function choose(name: string) {
    slot = name;
    item = '';
    items = null;
    if (name === '') return;
    const answer = await call(app, 'GET', ownHintItemsPath(id, name));
    // Another slot was chosen meanwhile
    if (slot !== name) return;
    items = answer.ok ? decodeOwnHintItems(answer.body) : null;
    problem = answer.ok ? (items ? null : unexpected()) : answer.message;
  }

  function pick() {
    void picking.run(async () => {
      const answer = await call(app, 'POST', ownHintsPath(id), ownHintBody(slot, items?.locked ? null : item));
      await load();
      return answer.ok ? null : answer.message;
    });
  }

  $effect(() => untrack(() => void load()));
</script>

<Dialog open title={d.pickHint} {onclose} resizes>
  <div class="content" data-testid="own-hints">
    <p class="muted">{d.ownHintsNote}</p>
    {#if view && hints}
      <p class="used" data-testid="own-hints-used">{view.used}</p>
      {#if view.open.length > 0}
        <ul class="open">
          {#each view.open as line, i (i)}<li data-testid="own-hint">{line}</li>{/each}
        </ul>
      {/if}
      {#if hints.slots.length === 0}
        <p class="muted">{d.ownHintsNoSlot}</p>
      {:else if view.left}
        <div class="row">
          <Select
            options={hints.slots.map(({ name }) => ({ value: name, label: name }))}
            selected={slot}
            onselect={(name) => void choose(name)}
            label={d.ownHintSlot}
            minHeight={34}
            maxLabel={220}
            testid="own-hint-slot"
          />
          {#if items?.locked}
            <span>{d.ownHintKey}</span>
          {:else if items?.known && items.items.length > 0}
            <SearchableSelect
              options={items.items.map((name) => ({ value: name, label: name, detail: '' }))}
              selected={item}
              onselect={(name) => (item = name)}
              label={d.ownHintItem}
              placeholder={d.ownHintItem}
              width={260}
              minHeight={34}
              testid="own-hint-item"
            />
          {/if}
        </div>
        {#if items && !items.known}<p class="muted">{d.ownHintsUnknown}</p>{/if}
        {#if items?.known && !items.locked && items.items.length === 0}
          <p class="muted">{d.ownHintsNothingLeft}</p>
        {/if}
        <span data-testid="own-hint-pick">
          <Button enabled={ready && !picking.busy} onclick={pick}>{d.pickHint}</Button>
        </span>
      {:else}
        <p class="muted">{d.ownHintsAllOpen}</p>
      {/if}
    {:else if !problem}
      <p class="muted">…</p>
    {/if}
    {#if picking.problem ?? problem}
      <p class="problem" role="alert" data-testid="own-hint-problem">{picking.problem ?? problem}</p>
    {/if}
  </div>
</Dialog>

<style>
  .content {
    display: flex;
    flex-direction: column;
    gap: 12px;
    padding: 16px;
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.45;
  }

  .row {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  .used {
    font-weight: 600;
  }

  .open {
    display: flex;
    flex-direction: column;
    gap: 4px;
    margin: 0;
    padding-left: 18px;
    overflow-wrap: anywhere;
  }

  .muted {
    color: var(--c-muted);
  }

  .problem {
    color: var(--c-trap);
  }
</style>
