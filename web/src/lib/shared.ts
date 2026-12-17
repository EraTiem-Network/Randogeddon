// What the app takes from `@randogeddon/shared` (:shared compiled to JavaScript by the Gradle module shared-js): the
// one place for texts, themes and their logic. Read here, in one place, into the shapes the app uses, so a change of
// the library's shape is a change of this file only.
import * as shared from '@randogeddon/shared';
import type { ThemeMode } from './theme-head.ts';

/** A language Randogeddon speaks (Language.kt). */
export type Lang = 'en' | 'de';

/** A theme as the pickers show it. */
export interface ThemeInfo {
  /** Its code: its id in themes.css and in `ap-theme`. */
  id: string;
  /** Its name in English and in German. */
  name: Record<Lang, string>;
  /** Its font's family (`null`: the original's). */
  family: string | null;
  /** A display font (a pixel font): headings only, unless the account says otherwise. */
  display: boolean;
  /** How large its font is drawn against the original at the same size. */
  scale: number;
}

// The library as this file reads it: loosely, every field checked where it is used
type Loose = Record<string, unknown>;
const lib = shared as unknown as Loose;

function call(name: string, ...args: unknown[]): unknown {
  const fn = lib[name];
  if (typeof fn !== 'function') throw new Error(`@randogeddon/shared has no ${name}()`);
  return (fn as (...a: unknown[]) => unknown)(...args);
}

function text(value: unknown): string | null {
  return typeof value === 'string' ? value : null;
}

/** Shared's version: the app's (Kotlin exports a top-level property of an ES module as an object with `get()`). */
export const version: string = (() => {
  const v = lib.version as unknown;
  if (typeof v === 'string') return v;
  const get = (v as { get?: unknown } | undefined)?.get;
  return typeof get === 'function' ? (text(get.call(v)) ?? '') : '';
})();

/** Every theme, in the order they are offered in (Theme.kt's). */
export function themes(): ThemeInfo[] {
  const list = call('themes');
  return Array.from(list as ArrayLike<Loose>, (theme) => {
    const names = (theme.name ?? theme.names ?? {}) as Loose;
    const id = text(theme.id) ?? text(theme.code) ?? '';
    return {
      id,
      name: {
        en: text(theme.nameEn) ?? text(names.en) ?? id,
        de: text(theme.nameDe) ?? text(names.de) ?? id,
      },
      family: text(theme.fontFamily) ?? text(theme.family) ?? null,
      display: theme.fontDisplay === true || theme.display === true,
      scale: typeof theme.fontScale === 'number' ? theme.fontScale : typeof theme.scale === 'number' ? theme.scale : 1,
    };
  });
}

/** The next mode for the mode button: light, dark, automatic, light, … */
export function nextMode(mode: ThemeMode): ThemeMode {
  const next = call('nextMode', mode);
  return next === 'light' || next === 'dark' || next === 'auto' ? next : 'auto';
}

/**
 * The texts the app shows, in [lang]: Texts.kt's groups and members by their names (`t.account.modeLabel`,
 * `t.account.mode('dark')`), with the language's numbers and times (`t.number(n)`, `t.clock(ms)`). The library's own
 * type (TextsJs.kt): a text the Kotlin side doesn't export yet doesn't compile here.
 */
export type Texts = shared.TextsJs;

