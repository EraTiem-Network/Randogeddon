<!--
  One slot's editor (manage/SlotsSection.kt's SlotEditor): its players as chips (or *Open to all*), saved together
  (*Save* once something changed, red and asked first when someone loses it: a new password); *Hosted* switched at once
  (on asked once, off twice: a directly hosted Minecraft server stops), showing what is saved until it is; a player
  picked from the accounts or invited by address (the account then known here: [oninvited]). A slot named `.` or `..`
  can't be named in a request's path: nothing changes it. What it shows and asks is the library's (`editor`); the
  requests: actions.svelte.ts's SlotSaving ([onsaved] after a save that went through). One per slot as saved ({#key}
  around it).
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { slotBody, slotLosesQuestion, type AdminSessionJs, type SlotPlanJs, type UserRefJs } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import Check from '#lib/ui/Check.svelte';
  import Confirm from '#lib/ui/Confirm.svelte';
  import PlayerPicker from '#lib/ui/PlayerPicker.svelte';
  import UserChip from '#lib/ui/UserChip.svelte';
  import { SlotSaving } from './actions.svelte.ts';

  let {
    app,
    id,
    view,
    slot,
    invited,
    onsaved,
    oninvited,
  }: {
    app: Requester;
    id: string;
    view: AdminSessionJs;
    slot: SlotPlanJs;
    /** The accounts invited from here (not yet among the session's people). */
    invited: UserRefJs[];
    onsaved: () => void;
    oninvited: (user: UserRefJs) => void;
  } = $props();

  const saving = untrack(() => new SlotSaving(app, id, () => onsaved()));

  // The slot as changed here, from the one saved
  let ids = $state.raw(untrack(() => Array.from(slot.userIds)));
  let open = $state(untrack(() => slot.open));
  let asking = $state(false);
  /** Hosted switched: on asked once (1), off twice (2, then 3). */
  let hostedStep = $state(0);

  const s = $derived(t().sessionAdmin);
  const edit = $derived(view.editor(t(), slot.name, ids, open, invited));
  const hostedQuestions = $derived(Array.from(view.hostedQuestions(t(), slot.name)));
  const hostedQuestion = $derived(hostedStep > 0 ? (hostedQuestions[hostedStep - 1] ?? null) : null);
  const loses = $derived(slotLosesQuestion(t()));

  function save(hosted: boolean | null = null) {
    if (!edit) return;
    void saving.save(slot.name, edit.pathSafe, slotBody(ids, open, hosted));
  }

  function pick(user: UserRefJs) {
    if (!ids.includes(user.id)) ids = [...ids, user.id];
  }

  async function invite(address: string): Promise<UserRefJs | null> {
    const user = await saving.invite(address);
    if (user) oninvited(user);
    return user;
  }

  function hostedAnswered() {
    if (hostedStep === 1) {
      hostedStep = 0;
      save(true);
    } else if (hostedStep === 2) hostedStep = 3;
    else {
      hostedStep = 0;
      save(false);
    }
  }
</script>

{#if edit}
  <div class="editor">
    <div class="row">
      <span class="name">{slot.name}</span>
      {#if edit.changed}
        <span data-testid="slot-save">
          <Button
            danger={edit.loses}
            enabled={!saving.saving.busy && edit.pathSafe}
            onclick={() => (edit?.loses ? (asking = true) : save())}
          >
            {s.slotSave}
          </Button>
        </span>
      {/if}
      <span data-testid="slot-open">
        <Check label={s.openCheck} bind:checked={open} tip={s.openTip} enabled={edit.pathSafe} />
      </span>
      <span data-testid="slot-hosted">
        <Check
          label={s.hostedCheck}
          checked={slot.hosted}
          tip={s.hostedTip}
          enabled={edit.pathSafe}
          controlled
          onchange={(yes) => (hostedStep = yes ? 1 : 2)}
        />
      </span>
    </div>
    {#if asking}
      <Confirm
        question={loses.text}
        yes={loses.yes}
        danger={loses.danger}
        onyes={() => {
          asking = false;
          save();
        }}
        oncancel={() => (asking = false)}
        testid="slot-loses-confirm"
      />
    {/if}
    {#if hostedQuestion}
      <Confirm
        question={hostedQuestion.text}
        yes={hostedQuestion.yes}
        danger={hostedQuestion.danger}
        onyes={hostedAnswered}
        oncancel={() => (hostedStep = 0)}
        testid="slot-hosted-confirm"
      />
    {/if}
    {#if edit.line}<p class="line">{edit.line}</p>{/if}
    {#if !open}
      <div class="players">
        {#each edit.chips as chip (chip.id)}
          <UserChip
            text={chip.text}
            hue={chip.hue}
            remove={chip.remove}
            onremove={() => (ids = ids.filter((other) => other !== chip.id))}
          />
        {/each}
        <PlayerPicker
          choices={Array.from(edit.choices)}
          placeholder={edit.placeholder}
          onpick={pick}
          oninvite={invite}
          testid="slot-picker"
        />
      </div>
    {/if}
    {#if saving.saving.problem}<p class="problem" data-testid="slot-problem">{saving.saving.problem}</p>{/if}
  </div>
{/if}

<style>
  .editor {
    display: flex;
    flex-direction: column;
    gap: 6px;
  }

  .row {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .name {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    font-size: calc(13.5px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .line {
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

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
