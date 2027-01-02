<!--
  *Your account*: back and the title; the avatar; for an Administrator with single sign-on the
  provider's account (where they change their name, password, address and second factor), else the account's own;
  the language (of the app and the mails; none chosen follows the browser), the appearance (mode, font and where it
  shows, the themes by group, applied at once and saved for the account), Randogeddon Bridge's keys, and when the
  account deletes itself (not with single sign-on: it goes with theirs at the provider).
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { appearance } from '#lib/appearance.svelte.ts';
  import { applyLanguage } from '#lib/app/locale.ts';
  import { applyFont, applyTheme } from '#lib/app/look.ts';
  import type { Requester } from '#lib/app/call.ts';
  import { chime } from '#lib/dashboard/chime.ts';
  import { dashboardSettings, setMomentSound } from '#lib/dashboard/settings.svelte.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { browserLanguage } from '#lib/language.ts';
  import {
    autoDeleteBody,
    autoDeleteChoices,
    deletionLine,
    fontBody,
    fontChoices,
    fontScopeOffered,
    languageBody,
    languageChoices,
    type Theme,
    themeBody,
    themeGroups,
  } from '#lib/shared.ts';
  import type { FontScope, ThemeMode } from '#lib/theme-head.ts';
  import Button from '#lib/ui/Button.svelte';
  import Check from '#lib/ui/Check.svelte';
  import Choice from '#lib/ui/Choice.svelte';
  import IconButton from '#lib/ui/IconButton.svelte';
  import Section from '#lib/ui/Section.svelte';
  import Select from '#lib/ui/Select.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import { builds } from '#lib/ui/motion.ts';
  import { AccountPage } from './account.svelte.ts';
  import AvatarSection from './AvatarSection.svelte';
  import BridgeKeys from './BridgeKeys.svelte';
  import Labelled from './Labelled.svelte';
  import OwnAccount from './OwnAccount.svelte';
  import SettingsCard from './SettingsCard.svelte';
  import ThemeCard from './ThemeCard.svelte';

  let { app, onback, onrenamed }: { app: Requester; onback: () => void; onrenamed: () => void } = $props();

  const page = untrack(() => new AccountPage(app));
  $effect(() => {
    void page.load();
  });

  const acc = $derived(t().account);
  const account = $derived(page.account);
  const sso = $derived(account?.singleSignOn ?? null);

  // The language
  let languageState = $state<string | null>(null);
  const languageOptions = $derived(
    Array.from(languageChoices(t(), browserLanguage() ?? 'en'), (o) => ({ value: o.value, label: o.label })),
  );

  async function chooseLanguage(code: string) {
    const language = code === '' ? null : code;
    languageState = await page.change('PUT', '/api/account/language', languageBody(language));
    if (languageState === null) applyLanguage(language);
  }

  // The appearance: applied at once, then saved
  let appearanceState = $state<string | null>(null);

  async function saveTheme(theme: string, mode: ThemeMode) {
    applyTheme(theme, mode);
    appearanceState = await page.change('PUT', '/api/account/theme', themeBody(theme, mode));
  }

  async function saveFont(font: string | null, scope: FontScope) {
    applyFont(font, scope);
    appearanceState = await page.change('PUT', '/api/account/font', fontBody(font, scope));
  }

  const modes = $derived(
    (['light', 'dark', 'auto'] as const).map((mode) => ({
      value: mode as ThemeMode,
      label: acc.mode(mode),
      icon: mode === 'light' ? ('SUN' as const) : mode === 'dark' ? ('MOON' as const) : ('THEME' as const),
    })),
  );
  const fonts = $derived(
    Array.from(fontChoices(t(), appearance.theme), (o) => ({ value: o.value, label: o.label })),
  );
  const scopes = $derived([
    { value: 'auto' as FontScope, label: acc.fontScopeAuto },
    { value: 'headings' as FontScope, label: acc.fontScopeHeadings },
    { value: 'all' as FontScope, label: acc.fontScopeAll },
  ]);
  const groups = $derived(Array.from(themeGroups(t())));

  /** Kept in this browser; heard at once when it is turned on. */
  function momentSound(on: boolean) {
    setMomentSound(on);
    if (on) chime('goal');
  }

  // The deletion
  let deletionState = $state<string | null>(null);
  const deletions = $derived(Array.from(autoDeleteChoices(t()), (o) => ({ value: o.value, label: o.label })));

  async function chooseDeletion(code: string) {
    deletionState = await page.change('PUT', '/api/account/auto-delete', autoDeleteBody(code));
  }

  function openProvider(url: string) {
    window.open(url, '_blank', 'noopener,noreferrer');
  }
</script>

