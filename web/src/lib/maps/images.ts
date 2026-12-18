// The maps' images and the item grid's sheets, decoded, for as long as the page is open (the old app's MapImages): the
// last few used (the least recently used goes first, also while they are many pixels together: a big map is a hundred
// MB decoded). One image asked for twice at once (the panel and the window) is fetched once; a fetch goes on when its
// view closes, and is kept. Loaded from the origin's path (same origin: a canvas may read it).

const MOST = 6;
const MOST_PIXELS = 64_000_000;

/** In the order used, the least recent first. */
const kept = new Map<string, HTMLImageElement>();
const loading = new Map<string, Promise<HTMLImageElement | null>>();

/** The image of [path] if it is decoded already. */
export function cachedImage(path: string): HTMLImageElement | null {
  const image = kept.get(path);
  if (!image) return null;
  kept.delete(path);
  kept.set(path, image);
  return image;
}

function keep(path: string, image: HTMLImageElement) {
  kept.delete(path);
  kept.set(path, image);
  // The newest stays, however large it is
  const pixels = () => Array.from(kept.values()).reduce((sum, i) => sum + i.naturalWidth * i.naturalHeight, 0);
  while (kept.size > 1 && (kept.size > MOST || pixels() > MOST_PIXELS)) {
    const first = kept.keys().next().value;
    if (first === undefined) break;
    kept.delete(first);
  }
}

/** The image of [path], fetched and decoded unless it is kept; `null`: it can't be had, or doesn't decode. */
export function loadImage(path: string): Promise<HTMLImageElement | null> {
  const cached = cachedImage(path);
  if (cached) return Promise.resolve(cached);
  const running = loading.get(path);
  if (running) return running;
  const next = new Promise<HTMLImageElement | null>((resolve) => {
    const image = new Image();
    image.decoding = 'async';
    image.onload = () => {
      image
        .decode()
        .catch(() => {})
        .finally(() => resolve(image.naturalWidth > 0 ? image : null));
    };
    image.onerror = () => resolve(null);
    image.src = path;
  }).then((image) => {
    loading.delete(path);
    if (image) keep(path, image);
    return image;
  });
  loading.set(path, next);
  return next;
}
