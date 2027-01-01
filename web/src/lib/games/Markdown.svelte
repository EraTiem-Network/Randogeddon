<!--
  A guide's [blocks] (lib/shared's readMarkdown) drawn as the page's own elements. Its links open in a tab of their own;
  one to a heading of the guide (`#setup`) scrolls there; one that leads nowhere ([base]: guideLink) is its text. Wide
  tables and code scroll in themselves.
-->
<script lang="ts">
  import { guideLink, type Block, type Inline } from '#lib/shared.ts';

  let {
    blocks,
    base,
    testid = 'guide-text',
  }: { blocks: Block[]; base: string | null; testid?: string } = $props();

  let article: HTMLElement | undefined = $state();

  function toHeading(slug: string) {
    const headings = Array.from(article?.querySelectorAll<HTMLElement>('[data-slug]') ?? []);
    headings.find((one) => one.dataset.slug === decode(slug))?.scrollIntoView({ block: 'start' });
  }

  function decode(slug: string): string {
    try {
      return decodeURIComponent(slug).toLowerCase();
    } catch {
      return slug;
    }
  }
</script>

{#snippet line(of: Inline[])}
  {#each of as one, at (at)}
    {#if one.kind === 'text'}{one.text}{:else if one.kind === 'code'}<code>{one.text}</code
      >{:else if one.kind === 'strong'}<strong>{@render line(one.of)}</strong
      >{:else if one.kind === 'em'}<em>{@render line(one.of)}</em
      >{:else if one.kind === 'del'}<del>{@render line(one.of)}</del
      >{:else if one.kind === 'break'}<br />{:else if one.href.startsWith('#')}<button
        type="button"
        class="link hand"
        onclick={() => toHeading(one.href.slice(1))}>{@render line(one.of)}</button
      >{:else}{@const href = guideLink(one.href, base)}{#if href}<a
          class="link"
          {href}
          target="_blank"
          rel="noreferrer">{@render line(one.of)}</a
        >{:else}{@render line(one.of)}{/if}{/if}
  {/each}
{/snippet}

{#snippet all(list: Block[])}
  {#each list as block, at (at)}
    {#if block.kind === 'heading'}
      <svelte:element this={`h${Math.min(6, block.level + 2)}`} class="level-{block.level}" data-slug={block.slug}>
        {@render line(block.of)}
      </svelte:element>
    {:else if block.kind === 'paragraph'}
      <p>{@render line(block.of)}</p>
    {:else if block.kind === 'code'}
      <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
      <pre tabindex="0">{block.text}</pre>
    {:else if block.kind === 'quote'}
      <blockquote>{@render all(block.of)}</blockquote>
    {:else if block.kind === 'list'}
      <svelte:element this={block.start === null ? 'ul' : 'ol'} start={block.start ?? undefined}>
        {#each block.items as item, number (number)}<li>{@render all(item)}</li>{/each}
      </svelte:element>
    {:else if block.kind === 'table'}
      <div class="wide">
        <table>
          <thead>
            <tr>{#each block.head as cell, column (column)}<th>{@render line(cell)}</th>{/each}</tr>
          </thead>
          <tbody>
            {#each block.rows as row, number (number)}
              <tr>{#each row as cell, column (column)}<td>{@render line(cell)}</td>{/each}</tr>
            {/each}
          </tbody>
        </table>
      </div>
    {:else}
      <hr />
    {/if}
  {/each}
{/snippet}

<div class="markdown" bind:this={article} data-testid={testid}>{@render all(blocks)}</div>

<style>
  .markdown {
    max-width: 860px;
    min-width: 0;
    font-size: calc(13.5px * var(--font-text-scale));
    line-height: 1.6;
    overflow-wrap: anywhere;
    user-select: text;
  }

  .markdown :global(:is(h3, h4, h5, h6)) {
    margin: 1.4em 0 0.5em;
    font-size: calc(14px * var(--font-heading-scale));
    font-weight: 700;
    line-height: 1.35;
    scroll-margin-top: 16px;
  }

  .markdown :global(.level-1) {
    font-size: calc(18px * var(--font-heading-scale));
  }

  .markdown :global(.level-2) {
    font-size: calc(16px * var(--font-heading-scale));
  }

  .markdown > :global(:first-child) {
    margin-top: 0;
  }

  .markdown > :global(:last-child) {
    margin-bottom: 0;
  }

  .markdown :is(p, pre, blockquote, .wide),
  .markdown :global(:is(ul, ol)) {
    margin: 0 0 0.8em;
  }

  .markdown :global(:is(ul, ol)) {
    padding-left: 1.6em;
  }

  .markdown :global(ul) {
    list-style: disc;
  }

  .markdown :global(ol) {
    list-style: decimal;
  }

  .markdown li {
    margin-bottom: 0.3em;
  }

  .markdown li > :global(:last-child) {
    margin-bottom: 0;
  }

  .markdown :is(pre, code) {
    border-radius: var(--r-8);
    background-color: var(--c-panel-alt);
    font-family: var(--font-mono);
    font-size: 0.92em;
  }

  .markdown code {
    padding: 1px 5px;
  }

  .markdown pre {
    padding: 10px 12px;
    overflow-x: auto;
    overflow-wrap: normal;
  }

  .markdown blockquote {
    padding-left: 12px;
    border-left: 3px solid var(--c-accent);
    color: var(--c-muted);
  }

  .markdown hr {
    margin: 1.2em 0;
    border: 0;
    border-top: 1px solid var(--c-border);
  }

  .wide {
    overflow-x: auto;
  }

  .wide :is(th, td) {
    padding: 6px 10px;
    border: 1px solid var(--c-border);
    text-align: left;
    vertical-align: top;
  }

  .link {
    padding: 0;
    border: 0;
    background: none;
    color: var(--c-accent);
    font: inherit;
    text-align: inherit;
    text-decoration: underline;
    text-underline-offset: 2px;
  }
</style>
