<!--
  A QR code from its rows of `0` and `1` (account/TwoFactor.kt's QrCode): black on white with a quiet zone of four
  cells, in every theme (a scanner needs the contrast), [size] px square with round corners. Drawn here, no picture
  loaded; each row's dark runs as one rectangle.
-->
<script lang="ts">
  let { rows, size = 200, label }: { rows: string[]; size?: number; label: string } = $props();

  /** The quiet zone around it, in cells. */
  const QUIET = 4;

  const cells = $derived(rows.length + 2 * QUIET);
  const runs = $derived(
    rows.flatMap((row, y) => {
      const found: { x: number; y: number; width: number }[] = [];
      let start = -1;
      for (let x = 0; x <= row.length; x++) {
        const dark = row[x] === '1';
        if (dark && start < 0) start = x;
        if (!dark && start >= 0) {
          found.push({ x: start + QUIET, y: y + QUIET, width: x - start });
          start = -1;
        }
      }
      return found;
    }),
  );
</script>

<svg
  class="qr"
  viewBox="0 0 {cells} {cells}"
  width={size}
  height={size}
  role="img"
  aria-label={label}
  shape-rendering="crispEdges"
>
  <rect width={cells} height={cells} fill="#ffffff" />
  {#each runs as run, at (at)}
    <rect x={run.x} y={run.y} width={run.width} height="1" fill="#000000" />
  {/each}
</svg>

<style>
  .qr {
    display: block;
    flex: none;
    align-self: flex-start;
    border-radius: var(--r-10);
  }
</style>
