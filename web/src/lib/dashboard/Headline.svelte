<!--
  Randogeddon's mark and "RANDOGEDDON" in the brand's gradient beside it, one row centred above the top card
  (dashboard/Header.kt's Headline): the mark about as tall as the letters' line, both growing with the heading font's
  scale. Where the row is wider than the page (a phone), the mark and the word shrink together until it fits.
  [onhome]: a click (or Enter) on either goes to the main page.
-->
<script lang="ts">
  import Logo from '#lib/ui/Logo.svelte';

  let { onhome }: { onhome?: () => void } = $props();

  let width = $state(0);
  let row: HTMLElement | undefined = $state();
  let natural = $state({ width: 0, height: 0 });
  let word = $state({ width: 0, height: 0 });

  // Its own size, however wide that is: the drawing is scaled down to the room, not laid out anew
  $effect(() => {
    if (!row) return;
    const element = row;
    const observer = new ResizeObserver(() => {
      natural = { width: element.offsetWidth, height: element.offsetHeight };
    });
    observer.observe(element);
    return () => observer.disconnect();
  });

  // The screen's pixels per CSS pixel (the glow is drawn in the screen's, as Compose does), again after a zoom or a
  // move to another screen (both resize the window)
  let dpr = $state(1);
  $effect(() => {
    const take = () => (dpr = window.devicePixelRatio || 1);
    take();
    window.addEventListener('resize', take);
    return () => window.removeEventListener('resize', take);
  });

  const fit = $derived(natural.width > 0 && width > 0 && natural.width > width ? width / natural.width : 1);
  // The gradient runs corner to corner across the word (as Compose's linear gradient does): its angle is the diagonal's
  const angle = $derived(word.width > 0 ? 90 + (Math.atan2(word.height, word.width) * 180) / Math.PI : 135);
</script>

<div
  class="headline"
  style:--dpr={dpr}
  bind:clientWidth={width}
  style:height={fit < 1 ? `${natural.height * fit}px` : undefined}
>
  {#snippet content()}
    <span class="mark"><Logo size={44} /></span>
    <span
      class="word heading"
      style:--angle="{angle}deg"
      bind:clientWidth={word.width}
      bind:clientHeight={word.height}>RANDOGEDDON</span
    >
  {/snippet}
  {#if onhome}
    <div
      class="row home hand"
      role="button"
      tabindex="0"
      bind:this={row}
      style:transform={fit < 1 ? `scale(${fit})` : undefined}
      onclick={onhome}
      onkeydown={(event) => {
        if (event.key === 'Enter' || event.key === ' ') {
          event.preventDefault();
          onhome?.();
        }
      }}
    >
      {@render content()}
    </div>
  {:else}
    <div class="row" bind:this={row} style:transform={fit < 1 ? `scale(${fit})` : undefined}>
      {@render content()}
    </div>
  {/if}
</div>

<style>
  /* The row at its own height (not stretched to this one's: its height set from the row's measured itself down to
     0 on a phone), the padding on top of the shrunk height (Header.kt's Box: padding, then the shrunk row) */
  .headline {
    display: flex;
    box-sizing: content-box;
    align-items: flex-start;
    justify-content: center;
    padding-top: 4px;
    overflow: hidden;
  }

  .row {
    display: flex;
    flex: none;
    align-items: center;
    gap: 10px;
    transform-origin: top center;
  }

  .home {
    border-radius: var(--r-10);
  }

  .mark {
    display: inline-flex;
    width: calc(44px * var(--font-heading-scale));
    height: calc(44px * var(--font-heading-scale));
  }

  .mark :global(.logo) {
    width: 100%;
    height: 100%;
  }

  .word {
    --shadow: color-mix(in srgb, var(--c-brand-end) 30%, transparent);
    background: linear-gradient(var(--angle), var(--c-brand-start), var(--c-brand-end));
    background-clip: text;
    -webkit-background-clip: text;
    color: transparent;
    /* Compose's shadow is in the screen's pixels: an offset of 4 and a blur radius of 18 (a deviation of about 11),
       a third as wide on a phone's 3x screen as on a 1x one */
    filter: drop-shadow(0 calc(4px / var(--dpr)) calc(11px / var(--dpr)) var(--shadow));
    font-size: calc(34px * var(--font-heading-scale));
    font-weight: 900;
    letter-spacing: 6px;
    line-height: 1.4;
    white-space: nowrap;
  }

  :global(:root[data-mode='dark']) .word {
    --shadow: color-mix(in srgb, var(--c-brand-end) 55%, transparent);
  }
</style>
