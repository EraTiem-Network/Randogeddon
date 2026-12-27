// The server's answers read into what the app knows of them, and the requests' bodies written. A field the app doesn't
// know is left out (a newer server's); one missing has its default; one of the wrong kind makes the whole answer no
// answer (`null`).

/** Reads a value of its kind out of parsed JSON (`undefined`: the field isn't there), or throws. */
export type Decoder<T> = (value: unknown) => T;
export type Decoded<D> = D extends Decoder<infer T> ? T : never;

function kind<T>(name: string, is: (value: unknown) => value is T): Decoder<T> {
  return (value) => {
    if (is(value)) return value;
    throw new TypeError(`No ${name}: ${typeof value}`);
  };
}

export const string = kind('text', (value): value is string => typeof value === 'string');
export const number = kind('number', (value): value is number => typeof value === 'number');
export const integer = kind('whole number', (value): value is number => Number.isInteger(value));
export const boolean = kind('yes or no', (value): value is boolean => typeof value === 'boolean');

/** One of `codes`. */
export function oneOf<const T extends readonly string[]>(codes: T): Decoder<T[number]> {
  return kind('known code', (value): value is T[number] => codes.includes(value as string));
}

/** `null` where there is none. */
export function nullable<T>(decoder: Decoder<T>): Decoder<T | null> {
  return (value) => (value === undefined || value === null ? null : decoder(value));
}

/** `missing` where the field isn't there. */
export function or<T>(decoder: Decoder<T>, missing: T): Decoder<T> {
  return (value) => (value === undefined ? missing : decoder(value));
}

export function list<T>(decoder: Decoder<T>): Decoder<T[]> {
  return (value) => {
    if (!Array.isArray(value)) throw new TypeError('No list');
    return value.map(decoder);
  };
}

/** Values by names that aren't known beforehand. */
export function record<T>(decoder: Decoder<T>): Decoder<Record<string, T>> {
  return (value) => Object.fromEntries(Object.entries(fields(value)).map(([name, one]) => [name, decoder(one)]));
}

type Shape = Record<string, Decoder<unknown>>;
type Shaped<S extends Shape> = { [K in keyof S]: Decoded<S[K]> };

export function object<S extends Shape>(shape: S): Decoder<Shaped<S>> {
  return (value) => {
    const given = fields(value);
    const read = (name: string) => (Object.hasOwn(given, name) ? given[name] : undefined);
    return Object.fromEntries(
      Object.entries(shape).map(([name, decoder]) => [name, decoder(read(name))]),
    ) as Shaped<S>;
  };
}

function fields(value: unknown): Record<string, unknown> {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) throw new TypeError('No object');
  return value as Record<string, unknown>;
}

/** What `json` says, read by `decoder`; `null`: it isn't that. */
export function decode<T>(decoder: Decoder<T>, json: string): T | null {
  try {
    return decoder(JSON.parse(json));
  } catch {
    return null;
  }
}

/** A request's body; what is `null` is left out. */
export function body(request: Record<string, unknown>): string {
  return JSON.stringify(request, (_, value: unknown) => (value === null ? undefined : value));
}
