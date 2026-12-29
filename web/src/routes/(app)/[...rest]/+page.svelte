<!--
  Every other hash of the logged-in app (`#/settings`, `#/<session>`, `#/manage…`, `#/invite/<token>`,
  `#/email/<token>`, `#/reset/<token>`, `#/login/<token>`, `#/login-problem`): lib/shared's Route reads it.
  Links in mails and earlier versions' links have these forms.
-->
<script lang="ts">
  import Routed from '#lib/app/Routed.svelte';
</script>

<Routed />
