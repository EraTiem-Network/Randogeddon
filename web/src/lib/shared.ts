// What the app takes from the library shared with the Kotlin server: the one place for texts, themes and their logic.
// It moves to TypeScript area by area (`shared/`, from 0.26.26 on); the rest still comes from
// `@randogeddon/shared` (:shared compiled to JavaScript by the Gradle module shared-js).
import * as shared from '@randogeddon/shared';
import { THEMES, type Theme } from './shared/codes.ts';
import type { SlotFiles } from './shared/dashboard/connection.ts';
import type { Pill } from './shared/dashboard/parts.ts';
import type { PlayerDetail } from './shared/dashboard/player.ts';
import type { Summary } from './shared/dashboard/summary.ts';
import type { WatcherChoices } from './shared/dashboard/watchers.ts';
import type { Lang } from './shared/language.ts';
import { texts as ownTexts, type Texts as OwnTexts } from './shared/texts/index.ts';
import { LOOKS, ORIGINAL_FONT_FAMILY } from './shared/themes.ts';

export type { Lang } from './shared/language.ts';
export type { Theme, TimeOut } from './shared/codes.ts';
export { DEFAULT_THEME, nextMode } from './shared/themes.ts';

/** This build's version (elixir/VERSION, by vite.config.ts). */
export const version: string = __APP_VERSION__;

/** A theme as the pickers show it. */
export interface ThemeInfo {
  /** Its code: its id in themes.css and in `ap-theme`. */
  id: Theme;
  /** Its name in English and in German. */
  name: Record<Lang, string>;
  /** Its font's family (the default theme's: the original's). */
  family: string;
  /** A display font (a pixel font): headings only, unless the account says otherwise. */
  display: boolean;
  /** How large its font is drawn against the original at the same size. */
  scale: number;
}

const themeInfos: ThemeInfo[] = THEMES.map((id) => {
  const font = LOOKS[id].font;
  return {
    id,
    name: { en: ownTexts('en').account.theme(id), de: ownTexts('de').account.theme(id) },
    family: font?.family ?? ORIGINAL_FONT_FAMILY,
    display: font?.display ?? false,
    scale: font?.scale ?? 1,
  };
});

/** Every theme, in the order they are offered in. */
export function themes(): ThemeInfo[] {
  return themeInfos;
}

/**
 * One language's texts. Behind them (as their prototype) are the Kotlin library's, which its functions still take
 * their words from.
 */
export type Texts = OwnTexts & shared.TextsJs;

const made = new Map<Lang, Texts>();

/** The texts of a language (a browser's `de-AT` too); one Randogeddon doesn't speak: English. */
export function texts(lang: string): Texts {
  const own = ownTexts(lang);
  let t = made.get(own.language);
  if (!t) {
    t = Object.create(shared.texts(own.language), Object.getOwnPropertyDescriptors(own)) as Texts;
    made.set(own.language, t);
  }
  return t;
}

/** The words of the panel's parts, by the names the parts know them by. */
export const adminTexts = (t: Texts) => t;
export const blockedTexts = (t: Texts) => t.sessionAdmin;
export const cheatTexts = (t: Texts) => t.cheats;
export const newSessionTips = (t: Texts) => t.tips;
export const newSessionTexts = (t: Texts) => ({
  ...t.sessionAdmin,
  /** A slot's lock by its code. */
  lock(code: string): string {
    const words = t.sessionAdmin;
    return code === 'random' ? words.lockChance : code === 'locked' ? words.lockLocked : words.lockOpen;
  },
});

