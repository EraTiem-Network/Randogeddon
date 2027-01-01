// The app's icons as SVG, drawn by hand in a box of 100 by 100, each line a ninth of it wide, in `currentColor`.

/** Every icon's name. */
export const ICON_NAMES = [
  'THEME', 'SUN', 'MOON', 'CLOSE', 'CHEVRON', 'LOCK', 'KEY', 'FLAG', 'FEED', 'BACK', 'LOGOUT', 'ADMIN', 'CHECK',
  'USER', 'STAR', 'BULB', 'GIFT', 'LINK', 'CLOCK', 'HOURGLASS', 'RELEASE', 'PLAY', 'PAUSE', 'CIRCLE', 'SEARCH', 'TRAP',
  'SKULL', 'POWER', 'SERVER', 'SIGNPOST', 'RECEIVED', 'SENT', 'COPY', 'EYE', 'EYE_OFF', 'EXPAND', 'SHRINK', 'PIN',
  'FLAG_OPEN', 'ZOOM_IN', 'ZOOM_OUT', 'ZOOM_FIT', 'AUTO_FIT', 'MAP', 'GRID', 'SOUND',
  'SOUND_OFF', 'BOOK',
] as const;

export type IconName = (typeof ICON_NAMES)[number];

/** Each icon's SVG content, for `viewBox="0 0 100 100"`. */
export const ICONS: Record<IconName, string> = {
  THEME:
    '<circle cx="50" cy="50" r="38.889" fill="none" stroke="currentColor" stroke-width="11.111"/>' +
    '<path d="M50 88.889A38.889 38.889 0 0 1 50 11.111Z" fill="currentColor"/>',
  SUN:
    '<circle cx="50" cy="50" r="20" fill="currentColor"/>' +
    '<path d="M82 50L95 50" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M72.627 72.627L81.82 81.82" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M50 82L50 95" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M27.373 72.627L18.18 81.82" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M18 50L5 50" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M27.373 27.373L18.18 18.18" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M50 18L50 5" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M72.627 27.373L81.82 18.18" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>',
  MOON:
    '<path d="M48.743 10.02A40 40 0 1 0 88.94 59.149A32 32 0 0 1 48.743 10.02Z" fill="currentColor"/>',
  CLOSE:
    '<path d="M20 20L80 80" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M80 20L20 80" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>',
  CHEVRON:
    '<path d="M20 38L50 68L80 38" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>',
  LOCK:
    '<path d="M28 35A22 25 0 0 1 72 35" fill="none" stroke="currentColor" stroke-width="12.222"/>' +
    '<path d="M28 35L28 48" fill="none" stroke="currentColor" stroke-width="12.222"/>' +
    '<path d="M72 35L72 48" fill="none" stroke="currentColor" stroke-width="12.222"/>' +
    '<rect x="15" y="45" width="70" height="48" rx="10" fill="currentColor"/>',
  KEY:
    '<circle cx="30" cy="50" r="20" fill="none" stroke="currentColor" stroke-width="13.333"/>' +
    '<path d="M50 50L92 50" fill="none" stroke="currentColor" stroke-width="13.333" stroke-linecap="round"/>' +
    '<path d="M78 50L78 70" fill="none" stroke="currentColor" stroke-width="13.333" stroke-linecap="round"/>' +
    '<path d="M90 50L90 66" fill="none" stroke="currentColor" stroke-width="13.333" stroke-linecap="round"/>',
  FLAG:
    '<path d="M22 10L22 92" fill="none" stroke="currentColor" stroke-width="12.222" stroke-linecap="round"/>' +
    '<path d="M22 12L85 30L22 50Z" fill="currentColor"/>',
  FEED:
    '<circle cx="18" cy="28" r="10" fill="currentColor"/>' +
    '<path d="M36 28L88 28" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<circle cx="18" cy="50" r="10" fill="currentColor"/>' +
    '<path d="M36 50L70 50" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<circle cx="18" cy="72" r="10" fill="currentColor"/>' +
    '<path d="M36 72L88 72" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>',
  BACK:
    '<path d="M62 20L32 50L62 80" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>',
  LOGOUT:
    '<path d="M50 15L15 15L15 85L50 85" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M40 50L88 50" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M70 32L88 50L70 68" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>',
  ADMIN:
    '<circle cx="50" cy="50" r="26" fill="none" stroke="currentColor" stroke-width="14.444"/>' +
    '<path d="M80 50L94 50" fill="none" stroke="currentColor" stroke-width="16.667"/>' +
    '<path d="M71.213 71.213L81.113 81.113" fill="none" stroke="currentColor" stroke-width="16.667"/>' +
    '<path d="M50 80L50 94" fill="none" stroke="currentColor" stroke-width="16.667"/>' +
    '<path d="M28.787 71.213L18.887 81.113" fill="none" stroke="currentColor" stroke-width="16.667"/>' +
    '<path d="M20 50L6 50" fill="none" stroke="currentColor" stroke-width="16.667"/>' +
    '<path d="M28.787 28.787L18.887 18.887" fill="none" stroke="currentColor" stroke-width="16.667"/>' +
    '<path d="M50 20L50 6" fill="none" stroke="currentColor" stroke-width="16.667"/>' +
    '<path d="M71.213 28.787L81.113 18.887" fill="none" stroke="currentColor" stroke-width="16.667"/>',
  CHECK:
    '<path d="M18 52L42 76L84 28" fill="none" stroke="currentColor" stroke-width="15.556" stroke-linecap="round"/>',
  USER:
    '<circle cx="50" cy="33" r="17" fill="none" stroke="currentColor" stroke-width="11.111"/>' +
    '<path d="M18.05 77.739A34 30 0 0 1 81.95 77.739" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>',
  STAR:
    '<path d="M50 7L61.8 36.8L93.7 38.8L69 59.2L77 90.2L50 73L23 90.2L31 59.2L6.3 38.8L38.2 36.8Z" fill="currentColor"/>',
  BULB:
    '<circle cx="50" cy="38" r="26" fill="none" stroke="currentColor" stroke-width="11.111"/>' +
    '<path d="M38 74L62 74" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M42 88L58 88" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>',
  GIFT:
    '<rect x="16" y="42" width="68" height="44" fill="none" stroke="currentColor" stroke-width="11.111"/>' +
    '<path d="M10 42L90 42" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M50 28L50 86" fill="none" stroke="currentColor" stroke-width="11.111"/>' +
    '<path d="M30 28A10 10 0 0 1 50 28" fill="none" stroke="currentColor" stroke-width="11.111"/>' +
    '<path d="M50 28A10 10 0 0 1 70 28" fill="none" stroke="currentColor" stroke-width="11.111"/>',
  LINK:
    '<rect x="8" y="34" width="50" height="32" rx="16" fill="none" stroke="currentColor" stroke-width="11.111"/>' +
    '<rect x="42" y="34" width="50" height="32" rx="16" fill="none" stroke="currentColor" stroke-width="11.111"/>',
  CLOCK:
    '<circle cx="50" cy="50" r="40" fill="none" stroke="currentColor" stroke-width="11.111"/>' +
    '<path d="M50 50L50 26" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M50 50L68 60" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>',
  HOURGLASS:
    '<path d="M22 10L78 10L22 90L78 90Z" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linejoin="round"/>',
  RELEASE:
    '<g transform="rotate(45 50 50)"><path d="M42 34L20 34A16 16 0 0 0 20 66L42 66" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/><path d="M58 34L80 34A16 16 0 0 1 80 66L58 66" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/><path d="M50 20L50 12" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/><path d="M50 80L50 88" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/></g>',
  PLAY:
    '<path d="M30 18L80 50L30 82Z" fill="currentColor" stroke="currentColor" stroke-width="8" stroke-linejoin="round"/>',
  PAUSE:
    '<rect x="24" y="18" width="17" height="64" rx="5" fill="currentColor"/>' +
    '<rect x="59" y="18" width="17" height="64" rx="5" fill="currentColor"/>',
  CIRCLE:
    '<circle cx="50" cy="50" r="34" fill="none" stroke="currentColor" stroke-width="13.333"/>',
  SEARCH:
    '<circle cx="42" cy="42" r="26" fill="none" stroke="currentColor" stroke-width="13.333"/>' +
    '<path d="M62 62L88 88" fill="none" stroke="currentColor" stroke-width="15.556" stroke-linecap="round"/>',
  TRAP:
    '<path d="M50 10L92 86L8 86Z" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linejoin="round"/>' +
    '<path d="M50 40L50 60" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<circle cx="50" cy="73" r="7.778" fill="currentColor"/>',
  SKULL:
    '<path d="M70 73.933A36 36 0 1 0 30 73.933L30 84A6 6 0 0 0 36 90L47 90L47 78L53 78L53 90L64 90A6 6 0 0 0 70 84ZM26 46a10 10 0 1 0 20 0a10 10 0 1 0 -20 0ZM54 46a10 10 0 1 0 20 0a10 10 0 1 0 -20 0Z" fill="currentColor" fill-rule="evenodd"/>',
  POWER:
    '<path d="M67 24.555A34 34 0 1 1 33 24.555" fill="none" stroke="currentColor" stroke-width="13.333" stroke-linecap="round"/>' +
    '<path d="M50 8L50 48" fill="none" stroke="currentColor" stroke-width="13.333" stroke-linecap="round"/>',
  SERVER:
    '<rect x="12" y="12" width="76" height="34" rx="8" fill="none" stroke="currentColor" stroke-width="11.111"/>' +
    '<circle cx="30" cy="29" r="8.889" fill="currentColor"/>' +
    '<rect x="12" y="54" width="76" height="34" rx="8" fill="none" stroke="currentColor" stroke-width="11.111"/>' +
    '<circle cx="30" cy="71" r="8.889" fill="currentColor"/>',
  SIGNPOST:
    '<path d="M50 92L50 8" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M50 18L82 18L92 28L82 38L50 38" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M50 50L18 50L8 60L18 70L50 70" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>',
  RECEIVED:
    '<path d="M15 60L15 88L85 88L85 60" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M50 10L50 66" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M30 46L50 66L70 46" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>',
  SENT:
    '<path d="M30 45L15 45L15 88L85 88L85 45L70 45" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M50 68L50 10" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M32 28L50 10L68 28" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>',
  SOUND:
    '<path d="M10 38L28 38L50 18L50 82L28 62L10 62Z" fill="currentColor"/>' +
    '<path d="M64 36A19 19 0 0 1 64 64M77 21A39 39 0 0 1 77 79" fill="none" stroke="currentColor" stroke-width="9" stroke-linecap="round"/>',
  SOUND_OFF:
    '<path d="M10 38L28 38L50 18L50 82L28 62L10 62Z" fill="currentColor"/>' +
    '<path d="M66 38L90 62M90 38L66 62" fill="none" stroke="currentColor" stroke-width="9" stroke-linecap="round"/>',
  COPY:
    '<rect x="32" y="32" width="54" height="56" rx="8" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linejoin="round"/>' +
    '<path d="M20 68L14 68L14 12L66 12L66 20" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>',
  EYE:
    '<path d="M6 50Q50 8 94 50Q50 92 6 50Z" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linejoin="round"/>' +
    '<circle cx="50" cy="50" r="13" fill="currentColor"/>',
  EYE_OFF:
    '<path d="M6 50Q50 8 94 50Q50 92 6 50Z" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linejoin="round"/>' +
    '<circle cx="50" cy="50" r="13" fill="currentColor"/>' +
    '<path d="M14 86L86 14" fill="none" stroke="currentColor" stroke-width="13.333" stroke-linecap="round"/>',
  EXPAND:
    '<path d="M38 14L14 14L14 38" fill="none" stroke="currentColor" stroke-width="12.222" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M62 14L86 14L86 38" fill="none" stroke="currentColor" stroke-width="12.222" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M38 86L14 86L14 62" fill="none" stroke="currentColor" stroke-width="12.222" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M62 86L86 86L86 62" fill="none" stroke="currentColor" stroke-width="12.222" stroke-linecap="round" stroke-linejoin="round"/>',
  SHRINK:
    '<path d="M14 38L38 38L38 14" fill="none" stroke="currentColor" stroke-width="12.222" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M86 38L62 38L62 14" fill="none" stroke="currentColor" stroke-width="12.222" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M14 62L38 62L38 86" fill="none" stroke="currentColor" stroke-width="12.222" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M86 62L62 62L62 86" fill="none" stroke="currentColor" stroke-width="12.222" stroke-linecap="round" stroke-linejoin="round"/>',
  PIN:
    '<path d="M56 10L90 44M64 18L40 42M82 36L58 60M26 36L64 74M45 55L12 88" fill="none" stroke="currentColor" stroke-width="12.222" stroke-linecap="round" stroke-linejoin="round"/>',
  FLAG_OPEN:
    '<path d="M22 10L22 92" fill="none" stroke="currentColor" stroke-width="12.222" stroke-linecap="round"/>' +
    '<path d="M22 14L86 34L22 54" fill="none" stroke="currentColor" stroke-width="10.556" stroke-linecap="round" stroke-linejoin="round"/>',
  ZOOM_IN:
    '<circle cx="42" cy="42" r="30" fill="none" stroke="currentColor" stroke-width="11.111"/>' +
    '<path d="M65 65L90 90" fill="none" stroke="currentColor" stroke-width="15.556" stroke-linecap="round"/>' +
    '<path d="M29 42L55 42" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>' +
    '<path d="M42 29L42 55" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>',
  ZOOM_OUT:
    '<circle cx="42" cy="42" r="30" fill="none" stroke="currentColor" stroke-width="11.111"/>' +
    '<path d="M65 65L90 90" fill="none" stroke="currentColor" stroke-width="15.556" stroke-linecap="round"/>' +
    '<path d="M29 42L55 42" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>',
  ZOOM_FIT:
    '<path d="M12 36L12 12L36 12" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M64 12L88 12L88 36" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M88 64L88 88L64 88" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M36 88L12 88L12 64" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>',
  AUTO_FIT:
    '<path d="M12 36L12 12L36 12" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M64 12L88 12L88 36" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M88 64L88 88L64 88" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M36 88L12 88L12 64" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M34 70L50 30L66 70" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M40 56L60 56" fill="none" stroke="currentColor" stroke-width="11.111" stroke-linecap="round"/>',
  BOOK:
    '<path d="M50 24C38 14 24 13 10 16L10 78C24 75 38 76 50 86C62 76 76 75 90 78L90 16C76 13 62 14 50 24Z" fill="none" stroke="currentColor" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M50 24L50 84" fill="none" stroke="currentColor" stroke-width="10"/>',
  MAP:
    '<path d="M10 24L37 12L63 24L90 12L90 76L63 88L37 76L10 88Z" fill="none" stroke="currentColor" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>' +
    '<path d="M37 14L37 74" fill="none" stroke="currentColor" stroke-width="8.889" stroke-linecap="round"/>' +
    '<path d="M63 26L63 86" fill="none" stroke="currentColor" stroke-width="8.889" stroke-linecap="round"/>',
  GRID:
    '<rect x="14" y="14" width="30" height="30" rx="6" fill="none" stroke="currentColor" stroke-width="11.111"/>' +
    '<rect x="56" y="14" width="30" height="30" rx="6" fill="none" stroke="currentColor" stroke-width="11.111"/>' +
    '<rect x="14" y="56" width="30" height="30" rx="6" fill="none" stroke="currentColor" stroke-width="11.111"/>' +
    '<rect x="56" y="56" width="30" height="30" rx="6" fill="none" stroke="currentColor" stroke-width="11.111"/>',
};
