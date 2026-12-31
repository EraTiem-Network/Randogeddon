// The banner of a slot's moments: unlocked, at the goal, complete, released
type Kind = 'unlocked' | 'goal' | 'complete' | 'released';

export const englishMoments = {
  title(kind: Kind, slot: string): string {
    switch (kind) {
      case 'unlocked':
        return `${slot} is unlocked!`;
      case 'goal':
        return `${slot} reached the goal!`;
      case 'complete':
        return `${slot} is complete!`;
      case 'released':
        return `${slot} was released`;
    }
  },
  /** Who found the key of an unlocked slot. */
  keyFrom: (name: string): string => `key found by ${name}`,
  /** Several at once: how many of each. */
  sinceLastVisit: 'Since your last visit',
  justNow: 'Just now',
  unlocked: (n: number): string => `${n} unlocked`,
  done: (n: number): string => `${n} done`,
  released: (n: number): string => `${n} released`,
  /** The banner's own button: to the slot's card. */
  show: 'Show the slot',
  soundOn: 'Turn the sound on',
  soundOff: 'Turn the sound off',
};

export type MomentsTexts = typeof englishMoments;

export const germanMoments: MomentsTexts = {
  title(kind: Kind, slot: string): string {
    switch (kind) {
      case 'unlocked':
        return `${slot} ist entsperrt!`;
      case 'goal':
        return `${slot} hat das Ziel erreicht!`;
      case 'complete':
        return `${slot} ist komplett!`;
      case 'released':
        return `${slot} wurde freigegeben`;
    }
  },
  keyFrom: (name: string): string => `Schlüssel gefunden von ${name}`,
  sinceLastVisit: 'Seit deinem letzten Besuch',
  justNow: 'Gerade eben',
  unlocked: (n: number): string => `${n} entsperrt`,
  done: (n: number): string => `${n} fertig`,
  released: (n: number): string => `${n} freigegeben`,
  show: 'Slot zeigen',
  soundOn: 'Ton einschalten',
  soundOff: 'Ton ausschalten',
};
