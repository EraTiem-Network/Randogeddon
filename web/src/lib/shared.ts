// What the app takes from the library shared with the Kotlin server: the one place for texts, themes and their logic.
// It moves to TypeScript area by area (`shared/`, from 0.26.26 on); the rest still comes from
// `@randogeddon/shared` (:shared compiled to JavaScript by the Gradle module shared-js).
import * as shared from '@randogeddon/shared';
import { THEMES, type Theme } from './shared/codes.ts';
import type { PlayerDetail } from './shared/dashboard/player.ts';
import type { Summary } from './shared/dashboard/summary.ts';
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
  personAdded,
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

// The Session-Management panel with its actions, the cheats and a new session: the app's own as well
export { managePath, panelLimits } from './shared/manage/common.ts';
export { decodeAdminOverview, managePage, newPage, overviewServer } from './shared/manage/overview.ts';
export type { AdminOverview as AdminOverviewJs, ManageEntry as ManageEntryJs } from './shared/manage/overview.ts';
export type { GameServerState as GameServerStateJs } from './shared/manage/models.ts';
export {
  adminSessionDetails,
  decodeAdminSession,
  keepBody,
  keepRunningBody,
  keepRunningPath,
  spoilerQuestion,
} from './shared/manage/session.ts';
export type { AdminSession as AdminSessionJs } from './shared/manage/session.ts';
export {
  decodeUserRef,
  decodeUserRefs,
  inviteBody,
  inviteBody as newInviteBody,
  playerPicker,
  slotBody,
  slotLosesQuestion,
  slotPath,
} from './shared/manage/slots.ts';
export type { SlotPlan as SlotPlanJs } from './shared/manage/slots.ts';
export type { UserRef as UserRefJs } from './shared/option.ts';
export { emptyLog, emptyMinecraftLogs, logMarks } from './shared/manage/logs.ts';
export type { Log as LogJs, MinecraftLogs as MinecraftLogsJs } from './shared/manage/logs.ts';
export {
  commandBody,
  decodeGameServerState,
  serverControls,
  serverQuestion,
  serverView,
} from './shared/manage/game-server.ts';
export {
  decodeManagePeople,
  givenRoles,
  managePeopleSubtitle,
  personAdd,
  personPath,
  roleBody,
} from './shared/manage/people.ts';
export type { ManagePeople as ManagePeopleJs, PartPanel as PartPanelJs } from './shared/manage/people.ts';
export {
  decodeLogicState,
  decodeMinecraft,
  decodeSpoilerRun,
  logicMismatchWarning,
  patchFiles,
  patchFilesSubtitle,
} from './shared/manage/sections.ts';
export type {
  LogicState as LogicStateJs,
  Minecraft as MinecraftJs,
  MinecraftButton as MinecraftButtonJs,
  SpoilerRun as SpoilerRunJs,
  StateLine as StateLineJs,
} from './shared/manage/sections.ts';
export {
  cheatForm,
  cheatFormView,
  cheatLimits,
  cheatLog,
  cheatNamesPath,
  cheatPath,
  cheatSend,
  cheatServerKey,
  decodeCheatNames,
  decodeCheatView,
} from './shared/manage/cheats.ts';
export type {
  CheatForm as CheatFormJs,
  CheatFormView as CheatFormViewJs,
  CheatLogLine as CheatLogLineJs,
  CheatNames as CheatNamesJs,
  CheatView as CheatViewJs,
  PickRow as PickRowJs,
} from './shared/manage/cheats.ts';
export { adminPickProblem as pickProblem } from './shared/admin/common.ts';
export { idCheckPath, sessionIdChosen, sessionIdProblem, sessionIdTyped } from './shared/manage/session-ids.ts';
export {
  hostedQuestion,
  newSessionForm,
  newSessionLimits,
  removeQuestion,
  seedBody,
  seedPath,
  yamlsTooLarge,
} from './shared/manage/new-session.ts';
export type { NewSessionForm as NewSessionFormJs } from './shared/manage/new-session.ts';
export { newSessionHead, newSessionView } from './shared/manage/new-session-view.ts';
export type {
  NewSessionView as NewSessionViewJs,
  SlotRow as SlotRowJs,
} from './shared/manage/new-session-view.ts';
export {
  createdLines,
  creationLogFile,
  creationLogPath,
  creationPath,
  decodeCreation,
  generationLog,
  generationView,
  quietSince,
  refusal,
  withGenerationPart,
} from './shared/manage/generation.ts';
export type { Creation as CreationJs, Progress as ProgressJs } from './shared/manage/generation.ts';

// What still comes from the library takes a summary and a slot's detail as its own: read by it again (once)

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

type Rest<F, N extends unknown[]> = F extends (...args: [...N, ...infer R]) => unknown ? R : never;

export function worldMap(detail: PlayerDetail, t: Texts) {
  return shared.worldMap(theirDetail(detail), t);
}
export function packView(detail: PlayerDetail, ...rest: Rest<typeof shared.packView, [shared.PlayerDetailJs]>) {
  return shared.packView(theirDetail(detail), ...rest);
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

// The Blocked check (0.25.8)
export {
  blockedDetailPath,
  blockedItemPath,
  blockedItemsPath,
  blockedLimits,
  blockedMinutes,
  blockedPath,
  blockedReleaseOutcome,
  blockedReleaseQuestion,
  decodeBlockedItems,
  decodeBlockedReply,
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
