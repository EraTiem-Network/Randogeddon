<!--
  A page the new app doesn't have yet (a session's dashboard, its spoiler log, the panel): the old one at `/` has it.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
</script>

<div class="card building" data-testid="building">
  <p class="text">{t().next.building}</p>
</div>

<style>
  .building {
    padding: 16px 20px;
  }

  .text {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
