<!--
  The locks of a new session's form: the check that turns them on, and with them on, in a frame: how many slots start
  open at least (a slider, or by chance), the keys of a locked slot, the locks' balancing and accessibility; below it a
  SyncLock that has a single slot. What it shows is lib/shared's ([view]); every change goes to [session]'s form.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { newSessionTexts, newSessionTips, type NewSessionViewJs } from '#lib/shared.ts';
  import Check from '#lib/ui/Check.svelte';
  import InfoTip from '#lib/ui/InfoTip.svelte';
  import Select from '#lib/ui/Select.svelte';
  import StepSlider from '#lib/ui/StepSlider.svelte';
  import Labeled from './Labeled.svelte';
  import type { NewSession } from './newsession.svelte.ts';

  let { session, view }: { session: NewSession; view: NewSessionViewJs } = $props();

  const n = $derived(newSessionTexts(t()));
  const tips = $derived(newSessionTips(t()));
  const numbers = $derived(Array.from(view.lockNumbers));
  const checks = $derived(Array.from(view.lockChecks));
</script>

{#if view.locks}
  <span class="hook lone" data-testid="new-locks">
    <Check
      label={view.locks.label}
      checked={view.locks.checked}
      tip={view.locks.tip ?? undefined}
      controlled
      onchange={(on) => (session.form = session.form.withLocks(on))}
    />
  </span>
  {#if view.bar || numbers.length > 0}
    <div class="locks" data-testid="new-lock-settings">
      {#if view.bar}
        {@const bar = view.bar}
        <div class="open">
          <div class="bar" data-testid="new-open-bar">
            <span class="named">
              <span class="muted">{n.startOpen}</span>
              <InfoTip text={tips.openSlots} />
            </span>
            <span class="slider">
              {#if bar.slider}
                <span class="end">{bar.first}</span>
                <StepSlider
                  value={bar.value}
                  first={bar.first}
                  last={bar.last}
                  label={n.startOpen}
                  onchange={(count) => (session.form = session.form.withOpenCount(count))}
                  testid="new-open-slider"
                />
                <span class="end">{bar.last}</span>
              {/if}
              <span class="count" data-testid="new-open-count">{bar.text}</span>
            </span>
          </div>
          {#if view.byChance}
            {@const byChance = view.byChance}
            <span class="hook" data-testid="new-by-chance">
              <Check
                label={byChance.label}
                checked={byChance.checked}
                tip={byChance.tip ?? undefined}
                controlled
                onchange={(on) => (session.form = session.form.withCheck(byChance.key, on))}
              />
            </span>
          {/if}
        </div>
      {/if}
      {#if numbers.length > 0 || view.accessibility}
        <div class="grid">
          {#each numbers as number (number.key)}
            <Labeled
              label={number.label}
              tip={number.tip ?? null}
              number={number.value}
              onnumber={(value) => (session.form = session.form.withNumber(number.key, value))}
              above
              testid="new-number-{number.key}"
            />
          {/each}
          {#if view.accessibility}
            {@const select = view.accessibility}
            <Labeled label={select.label} tip={select.tip} above>
              <Select
                options={Array.from(select.choices, (choice) => ({ value: choice, label: choice }))}
                selected={select.value}
                onselect={(value) => (session.form = session.form.withSelect(select.key, value))}
                label={select.label}
                minHeight={34}
                testid="new-select-{select.key}"
              />
            </Labeled>
          {/if}
        </div>
      {/if}
      {#each checks as check (check.key)}
        <span class="hook lone" data-testid="new-check-{check.key}">
          <Check
            label={check.label}
            checked={check.checked}
            tip={check.tip ?? undefined}
            controlled
            onchange={(on) => (session.form = session.form.withCheck(check.key, on))}
          />
        </span>
      {/each}
    </div>
  {/if}
  {#each view.lonely as line, i (i)}<p class="trap" data-testid="new-lonely">{line}</p>{/each}
{/if}

<style>
  /* What the locks have to set: apart from the slots, tinted as the locks are */
  .locks {
    display: flex;
    flex-direction: column;
    gap: 14px;
    min-width: 0;
    padding: 14px;
    border-radius: var(--r-12);
    background-color: color-mix(in srgb, var(--c-locked) 8%, transparent);
  }

  .open {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 6px 24px;
  }

  /* The slider below its words where there is no room beside them (a phone) */
  .bar {
    display: flex;
    flex: 0 1 520px;
    flex-wrap: wrap;
    align-items: center;
    gap: 6px 10px;
    min-width: 0;
  }

  .named {
    display: inline-flex;
    align-items: center;
    gap: 6px;
  }

  .slider {
    display: flex;
    flex: 1 1 220px;
    align-items: center;
    gap: 8px;
    min-width: 0;
    min-height: var(--field-h);
  }

  /* Each number under its words, in columns as the page has room for */
  .grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(min(100%, 200px), 1fr));
    align-items: end;
    gap: 12px 24px;
  }

  .muted,
  .end,
  .trap {
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .muted,
  .end {
    color: var(--c-muted);
  }

  .end {
    font-size: calc(12px * var(--font-text-scale));
  }

  .trap {
    color: var(--c-trap);
    font-size: calc(12px * var(--font-text-scale));
  }

  .count {
    font-size: calc(13px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    white-space: nowrap;
  }

  /* A check box's test hook as a flex box: as a block, its line would make it taller than the check box in it */
  .hook {
    display: flex;
  }

  .lone {
    align-self: flex-start;
  }
</style>
