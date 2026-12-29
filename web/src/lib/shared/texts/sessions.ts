// The list of the user's sessions
import type { SessionStatus } from '../codes.ts';

/** The list of the user's sessions, and how a session stands. */
export const englishSessions = {
  status(status: SessionStatus): string {
    switch (status) {
      case 'live':
        return 'live';
      case 'finishing':
        return 'ending';
      case 'paused':
        return 'paused';
      case 'ended':
        return 'ended';
    }
  },
  running: 'Running',
  runningSubtitle: 'pick one to see its dashboard',
  finished: 'Finished',
  finishedSubtitle: 'as they were when they finished',
  finishedOn(date: string): string {
    return `finished ${date}`;
  },
  since(date: string): string {
    return `since ${date}`;
  },
  yourSlots(slots: string): string {
    return `Your slots: ${slots}`;
  },
  online(n: number): string {
    return `${n} online`;
  },
  slots(n: number): string {
    return n === 1 ? '1 slot' : `${n} slots`;
  },
};

export type SessionListTexts = typeof englishSessions;

export const germanSessions: SessionListTexts = {
  status(status: SessionStatus): string {
    switch (status) {
      case 'live':
        return 'live';
      case 'finishing':
        return 'endet';
      case 'paused':
        return 'pausiert';
      case 'ended':
        return 'beendet';
    }
  },
  running: 'Laufend',
  runningSubtitle: 'wähle eine, um ihr Dashboard zu sehen',
  finished: 'Beendet',
  finishedSubtitle: 'so, wie sie zu Ende gingen',
  finishedOn(date: string): string {
    return `beendet ${date}`;
  },
  since(date: string): string {
    return `seit ${date}`;
  },
  yourSlots(slots: string): string {
    return `Deine Slots: ${slots}`;
  },
  online(n: number): string {
    return `${n} online`;
  },
  slots(n: number): string {
    return n === 1 ? '1 Slot' : `${n} Slots`;
  },
};
