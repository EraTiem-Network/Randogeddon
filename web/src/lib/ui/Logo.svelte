<!--
  Randogeddon's mark (ui/Logo.kt): from 28 px up the full form (logo/mark.svg), below it the small one (a larger die, a
  shorter fire). The same in every theme. Decoration beside the name: the name is what is read.
-->
<script lang="ts">
  import mark from '$lib/assets/mark.svg';
  import markSmall from '$lib/assets/mark-small.svg';

  let { size }: { size: number } = $props();
</script>

<img class="logo" src={size >= 28 ? mark : markSmall} width={size} height={size} alt="" />

<style>
  .logo {
    display: block;
    flex: none;
  }
</style>
