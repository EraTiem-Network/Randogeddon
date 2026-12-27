// How numbers and times are written

/** How numbers and times are written; the functions using them are in `Formatting.kt`. */
export const englishFormat = {
  /** `12.3` or `12,3`. */
  decimalSeparator: '.',
  /** `12,345` or `12.345`. */
  groupSeparator: ',',
  never: 'never',
  justNow: 'just now',
  minutesAgo(n: number): string {
    return `${n}m ago`;
  },
  hoursAgo(n: number): string {
    return `${n}h ago`;
  },
  daysAgo(n: number): string {
    return `${n}d ago`;
  },
  /** A duration of hours and minutes, e.g. `4h 12m`. */
  hoursMinutes(hours: number, minutes: number): string {
    return `${hours}h ${minutes}m`;
  },
  daysHours(days: number, hours: number): string {
    return `${days}d ${hours}h`;
  },
  minutes(n: number): string {
    return `${n}m`;
  },
  /** Less than a minute, but more than nothing. */
  underAMinute: '<1m',
};

export type FormatTexts = typeof englishFormat;

export const germanFormat: FormatTexts = {
  decimalSeparator: ',',
  groupSeparator: '.',
  never: 'nie',
  justNow: 'gerade eben',
  minutesAgo(n: number): string {
    return `vor ${n} Min.`;
  },
  hoursAgo(n: number): string {
    return `vor ${n} Std.`;
  },
  daysAgo(n: number): string {
    return n === 1 ? 'vor 1 Tag' : `vor ${n} Tagen`;
  },
  hoursMinutes(hours: number, minutes: number): string {
    return `${hours} Std. ${minutes} Min.`;
  },
  daysHours(days: number, hours: number): string {
    return `${days} T. ${hours} Std.`;
  },
  minutes(n: number): string {
    return `${n} Min.`;
  },
  underAMinute: '<1 Min.',
};
