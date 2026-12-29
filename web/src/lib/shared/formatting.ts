// Numbers, sizes, durations and times, written as a language writes them
import { LANGUAGE, type Lang } from './language.ts';
import type { FormatTexts } from './texts/format.ts';

/** Milliseconds as whole units, never less than none. */
function whole(millis: number, unit: number): number {
  return Math.max(0, Math.trunc(millis / unit));
}

/** What every language's texts can write (`t.number(…)`); times are epoch milliseconds. */
export function formatting(lang: Lang, format: FormatTexts) {
  const { tag, numericDates } = LANGUAGE[lang];
  const self = {
    /** `12,345` (`12.345` in German). */
    number(value: number): string {
      const digits = String(Math.abs(value)).replace(/\B(?=(\d{3})+$)/g, format.groupSeparator);
      return value < 0 ? `-${digits}` : digits;
    },
    /** `12.3` (`12,3` in German): one decimal. */
    decimal(value: number): string {
      const tenths = Math.round(value * 10);
      const whole = Math.abs(tenths);
      return `${tenths < 0 ? '-' : ''}${Math.trunc(whole / 10)}${format.decimalSeparator}${whole % 10}`;
    },
    /** A file's size: `840 B`, `88.5 KB`, `4.2 MB`. */
    fileSize(bytes: number): string {
      if (bytes < 1024) return `${bytes} B`;
      if (bytes < 1024 * 1024) return `${self.decimal(bytes / 1024)} KB`;
      return `${self.decimal(bytes / (1024 * 1024))} MB`;
    },
    /** `4h 12m`, `12m`, `<1m`. */
    duration(millis: number): string {
      const minutes = whole(millis, 60_000);
      if (minutes >= 60) return format.hoursMinutes(Math.trunc(minutes / 60), minutes % 60);
      return minutes === 0 && millis > 0 ? format.underAMinute : format.minutes(minutes);
    },
    /** An age: `3d 4h` from a day on, else as `duration`. */
    age(millis: number): string {
      const hours = whole(millis, 3_600_000);
      return hours >= 24 ? format.daysHours(Math.trunc(hours / 24), hours % 24) : self.duration(millis);
    },
    /** `just now`, `5m ago`, … (`null`: `never`). */
    ago(epochMillis: number | null | undefined, now: number): string {
      if (epochMillis === null || epochMillis === undefined) return format.never;
      const seconds = whole(now - epochMillis, 1000);
      if (seconds < 60) return format.justNow;
      if (seconds < 3600) return format.minutesAgo(Math.trunc(seconds / 60));
      if (seconds < 86_400) return format.hoursAgo(Math.trunc(seconds / 3600));
      return format.daysAgo(Math.trunc(seconds / 86_400));
    },
    /** `08:17` (the 24 hours, in the browser's time zone). */
    clock(epochMillis: number): string {
      return new Date(epochMillis).toLocaleTimeString(tag, { hour: '2-digit', minute: '2-digit', hourCycle: 'h23' });
    },
    /** A day's line: `Sat, 14 Nov 2026`, `Sa., 14.11.2026`. */
    day(epochMillis: number): string {
      return new Date(epochMillis).toLocaleDateString(tag, {
        weekday: 'short',
        day: numericDates ? '2-digit' : 'numeric',
        month: numericDates ? '2-digit' : 'short',
        year: 'numeric',
      });
    },
    /** `14 Nov 2026, 08:17`, `14.11.2026, 08:17`. */
    date(epochMillis: number): string {
      return new Date(epochMillis).toLocaleString(tag, {
        day: numericDates ? '2-digit' : 'numeric',
        month: numericDates ? '2-digit' : 'short',
        year: 'numeric',
        hour: '2-digit',
        minute: '2-digit',
        hourCycle: 'h23',
      });
    },
  };
  return self;
}
