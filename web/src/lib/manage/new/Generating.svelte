<!--
  A new session while it generates (manage/NewSession.kt's busy form, GenerationViews.kt): nothing of the form (there
  is nothing to change now), just the session's ID, the four steps (the ones done with a check mark, the one it is at
  in the accent), about how far, the stage with *Cancel generation*, that it isn't stuck (how long it has run, counted
  each second, and what it does: working, waiting for its turn, no response), that it goes on in the background, why
  the cancel failed, and Generate.py's output as it comes. What it shows is the library's (`generationView`).
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { generationView, newSessionTexts } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import ProgressBar from '#lib/ui/ProgressBar.svelte';
  import GenerationLog from './GenerationLog.svelte';
  import type { NewSession } from './newsession.svelte.ts';

  let { session, id, now }: { session: NewSession; id: string; now: number } = $props();

  const n = $derived(newSessionTexts(t()));
  const view = $derived(generationView(t(), session.progress, session.startedAt, session.quietSince, now));
  const COLOURS: Record<string, string> = { done: 'var(--c-ok)', current: 'var(--c-accent)', todo: 'var(--c-muted)' };
</script>

<p class="id" data-testid="new-generating-id">{id}</p>
<p class="muted">{n.generatesSeed}</p>
<div class="steps" data-testid="new-steps">
  {#each view.steps as step (step.text)}
    {@const colour = COLOURS[step.state] ?? 'var(--c-muted)'}
    <span
      class="step"
      class:current={step.state === 'current'}
      style:--step={colour}
      data-state={step.state}
    >
      {#if step.state === 'done'}<Icon name="CHECK" size={11} color={colour} />{/if}
      <span class="step-text">{step.text}</span>
    </span>
  {/each}
</div>
<ProgressBar fraction={view.fraction} label={view.line} />
<div class="stage">
  <span class="muted grow" data-testid="new-stage">{view.line}</span>
  <span data-testid="new-cancel">
    <Button danger enabled={!session.cancelling} onclick={() => void session.cancel()}>{n.cancelGeneration}</Button>
  </span>
</div>
<div class="pills" data-testid="new-liveness">
  {#if view.time != null}<Pill text={view.time} color="var(--c-muted)" />{/if}
  <Pill text={view.pill} color={view.pillColor} />
</div>
<p class="small muted">{n.generatesInBackground}</p>
{#if session.error}<p class="problem" data-testid="new-problem">{session.error.message}</p>{/if}
<GenerationLog log={session.log} />

<style>
  .id {
    font-size: calc(18px * var(--font-text-scale));
    font-weight: 700;
    line-height: 1.4;
    overflow-wrap: anywhere;
  }

  .muted {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .small {
    font-size: calc(12px * var(--font-text-scale));
  }

  .steps {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 6px 8px;
  }

  .step {
    display: inline-flex;
    align-items: center;
    gap: 5px;
    padding: 4px 10px;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--step) 10%, transparent);
    color: var(--step);
  }

  .step.current {
    background-color: color-mix(in srgb, var(--step) 16%, transparent);
    font-weight: 600;
  }

  .step-text {
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }

  .stage {
    display: flex;
    align-items: center;
    gap: 12px;
  }

  .grow {
    flex: 1;
    min-width: 0;
  }

  .pills {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
