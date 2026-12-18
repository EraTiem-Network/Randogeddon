<!--
  The *General* heading below the session's frame (manage/Admin.kt's AdminView): what concerns every session, the
  Administrators' (the page shows it only to them), before the finished sessions; as large as the panel's own headings
  (ADMIN_HEADING).
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
</script>

<h2 class="general heading" data-testid="admin-general">{t().panel.general}</h2>

<style>
  .general {
    padding: 8px 0 0 4px;
    font-size: calc(20px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }
</style>
