// The frame a map (or the Blocked check's picture) lies in: moved and zoomed in it, what fits beside and above it.
// Everything in px.

/** A square is no smaller than this on screen: zoomed out, it can still be hit. */
const SQUARE_LEAST = 10;
const ZOOM_STEP = 1.25;
const ZOOM_LEAST = 0.05;
const ZOOM_MOST = 4;
/** The frame's height in a slot's panel. */
const FRAME_LEAST = 240;
const FRAME_MOST = 600;

export const clamp = (value: number, least: number, most: number) => Math.min(Math.max(value, least), most);

/** Where a picture lies in its frame: `scale` px a pixel of its own, its top left corner at `x`, `y`. */
export class FrameView {
  readonly scale: number;
  readonly x: number;
  readonly y: number;

  constructor(scale: number, x: number, y: number) {
    this.scale = scale;
    this.x = x;
    this.y = y;
  }

  same(other: FrameView | null | undefined): boolean {
    return !!other && other.scale === this.scale && other.x === this.x && other.y === this.y;
  }
}

/** The whole picture in the frame, as large as it fits, in its middle. */
export function fitView(frameWidth: number, frameHeight: number, width: number, height: number): FrameView {
  if (Math.min(frameWidth, frameHeight, width, height) <= 0) return new FrameView(1, 0, 0);
  const scale = clamp(Math.min(frameWidth / width, frameHeight / height), ZOOM_LEAST, ZOOM_MOST);
  return new FrameView(scale, (frameWidth - width * scale) / 2, (frameHeight - height * scale) / 2);
}

/**
 * `view` kept in the frame: a picture larger than it covers it, a smaller one lies in its middle (or, not `centred`,
 * at its start).
 */
export function keepInFrame(
  { scale, x, y }: FrameView,
  frameWidth: number,
  frameHeight: number,
  width: number,
  height: number,
  centred = true,
): FrameView {
  const along = (at: number, frame: number, shown: number) => {
    if (shown > frame) return clamp(at, frame - shown, 0);
    return centred ? (frame - shown) / 2 : 0;
  };
  return new FrameView(scale, along(x, frameWidth, width * scale), along(y, frameHeight, height * scale));
}

/** `view` at `scale`, what is under `atX`, `atY` left there. */
export function zoomAt(
  { scale: before, x, y }: FrameView,
  scale: number,
  atX: number,
  atY: number,
  frameWidth: number,
  frameHeight: number,
  width: number,
  height: number,
  centred = true,
): FrameView {
  const ratio = scale / before;
  const moved = new FrameView(scale, atX - (atX - x) * ratio, atY - (atY - y) * ratio);
  return keepInFrame(moved, frameWidth, frameHeight, width, height, centred);
}

export function panBy(
  { scale, x, y }: FrameView,
  dx: number,
  dy: number,
  frameWidth: number,
  frameHeight: number,
  width: number,
  height: number,
): FrameView {
  return keepInFrame(new FrameView(scale, x + dx, y + dy), frameWidth, frameHeight, width, height);
}

/** How far the zoom goes, `fit` being the whole picture in its frame. */
export const leastZoom = (fit: number): number => Math.max(Math.min(fit, 1), ZOOM_LEAST);
export const mostZoom = (fit: number): number => Math.max(fit, ZOOM_MOST);

export const zoomIn = (scale: number, most: number): number => Math.max(scale, Math.min(most, scale * ZOOM_STEP));
export const zoomOut = (scale: number, least: number): number => Math.min(scale, Math.max(least, scale / ZOOM_STEP));

/** The wheel's zoom, `delta` its turn (down: smaller), a step an event at most. */
export function wheelZoom(scale: number, delta: number, least: number, most: number): number {
  if (delta === 0) return scale;
  return clamp(scale * ZOOM_STEP ** -clamp(delta, -1, 1), Math.min(least, scale), Math.max(most, scale));
}

/** The frame's height in a slot's panel: the image's at that width, within bounds. */
export function panelFrameHeight(frameWidth: number, width: number, height: number): number {
  return width <= 0 || height <= 0 ? FRAME_MOST : clamp((height * frameWidth) / width, FRAME_LEAST, FRAME_MOST);
}

/** The edge of a square of `size` pixels, and how far its border reaches out, at `scale`. */
export const squareEdge = (size: number, scale: number): number => Math.max(size * scale, SQUARE_LEAST);
export const squareBorder = (border: number, scale: number): number => Math.max(0, border) * scale;

/** A press and its release: a click, not a drag. */
export function mapClick(pressX: number, pressY: number, releaseX: number, releaseY: number): boolean {
  return Math.hypot(releaseX - pressX, releaseY - pressY) <= 4;
}

/** How far a note keeps from the pointer. */
const NOTE_GAP = 14;

/** Where a note goes: right of the pointer and below it, or above it where there is no room below. */
export function notePlace(
  pointerX: number,
  pointerY: number,
  width: number,
  height: number,
  right: number,
  bottom: number,
  least: number,
): { x: number; y: number } {
  const x = Math.max(Math.min(pointerX + NOTE_GAP, right - width), least);
  const below = pointerY + NOTE_GAP;
  const above = pointerY - NOTE_GAP - height;
  if (below + height <= bottom) return { x, y: below };
  return { x, y: above >= 0 ? above : Math.max(bottom - height, 0) };
}

/** Between the parts of the frame's strips. */
const GAP = 8;
const DROPDOWN = { least: 140, sides: 40, labelLeast: 60 };

/** How the frame's top strip fits: the maps as chips or in one dropdown, the filter beside them or below. */
export interface StripFit {
  chips: boolean;
  oneLine: boolean;
  dropdownWidth: number;
  dropdownLabel: number;
}

/** In `most` px: the chips, what stands after them (its gaps with it) and the filter at the end. */
export function stripFit(most: number, chips: number, after: number, end: number): StripFit {
  if (chips + after <= most) {
    return { chips: true, oneLine: chips + after + GAP + end <= most, dropdownWidth: 0, dropdownLabel: 0 };
  }
  const beside = most - after - GAP - end;
  const oneLine = beside >= DROPDOWN.least;
  const dropdownWidth = Math.max(oneLine ? beside : most - after, 0);
  const dropdownLabel = Math.max(dropdownWidth - DROPDOWN.sides, DROPDOWN.labelLeast);
  return { chips: false, oneLine, dropdownWidth, dropdownLabel };
}

/** The views' tabs need less room at their sides to stand beside what is at the row's end. */
export function viewTabsNarrow(tabs: number, tail: number, most: number): boolean {
  return tabs > 0 && tabs + GAP + tail > most;
}
