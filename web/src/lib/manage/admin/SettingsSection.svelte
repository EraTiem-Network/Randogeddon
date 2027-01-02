<!--
  The settings for everyone, a line each: how many running sessions of their own a user may have at once unless their
  account has its own number (0: only Administrators create sessions), how many game servers may run at once (empty: no
  limit), a game server's and a hosted Minecraft server's minutes without a player before it sleeps, how many live
  streams one address may hold (empty: no limit); *Save* once they changed and fit, why one doesn't (a line each), what
  loading or saving said.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { adminTexts } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import NumberField from '#lib/ui/NumberField.svelte';
  import Section from '#lib/ui/Section.svelte';
  import { limits, type SettingsState } from './admin.svelte.ts';

  let { settings }: { settings: SettingsState } = $props();

  $effect(() => {
    untrack(() => settings.ensure());
  });

  const u = $derived(adminTexts(t()).users);
  const form = $derived(settings.form);
</script>

<Section title={u.settings} subtitle={u.settingsSubtitle}>
  <div class="card settings" data-testid="admin-settings">
    <span class="setting">
      <span class="label">{u.sessionsPerUser}</span>
      <InfoTip text={u.sessionsPerUserTip} />
      <NumberField
        value={settings.perUser}
        placeholder="1"
        min={limits.sessionsPerUserMin}
        max={limits.sessionsPerUserMax}
        minHeight={34}
        label={u.sessionsPerUser}
        onchange={(value) => {
          settings.perUser = value;
          settings.edited();
        }}
        testid="admin-per-user"
      />
    </span>
    <span class="setting">
      <span class="label">{u.gameServers}</span>
      <InfoTip text={u.gameServersTip} />
      <NumberField
        value={settings.servers}
        placeholder="∞"
        min={limits.gameServersMin}
        max={limits.gameServersMax}
        minHeight={34}
        label={u.gameServers}
        onchange={(value) => {
          settings.servers = value;
          settings.edited();
        }}
        testid="admin-game-servers"
      />
    </span>
    <span class="setting">
      <span class="label">{u.idleMinutes}</span>
      <InfoTip text={u.idleMinutesTip} />
      <NumberField
        value={settings.idle}
        placeholder="30"
        min={limits.idleMinutesMin}
        max={limits.idleMinutesMax}
        minHeight={34}
        label={u.idleMinutes}
        onchange={(value) => {
          settings.idle = value;
          settings.edited();
        }}
        testid="admin-idle"
      />
    </span>
    <span class="setting">
      <span class="label">{u.minecraftIdleMinutes}</span>
      <InfoTip text={u.minecraftIdleMinutesTip} />
      <NumberField
        value={settings.minecraftIdle}
        placeholder="5"
        min={limits.idleMinutesMin}
        max={limits.idleMinutesMax}
        minHeight={34}
        label={u.minecraftIdleMinutes}
        onchange={(value) => {
          settings.minecraftIdle = value;
          settings.edited();
        }}
        testid="admin-minecraft-idle"
      />
    </span>
    <span class="setting">
      <span class="label">{u.watchStreams}</span>
      <InfoTip text={u.watchStreamsTip} />
      <NumberField
        value={settings.watch}
        placeholder="∞"
        min={limits.watchStreamsMin}
        max={limits.watchStreamsMax}
        minHeight={34}
        label={u.watchStreams}
        onchange={(value) => {
          settings.watch = value;
          settings.edited();
        }}
        testid="admin-watch"
      />
    </span>
    <span data-testid="admin-settings-save">
      <Button enabled={form.ready} onclick={() => void settings.save()}>{t().common.save}</Button>
    </span>
    {#each form.problems as problem (problem)}<p class="said" data-testid="admin-settings-problem">{problem}</p>{/each}
    {#if settings.said}
      <p class="said" class:ok={settings.said.ok} data-testid="admin-settings-said">{settings.said.text}</p>
    {/if}
  </div>
</Section>

<style>
  .settings {
    display: flex;
    flex-direction: column;
    gap: 10px;
    padding: 16px;
  }

  .setting {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  /* The fields in a column of their own at the right */
  .setting > :global(:last-child) {
    margin-left: auto;
  }

  .label {
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .said {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .said.ok {
    color: var(--c-ok-text);
  }
</style>