// Requests, routes, the login, the sessions' page, *Your account* and the Administrators' sections: the app's own
export { pathSegment, rangePath, retryDelay } from './shared/requests.ts';
export { watchToken, dashboardHash, loginLink, loginProblemLink, panelHash, parseRoute } from './shared/routes.ts';
export type { Route as RouteJs } from './shared/routes.ts';
export { hue } from './shared/colours.ts';
export { compactSize, decodeGameIcons } from './shared/game-chips.ts';
export type { GameIcons as GameIconsJs } from './shared/game-chips.ts';
export {
  errorDetail as adminErrorDetail,
  errorText,
  loginEnded,
  passwordRefused,
  serverMessage,
} from './shared/refusals.ts';
export { emailReady } from './shared/names.ts';
export type { Option as OptionJs } from './shared/option.ts';
export {
  decodeMe,
  decodeSessions,
  hero,
  homeTarget,
  knownSession,
  panelTarget,
  pickerColumns,
  sessionGroups,
  toSessions,
} from './shared/home.ts';
export type {
  Hero as HeroJs,
  Me as MeJs,
  SessionCard as SessionCardJs,
  SessionEntry as SessionEntryJs,
  SessionGroup as SessionGroupJs,
  SwitchOption as SwitchOptionJs,
} from './shared/home.ts';
export {
  accountMaxLength,
  codeBody,
  decodeConfirmedEmail,
  decodeForgotHint,
  decodeInvitation,
  decodeLoginOptions,
  decodeLoginStep,
  decodeRecoveryCodes,
  decodeResetName,
  decodeTotpSetup,
  forgotBody,
  forgotSendBody,
  linkBody,
  loginBody,
  nameMaxLength,
  nameMinLength,
  passwordMinLength,
  pendingBody,
  resetBody,
  signupBody,
  signupDeleteChoices,
  tokenBody,
} from './shared/login.ts';
export type {
  Invitation as InvitationJs,
  LoginOptions as LoginOptionsJs,
  LoginStep as LoginStepJs,
  TotpSetup as TotpSetupJs,
} from './shared/login.ts';
export {
  autoDeleteBody,
  autoDeleteChoices,
  decodeAccount,
  decodeBridgeKeys,
  deletionLine,
  emailBody,
  fontBody,
  fontChoices,
  fontScopeOffered,
  forgottenSettings,
  languageBody,
  languageChoices,
  languages,
  nameBody,
  nameProblem,
  nameReady,
  passwordChangeBody,
  themeBody,
  themeGroups,
  themeSwatch,
  timeZoneBody,
  timeZoneToTell,
} from './shared/account.ts';
export type {
  Account as AccountJs,
  BridgeKey as BridgeKeyJs,
  Swatch as SwatchJs,
  ThemeCards as ThemeGroupJs,
} from './shared/account.ts';
export { adminLimits, adminPickProblem, adminWithDetail } from './shared/admin/common.ts';
export type {
  AdminFact as AdminFactJs,
  AdminLimits as AdminLimitsJs,
  AdminOutcome as AdminOutcomeJs,
  AdminPill as AdminPillJs,
} from './shared/admin/common.ts';
export {
  accountActionBody,
  addressReady,
  adminUserPath,
  decodeAdminUser,
  decodeAdminUsers,
  decodeAppSettings,
  decodeVersions,
  defaultTimeOut,
  inviteForm,
  ownLimitForm,
  reasonProblem,
  sessionLimitBody,
  settingsForm,
  timeOutChoices,
  userEmailBody,
  userInviteBody,
  usersSubtitle,
  versionLines,
} from './shared/admin/users.ts';
export type {
  AdminUser as AdminUserJs,
  AppSettings as AppSettingsJs,
  InviteForm as InviteFormJs,
  LimitForm as LimitFormJs,
  SettingsForm as SettingsFormJs,
  Versions as VersionsJs,
} from './shared/admin/users.ts';
export {
  adminUploadPillColor,
  adminUploadPillTip,
  apworldParts,
  apworldRemovalBody,
  apworldUploadBody,
  decodeApworldResult,
  decodeApworldResults,
  decodeArchipelagoInfo,
  releaseView,
} from './shared/admin/apworlds.ts';
export type {
  ApworldChip as ApworldChipJs,
  ApworldResult as ApworldResultJs,
  ArchipelagoInfo as ArchipelagoInfoJs,
  OtherApworld as OtherApworldJs,
  ReleasePill as ReleasePillJs,
  ReleaseView as ReleaseViewJs,
} from './shared/admin/apworlds.ts';
export {
  decodeGameIconList,
  decodeTrackerPackList,
  decodeTrackerPackResult,
  gameIconOutcome,
  gameIconRemovalBody,
  gameIconRemoved,
  gameIconUploadBody,
  trackerPackPath,
  trackerPackUploadBody,
} from './shared/admin/packs.ts';
export type {
  GameIconList as GameIconListJs,
  GameIconRow as GameIconRowJs,
  PackCard as PackCardJs,
  PackLine as PackLineJs,
  TrackerPack as TrackerPackJs,
  TrackerPackList as TrackerPackListJs,
  TrackerPackResult as TrackerPackResultJs,
} from './shared/admin/packs.ts';

