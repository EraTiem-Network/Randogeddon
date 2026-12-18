<!--
  A file picker without a look of its own (app/Platform.kt's pickFiles): [pick] opens the dialog (the browser's own
  that remembers each [kind]'s folder where it has one, else a hidden file input's, `<testid>` for the tests); each
  file larger than [maxBytes] or unreadable is said ([onproblem]), the others read as text or as base64 ([binary]) go
  to [onpicked]. [onstart]: files arrived, before either.
-->
<script lang="ts">
  import { deliver, pickFiles, type PickedFile, type PickOptions, type PickProblem } from './files.ts';

  let {
    kind,
    accept,
    binary = false,
    maxBytes = Infinity,
    multiple = false,
    onstart,
    onproblem,
    onpicked,
    testid,
  }: {
    kind: string;
    accept: string;
    binary?: boolean;
    maxBytes?: number;
    multiple?: boolean;
    onstart?: () => void;
    onproblem?: (fileName: string, problem: PickProblem) => void;
    onpicked: (files: PickedFile[]) => void;
    testid?: string;
  } = $props();

  let input: HTMLInputElement | undefined = $state();

  function options(): PickOptions {
    return {
      kind,
      accept,
      binary,
      maxBytes,
      multiple,
      onstart: () => onstart?.(),
      onproblem: (fileName, problem) => onproblem?.(fileName, problem),
      onpicked: (files) => onpicked(files),
    };
  }

  /** Opens the dialog (from a click: the browser allows it only then). */
  export function pick() {
    if (input) pickFiles(options(), input);
  }

  function changed() {
    if (!input) return;
    const files = Array.from(input.files ?? []);
    // The same file can be picked again
    input.value = '';
    void deliver(files, options());
  }
</script>

<input
  bind:this={input}
  type="file"
  hidden
  tabindex="-1"
  aria-hidden="true"
  {accept}
  {multiple}
  onchange={changed}
  data-testid={testid}
/>
