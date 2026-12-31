// The ended sessions whose finishing animation this browser has shown (by lib/shared's `finishMark`, which doesn't say
// which session it is): each shows it once by itself. Kept over a logout, or every login would show them again.
const KEY = 'ap-finale-seen';
const MOST = 100;

function seen(): string[] {
  try {
    const kept: unknown = JSON.parse(localStorage.getItem(KEY) ?? '[]');
    return Array.isArray(kept) ? kept.filter((mark) => typeof mark === 'string') : [];
  } catch {
    return [];
  }
}

export const finaleSeen = (mark: string) => seen().includes(mark);

/** Keeps `mark`; `false`: the browser keeps nothing (it would be shown on every visit). */
export function keepFinaleSeen(mark: string): boolean {
  try {
    localStorage.setItem(KEY, JSON.stringify([...seen().filter((one) => one !== mark), mark].slice(-MOST)));
    return true;
  } catch {
    return false;
  }
}