// A session's dashboard and the Watch page, their long lists, the watchers' card and the spoiler log: the app's own too
export { decodeSummary } from './shared/dashboard/summary.ts';
export type { Summary as SummaryJs } from './shared/dashboard/summary.ts';
export type { Fact as FactJs, Part as PartJs, Pill as PillJs } from './shared/dashboard/parts.ts';
export type { Bars as BarsJs } from './shared/dashboard/progress.ts';
export { gridColumns, masonry, masonryColumns, statTiles } from './shared/dashboard/overview.ts';
export type { Tile as TileJs } from './shared/dashboard/overview.ts';
export { peopleCards, personPanel } from './shared/dashboard/people.ts';
export type {
  Lock as LockJs,
  PersonCard as PersonCardJs,
  PersonPanel as PersonPanelJs,
  PersonWorld as PersonWorldJs,
  WorldRow as WorldRowJs,
} from './shared/dashboard/people.ts';
export {
  availableByBody,
  decodeCheckRange,
  decodePlayerDetail,
  decodeReceivedItemRange,
  decodeSentItemRange,
  playerPanel,
} from './shared/dashboard/player.ts';
export type {
  Connection as ConnectionJs,
  Item as ItemJs,
  PlayerDetail as PlayerDetailJs,
  PlayerPanel as PlayerPanelJs,
} from './shared/dashboard/player.ts';
export { hintRows, hintStates, hintWorlds } from './shared/dashboard/hints.ts';
export type { HintRow as HintRowJs, OpenHint as OpenHintJs } from './shared/dashboard/hints.ts';
export { decodeEventRange, feedKinds, feedLine, liveEvents } from './shared/dashboard/feed.ts';
export type { FeedEvent as FeedEventJs, FeedLine as FeedLineJs } from './shared/dashboard/feed.ts';
export { dashboardNotices, finishBanner, finishPath, heroConnecting, heroSummary } from './shared/dashboard/header.ts';
export type {
  FinishBanner as FinishBannerJs,
  HeroPill as HeroPillJs,
  HeroSummary as HeroSummaryJs,
} from './shared/dashboard/header.ts';
export {
  dashboardLayout,
  feedAtSetting,
  feedDocked,
  feedPosition,
  feedPositions,
  floatingFeedOn,
  floatingPlace,
} from './shared/dashboard/layout.ts';
export type {
  DashboardLayout as DashboardLayoutJs,
  FloatingPlace as FloatingPlaceJs,
} from './shared/dashboard/layout.ts';
export {
  bridgeTip,
  bridgeView,
  connectionCard,
  decodeBridgeDownloads,
  decodeBridgeKey,
  decodeConnection,
  decodeSlotFiles,
} from './shared/dashboard/connection.ts';
export type {
  BridgeDownloads as BridgeDownloadsJs,
  BridgeRow as BridgeRowJs,
  BridgeView as BridgeViewJs,
  ConnectionCard as ConnectionCardJs,
  ConnectionSlot as ConnectionSlotJs,
  Link as LinkJs,
  NewBridgeKey as NewBridgeKeyJs,
  SessionConnection as SessionConnectionJs,
  SlotFile as SlotFileJs,
  SlotFiles as SlotFilesJs,
  TipPart as TipPartJs,
} from './shared/dashboard/connection.ts';
export {
  decodeShareLink,
  decodeWatcherChoices,
  decodeWatchers,
  shareLinkUnknown,
  shareLinkUrl,
  watcherAdd,
  watcherAdded,
  watcherPath,
  watcherRoleTip,
  watchersPath,
  watchersSubtitle,
} from './shared/dashboard/watchers.ts';
export type {
  ShareLink as ShareLinkJs,
  Watcher as WatcherJs,
  WatcherAdd as WatcherAddJs,
  WatcherChoices as WatcherChoicesJs,
  Watchers as WatchersJs,
} from './shared/dashboard/watchers.ts';
export { WindowedList as WindowedListJs } from './shared/windowed.ts';
export type { RangeRequest as RangeRequestJs } from './shared/windowed.ts';
export {
  decodeSpoiler,
  decodeSpoilerFindings,
  decodeSpoilerLines,
  decodeSpoilerPaths,
  decodeSpoilerPlacements,
  decodeSpoilerSettings,
  firstFindingFrom,
  panelSpoilerHash,
  spoilerBack,
  spoilerFindings,
  spoilerHash,
  spoilerLimits,
  spoilerLinesPath,
  spoilerListPath,
  spoilerOpen,
  spoilerPath,
  spoilerSearchCount,
  spoilerSearchPath,
  spoilerSettingsPath,
  spoilerSlotFilters,
  spoilerSubtitleLine,
  stepFinding,
} from './shared/spoiler.ts';
export type {
  Playthrough as PlaythroughJs,
  SearchCount as SearchCountJs,
  ShownSphere as ShownSphereJs,
  SpherePill as SpherePillJs,
  Spoiler as SpoilerJs,
  SpoilerFindings as SpoilerFindingsJs,
  SpoilerLimits as SpoilerLimitsJs,
  SpoilerOption as SpoilerOptionJs,
  SpoilerPath as SpoilerPathJs,
  SpoilerSection as SpoilerSectionJs,
  SpoilerSettings as SpoilerSettingsJs,
  SpoilerSlot as SpoilerSlotJs,
  SpoilerStep as SpoilerStepJs,
  SpoilerTab as SpoilerTabJs,
} from './shared/spoiler.ts';

