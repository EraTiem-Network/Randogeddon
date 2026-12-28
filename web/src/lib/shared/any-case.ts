// Text looked for in any case, letter by letter: a place found in the folded text is the same place in the text itself

/** `text` as long as before, each letter in small ones (one that would become several stays). */
export function folded(text: string): string {
  if (/^[\0-\x7f]*$/.test(text)) return text.toLowerCase();
  let result = '';
  for (let i = 0; i < text.length; i++) {
    const upper = text[i]!.toUpperCase();
    result += (upper.length > 1 ? text[i]! : upper).toLowerCase()[0]!;
  }
  return result;
}

/** `query` is in `text`, in any case. */
export function contains(text: string, query: string): boolean {
  return folded(text).includes(folded(query));
}
