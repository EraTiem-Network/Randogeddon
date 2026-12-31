<!--
  The picked [picture] cropped round: dragged (mouse, finger, the arrow keys) and zoomed (wheel, two fingers, + and -,
  the slider), with the result beside it as small as it shows. [onsave]: the square inside the circle's box as a
  picture of its own (base64), on white where the picture is transparent; [busy] while it is sent, [problem] why it
  wasn't taken. Drawn on canvases: the page's policy allows no picture from anywhere but the server.
-->
<script lang="ts">
  import { untrack } from 'svelte';
  import { t } from '#lib/i18n.svelte.ts';
  import { base64Of } from '#lib/manage/admin/images.ts';
  import Button from '#lib/ui/Button.svelte';
  import Dialog from '#lib/ui/Dialog.svelte';
  import SmallButton from '#lib/ui/SmallButton.svelte';
  import StepSlider from '#lib/ui/StepSlider.svelte';
  import { type Crop, moved, stepOf, wholeCrop, ZOOM_STEPS, zoomAt, zoomedTo, zoomOf } from './crop.ts';

  let {
    picture,
    busy,
    problem,
    onsave,
    onother,
    onclose,
  }: {
    picture: ImageBitmap;
    busy: boolean;
    problem: string | null;
    onsave: (base64: string) => void;
    /** Another picture instead. */
    onother: () => void;
    onclose: () => void;
  } = $props();

  /** The canvas's pixels each way (shown as wide as there is room), and the picture's that is sent. */
  const EDGE = 640;
  const SENT = 512;
  /** What an arrow key moves (of the square's side), and what + and - zoom by. */
  const STEP = 0.05;
  const FACTOR = 1.15;
  const PREVIEWS = [64, 40, 24];

  let crop = $state.raw<Crop>(untrack(() => wholeCrop(picture)));
  let failed = $state(false);
  let stage: HTMLCanvasElement | undefined = $state();
  let previews: HTMLCanvasElement[] = $state([]);
  /** The pointers down on it, by their IDs, where they are (shares of the canvas from its middle). */
  const pointers = new Map<number, { x: number; y: number }>();

  const a = $derived(t().account);

  // Another picture: from its whole again
  $effect(() => {
    crop = wholeCrop(picture);
    failed = false;
  });

  function draw(canvas: HTMLCanvasElement, edge: number): CanvasRenderingContext2D | null {
    canvas.width = edge;
    canvas.height = edge;
    const context = canvas.getContext('2d');
    if (!context) return null;
    context.imageSmoothingQuality = 'high';
    context.fillStyle = '#fff';
    context.fillRect(0, 0, edge, edge);
    const { x, y, side } = crop;
    context.drawImage(picture, x - side / 2, y - side / 2, side, side, 0, 0, edge, edge);
    return context;
  }

  $effect(() => {
    if (stage) {
      const context = draw(stage, EDGE);
      // Outside the circle: dimmed, so what is cut off still shows
      if (context) {
        context.beginPath();
        context.rect(0, 0, EDGE, EDGE);
        context.arc(EDGE / 2, EDGE / 2, EDGE / 2 - 1, 0, Math.PI * 2, true);
        context.fillStyle = 'rgb(0 0 0 / 55%)';
        context.fill('evenodd');
      }
    }
    // Twice their size, for sharp screens
    previews.forEach((canvas, i) => canvas && draw(canvas, PREVIEWS[i]! * 2));
  });

  function at(event: { clientX: number; clientY: number }) {
    const box = stage!.getBoundingClientRect();
    return { x: (event.clientX - box.left) / box.width - 0.5, y: (event.clientY - box.top) / box.height - 0.5 };
  }

  function down(event: PointerEvent) {
    if (event.button !== 0 || busy) return;
    stage?.setPointerCapture(event.pointerId);
    pointers.set(event.pointerId, at(event));
  }

  function drag(event: PointerEvent) {
    const before = pointers.get(event.pointerId);
    if (!before) return;
    const now = at(event);
    const other = [...pointers].find(([id]) => id !== event.pointerId)?.[1];
    pointers.set(event.pointerId, now);
    if (!other) {
      crop = moved(picture, crop, before.x - now.x, before.y - now.y);
      return;
    }
    // Two fingers: apart is closer, and what is between them goes along
    const apart = (one: { x: number; y: number }) => Math.max(0.02, Math.hypot(one.x - other.x, one.y - other.y));
    const middle = { x: (now.x + other.x) / 2, y: (now.y + other.y) / 2 };
    const along = moved(picture, crop, (before.x - now.x) / 2, (before.y - now.y) / 2);
    crop = zoomedTo(picture, along, (zoomOf(picture, along) * apart(now)) / apart(before), middle);
  }

  function up(event: PointerEvent) {
    pointers.delete(event.pointerId);
  }

  function zoomBy(factor: number, point?: { x: number; y: number }) {
    if (!busy) crop = zoomedTo(picture, crop, zoomOf(picture, crop) * factor, point);
  }

  // Not passive: the page behind must not scroll along
  $effect(() => {
    const canvas = stage;
    if (!canvas) return;
    const wheel = (event: WheelEvent) => {
      event.preventDefault();
      zoomBy(Math.exp(-event.deltaY * (event.deltaMode === 1 ? 0.05 : 0.002)), at(event));
    };
    canvas.addEventListener('wheel', wheel, { passive: false });
    return () => canvas.removeEventListener('wheel', wheel);
  });

  function key(event: KeyboardEvent) {
    const moves: Record<string, [number, number]> = {
      ArrowLeft: [-STEP, 0], ArrowRight: [STEP, 0], ArrowUp: [0, -STEP], ArrowDown: [0, STEP],
    };
    const move = moves[event.key];
    if (move) {
      if (!busy) crop = moved(picture, crop, ...move);
    } else if (event.key === '+' || event.key === '=') zoomBy(FACTOR);
    else if (event.key === '-') zoomBy(1 / FACTOR);
    else return;
    event.preventDefault();
  }

  async function save() {
    const canvas = document.createElement('canvas');
    // A browser that can't write WebP gives a PNG
    const blob = draw(canvas, SENT)
      ? await new Promise<Blob | null>((done) => canvas.toBlob(done, 'image/webp', 0.92))
      : null;
    const base64 = blob && (await base64Of(blob));
    failed = !base64;
    if (base64) onsave(base64);
  }