// What still comes from the library takes a summary, a slot's detail, the files and the accounts to choose from as its
// own: read by it again (once)

function theirs<Ours extends object, Theirs>(read: (ours: Ours) => Theirs | null | undefined): (ours: Ours) => Theirs {
  const had = new WeakMap<Ours, Theirs>();
  return (ours) => {
    let it = had.get(ours);
    if (it === undefined) {
      it = read(ours)!;
      had.set(ours, it);
    }
    return it;
  };
}
const theirSummary = theirs((summary: Summary) => shared.decodeSummary(JSON.stringify(summary.data)));
const theirDetail = theirs((detail: PlayerDetail) => shared.decodePlayerDetail(JSON.stringify(detail.data)));
const theirChoices = theirs((choices: WatcherChoices) =>
  shared.decodeWatcherChoices(JSON.stringify(choices.options.map(({ value, label }) => ({ id: value, name: label })))),
);
const theirFiles = theirs((files: SlotFiles) => shared.decodeSlotFiles(JSON.stringify({ files: files.files })));

type Rest<F, N extends unknown[]> = F extends (...args: [...N, ...infer R]) => unknown ? R : never;

export function worldMap(detail: PlayerDetail, t: Texts) {
  return shared.worldMap(theirDetail(detail), t);
}
export function packView(detail: PlayerDetail, ...rest: Rest<typeof shared.packView, [shared.PlayerDetailJs]>) {
  return shared.packView(theirDetail(detail), ...rest);
}
export function logicMismatchWarning(t: Texts, summary: Summary | null) {
  return shared.logicMismatchWarning(t, summary && theirSummary(summary));
}
export function patchFiles(t: Texts, id: string, files: SlotFiles) {
  return shared.patchFiles(t, id, theirFiles(files));
}
export function patchFilesSubtitle(t: Texts, files: SlotFiles | null) {
  return shared.patchFilesSubtitle(t, files && theirFiles(files));
}
/** `GET /api/sessions/{id}/people`: everyone with a part in the session. */
export interface ManagePeopleJs extends Omit<shared.ManagePeopleJs, 'panel'> {
  panel(t: Texts, personId: string, summary: Summary | null, now: number): PartPanelJs | null;
}
export type PartSlotJs = Omit<shared.PartSlotJs, 'pills'> & { pills: Pill[] };
export type PartPanelJs = Omit<shared.PartPanelJs, 'slots'> & { slots: PartSlotJs[] };
export function decodeManagePeople(json: string): ManagePeopleJs | null {
  const people = shared.decodeManagePeople(json);
  if (!people) return null;
  const panel = people.panel.bind(people);
  return Object.assign(people, {
    panel: (t: Texts, personId: string, summary: Summary | null, now: number) =>
      panel(t, personId, summary && theirSummary(summary), now) as PartPanelJs | null,
  });
}
export function personAdded(
  t: Texts,
  choices: WatcherChoices | null,
  ...rest: Rest<typeof shared.personAdded, [shared.TextsJs, shared.WatcherChoicesJs | null]>
) {
  return shared.personAdded(t, choices && theirChoices(choices), ...rest);
}
export function blockedSlots(summary: Summary) {
  return shared.blockedSlots(theirSummary(summary));
}
export function blockedLogicRunning(summary: Summary) {
  return shared.blockedLogicRunning(theirSummary(summary));
}

