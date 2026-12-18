<!-- Something works meanwhile (ui/Surfaces.kt's Working): an arc of 270° going round once a second, 2 px wide. -->
<script lang="ts">
  let { size = 12, color = 'currentColor' }: { size?: number; color?: string } = $props();

  // The arc's radius: its line inside the box
  const r = $derived((size - 2) / 2);
  const c = $derived(size / 2);
</script>

<svg class="spinner" width={size} height={size} viewBox="0 0 {size} {size}" aria-hidden="true" focusable="false">
  <!-- From 3 o'clock, 270° clockwise to 12 o'clock -->
  <path
    d="M{c + r} {c}A{r} {r} 0 1 1 {c} {c - r}"
    fill="none"
    stroke={color}
    stroke-width="2"
    stroke-linecap="round"
  />
</svg>

<style>
  .spinner {
    flex: none;
    animation: turn 1s linear infinite;
  }

  @keyframes turn {
    to {
      transform: rotate(360deg);
    }
  }
</style>
