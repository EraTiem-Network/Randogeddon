<!-- For an Administrator: that the server's nightly backup failed or doesn't run any more; nothing while it does. -->
<script lang="ts">
  import { call, type Requester } from '#lib/app/call.ts';
  import Banner from '#lib/dashboard/Banner.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { adminLimits, backupNotice, decodeBackup, type Backup } from '#lib/shared.ts';

  let { app }: { app: Requester } = $props();

  let backup = $state.raw<Backup | null>(null);
  $effect(() => {
    void call(app, 'GET', adminLimits().backupPath).then((answer) => {
      if (answer.ok) backup = decodeBackup(answer.body);
    });
  });
  const notice = $derived(backup && backupNotice(t(), backup, Date.now()));
</script>

{#if notice}<Banner text={notice} />{/if}
