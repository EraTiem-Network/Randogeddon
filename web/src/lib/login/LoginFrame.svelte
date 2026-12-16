<!--
  The login's frame (the old index.html's #login and page.css): over the whole page in its colour, one form card in
  the middle, 340 px at most; its fields, hints, messages and buttons as there, in the browser's own font. The new
  password from *Your account* opens in it too.
-->
<script lang="ts">
  import type { Snippet } from 'svelte';

  let { children }: { children: Snippet } = $props();
</script>

<div class="login-frame fades">
  {@render children()}
</div>

<style>
  .login-frame {
    position: fixed;
    inset: 0;
    z-index: 10;
    display: flex;
    align-items: center;
    justify-content: center;
    padding: 16px;
    overflow-y: auto;
    background: var(--c-background);
    color: var(--c-text);
    font:
      14px/1.4 system-ui,
      -apple-system,
      'Segoe UI',
      Roboto,
      sans-serif;
  }

  .login-frame :global(form) {
    display: flex;
    flex-direction: column;
    gap: 12px;
    /* The old page's 340 px are the content's: its padding comes on top (no border-box there) */
    box-sizing: content-box;
    width: 100%;
    max-width: 340px;
    margin: auto 0;
    padding: 24px;
    border: 1px solid var(--c-border);
    border-radius: 20px;
    background: var(--c-panel);
    color: var(--c-text);
  }

  /* No trimmed lines in here: the old page is the browser's own, not Compose's */
  .login-frame :global(*) {
    text-box: normal;
  }

  .login-frame :global(h1) {
    margin: 0 0 4px;
    font-size: 22px;
    font-weight: 700;
  }

  .login-frame :global(h1.brand) {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .login-frame :global(label) {
    display: flex;
    flex-direction: column;
    gap: 4px;
    color: var(--c-muted);
    font-size: 12.5px;
  }

  /* 16px: a phone (iOS) zooms into a smaller field it focuses */
  .login-frame :global(input),
  .login-frame :global(select) {
    padding: 9px 11px;
    border: 1px solid var(--c-border);
    border-radius: 10px;
    background: var(--c-background);
    color: var(--c-text);
    font: inherit;
    font-size: 16px;
  }

  .login-frame :global(input:focus),
  .login-frame :global(select:focus) {
    outline: 2px solid var(--c-accent);
    outline-offset: -1px;
  }

  .login-frame :global(.hint) {
    margin: 0;
    color: var(--c-muted);
    font-size: 12.5px;
  }

  .login-frame :global(.message) {
    min-height: 1.4em;
    margin: 0;
    color: var(--c-trap);
  }

  .login-frame :global(button.primary),
  .login-frame :global(button.secondary),
  .login-frame :global(a.sso) {
    padding: 10px;
    border: 0;
    border-radius: 10px;
    background: linear-gradient(90deg, var(--c-brand-start), var(--c-accent));
    color: var(--c-on-brand);
    font: inherit;
    font-weight: 600;
    text-align: center;
    cursor: pointer;
  }

  .login-frame :global(button.primary:disabled),
  .login-frame :global(button.secondary:disabled) {
    opacity: 0.6;
    cursor: default;
  }

  /* The secondary ones, and the provider's login: a link styled like one */
  .login-frame :global(button.secondary),
  .login-frame :global(a.sso) {
    border: 1px solid var(--c-border);
    background: var(--c-background);
    color: var(--c-text);
  }

  .login-frame :global(a.sso) {
    text-align: center;
    text-decoration: none;
  }

  .login-frame :global(code) {
    color: var(--c-text);
    font:
      13px/1.5 ui-monospace,
      Menlo,
      Consolas,
      monospace;
    word-break: break-all;
  }
</style>