</script>

<Dialog open title={a.avatarCrop} {onclose} maxWidth={440}>
  <div class="cropper" data-testid="avatar-cropper">
    <!-- A picture to move about: its keys are said by its label -->
    <!-- svelte-ignore a11y_no_interactive_element_to_noninteractive_role -->
    <canvas
      bind:this={stage}
      class="stage"
      tabindex="0"
      role="application"
      aria-label={a.avatarCropHint}
      onpointerdown={down}
      onpointermove={drag}
      onpointerup={up}
      onpointercancel={up}
      onkeydown={key}
      data-crop="{Math.round(crop.x)},{Math.round(crop.y)},{Math.round(crop.side)}"
      data-testid="avatar-stage"
    ></canvas>
    <p class="hint">{a.avatarCropHint}</p>
    <div class="row">
      <span class="label">{a.avatarZoom}</span>
      <StepSlider
        value={stepOf(zoomOf(picture, crop))}
        first={0}
        last={ZOOM_STEPS}
        label={a.avatarZoom}
        onchange={(step) => {
          if (!busy) crop = zoomedTo(picture, crop, zoomAt(step));
        }}
        testid="avatar-zoom"
      />
    </div>
    <div class="row previews" aria-hidden="true">
      <span class="label">{a.avatarPreview}</span>
      {#each PREVIEWS as edge, i (edge)}
        <canvas bind:this={previews[i]} class="preview" style:width="{edge}px" style:height="{edge}px"></canvas>
      {/each}
    </div>
    {#if problem ?? failed}
      <p class="problem" role="alert" data-testid="avatar-problem">{problem ?? a.avatarUnreadable}</p>
    {/if}
    <div class="row end">
      <span class="other"><SmallButton onclick={onother}>{a.avatarOther}</SmallButton></span>
      <Button onclick={onclose}>{t().common.cancel}</Button>
      <span data-testid="avatar-save">
        <Button enabled={!busy} onclick={() => void save()}>{busy ? a.avatarChecking : t().common.save}</Button>
      </span>
    </div>
  </div>
</Dialog>

<style>
  .cropper {
    display: flex;
    flex-direction: column;
    gap: 12px;
  }

  .stage {
    width: 100%;
    max-width: 320px;
    aspect-ratio: 1;
    align-self: center;
    border-radius: var(--r-10);
    cursor: grab;
    touch-action: none;
  }

  .stage:active {
    cursor: grabbing;
  }

  .stage:focus-visible {
    outline: var(--ring) solid var(--c-accent);
    outline-offset: 2px;
  }

  .hint {
    color: var(--c-muted);
    font-size: calc(12px * var(--font-text-scale));
    line-height: 1.4;
    text-align: center;
  }

  .row {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 10px;
  }

  .row.end {
    justify-content: flex-end;
  }

  .other {
    margin-right: auto;
  }

  .label {
    min-width: 64px;
    color: var(--c-muted);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }

  .preview {
    border-radius: 50%;
  }

  .problem {
    color: var(--c-trap);
    font-size: calc(12.5px * var(--font-text-scale));
    line-height: 1.4;
  }
</style>
