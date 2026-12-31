// The square of a picture that becomes the avatar: where it lies and how large it is, in the picture's own pixels,
// always wholly inside it.

export interface Size {
  width: number;
  height: number;
}

/** The square: its middle, and its side. */
export interface Crop {
  x: number;
  y: number;
  side: number;
}

/** At most this much closer than the largest square. */
export const MAX_ZOOM = 8;

const within = (value: number, least: number, most: number) => Math.min(most, Math.max(least, value));

/** The largest square in the middle. */
export function wholeCrop({ width, height }: Size): Crop {
  return { x: width / 2, y: height / 2, side: Math.min(width, height) };
}

/** `crop` as large as allowed and moved back inside the picture. */
export function fitted({ width, height }: Size, crop: Crop): Crop {
  const largest = Math.min(width, height);
  const side = within(crop.side, largest / MAX_ZOOM, largest);
  const half = side / 2;
  return { side, x: within(crop.x, half, width - half), y: within(crop.y, half, height - half) };
}

/** Moved by `dx`, `dy`: shares of its side. */
export function moved(size: Size, crop: Crop, dx: number, dy: number): Crop {
  return fitted(size, { ...crop, x: crop.x + dx * crop.side, y: crop.y + dy * crop.side });
}

/** How much closer than the largest square, from 1 to `MAX_ZOOM`. */
export function zoomOf({ width, height }: Size, crop: Crop): number {
  return Math.min(width, height) / crop.side;
}

/** At `zoom`, the point `at` (shares of the square from its middle, -0.5 to 0.5) staying where it is. */
export function zoomedTo(size: Size, crop: Crop, zoom: number, at = { x: 0, y: 0 }): Crop {
  const largest = Math.min(size.width, size.height);
  const side = largest / within(zoom, 1, MAX_ZOOM);
  return fitted(size, { side, x: crop.x + at.x * (crop.side - side), y: crop.y + at.y * (crop.side - side) });
}

/** The zoom's slider: 0 to `ZOOM_STEPS`, each step the same factor. */
export const ZOOM_STEPS = 100;

export function stepOf(zoom: number): number {
  return Math.round((Math.log(within(zoom, 1, MAX_ZOOM)) / Math.log(MAX_ZOOM)) * ZOOM_STEPS);
}

export function zoomAt(step: number): number {
  return MAX_ZOOM ** (within(step, 0, ZOOM_STEPS) / ZOOM_STEPS);
}
