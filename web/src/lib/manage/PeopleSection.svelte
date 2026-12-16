<!--
  The session's people, read-only (manage/People.kt's PeopleSection): how many of each part, everyone as a pill (their
  name, their part in its colour; a click opens their panel), and whether the share link is on. Adding someone, other
  parts and the share link's changes are the old panel's still.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { WatchersState } from '#lib/dashboard/watchers.svelte.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { managePeopleSubtitle, shareLinkUnknown } from '#lib/shared.ts';
  import Avatar from '#lib/ui/Avatar.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Section from '#lib/ui/Section.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import { PeopleState } from './manage.svelte.ts';
  import PersonPanel from './PersonPanel.svelte';

  let { app, id, now }: { app: Requester; id: string; now: number } = $props();

  // One for the section: another session's is another section ({#key} around the page)
  const people = untrack(() => new PeopleState(app, id));
  const share = untrack(() => new WatchersState(app, id));
  let open = $state<string | null>(null);

  const pills = $derived(people.people ? Array.from(people.people.pills(t())) : []);
  const panel = $derived(open && people.people ? people.people.panel(t(), open, people.summary, now) : null);
  const shareLine = $derived(share.share ? share.share.line(t()) : shareLinkUnknown(t()));

  $effect(() => {
    void people.load();
    void share.loadShare();
  });

  function openPanel(personId: string) {
    open = personId;
    void people.loadSummary();
  }
</script>

{#if panel}<PersonPanel {panel} onclose={() => (open = null)} />{/if}

<Section title={t().people.title} subtitle={managePeopleSubtitle(t(), people.people)}>
  <div class="card people" data-testid="people">
    {#if people.problem}<p class="problem">{people.problem}</p>{/if}
    {#if pills.length > 0}
      <div class="pills">
        {#each pills as person (person.id)}
          <!-- Not a button: the name's tip is in it (a button holds no popup) -->
          <div
            class="pill press hand"
            role="button"
            tabindex="0"
            style:background-color={person.tint}
            onclick={() => openPanel(person.id)}
            onkeydown={(event) => {
              if (event.key !== 'Enter' && event.key !== ' ') return;
              event.preventDefault();
              openPanel(person.id);
            }}
            data-testid="person"
          >
            <Avatar initial={person.initial} hue={person.hue} size={22} />
            <Tip text={person.account}>
              <span class="name" class:deleted={person.deleted}>{person.name}</span>
            </Tip>
            <span class="role" style:color={person.roleColor}>{person.role}</span>
          </div>
        {/each}
      </div>
      <div class="divider"></div>
    {/if}
    <div class="share">
      <span class="share-title">{t().people.shareLink}</span>
      <InfoTip text={t().people.shareLinkTip} />
      <span class="share-line" data-testid="people-share-line">{shareLine}</span>
    </div>
  </div>
</Section>

<style>
  .people {
    display: flex;
    flex-direction: column;
    gap: 10px;
    padding: 16px;
  }

  .pills {
    display: flex;
    flex-wrap: wrap;
    gap: 8px;
  }

  .pill {
    display: flex;
    align-items: center;
    gap: 6px;
    padding: 4px 10px 4px 4px;
    border-radius: var(--r-pill);
    color: var(--c-text);
  }

  .name {
    font-size: calc(12.5px * var(--font-text-scale));
    font-weight: 700;
    line-height: 1.4;
    white-space: nowrap;
  }

  .name.deleted {
    color: var(--c-muted);
  }

  .role {
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }

  .share {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .share-title {
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
  }

  .share-line {
    flex: 1;
    min-width: 0;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
  }
</style>
