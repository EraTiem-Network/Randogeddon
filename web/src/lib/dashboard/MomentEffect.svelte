<!--
  A slot's moment, drawn over its row for app.css' `--t-moment`: light runs over it, and its lock shakes and bursts
  (unlocked), confetti flies (at the goal, complete), or waves carry its items away (released). Decoration: the banner
  (Moments.svelte) says what happened.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import type { MomentKindJs } from '#lib/shared.ts';

  let { kind }: { kind: MomentKindJs } = $props();

  const COLOURS = {
    unlocked: 'var(--c-key)', goal: 'var(--c-ok)', complete: 'var(--c-ok)', released: 'var(--c-progression)',
  };
  const done = $derived(kind === 'goal' || kind === 'complete');

  /** 0 to 1, mixed, the same every time. */
  const mixed = (i: number) => {
    const far = Math.abs(Math.sin(i * 12.9898 + 4.1) * 43758.5453);
    return far - Math.floor(far);
  };
  const sparks = Array.from({ length: 14 }, (_, i) => {
    const angle = (i / 14) * 2 * Math.PI;
    const far = 34 + 34 * mixed(i);
    return { x: Math.cos(angle) * far, y: Math.sin(angle) * far };
  });
  const confetti = Array.from({ length: 44 }, (_, i) => ({
    x: (mixed(i) - 0.5) * 380,
    y: -25 - 95 * mixed(i + 100),
    fall: 40 + 80 * mixed(i + 200),
    turn: 360 + 540 * mixed(i + 300),
    hue: i % 8,
  }));
  const items = Array.from({ length: 12 }, (_, i) => ({
    x: Math.cos((i / 12) * 2 * Math.PI) * (110 + 60 * mixed(i)),
    y: Math.sin((i / 12) * 2 * Math.PI) * (45 + 30 * mixed(i)),
    late: mixed(i + 400) * 0.12,
  }));
</script>

