<!--
  The session's people: how many of each part; giving someone a part (watcher, support or Session-Manager: its tip says
  what it may) by name or a new address (an invitation), what that said; everyone as a pill (their name, their part in
  its colour; a click opens their panel: another part, or theirs taken); and the share link (ShareLinkPart.svelte).
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import ShareLinkPart from '#lib/dashboard/ShareLinkPart.svelte';
  import { WatchersState } from '#lib/dashboard/watchers.svelte.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { givenRoles, managePeopleSubtitle, personAdd, personAdded } from '#lib/shared.ts';
  import Avatar from '#lib/ui/Avatar.svelte';
  import Button from '#lib/ui/Button.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import SearchableSelect from '#lib/ui/SearchableSelect.svelte';
  import Section from '#lib/ui/Section.svelte';
  import TextField from '#lib/ui/TextField.svelte';
  import Tip from '#lib/ui/Tip.svelte';
  import { PeopleState } from './manage.svelte.ts';
  import PersonPanel from './PersonPanel.svelte';

  /** The fields' height. */
  const FIELD_HEIGHT = 34;

  let { app, id, now }: { app: Requester; id: string; now: number } = $props();

  // One for the section: another session's is another section ({#key} around the page)
  const people = untrack(() => new PeopleState(app, id));
  const share = untrack(() => new WatchersState(app, id));
  let open = $state<string | null>(null);

  // Adding: the part, the account picked or a new address (typing one drops the pick, picking one the address)
  let role = $state('watcher');
  let user = $state<string | null>(null);
  let email = $state('');
  let busy = $state(false);
  /** What adding said: `[true, text]` added, `[false, text]` refused; `null`: nothing yet. */
  let said = $state<[boolean, string] | null>(null);

  const pills = $derived(people.people ? Array.from(people.people.pills(t())) : []);
  const panel = $derived(open && people.people ? people.people.panel(t(), open, people.summary, now) : null);
  const roles = $derived(Array.from(givenRoles(t())));
  const roleOptions = $derived(roles.map((r) => ({ value: r.code, label: r.label, detail: '' })));
  const roleTip = $derived(roles.find((r) => r.code === role)?.tip ?? '');
  const options = $derived(
    Array.from(people.choices?.options ?? []).map((o) => ({ value: o.value, label: o.label, detail: '' })),
  );
  const add = $derived(personAdd(t(), role, user, email, busy));

  async function addPerson() {
    if (!add.ready) return;
    busy = true;
    const message = personAdded(t(), people.choices, role, user, email);
    const problem = await people.add(add.body);
    said = problem ? [false, problem] : [true, message];
    if (!problem) {
      user = null;
      email = '';
    }
    busy = false;
  }

  $effect(() => {
    void people.load();
    void share.loadShare();
  });

  function openPanel(personId: string) {
    open = personId;
    void people.loadSummary();
  }
</script>

{#if panel && open}
  {@const personId = open}
  <PersonPanel {panel} {people} {personId} onclose={() => (open = null)} />
{/if}

<Section title={t().people.title} subtitle={managePeopleSubtitle(t(), people.people)}>
  <div class="card people" data-testid="people">
    <div class="adding">
      <Tip text={roleTip}>
        <SearchableSelect
          options={roleOptions}
          selected={role}
          onselect={(value) => (role = value)}
          label={t().people.partLabel}
          width={170}
          minHeight={FIELD_HEIGHT}
          testid="person-role"
        />
      </Tip>
      <SearchableSelect
        {options}
        selected={user ?? ''}
        onselect={(value) => {
          user = value;
          email = '';
        }}
        label={t().people.someone}
        placeholder={options.length === 0 ? t().people.nobodyLeft : t().people.someone}
        width={200}
        minHeight={FIELD_HEIGHT}
        testid="person-pick"
      />
      <span class="muted">{t().people.or}</span>
      <div class="address" data-testid="person-address">
        <TextField
          bind:value={email}
          oninput={() => {
            user = null;
            said = null;
          }}
          placeholder={t().people.newAddress}
          label={t().people.newAddress}
          type="email"
          minHeight={FIELD_HEIGHT}
          onsubmit={() => void addPerson()}
        />
      </div>
      <span class="with-tip">
        <span data-testid="person-add">
          <Button enabled={add.ready} onclick={() => void addPerson()}>{add.label}</Button>
        </span>
        <InfoTip text={t().people.inviteTip} />
      </span>
    </div>
    {#if said}
      <p class="said" class:ok={said[0]} data-testid="person-said">{said[1]}</p>
    {/if}
    {#if people.problem}<p class="problem">{people.problem}</p>{/if}
    {#if pills.length > 0}
      <div class="divider"></div>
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
            <Avatar initial={person.initial} hue={person.hue} avatar={person.avatar} size={22} />
            <Tip text={person.account}>
              <span class="name" class:deleted={person.deleted}>{person.name}</span>
            </Tip>
            <span class="role" style:--role={person.roleColor}>{person.role}</span>
          </div>
        {/each}
      </div>
    {/if}
    <div class="divider"></div>
    <ShareLinkPart card={share} />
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
    color: color-mix(in srgb, var(--role) var(--ink), var(--c-text));
    font-size: calc(11.5px * var(--font-text-scale));
    line-height: 1.4;
    white-space: nowrap;
  }

  .adding {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }

  .address {
    width: 220px;
  }

  .muted {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
  }

  .with-tip {
    display: inline-flex;
    align-items: center;
    gap: 6px;
  }

  .said {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
  }

  .said.ok {
    color: var(--c-ok-text);
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
  }
</style>
