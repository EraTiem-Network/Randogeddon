<!--
  The end of a session whose every slot was done, over the whole window: the logo falls in as a meteor (meteor.ts), then the
  title, the session's numbers counted up, and the way to its replay. Without movement where the system asks for that.
  Escape or *Close* closes it ([onclose]).
-->
<script lang="ts">
  import { onMount } from 'svelte';
  import { prefersReducedMotion } from 'svelte/motion';
  import mark from '#lib/assets/mark.svg';
  import { t } from '#lib/i18n.svelte.ts';
  import { cssColour } from '#lib/maps/paint.svelte.ts';
  import { finishFacts, type SummaryJs } from '#lib/shared.ts';
  import { FALL_S, Meteor, place } from './meteor.ts';

  let { summary, onclose, onreplay }: { summary: SummaryJs; onclose: () => void; onreplay: () => void } = $props();

  const SIZE = 150;
  /** The numbers count from here on, for so long. */
  const COUNT_FROM_S = FALL_S + 0.75;
  const COUNT_S = 1.4;
  /** By then everything has come to rest. */
  const END_S = 9;

  let dialog: HTMLDialogElement | undefined = $state();
  let scene: HTMLElement | undefined = $state();
  let canvas: HTMLCanvasElement | undefined = $state();
  let logo: HTMLImageElement | undefined = $state();
  let landed = $state(false);
  let counted = $state(0);

  const facts = $derived(finishFacts(summary, t()));

  onMount(() => {
    if (dialog && !dialog.open) dialog.showModal();
    if (prefersReducedMotion.current) {
      landed = true;
      counted = 1;
      return;
    }
    const x = canvas?.getContext('2d');
    if (!canvas || !x || !logo || !scene) return;
    const box = logo.getBoundingClientRect();
    const target: [number, number] = [box.left + box.width / 2, box.top + box.height / 2];
    // From beyond the window's edge
    const distance = Math.max(target[0], target[1]) + SIZE;
    const colors = Array.from({ length: 8 }, (_, i) => cssColour(`--c-hue-${i}`));
    const meteor = new Meteor(target, SIZE, distance, colors);
    let start: number | null = null;
    let next = requestAnimationFrame(function step(now) {
      start ??= now;
      const time = (now - start) / 1000;
      const [width, height, scale] = [canvas!.clientWidth, canvas!.clientHeight, devicePixelRatio || 1];
      const [w, h] = [Math.round(width * scale), Math.round(height * scale)];
      if (canvas!.width !== w || canvas!.height !== h) [canvas!.width, canvas!.height] = [w, h];
      x.setTransform(scale, 0, 0, scale, 0, 0);
      meteor.draw(x, width, height, time);
      const at = place(time, distance);
      logo!.style.transform = `translate(${at.x}px, ${at.y}px) scale(${at.scale})`;
      logo!.style.visibility = 'visible';
      scene!.style.transform = `translate(${at.shake[0]}px, ${at.shake[1]}px)`;
      landed = time >= FALL_S;
      const p = Math.min(1, Math.max(0, (time - COUNT_FROM_S) / COUNT_S));
      counted = 1 - (1 - p) ** 3;
      if (time < END_S) next = requestAnimationFrame(step);
    });
    return () => cancelAnimationFrame(next);
  });

  function cancel(event: Event) {
    event.preventDefault();
    onclose();
  }
</script>

<dialog bind:this={dialog} class="finale" aria-label={t().finish.survived} oncancel={cancel} data-testid="finale">
  <div class="scene" class:landed class:still={prefersReducedMotion.current} bind:this={scene}>
    <canvas bind:this={canvas}></canvas>
    <img bind:this={logo} class="mark" src={mark} width={SIZE} height={SIZE} alt="" draggable="false" />
    <div class="titles">
      <h2 class="heading">{t().finish.survived}</h2>
      <p>{summary.name}</p>
    </div>
    <div class="facts">
      {#each facts as fact (fact.label)}
        <div class="fact">
          <b>{t().number(Math.round(fact.value * counted))}</b>
          <span>{fact.label}</span>
        </div>
      {/each}
    </div>
    <div class="ends">
      <button type="button" class="main press hand" onclick={onreplay}>{t().finish.watchReplay}</button>
      <button type="button" class="press hand" onclick={onclose}>{t().dialogs.close}</button>
    </div>
  </div>
</dialog>

<style>
  /* A night sky in every theme: the fire wants it dark */
  .finale {
    width: 100vw;
    max-width: 100vw;
    height: 100dvh;
    max-height: 100dvh;
    margin: 0;
    padding: 0;
    overflow: hidden;
    border: 0;
    background: radial-gradient(circle at 50% 120%, #2a1622, #0b0a14 60%, #06060b);
    color: #f1effa;
  }

  .finale:focus-visible {
    outline: none;
  }

  .scene {
    position: relative;
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    gap: 26px;
    height: 100%;
    padding: 20px;
    overflow-y: auto;
    text-align: center;
  }

  canvas {
    position: absolute;
    inset: 0;
    width: 100%;
    height: 100%;
    pointer-events: none;
  }

  .mark {
    position: relative;
    flex: none;
    visibility: hidden;
  }

  .still .mark {
    visibility: visible;
  }

  .titles,
  .facts,
  .ends {
    position: relative;
    visibility: hidden;
  }

  .landed .titles,
  .landed .facts,
  .landed .ends {
    visibility: visible;
    animation: rise 600ms 350ms both;
  }

  .landed .facts {
    animation-delay: 750ms;
  }

  .landed .ends {
    animation-delay: 1500ms;
  }

  .still .titles,
  .still .facts,
  .still .ends {
    animation: none;
  }

  @keyframes rise {
    from {
      opacity: 0;
      transform: translateY(16px);
    }
  }

  h2 {
    background: linear-gradient(135deg, #ffb52e, #ff5a2a);
    background-clip: text;
    color: transparent;
    font-size: calc(clamp(28px, 6vw, 52px) * var(--font-heading-scale));
    font-weight: 800;
    line-height: 1.2;
    text-box: normal;
  }

  .titles p {
    margin-top: 12px;
    color: #a9a5c0;
    font-size: calc(15px * var(--font-text-scale));
  }

  .facts,
  .ends {
    display: flex;
    flex-wrap: wrap;
    justify-content: center;
    gap: 10px;
  }

  .fact {
    min-width: 116px;
    padding: 14px 16px;
    border-radius: 14px;
    background-color: rgb(255 255 255 / 8%);
  }

  .fact b {
    display: block;
    font-size: calc(23px * var(--font-text-scale));
    font-variant-numeric: tabular-nums;
  }

  .fact span {
    display: block;
    margin-top: 9px;
    color: #a9a5c0;
    font-size: calc(12px * var(--font-text-scale));
  }

  .ends button {
    padding: 11px 18px;
    border-radius: var(--r-pill);
    background-color: rgb(255 255 255 / 12%);
    color: #f1effa;
    font-size: calc(14px * var(--font-text-scale));
    font-weight: 600;
  }

  .ends .main {
    background-color: #c2410c;
    color: #fff;
  }
</style>
