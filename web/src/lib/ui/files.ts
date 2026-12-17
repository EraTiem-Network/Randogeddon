// Picking files as the old app does (app/Platform.kt's pickFiles, Platform.wasmJs.kt's jsPickFiles): where the browser
// can (`showOpenFilePicker`, Chromium's), the dialog opens in the folder that kind was last picked from, each kind its
// own; elsewhere (Firefox, Safari), or where that dialog fails, the plain file dialog of a hidden input. Each file
// larger than the limit is left out unread, as is one the browser can't read: said once per file. The others are read
// as text, or as base64 ([binary]); nothing is kept (no object URLs, no handles).

/** A file picked and read: its name, its text or (binary) its base64. */
export interface PickedFile {
  fileName: string;
  content: string;
}

/** Why a picked file was left out unread. */
export type PickProblem = 'too-large' | 'unreadable';

export interface PickOptions {
  /** Its kind (`apworld`, `trackerpack`): letters, digits, `_` and `-`, at most 32; the dialog remembers its folder. */
  kind: string;
  /** The endings offered (`.zip`), a hint only: check what arrives. */
  accept: string;
  binary: boolean;
  maxBytes: number;
  multiple: boolean;
  /** Files arrived (before any of them is said to be left out, or read). */
  onstart?: () => void;
  onproblem: (fileName: string, problem: PickProblem) => void;
  /** The files read, in their order; not at all if none is left. */
  onpicked: (files: PickedFile[]) => void;
}

/** [file] read as text, or as base64; `null`: the browser couldn't. */
export function readFile(file: File, binary: boolean): Promise<string | null> {
  return new Promise((done) => {
    const reader = new FileReader();
    reader.onload = () => {
      const result = typeof reader.result === 'string' ? reader.result : null;
      done(result === null ? null : binary ? result.substring(result.indexOf(',') + 1) : result);
    };
    reader.onerror = () => done(null);
    reader.onabort = () => done(null);
    try {
      if (binary) reader.readAsDataURL(file);
      else reader.readAsText(file);
    } catch {
      done(null);
    }
  });
}

/** The [files] picked: the ones too large or unreadable said, the others read and handed on. */
export async function deliver(files: File[], options: PickOptions): Promise<void> {
  if (files.length === 0) return;
  options.onstart?.();
  const read = await Promise.all(
    files.map(async (file) => {
      if (file.size > options.maxBytes) {
        options.onproblem(file.name, 'too-large');
        return null;
      }
      const content = await readFile(file, options.binary);
      if (content === null) {
        options.onproblem(file.name, 'unreadable');
        return null;
      }
      return { fileName: file.name, content };
    }),
  );
  const picked = read.filter((file): file is PickedFile => file !== null);
  if (picked.length > 0) options.onpicked(picked);
}

interface FileHandle {
  name: string;
  getFile(): Promise<File>;
}

type OpenFilePicker = (options: {
  id?: string;
  multiple: boolean;
  types?: { description: string; accept: Record<string, string[]> }[];
}) => Promise<FileHandle[]>;

/**
 * Opens the dialog for [options]: the browser's own where it has one, else [input]'s (a hidden `<input type=file>`
 * whose `change` hands its files to [deliver]).
 */
export function pickFiles(options: PickOptions, input: HTMLInputElement) {
  const open = (window as unknown as { showOpenFilePicker?: OpenFilePicker }).showOpenFilePicker;
  if (typeof open !== 'function') {
    input.click();
    return;
  }
  const id = options.kind.replace(/[^A-Za-z0-9_-]/g, '').slice(0, 32);
  const endings = options.accept
    .split(',')
    .map((ending) => ending.trim())
    .filter((ending) => /^\.[A-Za-z0-9]{1,16}$/.test(ending));
  const wanted: Parameters<OpenFilePicker>[0] = { multiple: options.multiple };
  if (id) wanted.id = id;
  if (endings.length > 0) {
    wanted.types = [{ description: endings.join(', '), accept: { 'application/octet-stream': endings } }];
  }
  open.call(window, wanted).then(
    async (handles) => {
      const files = await Promise.all(
        handles.map((handle) =>
          handle.getFile().catch(() => {
            options.onproblem(handle.name, 'unreadable');
            return null;
          }),
        ),
      );
      await deliver(
        files.filter((file): file is File => file !== null),
        options,
      );
    },
    (error: unknown) => {
      // Cancelled: nothing; refused (no permission, a sandbox): the plain dialog
      if ((error as { name?: unknown } | null)?.name !== 'AbortError') input.click();
    },
  );
}
