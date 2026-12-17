<!--
  A slider over the whole numbers from [first] to [last] (ui/Inputs.kt's StepSlider): tap the track or drag the knob;
  from the keyboard (Tab to it) the arrow keys step, Home and End go to the ends. Each number is a dot on the track
  while there are few of them (20 at most). [onchange]: the number picked; [label]: what it sets, for assistive tools.
-->
<script lang="ts">
  let {
    value,
    first,
    last,
    label,
    onchange,
    testid,
  }: {
    value: number;
    first: number;
    last: number;
    label?: string;
    onchange: (value: number) => void;
    testid?: string;
  } = $props();

  /** The knob's size; the track runs from its middle at one end to its middle at the other. */
  const KNOB = 20;
  /** Dots up to this many steps. */
  const MOST_DOTS = 20;

  let slider: HTMLElement | undefined = $state();
  let dragging = $state(false);

  const steps = $derived(Math.max(1, last - first));
  const fraction = $derived(Math.min(1, Math.max(0, (value - first) / steps)));
  const dots = $derived(steps <= MOST_DOTS ? Array.from({ length: steps + 1 }, (_, i) => i / steps) : []);

  function change(to: number) {
    const next = Math.min(last, Math.max(first, to));
    if (next !== value) onchange(next);
  }

  /** The number under [x] (the page's), from the knob's middle at either end. */
  function pick(x: number) {
    if (!slider) return;
    const box = slider.getBoundingClientRect();
    const f = Math.min(1, Math.max(0, (x - box.left - KNOB / 2) / Math.max(1, box.width - KNOB)));
    change(first + Math.round(f * steps));
  }

  function down(event: PointerEvent) {
    if (event.button !== 0) return;
    event.preventDefault();
    slider?.focus();
    slider?.setPointerCapture(event.pointerId);
    dragging = true;
    pick(event.clientX);
  }

  function moved(event: PointerEvent) {
    if (dragging) pick(event.clientX);
  }

  function up(event: PointerEvent) {
    dragging = false;
    if (slider?.hasPointerCapture(event.pointerId)) slider.releasePointerCapture(event.pointerId);
  }

  function key(event: KeyboardEvent) {
    const to =
      event.key === 'ArrowLeft' || event.key === 'ArrowDown'
        ? value - 1
        : event.key === 'ArrowRight' || event.key === 'ArrowUp'
          ? value + 1
          : event.key === 'Home'
            ? first
            : event.key === 'End'
              ? last
              : null;
    if (to === null) return;
    event.preventDefault();
    change(to);
  }
</script>

<div
  class="slider hand"
  role="slider"
  tabindex="0"
  aria-label={label}
  aria-valuemin={first}
  aria-valuemax={last}
  aria-valuenow={value}
  style:--knob="{KNOB}px"
  bind:this={slider}
  onpointerdown={down}
  onpointermove={moved}
  onpointerup={up}
  onpointercancel={up}
  onkeydown={key}
  data-testid={testid}
>
  <span class="track"><span class="fill" style:width="{fraction * 100}%"></span></span>
  {#each dots as at, i (i)}
    <span class="dot" class:on={at <= fraction} style:left="calc(var(--knob) / 2 - 2px + (100% - var(--knob)) * {at})"
    ></span>
  {/each}
  <span class="knob" style:left="calc((100% - var(--knob)) * {fraction})"></span>
</div>

<style>
  .slider {
    position: relative;
    flex: 1;
    min-width: 0;
    height: 28px;
    border-radius: var(--r-pill);
    touch-action: none;
  }

  .slider:focus-visible {
    outline: var(--ring) solid var(--c-accent);
    outline-offset: 1px;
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
    display: block;
    height: 100%;
    border-radius: var(--r-pill);
    background-color: var(--c-brand);
  }

  .dot {
    position: absolute;
    top: 12px;
    width: 4px;
    height: 4px;
    border-radius: 50%;
    background-color: color-mix(in srgb, var(--c-muted) 60%, transparent);
  }

  .dot.on {
    background-color: color-mix(in srgb, var(--c-on-brand) 80%, transparent);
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
</style>
