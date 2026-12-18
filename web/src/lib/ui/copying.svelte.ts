// Copying to the clipboard as the old app's Copying (ui/Copy.kt): [copied] for a moment after each copy the browser
// took (one it refuses, as on a page without HTTPS, says nothing); shared by a copy button and a menu that copies.

/** How long a copy button says that it copied. */
export const COPIED_SHOWN_MS = 1500;

export class Copying {
  copied = $state(false);
  private back: ReturnType<typeof setTimeout> | undefined;

  async copy(text: string) {
    try {
      await navigator.clipboard.writeText(text);
    } catch {
      return;
    }
    this.copied = true;
    clearTimeout(this.back);
    this.back = setTimeout(() => (this.copied = false), COPIED_SHOWN_MS);
  }

  dispose() {
    clearTimeout(this.back);
  }
}
