<!--
  One slot of the new session's form: its game's chip, its name with its game and file, its lock switch (with the locks
  on, not a SyncLock's), *Open to all* and *Hosted* (on asked once more: its players go); with the locks on its SyncLock
  and (locked) its own keys; an Administrator's hosted Minecraft Dig slot's *Host here*; the lines that say what hosted
  and open mean; its players as chips with the picker (not while open to all; a draft's: only shown), an address
  invited from it, why that failed. On a wide page all its controls are beside the name; else the locks' on a line
  below, on a narrow page the two checks on one more, the switch without its word. [grouped]: under who added it (a
  draft's): open to all or hosted it is so marked, and its players show only where they say who joins a hosted one.
  What it shows is lib/shared's ([row]); every change goes to [session]'s form.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { hostedQuestion, newSessionTexts, type SlotRowJs, type UserRefJs } from '#lib/shared.ts';
  import Check from '#lib/ui/Check.svelte';
  import Confirm from '#lib/ui/Confirm.svelte';
  import GameChip from '#lib/ui/GameChip.svelte';
  import Pill from '#lib/ui/Pill.svelte';
  import PlayerPicker from '#lib/ui/PlayerPicker.svelte';
  import Select from '#lib/ui/Select.svelte';
  import UserChip from '#lib/ui/UserChip.svelte';
  import LockSwitch from './LockSwitch.svelte';
  import type { NewSession } from './newsession.svelte.ts';

  /** Below this page width, the checks go on a line of their own. */
  const NARROW = 600;
  /** From this page width on, the locks' controls stand beside the checks. */
  const ONE_LINE = 1000;

  let { row, session, grouped = false }: { row: SlotRowJs; session: NewSession; grouped?: boolean } = $props();

  let asking = $state(false);
  let pageWidth = $state(1000);

  const s = $derived(t().sessionAdmin);
  const n = $derived(newSessionTexts(t()));
  const narrow = $derived(pageWidth < NARROW);
  const oneLine = $derived(pageWidth >= ONE_LINE);
  const question = $derived(hostedQuestion(t()));
  const ids = $derived(Array.from(row.chips, (chip) => chip.id));
  const syncs = $derived(Array.from(row.syncs, (choice) => ({ value: choice.value ?? null, label: choice.label })));
  const keys = $derived(
    Array.from(row.keyChoices ?? [], (choice) => ({ value: choice.value ?? null, label: choice.label })),
  );
  const players = $derived(!row.open && (!grouped || row.hosted));

  function hosted(yes: boolean) {
    if (yes) asking = true;
    else session.form = session.form.withHosted(row.name, false);
  }

  function pick(user: UserRefJs) {
    if (!ids.includes(user.id)) session.form = session.form.withUsers(row.name, [...ids, user.id]);
  }
</script>

<svelte:window bind:innerWidth={pageWidth} />

{#snippet sync()}
  <Select
    options={syncs}
    selected={row.sync ?? null}
    onselect={(number) => (session.form = session.form.withSync(row.name, number))}
    label={row.name}
    minHeight={34}
    testid="slot-sync"
  />
{/snippet}

{#snippet ownKeys()}
  {#if row.keyChoices}
    <Select
      options={keys}
      selected={row.keys ?? null}
      onselect={(range) => (session.form = session.form.withKeys(row.name, range))}
      label={row.name}
      minHeight={34}
      testid="slot-keys"
    />
  {/if}
{/snippet}

{#snippet lock()}
  {#if row.lock}
    <LockSwitch
      choice={row.lock.choice}
      lockAllowed={row.lock.lockAllowed}
      word={!narrow}
      onchange={(choice) => (session.form = session.form.withChoice(row.name, choice))}
      testid="slot-lock"
    />
  {/if}
{/snippet}

{#snippet checks()}
  <span class="hook" data-testid="slot-open">
    <Check
      label={s.openCheck}
      checked={row.open}
      tip={s.openTip}
      controlled
      onchange={(yes) => (session.form = session.form.withOpen(row.name, yes))}
    />
  </span>
  <span class="hook" data-testid="slot-hosted">
    <Check label={s.hostedCheck} checked={row.hosted} tip={s.hostedTip} controlled onchange={hosted} />
  </span>
{/snippet}

{#if !grouped}<div class="divider"></div>{/if}
<div class="slot" data-testid="new-slot" data-slot={row.name}>
  <GameChip initials={row.initials} hue={row.hue} game={row.game} label={row.game} />
  <div class="body">
    <div class="head">
      <div class="names">
        <span class="named">
          <span class="name">{row.name}</span>
          {#if grouped && (row.open || row.hosted)}
            <span class="marks" data-testid="slot-marks">
              {#if row.open}<Pill text={s.openCheck} />{/if}
              {#if row.hosted}<Pill text={s.hostedCheck} color="var(--c-warn)" />{/if}
            </span>
          {/if}
        </span>
        <span class="line">{row.line}</span>
      </div>
      {#if oneLine}
        <!-- The switch and the checks at the line's end, whatever else a slot has: in a line down the list -->
        <div class="controls">
          {#if row.extras}
            {@render ownKeys()}
            {@render sync()}
          {/if}
          {@render lock()}
          {@render checks()}
        </div>
      {:else if !narrow}
        <div class="controls">{@render checks()}</div>
      {/if}
    </div>
    {#if !oneLine && (row.lock || row.extras)}
      <div class="controls">
        {@render lock()}
        {#if row.extras}
          {@render sync()}
          {@render ownKeys()}
        {/if}
      </div>
    {/if}
    {#if narrow}<div class="controls">{@render checks()}</div>{/if}
    {#if asking}
      <Confirm
        question={question.text}
        yes={question.yes}
        danger={question.danger}
        onyes={() => {
          asking = false;
          session.form = session.form.withHosted(row.name, true);
        }}
        oncancel={() => (asking = false)}
        testid="slot-hosted-confirm"
      />
    {/if}
    {#if row.direct != null}
      <span class="hook lone" data-testid="slot-direct">
        <Check
          label={n.hostDirectly}
          checked={row.direct}
          controlled
          onchange={(yes) => (session.form = session.form.withDirect(row.name, yes))}
        />
      </span>
    {/if}
    {#each row.notes as note (note)}<p class="note">{note}</p>{/each}
    {#if players}
      <div class="players">
        {#each row.chips as chip (chip.id)}
          <UserChip
            text={chip.text}
            hue={chip.hue}
            remove={chip.remove}
            onremove={row.owned
              ? undefined
              : () =>
                  (session.form = session.form.withUsers(
                    row.name,
                    ids.filter((id) => id !== chip.id),
                  ))}
          />
        {/each}
        {#if !row.owned}
          <PlayerPicker
            choices={Array.from(row.choices)}
            placeholder={row.placeholder}
            onpick={pick}
            oninvite={(address) => session.invite(row.name, address)}
            testid="slot-picker"
          />
        {/if}
      </div>
      {#if session.inviteProblems[row.name]}
        <p class="problem" data-testid="slot-invite-problem">{session.inviteProblems[row.name]}</p>
      {/if}
    {/if}
  </div>
</div>

<style>
  .slot {
    display: flex;
    align-items: flex-start;
    gap: 10px;
    min-width: 0;
  }

  .body {
    display: flex;
    flex: 1;
    flex-direction: column;
    gap: 6px;
    min-width: 0;
  }

  /* The controls beside the name, or all of them on the next line where they don't fit there */
  .head {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 6px 12px;
  }

  .names {
    display: flex;
    flex: 1 1 140px;
    flex-direction: column;
    min-width: 0;
  }

  .named {
    display: flex;
    align-items: center;
    gap: 6px;
    min-width: 0;
  }

  .marks {
    display: flex;
    flex: none;
    gap: 4px;
  }

  .name,
  .line {
    overflow: hidden;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .name {
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
  }

  .line {
    color: var(--c-muted);
    font-size: calc(11.5px * var(--font-text-scale));
    /* The browser rounds this line's trimmed height up (14 px at 11.5 px): that pixel off the slot's line again */
    margin-bottom: -1px;
  }

  .controls {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 6px 8px;
    min-width: 0;
  }

  .note {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
  }

  .players {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 6px;
  }

  /* A check box's test hook as a flex box: as a block, its line (the page's 14 px at 1.4) made it 4 px taller than
     the check box in it, and the box sat at its top instead of in the middle of the slot's line */
  .hook {
    display: flex;
  }

  .lone {
    align-self: flex-start;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
