<!-- A part of a dialog (ui/Dialogs.kt's DialogSection): its title, in capitals. -->
<script lang="ts">
  let { title }: { title: string } = $props();
</script>

<h3 class="dialog-section">{title}</h3>

<style>
  .dialog-section {
    margin-bottom: 8px;
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    font-weight: 600;
    line-height: 1.4;
    text-transform: uppercase;
  }
</style>