export function texts(lang: Lang): Texts {
  return shared.texts(lang);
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
  pathSegment,
  peopleCards,
  personPanel,
  playerPanel,
  rangePath,
  retryDelay,
  statTiles,
  watchToken,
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
  OptionJs,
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

// The login, the top card, the sessions' page and *Your account* (App.kt): the server's answers decoded and the
// requests' bodies encoded by the library, the routes read by shared's Router, and what the pages show worked out
// there
export {
  accountMaxLength,
  autoDeleteBody,
  autoDeleteChoices,
  codeBody,
  dashboardHash,
  decodeAccount,
  decodeBridgeKeys,
  decodeConfirmedEmail,
  decodeForgotHint,
  decodeInvitation,
  decodeLoginOptions,
  decodeLoginStep,
  decodeMe,
  decodeRecoveryCodes,
  decodeResetName,
  decodeSessions,
  decodeTotpSetup,
  defaultTheme,
  deletionLine,
  emailBody,
  emailReady,
  errorText,
  fontBody,
  fontChoices,
  fontScopeOffered,
  forgotBody,
  forgotSendBody,
  forgottenSettings,
  hero,
  homeTarget,
  knownSession,
  languageBody,
  languageChoices,
  languages,
  linkBody,
  loginBody,
  loginEnded,
  loginLink,
  loginProblemLink,
  nameBody,
  nameMaxLength,
  nameMinLength,
  nameProblem,
  nameReady,
  panelHash,
  panelTarget,
  parseRoute,
  passwordChangeBody,
  passwordMinLength,
  passwordRefused,
  pendingBody,
  pickerColumns,
  resetBody,
  serverMessage,
  sessionGroups,
  signupBody,
  signupDeleteChoices,
  themeBody,
  themeGroups,
  themeSwatch,
  timeZoneBody,
  timeZoneToTell,
  toSessions,
  tokenBody,
} from '@randogeddon/shared';

export type {
  AccountJs,
  BridgeKeyJs,
  HeroJs,
  InvitationJs,
  LoginOptionsJs,
  LoginStepJs,
  MeJs,
  RouteJs,
  SessionCardJs,
  SessionEntryJs,
  SessionGroupJs,
  SwatchJs,
  SwitchOptionJs,
  ThemeGroupJs,
  TotpSetupJs,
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
  floatingFeedOn,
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
  hue,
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
  blockedTexts,
  cheatForm,
  cheatFormView,
  cheatLimits,
  cheatLog,
  cheatNamesPath,
  cheatPath,
  cheatSend,
  cheatServerKey,
  cheatTexts,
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
  BlockedTextsJs,
  CheatFormJs,
  CheatFormViewJs,
  CheatLimitsJs,
  CheatLogLineJs,
  CheatNamesJs,
  CheatSendJs,
  CheatTextsJs,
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
  newSessionTexts,
  newSessionTips,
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
  NewSessionTextsJs,
  NewSessionTipsJs,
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

// The Administrators' sections (0.25.9)
export {
  accountActionBody,
  addressReady,
  adminErrorDetail,
  adminLimits,
  adminPickProblem,
  adminTexts,
  adminUploadPillColor,
  adminUploadPillTip,
  adminUserPath,
  adminWithDetail,
  apworldParts,
  apworldRemovalBody,
  apworldUploadBody,
  compactSize,
  decodeAdminUser,
  decodeAdminUsers,
  decodeAppSettings,
  decodeApworldResult,
  decodeApworldResults,
  decodeArchipelagoInfo,
  decodeGameIconList,
  decodeTrackerPackList,
  decodeTrackerPackResult,
  decodeVersions,
  defaultTimeOut,
  gameIconOutcome,
  gameIconRemovalBody,
  gameIconRemoved,
  gameIconUploadBody,
  inviteForm,
  ownLimitForm,
  reasonProblem,
  releaseView,
  sessionLimitBody,
  settingsForm,
  timeOutChoices,
  trackerPackPath,
  trackerPackUploadBody,
  userEmailBody,
  userInviteBody,
  usersSubtitle,
  versionLines,
} from '@randogeddon/shared';
export type {
  AdminFactJs,
  AdminLimitsJs,
  AdminOutcomeJs,
  AdminPillJs,
  AdminTextsJs,
  AdminTipsJs,
  AdminUserJs,
  AppSettingsJs,
  ApworldChipJs,
  ApworldResultJs,
  ApworldTextsJs,
  ArchipelagoInfoJs,
  GameIconListJs,
  GameIconRowJs,
  GameIconTextsJs,
  InviteFormJs,
  LimitFormJs,
  OtherApworldJs,
  PackCardJs,
  PackLineJs,
  ReleasePillJs,
  ReleaseViewJs,
  SettingsFormJs,
  TrackerPackJs,
  TrackerPackListJs,
  TrackerPackResultJs,
  TrackerPackTextsJs,
  UserAdminTextsJs,
  VersionsJs,
} from '@randogeddon/shared';
