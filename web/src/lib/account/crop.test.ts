import { describe, expect, it } from 'vitest';
import { fitted, MAX_ZOOM, moved, stepOf, wholeCrop, ZOOM_STEPS, zoomAt, zoomedTo, zoomOf } from './crop.ts';

const wide = { width: 1000, height: 400 };

describe("the avatar's square", () => {
  it('starts as the largest one in the middle', () => {
    expect(wholeCrop(wide)).toEqual({ x: 500, y: 200, side: 400 });
    expect(wholeCrop({ width: 30, height: 90 })).toEqual({ x: 15, y: 45, side: 30 });
  });

  it('moves only inside the picture', () => {
    const whole = wholeCrop(wide);
    expect(moved(wide, whole, 0.5, 0.5)).toEqual({ x: 700, y: 200, side: 400 });
    expect(moved(wide, whole, -9, 0)).toEqual({ x: 200, y: 200, side: 400 });
    expect(fitted(wide, { x: 0, y: 0, side: 9999 })).toEqual({ x: 200, y: 200, side: 400 });
  });

  it('zooms towards a point, from the largest square to eight times', () => {
    const whole = wholeCrop(wide);
    const closer = zoomedTo(wide, whole, 2, { x: 0.5, y: -0.5 });
    expect(closer).toEqual({ x: 600, y: 100, side: 200 });
    expect(zoomOf(wide, closer)).toBe(2);
    expect(zoomedTo(wide, closer, 0.1)).toEqual({ x: 600, y: 200, side: 400 });
    expect(zoomedTo(wide, whole, 99).side).toBe(400 / MAX_ZOOM);
  });

  it("has a slider's step for each zoom", () => {
    expect([stepOf(1), stepOf(MAX_ZOOM), zoomAt(0), zoomAt(ZOOM_STEPS)]).toEqual([0, ZOOM_STEPS, 1, MAX_ZOOM]);
    for (const step of [1, 37, 99]) expect(stepOf(zoomAt(step))).toBe(step);
  });
});
