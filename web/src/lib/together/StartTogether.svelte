<!--
  Starts a session its players put together ([id]: its ID, [ready]: it is a free one): what they see of each other's
  slots, for good, how many each may add, and whether one plays oneself. [onstarted] once it is there.
-->
<script lang="ts">
  import { Action } from '#lib/app/action.svelte.ts';
  import { call, type Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import Labeled from '#lib/manage/new/Labeled.svelte';
  import { draftsPath, SLOTS_EACH_MAX, startDraftBody, VISIBILITIES, type Visibility } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import Check from '#lib/ui/Check.svelte';
  import Choice from '#lib/ui/Choice.svelte';
  import NumberField from '#lib/ui/NumberField.svelte';

  let {
    app,
    id,
    ready,
    onstarted,
  }: { app: Requester; id: string; ready: boolean; onstarted: () => void } = $props();

  let visibility = $state<Visibility>('games');
  let each = $state('1');
  let plays = $state(true);
  const starting = new Action();

  const w = $derived(t().together);
  const eachReady = $derived(Number(each) >= 1 && Number(each) <= SLOTS_EACH_MAX);

  function start() {
    void starting.run(async () => {
      const answer = await call(app, 'POST', draftsPath, startDraftBody(id, visibility, Number(each), plays));
      if (!answer.ok) return answer.message;
      onstarted();
      return null;
    });
  }
</script>

<p class="muted">{w.startIntro}</p>
<div class="group">
  <span class="label">{w.visibility}</span>
  <Choice
    options={VISIBILITIES.map((value) => ({ value, label: w.visibilityChoice[value] }))}
    selected={visibility}
    onselect={(value) => (visibility = value)}
    label={w.visibility}
  />
  <p class="muted">{w.sees(visibility)} {w.visibilityNote}</p>
</div>
<div class="flow">
  <Labeled label={w.slotsEach} tip={w.slotsEachTip}>
    <NumberField
      value={each}
      min={1}
      max={SLOTS_EACH_MAX}
      minHeight={34}
      label={w.slotsEach}
      onchange={(value) => (each = value)}
      testid="start-slots-each"
    />
  </Labeled>
  <span class="hook" data-testid="start-plays"><Check label={w.iPlay} bind:checked={plays} /></span>
</div>
{#if starting.problem}<p class="problem" role="alert" data-testid="start-problem">{starting.problem}</p>{/if}
<span data-testid="start-together">
  <Button enabled={ready && eachReady && !starting.busy} onclick={start}>{w.start}</Button>
</span>

<style>
  .group {
    display: flex;
    flex-direction: column;
    gap: 8px;
  }

  .label {
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .flow {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px 16px;
  }

  .hook {
    display: flex;
  }

  .muted,
  .problem {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.45;
  }

  .problem {
    color: var(--c-trap);
  }
</style>