<div class="moment" style:--moment={COLOURS[kind]} aria-hidden="true" data-testid="moment-{kind}">
  <div class="light"><div class="band"></div></div>
  {#if kind === 'unlocked'}
    <i class="at-chip cover"></i>
    <span class="at-chip shaking"><Icon name="LOCK" size={26} color="var(--moment)" /></span>
    <span class="at-chip opened"><Icon name="KEY" size={30} color="var(--moment)" /></span>
    {#each sparks as { x, y }, i (i)}
      <i class="at-chip spark" style:--x="{x}px" style:--y="{y}px"></i>
    {/each}
  {:else if done}
    <span class="middle stamp"><Icon name={kind === 'goal' ? 'FLAG' : 'CHECK'} size={34} color="var(--moment)" /></span>
    {#each confetti as { x, y, fall, turn, hue }, i (i)}
      <i
        class="middle paper"
        style:--x="{x}px"
        style:--y="{y}px"
        style:--fall="{fall}px"
        style:--turn="{turn}deg"
        style:background-color="var(--c-hue-{hue})"
      ></i>
    {/each}
  {:else}
    {#each [0, 1, 2] as i (i)}<i class="middle wave" style:--late={i * 0.1}></i>{/each}
    {#each items as { x, y, late }, i (i)}
      <i class="middle item" style:--x="{x}px" style:--y="{y}px" style:--late={late}></i>
    {/each}
    <span class="middle stamp"><Icon name="RELEASE" size={32} color="var(--moment)" /></span>
  {/if}
</div>

<style>
  .moment {
    position: absolute;
    inset: 6px 0 0;
    z-index: 2;
    pointer-events: none;
  }

  .light {
    position: absolute;
    inset: 0;
    overflow: hidden;
    border-radius: var(--r-10);
    background-color: color-mix(in srgb, var(--moment) 16%, transparent);
    box-shadow: inset 0 0 0 1.5px var(--moment);
    animation: glow var(--t-moment) var(--ease-out) both;
  }

  .band {
    position: absolute;
    inset: 0;
    background: linear-gradient(
      100deg,
      transparent 30%,
      color-mix(in srgb, var(--moment) 45%, transparent) 50%,
      transparent 70%
    );
    animation: sweep calc(var(--t-moment) * 0.45) var(--ease-move) both;
  }

  /* On the game's chip: its middle, 34 px wide, 6 px in */
  .at-chip,
  .middle {
    position: absolute;
    display: block;
    translate: -50% -50%;
  }

  .at-chip {
    top: 24px;
    left: 23px;
  }

  .middle {
    top: 50%;
    left: 50%;
  }

  /* The chip's letters stay under the lock and the key */
  .cover {
    width: 34px;
    height: 34px;
    border-radius: var(--r-10);
    background-color: var(--c-panel);
    animation: glow var(--t-moment) var(--ease-out) both;
  }

  .shaking {
    animation: burst calc(var(--t-moment) * 0.5) var(--ease-move) both;
  }

  .opened {
    animation: open calc(var(--t-moment) * 0.65) var(--ease-out) calc(var(--t-moment) * 0.33) both;
  }

  .spark {
    width: 5px;
    height: 5px;
    border-radius: 50%;
    background-color: var(--moment);
    animation: fly calc(var(--t-moment) * 0.4) var(--ease-out) calc(var(--t-moment) * 0.35) both;
  }

  .stamp {
    animation: stamp calc(var(--t-moment) * 0.8) var(--ease-out) both;
  }

  .paper {
    width: 8px;
    height: 5px;
    animation: paper calc(var(--t-moment) * 0.9) calc(var(--t-moment) * 0.06) both;
  }

  .wave {
    width: 60px;
    height: 60px;
    border: 2px solid var(--moment);
    border-radius: 50%;
    animation: wave calc(var(--t-moment) * 0.6) var(--ease-out) calc(var(--t-moment) * var(--late)) both;
  }

  .item {
    width: 7px;
    height: 7px;
    border-radius: 2px;
    background-color: var(--moment);
    animation: fly calc(var(--t-moment) * 0.6) var(--ease-out) calc(var(--t-moment) * var(--late)) both;
  }

  @keyframes glow {
    0%,
    100% {
      opacity: 0;
    }

    12%,
    60% {
      opacity: 1;
    }
  }

  @keyframes sweep {
    from {
      translate: -100% 0;
    }

    to {
      translate: 100% 0;
    }
  }

  @keyframes burst {
    0% {
      rotate: 0deg;
    }

    12%,
    36%,
    60% {
      rotate: -16deg;
    }

    24%,
    48% {
      rotate: 16deg;
    }

    72% {
      opacity: 1;
      rotate: 0deg;
      scale: 0.85;
    }

    100% {
      opacity: 0;
      scale: 2;
    }
  }

  @keyframes open {
    0% {
      opacity: 0;
      scale: 0.3;
    }

    25%,
    70% {
      opacity: 1;
      scale: 1.15;
    }

    100% {
      opacity: 0;
      scale: 1;
    }
  }

  @keyframes fly {
    0% {
      opacity: 0;
    }

    10% {
      opacity: 1;
    }

    100% {
      opacity: 0;
      translate: calc(-50% + var(--x)) calc(-50% + var(--y));
    }
  }

  @keyframes stamp {
    0% {
      opacity: 0;
      scale: 2.6;
    }

    18% {
      opacity: 1;
      scale: 0.9;
    }

    26%,
    70% {
      opacity: 1;
      scale: 1;
    }

    100% {
      opacity: 0;
      scale: 1;
    }
  }

  @keyframes paper {
    0% {
      opacity: 0;
      animation-timing-function: cubic-bezier(0.1, 0.7, 0.4, 1);
    }

    5% {
      opacity: 1;
    }

    35% {
      opacity: 1;
      translate: calc(-50% + var(--x) * 0.8) calc(-50% + var(--y));
      animation-timing-function: cubic-bezier(0.5, 0, 0.9, 0.6);
    }

    80% {
      opacity: 1;
    }

    100% {
      opacity: 0;
      rotate: var(--turn);
      translate: calc(-50% + var(--x)) calc(-50% + var(--fall));
    }
  }

  @keyframes wave {
    0% {
      opacity: 0.9;
      scale: 0.2;
    }

    100% {
      opacity: 0;
      scale: 4;
    }
  }
</style>
