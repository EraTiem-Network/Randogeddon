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

/** Where `query` is in `text`, in any case, one after the other. */
export function places(text: string, query: string): number[] {
  const [where, what] = [folded(text), folded(query)];
  const found: number[] = [];
  for (let at = where.indexOf(what); at >= 0; at = where.indexOf(what, at + what.length)) found.push(at);
  return found;
}