// A slot's maps in its panel (Maps.kt): the pack's maps and its logic decoded by the library, the views, the colours,
// the frame's zoom, the generated map's layout and the item grid worked out there; the maps only draw it
export {
  decodePackLogic,
  decodePackMap,
  fitView,
  FrameViewJs,
  followMap,
  generatedLine,
  gridShown,
  itemFitScale,
  itemGridMeasures,
  itemGridWith,
  itemsLine,
  keepInFrame,
  keptLogic,
  keptUntil,
  leastZoom,
  logicAsked,
  logicPollMs,
  mapChoiceSettings,
  mapChoices,
  mapClick,
  mapFilters,
  mapInspectColour,
  mapSizeLarger,
  mapSizeSmaller,
  mapViews,
  mostZoom,
  notePlace,
  packMeasures,
  panBy,
  panelFrameHeight,
  squareDark,
  squareLight,
  stripFit,
  viewTabsNarrow,
  wheelZoom,
  worldMeasures,
  zoomAt,
  zoomIn,
  zoomOut,
} from '@randogeddon/shared';

export type {
  CellJs,
  CheckLineJs,
  GridCellJs,
  ItemNodeJs,
  ItemNoteJs,
  ItemRectJs,
  ItemStatesJs,
  LayerJs,
  LegendItemJs,
  MapChoicesJs,
  PackLogicJs,
  PackMapJs,
  PackMapViewJs,
  PackItemsJs,
  PackViewJs,
  PaintJs,
  PlaceJs,
  PlaceNoteJs,
  PlacedNodeJs,
  SettingJs,
  SpriteJs,
  SquarePartJs,
  StripFitJs,
  ViewTabJs,
  WorldMapJs,
  WorldNodeJs,
  WorldNoteJs,
} from '@randogeddon/shared';

// The Session-Management panel, read-only (0.25.7): Manage.kt
export {
  adminSessionDetails,
  decodeAdminOverview,
  decodeAdminSession,
  decodeGameServerState,
  decodeLogicState,
  decodeMinecraft,
  decodeSpoilerRun,
  emptyLog,
  emptyMinecraftLogs,
  logMarks,
  managePage,
  managePath,
  managePeopleSubtitle,
  overviewServer,
  panelLimits,
  serverView,
} from '@randogeddon/shared';

export type {
  AdminOverviewJs,
  AdminSessionJs,
  GameServerStateJs,
  LabelledJs,
  LogicStateJs,
  LogJs,
  LogLineJs,
  ManageEntryJs,
  ManagePersonJs,
  MinecraftJs,
  MinecraftLogsJs,
  MinecraftRowJs,
  NamedJs,
  PanelLimitsJs,
  PatchFileJs,
  ServerViewJs,
  SlotPlanJs,
  SlotPlayerJs,
  SpoilerRunJs,
  StateLineJs,
} from '@randogeddon/shared';

