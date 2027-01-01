<!--
  A slot's lock with mixed locks: a switch with three stops, open, left to chance, locked. Tap a stop or drag the knob
  (where it is let go counts); from the keyboard (a stop of Tab) Left and Right move it a stop; locked only while
  [lockAllowed] (its stop faint while not). Its [word] takes the room of the longest one, so a list's switches stand in
  a line; without it (a narrow page's), the stop's word is still the switch's for assistive tools, and its tip stays.
  [choice] by its code (`open`, `random`, `locked`), [onchange] the one picked.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { newSessionTexts, newSessionTips } from '#lib/shared.ts';
  import Tip from '#lib/ui/Tip.svelte';

  let {
    choice,
    lockAllowed,
    word = true,
    onchange,
    testid,
  }: {
    choice: string;
    lockAllowed: boolean;
    word?: boolean;
    onchange: (choice: string) => void;
    testid?: string;
  } = $props();

  const STOPS = ['open', 'random', 'locked'];
  const COLOURS: Record<string, string> = {
    open: 'var(--c-ok)',
    random: 'var(--c-accent)',
    locked: 'var(--c-locked)',
  };

  let box: HTMLElement | undefined = $state();
  let at: number | null = null;

  const index = $derived(Math.max(0, STOPS.indexOf(choice)));
  const colour = $derived(COLOURS[choice] ?? 'var(--c-accent)');
  const words = $derived(STOPS.map((stop) => newSessionTexts(t()).lock(stop)));
  const label = $derived(words[index]!);

  function down(event: PointerEvent) {
    if (event.button !== 0) return;
    event.preventDefault();
    box?.focus();
    box?.setPointerCapture(event.pointerId);
    at = event.clientX;
  }

  function moved(event: PointerEvent) {
    if (at !== null) at = event.clientX;
  }

  function up(event: PointerEvent) {
    if (at === null || !box) return;
    const rect = box.getBoundingClientRect();
    const picked = STOPS[Math.min(2, Math.max(0, Math.floor(((at - rect.left) / rect.width) * 3)))]!;
    at = null;
    if (box.hasPointerCapture(event.pointerId)) box.releasePointerCapture(event.pointerId);
    if (picked !== 'locked' || lockAllowed || choice === 'locked') onchange(picked);
  }

  function key(event: KeyboardEvent) {
    const by = event.key === 'ArrowLeft' ? -1 : event.key === 'ArrowRight' ? 1 : 0;
    if (by === 0) return;
    event.preventDefault();
    const picked = STOPS[Math.min(2, Math.max(0, index + by))]!;
    if (picked !== choice && (picked !== 'locked' || lockAllowed)) onchange(picked);
  }
</script>

<Tip text={newSessionTips(t()).lockSwitch}>
  <span class="lock">
    {#if word}
      <span class="word" style:color={colour} aria-hidden="true">
        {#each words as one, i (i)}<span class:shown={i === index}>{one}</span>{/each}
      </span>
    {/if}
    <span
      class="switch hand"
      role="slider"
      tabindex="0"
      aria-label={label}
      aria-valuemin={0}
      aria-valuemax={2}
      aria-valuenow={index}
      aria-valuetext={label}
      style:--lock={colour}
      bind:this={box}
      onpointerdown={down}
      onpointermove={moved}
      onpointerup={up}
      onpointercancel={() => (at = null)}
      onkeydown={key}
      data-testid={testid}
      data-choice={choice}
    >
      {#each STOPS as stop, i (stop)}
        <span class="stop" class:faint={stop === 'locked' && !lockAllowed} style:left="{4 + 25 * i + 7}px"></span>
      {/each}
      <span class="knob" style:left="{4 + 25 * index}px">
        {#if choice === 'open'}
          <Icon name="CHECK" size={12} color="var(--c-on-brand)" />
        {:else if choice === 'locked'}
          <Icon name="LOCK" size={12} color="var(--c-on-brand)" />
        {:else}
          <span class="chance">?</span>
        {/if}
      </span>
    </span>
  </span>
</Tip>

<style>
  .lock {
    display: inline-flex;
    align-items: center;
    flex: none;
    gap: 8px;
  }

  /* Every stop's word in one cell, the stop's own shown */
  .word {
    display: inline-grid;
    justify-items: end;
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }

  .word > span {
    grid-area: 1 / 1;
    visibility: hidden;
  }

  .word > .shown {
    visibility: visible;
  }

  /* 78 by 28, its knob travelling 50 px between the stops */
  .switch {
    position: relative;
    flex: none;
    width: 78px;
    height: 28px;
    box-sizing: border-box;
    border: 1px solid color-mix(in srgb, var(--lock) 50%, transparent);
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--lock) 16%, transparent);
    touch-action: none;
  }

  .switch:focus-visible {
    outline: var(--ring) solid var(--c-accent);
    outline-offset: 1px;
  }

  .stop {
    position: absolute;
    top: 10px;
    width: 6px;
    height: 6px;
    margin-left: -1px;
    border-radius: 50%;
    background-color: color-mix(in srgb, var(--c-muted) 60%, transparent);
  }

  .stop.faint {
    background-color: color-mix(in srgb, var(--c-muted) 20%, transparent);
  }

  .knob {
    position: absolute;
    top: 3px;
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 20px;
    height: 20px;
    margin-left: -1px;
    border-radius: 50%;
    background-color: var(--lock);
    transition: left var(--t-quick) var(--ease-move);
  }

  .chance {
    color: var(--c-on-brand);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 700;
    line-height: 1;
  }
</style>
