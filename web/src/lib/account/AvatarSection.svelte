<!--
  The account's avatar: as it shows, a picture picked, cropped (AvatarCropper) and uploaded, which the server checks
  before anyone sees it; replaced; removed. Without uploads on this server only a removal is offered, and nothing at
  all without an avatar. [onchanged]: the rest of the page shows the new one.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { blobOf } from '#lib/manage/admin/images.ts';
  import { type AccountJs, hue } from '#lib/shared.ts';
  import Avatar from '#lib/ui/Avatar.svelte';
  import Button from '#lib/ui/Button.svelte';
  import FilePicker from '#lib/ui/FilePicker.svelte';
  import Section from '#lib/ui/Section.svelte';
  import { type AccountPage, AvatarState } from './account.svelte.ts';
  import AvatarCropper from './AvatarCropper.svelte';
  import SettingsCard from './SettingsCard.svelte';

  let { page, account, onchanged }: { page: AccountPage; account: AccountJs; onchanged: () => void } = $props();

  /** A photo as cameras make them; only its cropped square is sent. */
  const MAX_BYTES = 30 * 1024 * 1024;

  const avatar = untrack(() => new AvatarState(page, () => onchanged()));
  let picker: FilePicker | undefined = $state();
  let picture = $state.raw<ImageBitmap | null>(null);

  const a = $derived(t().account);
  const uploads = $derived(account.avatarUpload === 'on');

  async function picked(base64: string) {
    avatar.said = null;
    avatar.problem = null;
    const bitmap = await createImageBitmap(blobOf(base64)).catch(() => null);
    // One left open stays
    if (!bitmap) {
      if (picture) avatar.problem = a.avatarUnreadable;
      else avatar.said = { ok: false, text: a.avatarUnreadable };
      return;
    }
    picture?.close();
    picture = bitmap;
  }

  function close() {
    picture?.close();
    picture = null;
    avatar.problem = null;
  }

  async function save(base64: string) {
    if (await avatar.upload(base64)) close();
  }
</script>

<FilePicker
  bind:this={picker}
  kind="avatar"
  accept=".png,.jpg,.jpeg,.webp,.gif,.avif"
  binary
  maxBytes={MAX_BYTES}
  onproblem={(_file, problem) =>
    (avatar.said = { ok: false, text: problem === 'too-large' ? a.avatarTooLarge : a.avatarUnreadable })}
  onpicked={(files) => {
    if (files[0]) void picked(files[0].content);
  }}
  testid="avatar-file"
/>

{#if account.avatarUpload !== 'off' || account.avatar !== null}
  <Section title={a.avatar} subtitle={a.avatarSubtitle}>
    <SettingsCard>
      <div class="avatar" data-testid="avatar">
        <Avatar
          initial={account.name.slice(0, 1).toUpperCase()}
          hue={hue(account.name)}
          avatar={account.avatar}
          size={72}
        />
        <div class="beside">
          <div class="row">
            {#if uploads}
              <span data-testid="avatar-pick">
                <Button enabled={!avatar.action.busy} onclick={() => picker?.pick()}>
                  {account.avatar === null ? a.avatarUpload : a.avatarReplace}
                </Button>
              </span>
            {/if}
            {#if account.avatar !== null}
              <span data-testid="avatar-remove">
                <Button enabled={!avatar.action.busy} onclick={() => void avatar.remove()}>{a.avatarRemove}</Button>
              </span>
            {/if}
          </div>
          <p class="small">{account.avatarUpload === 'blocked' ? a.avatarBlocked : uploads ? a.avatarHint : ''}</p>
        </div>
      </div>
      {#if avatar.said}
        <p class={avatar.said.ok ? 'state' : 'problem'} data-testid="avatar-said">{avatar.said.text}</p>
      {/if}
    </SettingsCard>
  </Section>
{/if}

{#if picture}
  <AvatarCropper
    {picture}
    busy={avatar.action.busy}
    problem={avatar.problem}
    onsave={(base64) => void save(base64)}
    onother={() => picker?.pick()}
    onclose={close}
  />
{/if}

<style>
  .avatar {
    display: flex;
    align-items: center;
    gap: 16px;
  }

  .beside {
    display: flex;
    flex: 1;
    flex-direction: column;
    gap: 8px;
    min-width: 0;
  }
</style>