// The Session-Management panel's actions (0.25.8): Manage.kt's, worked out by shared's web/manage/Actions.kt
export {
  commandBody,
  decodeUserRef,
  decodeUserRefs,
  givenRoles,
  inviteBody,
  keepBody,
  keepRunningBody,
  keepRunningPath,
  personAdd,
  personPath,
  playerPicker,
  roleBody,
  serverControls,
  serverQuestion,
  slotBody,
  slotLosesQuestion,
  slotPath,
  spoilerQuestion,
} from '@randogeddon/shared';

export type {
  KeepChoiceJs,
  MinecraftButtonJs,
  PartChoicesJs,
  PartRoleJs,
  PersonAddJs,
  PickerJs,
  QuestionJs,
  RoleChoiceJs,
  ServerControlsJs,
  SessionControlsJs,
  SlotChipJs,
  SlotEditJs,
  UserRefJs,
} from '@randogeddon/shared';

// The cheats and the Blocked check (0.25.8)
export {
  blockedDetailPath,
  blockedItemPath,
  blockedItemsPath,
  blockedLimits,
  blockedMinutes,
  blockedPath,
  blockedReleaseOutcome,
  blockedReleaseQuestion,
  cheatForm,
  cheatFormView,
  cheatLimits,
  cheatLog,
  cheatNamesPath,
  cheatPath,
  cheatSend,
  cheatServerKey,
  decodeBlockedItems,
  decodeBlockedReply,
  decodeCheatNames,
  decodeCheatView,
  decodeOpenChecks,
  pictureMeasures,
  PictureViewJs,
  releaseParts,
} from '@randogeddon/shared';
export type {
  BlockedAnswerJs,
  BlockedLimitsJs,
  BlockedLineJs,
  BlockedPartJs,
  BlockedPictureJs,
  BlockedReplyJs,
  BlockedSlotJs,
  CheatFormJs,
  CheatFormViewJs,
  CheatLimitsJs,
  CheatLogLineJs,
  CheatNamesJs,
  CheatSendJs,
  CheatViewJs,
  PickRowJs,
  PictureBoxJs,
  PictureCheckJs,
  PictureItemJs,
  PictureMeasuresJs,
  PicturePanelJs,
  PicturePathsJs,
  PictureSpotJs,
  PictureStartJs,
  PictureTextJs,
  PictureWayJs,
  PictureWordsJs,
  ReleaseOutcomeJs,
  ReleasePartJs,
} from '@randogeddon/shared';

// A new session's page (0.25.9): NewSession.kt, worked out by shared's web/manage/newsession/
export {
  createdLines,
  creationLogFile,
  creationLogPath,
  creationPath,
  decodeCreation,
  generationLog,
  generationView,
  hostedQuestion,
  idCheckPath,
  newInviteBody,
  newPage,
  newSessionForm,
  newSessionHead,
  newSessionLimits,
  newSessionView,
  pickProblem,
  quietSince,
  refusal,
  removeQuestion,
  seedBody,
  seedPath,
  sessionIdChosen,
  sessionIdProblem,
  sessionIdTyped,
  withGenerationPart,
  yamlsTooLarge,
} from '@randogeddon/shared';
export type {
  CheckViewJs,
  CreationJs,
  GenerationPartJs,
  GenerationViewJs,
  InspectedJs,
  KeyChoiceJs,
  LockSwitchViewJs,
  MeaningJs,
  NewSessionFormJs,
  NewSessionHeadJs,
  NewSessionLimitsJs,
  NewSessionViewJs,
  NumberViewJs,
  OpenBarViewJs,
  ProgressJs,
  RefusalJs,
  SeedViewJs,
  SelectViewJs,
  SlotRowJs,
  StepJs,
  SyncChoiceJs,
  YamlChipJs,
} from '@randogeddon/shared';

