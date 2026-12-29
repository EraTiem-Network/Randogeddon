<!--
  Every other hash of the logged-in app (`#/settings`, `#/<session>`, `#/manage…`, `#/invite/<token>`,
  `#/email/<token>`, `#/reset/<token>`, `#/login/<token>`, `#/login-problem`): lib/shared's Route reads it, as the old
  app does, so each old link opens the same page.
-->
<script lang="ts">
  import Routed from '#lib/app/Routed.svelte';
</script>

<Routed />
