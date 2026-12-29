// What the dashboard's parts are made of: pills, facts, and lines whose parts are written differently
import { colour, type ColourName } from '../colours.ts';

/** A pill: its text (empty: the icon alone) in its colour (CSS), after `icon` and before that `mark`. */
export interface Pill {
  text: string;
  color: string;
  icon: string | null;
  tip: string | null;
  /** A second icon that says where the number comes from. */
  mark: string | null;
  /** The logic's warning: framed, its sign first, its tip wide. */
  warning: boolean;
}

export function pill(
  text: string,
  color: ColourName,
  icon: string | null = null,
  tip: string | null = null,
  rest: Partial<Pill> = {},
): Pill {
  return { text, color: colour(color), icon, tip, mark: null, warning: false, ...rest };
}

/** A fact of a panel: its label above its value (in its colour, CSS). */
export interface Fact {
  label: string;
  value: string;
  color: string;
}

export function fact(label: string, value: string, color: ColourName = 'text'): Fact {
  return { label, value, color: colour(color) };
}

/** A part of a line: its weight (400, 600, 700), its colour (CSS; `null`: the line's), maybe in italics. */
export interface Part {
  text: string;
  weight: number;
  color: string | null;
  italic: boolean;
}

export interface Style {
  weight?: number;
  color?: ColourName;
  italic?: boolean;
}

export function part(text: string, { weight = 400, color, italic = false }: Style = {}): Part {
  return { text, weight, color: color ? colour(color) : null, italic };
}

/**
 * `template` (`{sender} sent {item} to {receiver}`) in its parts: each mark as `marks` has it, the words between them
 * in the style `rest`.
 */
export function templateParts(template: string, marks: Record<string, Part>, rest?: Style): Part[] {
  // Split with its marks' names kept: words, name, words, name, … words
  return template
    .split(/\{(\w+)\}/)
    .flatMap((text, i) => (i % 2 ? [marks[text] ?? part('')] : text === '' ? [] : [part(text, rest)]));
}

/** `template` with its marks filled in. */
export function fillTemplate(template: string, marks: Record<string, string>): string {
  return template.replace(/\{(\w+)\}/g, (_, name: string) => marks[name] ?? '');
}

/** The first letter large. */
export function capital(text: string): string {
  return text.slice(0, 1).toUpperCase() + text.slice(1);
}

/** `parts` that there are, on one line. */
export function line(...parts: (string | null | false)[]): string {
  return parts.filter((part) => part !== null && part !== false).join(' · ');
}

export function sum<T>(all: T[], of: (one: T) => number): number {
  return all.reduce((total, one) => total + of(one), 0);
}

/** `part` of `whole`, 0 to 1. */
export function fraction(part: number, whole: number): number {
  return whole > 0 ? part / whole : 0;
}
