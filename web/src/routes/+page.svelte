<!-- `#/`: the new app's first page, while it is being built (the old app at `/` is the one to use). -->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import Logo from '#lib/ui/Logo.svelte';
  import PageFrame from '#lib/ui/PageFrame.svelte';
</script>

<PageFrame>
  <div class="card placeholder">
    <div class="brand">
      <Logo size={34} />
      <h1 class="name heading">Randogeddon</h1>
    </div>
    <p class="building">{t().next.building}</p>
  </div>
</PageFrame>

<style>
  .placeholder {
    display: flex;
    flex-direction: column;
    gap: 8px;
    padding: 16px 20px;
  }

  .brand {
    display: flex;
    align-items: center;
    gap: 10px;
  }

  .name {
    font-size: calc(22px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }

  .building {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
  }
</style>
