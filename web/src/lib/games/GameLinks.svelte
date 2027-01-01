<!--
  The links an Administrator adds to a game's page: a row each with its title and address, taken away or added; saved
  together ([onsave]: what went wrong, if anything), once every row is a link.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { Action } from '#lib/app/action.svelte.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { linkReady, MOST_LINKS, type GameLinkJs } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import IconButton from '#lib/ui/IconButton.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import TextField from '#lib/ui/TextField.svelte';

  let {
    links,
    onsave,
    onclose,
  }: { links: GameLinkJs[]; onsave: (links: GameLinkJs[]) => Promise<string | null>; onclose: () => void } = $props();

  let next = 0;
  const row = (link: GameLinkJs) => ({ ...link, id: next++ });
  let rows = $state(untrack(() => links.map(row)));
  const saving = new Action();

  const ready = $derived(rows.every(linkReady));

  function save() {
    if (!ready) return;
    const wanted = rows.map(({ title, url }) => ({ title: title.trim(), url: url.trim() }));
    void saving.run(async () => {
      const problem = await onsave(wanted);
      if (problem === null) onclose();
      return problem;
    });
  }
</script>

<div class="editor" data-testid="game-links-editor">
  {#if rows.length === 0}<p class="muted">{t().games.noLinks}</p>{/if}
  {#each rows as link (link.id)}
    <div class="link">
      <span class="name">
        <TextField
          bind:value={link.title}
          placeholder={t().games.linkTitle}
          label={t().games.linkTitle}
          onsubmit={save}
        />
      </span>
      <span class="url">
        <TextField bind:value={link.url} placeholder={t().games.linkUrl} label={t().games.linkUrl} onsubmit={save} />
      </span>
      <IconButton
        icon="CLOSE"
        label={t().games.removeLink}
        onclick={() => (rows = rows.filter((one) => one.id !== link.id))}
      />
    </div>
  {/each}
  {#if saving.problem}<p class="problem" role="alert">{saving.problem}</p>{/if}
  <div class="buttons">
    {#if rows.length < MOST_LINKS}
      <SmallButton onclick={() => rows.push(row({ title: '', url: '' }))}>{t().games.addLink}</SmallButton>
    {/if}
    <span class="end"><SmallButton onclick={onclose}>{t().common.cancel}</SmallButton></span>
    <Button enabled={ready && !saving.busy} onclick={save}>
      {saving.busy ? t().games.saving : t().common.save}
    </Button>
  </div>
</div>

<style>
  .editor {
    display: flex;
    flex-direction: column;
    gap: 8px;
  }

  .link,
  .buttons {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  .name {
    flex: 1 1 140px;
    min-width: 0;
  }

  .url {
    flex: 2 1 200px;
    min-width: 0;
  }

  .end {
    margin-left: auto;
  }

  .muted {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
  }
</style>
