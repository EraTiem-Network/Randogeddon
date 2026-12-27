// What the app takes from the library shared with the Kotlin server: the one place for texts, themes and their logic.
// It moves to TypeScript area by area (`shared/`, from 0.26.26 on); the rest still comes from
// `@randogeddon/shared` (:shared compiled to JavaScript by the Gradle module shared-js).
import * as shared from '@randogeddon/shared';
import { THEMES, type Theme } from './shared/codes.ts';
import type { Lang } from './shared/language.ts';
import type { Route } from './shared/routes.ts';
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
export { compactSize } from './shared/game-chips.ts';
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

/** The pinned feed floats over the page at `route` (the dashboard: unless the feed is hidden there). */
export function floatingFeedOn(route: Route, visible: boolean, pinned: boolean): boolean {
  return shared.floatingFeedOn(shared.parseRoute(route.hash), visible, pinned);
}

// The share link's page (Watch.kt, Windowed.kt): the summary and a slot's detail decoded by the library, and what the
// page shows worked out there; the page only draws it
export {
  decodeCheckRange,
  decodeEventRange,
  decodePlayerDetail,
  decodeReceivedItemRange,
  decodeSentItemRange,
  decodeSummary,
  feedKinds,
  feedLine,
  gridColumns,
  hintRows,
  hintStates,
  hintWorlds,
  liveEvents,
  masonry,
  masonryColumns,
  peopleCards,
  personPanel,
  playerPanel,
  statTiles,
  WindowedListJs,
} from '@randogeddon/shared';

export type {
  BarsJs,
  ConnectionJs,
  EventRangeJs,
  FactJs,
  FeedEventJs,
  FeedLineJs,
  HintRowJs,
  ItemJs,
  LockJs,
  OpenHintJs,
  PartJs,
  PersonCardJs,
  PersonPanelJs,
  PersonWorldJs,
  PillJs,
  PlayerDetailJs,
  PlayerPanelJs,
  RangeRequestJs,
  SummaryJs,
  TileJs,
  WorldRowJs,
} from '@randogeddon/shared';

// A session's dashboard for the logged-in user (Session.kt): the top card's summary, the notices and the finish
// banner, *Your connection* with Randogeddon Bridge, the feed's place and the layout, the pinned feed's place, the
// games' icons, the available-by choice
export {
  availableByBody,
  bridgeTip,
  bridgeView,
  connectionCard,
  dashboardLayout,
  dashboardNotices,
  decodeBridgeDownloads,
  decodeBridgeKey,
  decodeConnection,
  decodeGameIcons,
  decodeSlotFiles,
  feedAtSetting,
  feedDocked,
  feedPosition,
  feedPositions,
  finishBanner,
  finishPath,
  floatingPlace,
  heroConnecting,
  heroSummary,
  spoilerHash,
} from '@randogeddon/shared';

export type {
  BridgeDownloadsJs,
  BridgeRowJs,
  BridgeViewJs,
  ConnectionCardJs,
  ConnectionSlotJs,
  DashboardLayoutJs,
  FinishBannerJs,
  FloatingPlaceJs,
  GameIconsJs,
  HeroPillJs,
  HeroSummaryJs,
  LinkJs,
  NewBridgeKeyJs,
  SessionConnectionJs,
  SlotFileJs,
  SlotFilesJs,
  TipPartJs,
} from '@randogeddon/shared';

// The players' Watchers card on a session's dashboard (Watchers.kt): its watchers, adding and taking them away, the
// share link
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
} from '@randogeddon/shared';

export type {
  ShareLinkJs,
  WatcherAddJs,
  WatcherChoicesJs,
  WatcherJs,
  WatchersJs,
} from '@randogeddon/shared';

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
  packView,
  panBy,
  panelFrameHeight,
  squareDark,
  squareLight,
  stripFit,
  viewTabsNarrow,
  wheelZoom,
  worldMap,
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

// A session's spoiler log page (0.25.7): Spoiler.kt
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
} from '@randogeddon/shared';

export type {
  PlaythroughJs,
  SearchCountJs,
  ShownSphereJs,
  SpherePillJs,
  SpoilerFindingsJs,
  SpoilerJs,
  SpoilerLimitsJs,
  SpoilerLinesJs,
  SpoilerOptionJs,
  SpoilerPathJs,
  SpoilerPathsJs,
  SpoilerPlacementsJs,
  SpoilerSectionJs,
  SpoilerSettingsJs,
  SpoilerSlotJs,
  SpoilerStepJs,
  SpoilerTabJs,
} from '@randogeddon/shared';

// The Session-Management panel, read-only (0.25.7): Manage.kt
export {
  adminSessionDetails,
  decodeAdminOverview,
  decodeAdminSession,
  decodeGameServerState,
  decodeLogicState,
  decodeManagePeople,
  decodeMinecraft,
  decodeSpoilerRun,
  emptyLog,
  emptyMinecraftLogs,
  logicMismatchWarning,
  logMarks,
  managePage,
  managePath,
  managePeopleSubtitle,
  overviewServer,
  panelLimits,
  patchFiles,
  patchFilesSubtitle,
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
  ManagePeopleJs,
  ManagePersonJs,
  MinecraftJs,
  MinecraftLogsJs,
  MinecraftRowJs,
  NamedJs,
  PanelLimitsJs,
  PartPanelJs,
  PartSlotJs,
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
  personAdded,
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
  blockedLogicRunning,
  blockedMinutes,
  blockedPath,
  blockedReleaseOutcome,
  blockedReleaseQuestion,
  blockedSlots,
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

