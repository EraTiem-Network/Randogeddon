<!--
  A slot of a session being put together: its game's chip, its name, its game and what is set of it; to look at where
  one sees its YAML, and with [onedit] to change and to remove (asked once more).
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { draftQuestions, type DraftSlotRow } from '#lib/shared.ts';
  import Confirm from '#lib/ui/Confirm.svelte';
  import CopyTextButton from '#lib/ui/CopyTextButton.svelte';
  import Dialog from '#lib/ui/Dialog.svelte';
  import GameChip from '#lib/ui/GameChip.svelte';
  import IconButton from '#lib/ui/IconButton.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';

  let {
    row,
    onedit,
    onremove,
  }: { row: DraftSlotRow; onedit?: () => void; onremove?: () => void } = $props();

  let looking = $state(false);
  let asking = $state(false);

  const w = $derived(t().together);
  const question = $derived(draftQuestions.slot(t(), row.name));
  const yaml = $derived(row.slot.yaml);
</script>

<div class="slot" data-testid="draft-slot" data-slot={row.name}>
  <GameChip initials={row.initials} hue={row.hue} game={row.game} size={34} />
  <div class="texts">
    <span class="name">{row.name}</span>
    <span class="muted">{row.detail === null ? row.game : `${row.game} · ${row.detail}`}</span>
  </div>
  {#if yaml !== null && !onedit}<SmallButton onclick={() => (looking = true)}>{w.view}</SmallButton>{/if}
  {#if onedit}<SmallButton onclick={onedit}>{w.edit}</SmallButton>{/if}
  {#if onremove}
    <IconButton icon="CLOSE" size={28} label={w.removeSlot(row.name)} onclick={() => (asking = true)} />
  {/if}
</div>
{#if asking}
  <Confirm
    question={question.text}
    yes={question.yes}
    danger={question.danger}
    onyes={() => {
      asking = false;
      onremove?.();
    }}
    oncancel={() => (asking = false)}
    testid="draft-slot-confirm"
  />
{/if}
{#if yaml !== null}
  <Dialog open={looking} title={`${row.name} · ${row.game}`} onclose={() => (looking = false)} maxWidth={680}>
    <div class="look">
      <pre data-testid="draft-slot-yaml">{yaml}</pre>
      <span><CopyTextButton text={() => yaml} /></span>
    </div>
  </Dialog>
{/if}

<style>
  .slot {
    display: flex;
    align-items: center;
    gap: 10px;
    min-width: 0;
  }

  .texts {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-width: 0;
  }

  .name,
  .muted {
    overflow: hidden;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .name {
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
  }

  .muted {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
  }

  .look {
    display: flex;
    flex-direction: column;
    gap: 12px;
    padding: 16px;
  }

  pre {
    margin: 0;
    overflow-x: auto;
    font-size: 12.5px;
    line-height: 1.5;
    user-select: text;
  }
</style>
