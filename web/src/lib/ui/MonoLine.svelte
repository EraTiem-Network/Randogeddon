<!--
  A monospace text on one line (ui/Surfaces.kt's Mono with oneLine): cut in the middle where it doesn't fit, so its
  start and its end (a port, a file's ending) still show. 13 px unless [size] says otherwise.
-->
<script lang="ts">
  let { text, size = 13 }: { text: string; size?: number } = $props();

  /** The end kept whole where the line is cut. */
  const TAIL = 10;

  const head = $derived(text.length > TAIL * 2 ? text.slice(0, text.length - TAIL) : text);
  const tail = $derived(text.length > TAIL * 2 ? text.slice(text.length - TAIL) : '');
</script>

<span class="mono-line" style:font-size="{size}px"
  ><span class="head">{head}</span>{#if tail}<span class="tail">{tail}</span>{/if}</span
>

<style>
  .mono-line {
    display: flex;
    min-width: 0;
    color: var(--c-text);
    font-family: var(--font-mono);
    line-height: 1.4;
    white-space: pre;
  }

  .head {
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
  }

  .tail {
    flex: none;
  }
</style>
