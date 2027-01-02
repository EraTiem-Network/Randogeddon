<!--
  A session's spoiler log: what the seed was made with and where every item lies (there from the seed on, the tab it
  opens on), and by tabs of their own what is worked out after the seed: the playthrough sphere by sphere, then the
  paths; and the log as text, searchable, for what the views leave out. [running]: the session isn't finished: the page
  first warns, as the panel's button does, and asks for the log only once that is answered (a link to it doesn't spoil
  the seed by itself; the answer is kept for the tab); `null`: not known yet (the sessions are loading), nothing is
  asked meanwhile. [onback] closes it (the panel or the dashboard). A phone (under 600 px): the steps as two lines each,
  the pickers and the searches below their headings. Its parts build up as they come; a tab's view comes in from the
  side its tab is on.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import type { Requester } from '#lib/app/call.ts';
  import { t } from '#lib/i18n.svelte.ts';
  import { spoilerSubtitleLine } from '#lib/shared.ts';
  import Button from '#lib/ui/Button.svelte';
  import IconButton from '#lib/ui/IconButton.svelte';
  import Tabs from '#lib/ui/Tabs.svelte';
  import { arrives, builds } from '#lib/ui/motion.ts';
  import FullLog from './FullLog.svelte';
  import PlaythroughView from './PlaythroughView.svelte';
  import { SpoilerPageState } from './spoiler.svelte.ts';
  import SpoilerPathsView from './SpoilerPathsView.svelte';
  import SpoilerPlacementsView from './SpoilerPlacementsView.svelte';
  import SpoilerSettingsView from './SpoilerSettingsView.svelte';

  /** Narrower than this: a phone's layout. */
  const NARROW = 600;

  let {
    app,
    id,
    running,
    checks = null,
    onback,
  }: {
    app: Requester;
    id: string;
    running: boolean | null;
    /** The session's checks so far; `null`: not known. */
    checks?: number | null;
    onback: () => void;
  } = $props();

  // One for the page: another session's is another page ({#key} around it)
  const page = untrack(() => new SpoilerPageState(app, id));
  let width = $state(0);
  let chosen = $state('everything');
  /** Which way the tabs last went: 1 to one further right, -1 further left. */
  let side = 0;

  const opens = $derived(page.opens(running));
  const spoiler = $derived(page.spoiler);
  const narrow = $derived(width > 0 && width < NARROW);
  const tabs = $derived(spoiler ? Array.from(spoiler.tabs(t())) : []);
  const playthrough = $derived(spoiler?.playthrough() ?? null);
  const slots = $derived(spoiler ? Array.from(spoiler.slots) : []);

  $effect(() => {
    if (opens) untrack(() => void page.load());
  });

  function choose(value: string) {
    const at = (tab: string) => tabs.findIndex((one) => one.value === tab);
    side = Math.sign(at(value) - at(chosen));
    chosen = value;
  }
</script>

<div
  class="spoiler"
  bind:clientWidth={width}
  data-testid="spoiler"
  {@attach builds(() => (!opens ? 'question' : spoiler === null ? 'loading' : 'log'))}
>
  <div class="head">
    <IconButton icon="BACK" label={t().dialogs.back} onclick={onback} testid="spoiler-back" />
    <div class="titles">
      <h1 class="title heading">{t().spoiler.title}</h1>
      <p class="subtitle" data-testid="spoiler-subtitle">{spoilerSubtitleLine(t(), id, spoiler)}</p>
    </div>
  </div>
  {#if !opens}
    {#if running === null}
      <p class="muted">{t().dialogs.loading}</p>
    {:else}
      <div class="card question" data-testid="spoiler-question">
        <p class="question-text">{t().sessionAdmin.confirmSpoiler}</p>
        <div class="buttons">
          <span data-testid="spoiler-show">
            <Button danger onclick={() => page.confirm()}>{t().sessionAdmin.showIt}</Button>
          </span>
          <Button onclick={onback}>{t().common.cancel}</Button>
        </div>
      </div>
    {/if}
  {:else}
    {#if page.problem}<p class="problem" data-testid="spoiler-problem">{page.problem}</p>{/if}
    {#if spoiler === null}
      {#if !page.problem}<p class="muted">{t().dialogs.loading}</p>{/if}
    {:else}
      {#if tabs.length > 1}
        <Tabs
          options={tabs.map((tab) => ({ value: tab.value, label: tab.label }))}
          selected={chosen}
          onselect={choose}
          label={t().spoiler.title}
        />
      {/if}
      <div class="view" {@attach arrives(() => chosen, () => side)}>
        {#if chosen === 'playthrough' && playthrough}
          {#if spoiler.unreduced}<p class="warn">{t().spoiler.unreduced}</p>{/if}
          <PlaythroughView {playthrough} {narrow} />
        {:else if chosen === 'paths'}
          <SpoilerPathsView {app} {id} {slots} {narrow} />
        {:else if chosen === 'text'}
          <FullLog {app} {id} {narrow} />
        {:else}
          <SpoilerSettingsView {app} {id} {narrow} />
          {#if spoiler.placements > 0}<SpoilerPlacementsView {app} {id} {slots} {narrow} {checks} />{/if}
        {/if}
      </div>
    {/if}
  {/if}
</div>

<style>
  .spoiler {
    display: flex;
    flex-direction: column;
    gap: 16px;
    min-width: 0;
  }

  /* A tab's view: its parts as far apart as the page's */
  .view {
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

  .titles {
    flex: 1;
    min-width: 0;
  }

  .title {
    font-size: calc(20px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.4;
  }

  .subtitle {
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .muted {
    color: var(--c-muted);
  }

  .question {
    display: flex;
    flex-direction: column;
    gap: 12px;
    padding: 16px;
  }

  .question-text {
    font-size: calc(13.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .buttons {
    display: flex;
    gap: 8px;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(13px * var(--font-text-scale));
  }

  .warn {
    color: var(--c-warn-text);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