<div class="settings" data-testid="settings" {@attach builds(() => (account ? 'account' : 'head'))}>
  <div class="head">
    <IconButton icon="BACK" label={t().dialogs.back} onclick={onback} testid="settings-back" />
    <h1 class="title heading">{acc.title}</h1>
  </div>
  {#if page.problem}<p class="problem">{page.problem}</p>{/if}

  {#if account}
    <AvatarSection {page} {account} onchanged={onrenamed} />
    {#if sso}
      <Section title={acc.providerAccount(sso)} subtitle={acc.providerAccountSubtitle}>
        <SettingsCard>
          <p class="body">{acc.providerAccountHint(sso)}</p>
          {#if account.singleSignOnAccount}
            {@const url = account.singleSignOnAccount}
            <div class="row"><Button onclick={() => openProvider(url)}>{acc.openProvider(sso)}</Button></div>
          {/if}
          <span class="tip"><Tip text={acc.idTip}><span class="small">{acc.localId(account.id)}</span></Tip></span>
        </SettingsCard>
      </Section>
    {:else}
      <OwnAccount {page} {account} {onrenamed} />
    {/if}

    <Section title={acc.languageTitle} subtitle={acc.languageSubtitle}>
      <SettingsCard>
        <Choice
          options={languageOptions}
          selected={account.language ?? ''}
          onselect={(code) => void chooseLanguage(code)}
          label={acc.languageTitle}
        />
        {#if languageState}<p class="problem">{languageState}</p>{/if}
      </SettingsCard>
    </Section>

    <Section title={acc.appearanceTitle} subtitle={acc.appearanceSubtitle}>
      <SettingsCard>
        <Labelled label={acc.modeLabel}>
          <Choice
            options={modes}
            selected={appearance.mode}
            onselect={(mode) => void saveTheme(appearance.theme, mode)}
            label={acc.modeLabel}
          />
        </Labelled>
        <Labelled label={acc.fontLabel}>
          <Select
            options={fonts}
            selected={appearance.font ?? ''}
            onselect={(font) => void saveFont(font === '' ? null : font, appearance.fontScope)}
            label={acc.fontLabel}
            minHeight={34}
            maxLabel={280}
            testid="font"
          />
        </Labelled>
        {#if fontScopeOffered(appearance.theme, appearance.font)}
          <Labelled label={acc.fontScopeLabel}>
            <Choice
              options={scopes}
              selected={appearance.fontScope}
              onselect={(scope) => void saveFont(appearance.font, scope)}
              label={acc.fontScopeLabel}
            />
          </Labelled>
        {/if}
        <!-- Every theme as it looks in the mode that shows now; a click picks it -->
        {#each groups as group (group.title)}
          <p class="group">{group.title}</p>
          <div class="themes" role="radiogroup" aria-label={group.title}>
            {#each group.themes as theme (theme)}
              <ThemeCard
                {theme}
                name={acc.theme(theme as Theme)}
                chosen={theme === appearance.theme}
                dark={appearance.resolved === 'dark'}
                onpick={() => void saveTheme(theme, appearance.mode)}
              />
            {/each}
          </div>
        {/each}
        <p class="notice">{acc.themesNotice}</p>
        {#if appearanceState}<p class="problem">{appearanceState}</p>{/if}
      </SettingsCard>
    </Section>

    <Section title={acc.soundTitle} subtitle={acc.soundSubtitle}>
      <SettingsCard>
        <span data-testid="moment-sound-setting">
          <Check wraps label={acc.momentSound} checked={dashboardSettings.momentSound} onchange={momentSound} />
        </span>
      </SettingsCard>
    </Section>

    <BridgeKeys {app} />

    {#if !sso}
      <Section title={acc.deletion} subtitle={acc.deletionSubtitle}>
        <SettingsCard>
          <div class="row">
            <span class="body">{acc.deleteIt}</span>
            <span class="deletion">
              <Select
                options={deletions}
                selected={account.autoDelete}
                onselect={(code) => void chooseDeletion(code)}
                label={acc.deleteIt}
                minHeight={34}
                testid="auto-delete"
              />
            </span>
          </div>
          <p class="state" data-testid="deletion-line">{deletionLine(t(), account)}</p>
          {#if deletionState}<p class="problem">{deletionState}</p>{/if}
        </SettingsCard>
      </Section>
    {/if}
  {/if}
</div>

<style>
  .settings {
    display: flex;
    flex-direction: column;
    gap: 16px;
    min-width: 0;
  }

  .head {
    display: flex;
    align-items: center;
    gap: 10px;
  }

  .title {
    font-size: calc(20px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .body {
    font-size: calc(13px * var(--font-text-scale));
    line-height: 1.4;
  }

  .tip {
    display: flex;
  }

  .group {
    padding-top: 4px;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .themes {
    display: flex;
    flex-wrap: wrap;
    gap: 10px;
  }

  .notice {
    padding-top: 4px;
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  /* 260 px wide, its label cut inside */
  .deletion {
    display: flex;
    width: 260px;
    max-width: 100%;
  }

  .deletion :global(.trigger) {
    flex: 1;
    justify-content: space-between;
  }
</style>
