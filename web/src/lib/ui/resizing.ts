// A dialog's size follows its content with a glide. The one place where the motion changes a layout: the card's own
// (its edges), while what is in it has its final width from the start and is only uncovered.
import { motion, still } from './motion.ts';

/** What a glide is called (`Animation.id`). */
export const RESIZING = 'resize';
/** A smaller change is just there. */
const LEAST = 4;

interface Size {
  width: number;
  height: number;
}

/** What a [Resizing] works on: the content in its scrolled [scroller], in the [card] as wide as the [dialog]. */
export interface ResizingParts {
  dialog: HTMLElement;
  card: HTMLElement;
  scroller: HTMLElement;
  content: HTMLElement;
}

/**
 * Whenever the content's size changes, and with it the card's, the card goes from the size shown to the new one; a
 * change on the way starts anew from there. Not with the window's size.
 */
export class Resizing {
  /** The size it has without a glide, in which window, and its content's height. */
  private last: (Size & { window: string; content: number }) | null = null;
  private going: Animation[] = [];
  private readonly observer: ResizeObserver;

  constructor(private readonly parts: ResizingParts) {
    this.observer = new ResizeObserver(() => {
      // Held at its final width, it is seen only to grow or shrink
      if (this.going.length > 0 && parts.content.offsetHeight === this.last?.content) return;
      this.follow();
    });
    this.observer.observe(parts.content);
  }

  /** Measures anew and goes there (the content's own changes do so by themselves, a new width of the dialog not). */
  follow() {
    const { dialog, card, scroller, content } = this.parts;
    const before = this.last;
    const shown: Size | null =
      this.going.length > 0 ? { width: card.offsetWidth, height: card.offsetHeight } : before;
    this.free();
    const now = { width: card.offsetWidth, height: card.offsetHeight };
    const screen = `${window.innerWidth} ${window.innerHeight}`;
    this.last = now.width > 0 ? { ...now, window: screen, content: content.offsetHeight } : null;
    if (!shown || !this.last || before?.window !== screen || still()) return;
    if (Math.abs(shown.width - now.width) < LEAST && Math.abs(shown.height - now.height) < LEAST) return;
    // The content as wide as it ends up (its scroll bar counted), in the card's middle
    const wide = content.offsetWidth;
    const around = dialog.offsetWidth - now.width;
    content.style.width = `${wide}px`;
    content.style.marginInline = `calc((100% - ${wide}px) / 2)`;
    scroller.style.overflow = 'hidden';
    const m = motion();
    const go = (node: HTMLElement, side: 'width' | 'height', from: number, to: number) => {
      const frames = [{ [side]: `${from}px` }, { [side]: `${to}px` }];
      const animation = node.animate(frames, { duration: m.move, easing: m.easeMove });
      animation.id = RESIZING;
      return animation;
    };
    this.going = [
      go(card, 'height', shown.height, now.height),
      go(dialog, 'width', shown.width + around, now.width + around),
    ];
    this.going[0]!.onfinish = () => this.free();
  }

  stop() {
    this.observer.disconnect();
    this.free();
  }

  private free() {
    for (const animation of this.going) animation.cancel();
    this.going = [];
    const { scroller, content } = this.parts;
    content.style.width = content.style.marginInline = scroller.style.overflow = '';
  }
}
