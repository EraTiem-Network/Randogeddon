<!--
  The live feed (dashboard/Feed.kt's Feed): its section with the feed itself (FeedBody) on a card, filling its place
  beside the players ([fillHeight]). In the heading: [onpin] pins it (a window floating over the pages, FloatingFeed)
  or takes the pin off ([pinned]: in the accent colour); [onposition] the place's choice (right, left, below; only
  where it can be beside the players); [onhide] the button hiding it. The share link's page has none of them.
-->
<script lang="ts">
  import { t } from '#lib/i18n.svelte.ts';
  import { feedPositions, type SummaryJs } from '#lib/shared.ts';
  import IconButton from '#lib/ui/IconButton.svelte';
  import Section from '#lib/ui/Section.svelte';
  import Select from '#lib/ui/Select.svelte';
  import FeedBody from './FeedBody.svelte';
  import type { SessionSource } from './source.ts';

  let {
    summary,
    repository,
    position = 'BELOW',
    fillHeight = false,
    pinned = false,
    onpin,
    onposition,
    onhide,
  }: {
    summary: SummaryJs;
    repository: SessionSource;
    /** `RIGHT`, `LEFT`, `BELOW`. */
    position?: string;
    fillHeight?: boolean;
    pinned?: boolean;
    onpin?: (pinned: boolean) => void;
    onposition?: (position: string) => void;
    onhide?: () => void;
  } = $props();

  const f = $derived(t().feed);
  const positions = $derived(feedPositions(t()).map((option) => ({ value: option.value, label: option.label })));
</script>

{#snippet actions()}
  {#if onpin}
    <IconButton
      icon="PIN"
      label={pinned ? f.unpin : f.pin}
      onclick={() => onpin?.(!pinned)}
      size={26}
      tint={pinned ? 'var(--c-accent)' : undefined}
      testid="feed-pin"
    />
  {/if}
  {#if onposition}
    <Select
      options={positions}
      selected={position}
      onselect={(value) => onposition?.(value)}
      label={f.title}
      minHeight={26}
      testid="feed-position"
    />
  {/if}
  {#if onhide}
    <IconButton icon="CLOSE" label={f.hide} onclick={() => onhide?.()} size={26} testid="feed-hide" />
  {/if}
{/snippet}

<Section
  title={f.title}
  subtitle={f.newestFirst}
  fill={fillHeight}
  actions={onpin || onposition || onhide ? actions : undefined}
>
  <div class="card body" class:fill={fillHeight}>
    <FeedBody {summary} {repository} {position} {fillHeight} />
  </div>
</Section>

<style>
  .body {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }

  .body.fill {
    flex: 1;
    min-height: 0;
  }
</style>
