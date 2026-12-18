<!--
  An upload's files as pills (manage/AdminApworlds.kt's UploadPills): each in its state's colour, its bar creeping
  towards 90 % while it is checked (an upload of several MB, then Archipelago's check: 30 s, slowing down), at 90 %
  while it waits for an answer, full once it is done; a check once added, a cross where it failed. Its tip: what came
  back (as wide as the window allows), else what it waits for.
-->
<script lang="ts">
  import Icon from '#lib/icons/Icon.svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { adminUploadPillColor, adminUploadPillTip } from '#lib/shared.ts';
  import Tip from '#lib/ui/Tip.svelte';
  import type { UploadPill } from './admin.svelte.ts';

  let { pills }: { pills: UploadPill[] } = $props();
</script>

{#snippet pillView(pill: UploadPill)}
  {@const color = adminUploadPillColor(pill.state)}
  <Tip text={adminUploadPillTip(t(), pill.state, pill.detail)} wide={pill.detail != null}>
    <span class="pill fades" style:--pill={color} data-testid="admin-upload-pill" data-state={pill.state}>
      <span class="bar {pill.state.toLowerCase()}"></span>
      <span class="content">
        {#if pill.state === 'ADDED'}
          <Icon name="CHECK" size={11} {color} />
        {:else if pill.state === 'FAILED'}
          <Icon name="CLOSE" size={10} {color} />
        {/if}
        <span class="file" class:waiting={pill.state === 'WAITING'}>{pill.file}</span>
      </span>
    </span>
  </Tip>
{/snippet}

<div class="pills">
  {#each pills as pill (pill.file)}{@render pillView(pill)}{/each}
</div>

<style>
  .pills {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }

  .pill {
    position: relative;
    display: inline-flex;
    overflow: hidden;
    border-radius: var(--r-pill);
    background-color: color-mix(in srgb, var(--pill) 12%, transparent);
    box-shadow: inset 0 0 0 1px color-mix(in srgb, var(--pill) 50%, transparent);
    transition:
      background-color 400ms,
      box-shadow 400ms;
  }

  /* The bar: the pill's background up to how far it is; from empty, even when the pill shows up being checked */
  .bar {
    position: absolute;
    inset: 0 auto 0 0;
    width: 100%;
    background-color: color-mix(in srgb, var(--pill) 32%, transparent);
    transition: width 400ms;
  }

  /* (More specific than a state's width, which would be where it starts otherwise) */
  @starting-style {
    .pill .bar.bar {
      width: 0;
    }
  }

  .bar.waiting {
    width: 0;
    transition: none;
  }

  .bar.checking {
    width: 90%;
    transition: width 30s cubic-bezier(0, 0, 0.2, 1);
  }

  .bar.asking {
    width: 90%;
  }

  .content {
    position: relative;
    display: inline-flex;
    align-items: center;
    gap: 5px;
    padding: 4px 10px;
  }

  .file {
    overflow: hidden;
    color: var(--c-text);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-overflow: ellipsis;
    white-space: nowrap;
  }

  .file.waiting {
    color: var(--c-muted);
  }
</style>
