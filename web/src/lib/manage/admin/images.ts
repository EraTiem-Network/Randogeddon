// A game icon's picture before its upload (manage/AdminGameIcons.kt with app/Platform.kt's imageSize and
// compactImage): its size in pixels, and, where it is larger than the icons' edge, drawn smaller into a PNG of its own
// (smooth edges on a small icon; a GIF's first frame), as the old app's Skia does. The browser's, or the tests'.

export interface ImageTools {
  /** The size in pixels of the picture [base64]; `null`: it doesn't decode. */
  size(base64: string): Promise<{ width: number; height: number } | null>;
  /** The picture [base64] drawn at [width] by [height] pixels, as a PNG (base64); `null`: it doesn't decode. */
  compact(base64: string, width: number, height: number): Promise<string | null>;
}

function blobOf(base64: string): Blob {
  const text = atob(base64);
  const bytes = new Uint8Array(text.length);
  for (let i = 0; i < text.length; i++) bytes[i] = text.charCodeAt(i);
  return new Blob([bytes]);
}

function base64Of(blob: Blob): Promise<string | null> {
  return new Promise((done) => {
    const reader = new FileReader();
    reader.onload = () => {
      const result = typeof reader.result === 'string' ? reader.result : null;
      done(result === null ? null : result.substring(result.indexOf(',') + 1));
    };
    reader.onerror = () => done(null);
    reader.readAsDataURL(blob);
  });
}

export const browserImages: ImageTools = {
  async size(base64) {
    try {
      const bitmap = await createImageBitmap(blobOf(base64));
      const size = { width: bitmap.width, height: bitmap.height };
      bitmap.close();
      return size;
    } catch {
      return null;
    }
  },

  async compact(base64, width, height) {
    try {
      const bitmap = await createImageBitmap(blobOf(base64));
      const canvas = document.createElement('canvas');
      canvas.width = width;
      canvas.height = height;
      const context = canvas.getContext('2d');
      if (!context) return null;
      context.imageSmoothingEnabled = true;
      context.imageSmoothingQuality = 'high';
      context.drawImage(bitmap, 0, 0, width, height);
      bitmap.close();
      const png = await new Promise<Blob | null>((done) => canvas.toBlob(done, 'image/png'));
      return png ? await base64Of(png) : null;
    } catch {
      return null;
    }
  },
};
