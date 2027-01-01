// Every text Randogeddon's web app shows, in one language: grouped by where it is shown. Plain texts are strings, texts
// with something in them functions; names from Archipelago (games, items, locations, slots) and people's names go in as
// they are.
//
// Adding a text: a member in its group's English object, then its German words (svelte-check asks for them).
import { formatting } from '../formatting.ts';
import { languageOf, type Lang } from '../language.ts';
import { englishAccount, germanAccount } from './account.ts';
import { englishApworlds, germanApworlds } from './apworlds.ts';
import { englishCheats, germanCheats } from './cheats.ts';
import { englishCommon, germanCommon } from './common.ts';
import {
  englishDashboard,
  englishFeed,
  englishFinish,
  germanDashboard,
  germanFeed,
  germanFinish,
} from './dashboard.ts';
import { englishConnection, englishDialogs, germanConnection, germanDialogs } from './dialogs.ts';
import { englishFormat, germanFormat } from './format.ts';
import { englishFrame, germanFrame } from './frame.ts';
import { englishGames, germanGames } from './games.ts';
import { englishGameIcons, germanGameIcons } from './game-icons.ts';
import { englishLogin, germanLogin } from './login.ts';
import { englishPanel, germanPanel } from './panel.ts';
import { englishPeople, englishWatch, germanPeople, germanWatch } from './people.ts';
import { englishProblems, germanProblems } from './problems.ts';
import { englishMoments, germanMoments } from './moments.ts';
import { englishReplay, germanReplay } from './replay.ts';
import { englishSessionAdmin, germanSessionAdmin } from './session-admin.ts';
import { englishSessions, germanSessions } from './sessions.ts';
import { englishSpoiler, germanSpoiler } from './spoiler.ts';
import { englishSessionTips, germanSessionTips } from './tips.ts';
import { englishTogether, germanTogether } from './together.ts';
import { englishTrackerPacks, germanTrackerPacks } from './tracker-packs.ts';
import { englishUserAdmin, germanUserAdmin } from './users.ts';

const english = {
  language: 'en' as Lang,
  format: englishFormat,
  common: englishCommon,
  frame: englishFrame,
  games: englishGames,
  sessions: englishSessions,
  together: englishTogether,
  account: englishAccount,
  dashboard: englishDashboard,
  feed: englishFeed,
  finish: englishFinish,
  moments: englishMoments,
  replay: englishReplay,
  dialogs: englishDialogs,
  connection: englishConnection,
  people: englishPeople,
  watch: englishWatch,
  spoiler: englishSpoiler,
  panel: englishPanel,
  cheats: englishCheats,
  apworlds: englishApworlds,
  trackerPacks: englishTrackerPacks,
  gameIcons: englishGameIcons,
  users: englishUserAdmin,
  sessionAdmin: englishSessionAdmin,
  tips: englishSessionTips,
  problems: englishProblems,
  login: englishLogin,
  ...formatting('en', englishFormat),
};

export type Texts = typeof english;

const german: Texts = {
  language: 'de' as Lang,
  format: germanFormat,
  common: germanCommon,
  frame: germanFrame,
  games: germanGames,
  sessions: germanSessions,
  together: germanTogether,
  account: germanAccount,
  dashboard: germanDashboard,
  feed: germanFeed,
  finish: germanFinish,
  moments: germanMoments,
  replay: germanReplay,
  dialogs: germanDialogs,
  connection: germanConnection,
  people: germanPeople,
  watch: germanWatch,
  spoiler: germanSpoiler,
  panel: germanPanel,
  cheats: germanCheats,
  apworlds: germanApworlds,
  trackerPacks: germanTrackerPacks,
  gameIcons: germanGameIcons,
  users: germanUserAdmin,
  sessionAdmin: germanSessionAdmin,
  tips: germanSessionTips,
  problems: germanProblems,
  login: germanLogin,
  ...formatting('de', germanFormat),
};

const TEXTS: Record<Lang, Texts> = { en: english, de: german };

/** The texts of `lang` (a browser's `de-AT` too); a language Randogeddon doesn't speak: English. */
export function texts(lang: string): Texts {
  return TEXTS[languageOf(lang) ?? 'en'];
}
