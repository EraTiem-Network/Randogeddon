<!--
  A slider with two knobs: a part, [low] to [high], of the whole numbers from [first] to [last]. Tap the track (the
  nearer knob comes) or drag one; from the keyboard each knob is a stop of its own (the arrow keys, Home and End).
  Neither passes the other. [onchange]: both ends; [labels]: what each knob sets, for assistive tools.
-->
<script lang="ts">
  type End = 'low' | 'high';

  let {
    low,
    high,
    first,
    last,
    labels,
    onchange,
    testid,
  }: {
    low: number;
    high: number;
    first: number;
    last: number;
    labels: Record<End, string>;
    onchange: (low: number, high: number) => void;
    testid?: string;
  } = $props();

  /** A knob's size; the track runs from its middle at one end to its middle at the other. */
  const KNOB = 20;

  let slider: HTMLElement | undefined = $state();
  let dragging = $state<End | null>(null);

  const steps = $derived(Math.max(1, last - first));
  const at = (value: number) => Math.min(1, Math.max(0, (value - first) / steps));
  const knobs = $derived([
    { end: 'low' as const, value: low, from: first, to: high },
    { end: 'high' as const, value: high, from: low, to: last },
  ]);

  function change(end: End, to: number) {
    const next = end === 'low' ? Math.min(high, Math.max(first, to)) : Math.min(last, Math.max(low, to));
    if (next !== (end === 'low' ? low : high)) onchange(end === 'low' ? next : low, end === 'low' ? high : next);
  }

  /** The number under [x] (the page's). */
  function under(x: number): number {
    const box = slider!.getBoundingClientRect();
    const f = Math.min(1, Math.max(0, (x - box.left - KNOB / 2) / Math.max(1, box.width - KNOB)));
    return first + Math.round(f * steps);
  }

  function down(event: PointerEvent) {
    if (event.button !== 0 || !slider) return;
    event.preventDefault();
    const to = under(event.clientX);
    // Both as near (one on the other too): the one that can go there
    const [toLow, toHigh] = [Math.abs(to - low), Math.abs(to - high)];
    const end = toLow < toHigh || (toLow === toHigh && (to < low || low === last)) ? 'low' : 'high';
    slider.querySelector<HTMLElement>(`[data-end="${end}"]`)?.focus();
    slider.setPointerCapture(event.pointerId);
    dragging = end;
    change(end, to);
  }

  function moved(event: PointerEvent) {
    if (dragging) change(dragging, under(event.clientX));
  }

  function up(event: PointerEvent) {
    dragging = null;
    if (slider?.hasPointerCapture(event.pointerId)) slider.releasePointerCapture(event.pointerId);
  }

  function key(event: KeyboardEvent, { end, value, from, to }: (typeof knobs)[number]) {
    const next: Partial<Record<string, number>> = {
      ArrowLeft: value - 1,
      ArrowDown: value - 1,
      ArrowRight: value + 1,
      ArrowUp: value + 1,
      Home: from,
      End: to,
    };
    const wanted = next[event.key];
    if (wanted === undefined) return;
    event.preventDefault();
    change(end, wanted);
  }
</script>

<!-- svelte-ignore a11y_no_static_element_interactions -->
<div
  class="slider hand"
  style:--knob="{KNOB}px"
  bind:this={slider}
  onpointerdown={down}
  onpointermove={moved}
  onpointerup={up}
  onpointercancel={up}
  data-testid={testid}
>
  <span class="track">
    <span class="fill" style:left="{at(low) * 100}%" style:width="{(at(high) - at(low)) * 100}%"></span>
  </span>
  {#each knobs as knob (knob.end)}
    <span
      class="knob"
      role="slider"
      tabindex="0"
      aria-label={labels[knob.end]}
      aria-valuemin={knob.from}
      aria-valuemax={knob.to}
      aria-valuenow={knob.value}
      data-end={knob.end}
      style:left="calc((100% - var(--knob)) * {at(knob.value)})"
      onkeydown={(event) => key(event, knob)}
    ></span>
  {/each}
</div>

<style>
  .slider {
    position: relative;
    flex: 1;
    min-width: 0;
    height: 28px;
    touch-action: none;
  }

  .track {
    position: absolute;
    top: 11px;
    right: calc(var(--knob) / 2);
    left: calc(var(--knob) / 2);
    height: 6px;
    overflow: hidden;
    border-radius: var(--r-pill);
    background-color: var(--c-bar-background);
  }

  .fill {
    position: absolute;
    height: 100%;
    background-color: var(--c-accent);
  }

  .knob {
    position: absolute;
    top: 4px;
    width: var(--knob);
    height: var(--knob);
    box-sizing: border-box;
    border: 2px solid var(--c-accent);
    border-radius: 50%;
    background-color: var(--c-on-brand);
    box-shadow: 0 1px 3px var(--c-shadow);
  }

  .knob:focus-visible {
    z-index: 1;
    outline: var(--ring) solid var(--c-accent);
    outline-offset: 1px;
  }
</style>
