// A session's slots in the panel: who plays them, open to all or hosted; their editor and the player picker
import { contains } from '../any-case.ts';
import { hue } from '../colours.ts';
import { body, decode, list } from '../json.ts';
import { emailReady, normalized } from '../names.ts';
import { type UserRef, userRef } from '../option.ts';
import { dotSegment, pathSegment } from '../requests.ts';
import type { Texts } from '../texts/index.ts';
import { managePath, type Question, question } from './common.ts';
import type { SlotPlanData } from './models.ts';

/** A slot as its section shows it: its players' chips (none where it is open to all). */
export interface SlotPlan {
  name: string;
  players: { text: string; hue: string }[];
  open: boolean;
  hosted: boolean;
  line: string | null;
  /** As saved: who plays it, its Minecraft server here. */
  userIds: string[];
  direct: boolean;
  /** The same while the slot is saved the same: its editor starts again with another. */
  key: string;
}

export function slotPlan(t: Texts, world: SlotPlanData, people: UserRef[]): SlotPlan {
  const { name, open, hosted, userIds, direct } = world;
  const player = (id: string) => {
    const user = people.find((one) => one.id === id);
    const label = user?.label ?? id;
    return { text: user?.invited ? t.sessionAdmin.invitedName(label) : label, hue: hue(label) };
  };
  return {
    name,
    players: open ? [] : userIds.map(player),
    open,
    hosted,
    line: playedLine(t, open, hosted),
    userIds,
    direct,
    key: JSON.stringify(world),
  };
}

/** Who plays an open or hosted slot; `null`: its players. */
export function playedLine({ sessionAdmin: s }: Texts, open: boolean, hosted: boolean): string | null {
  if (open) return hosted ? s.openHostedLine : s.openLine;
  return hosted ? s.hostedPlayersLine : null;
}

/** A player's chip in an editor: its text (an invited one so marked), its ×'s name. */
export interface SlotChip {
  id: string;
  text: string;
  remove: string;
  hue: string;
}

/** The chips of a slot's players, who else can be picked of `people`, and the picker's word. */
export function slotPlayers({ sessionAdmin: s }: Texts, ids: string[], people: UserRef[]) {
  const chip = (id: string): SlotChip => {
    // An account not known here was invited, too
    const { label, invited } = people.find((one) => one.id === id) ?? { label: id, invited: true };
    return { id, text: invited ? s.invitedName(label) : label, remove: s.removeItem(label), hue: hue(label) };
  };
  return {
    chips: ids.map(chip),
    choices: people.filter(({ id }) => !ids.includes(id)),
    placeholder: ids.length === 0 ? s.addPlayer : s.addAnother,
  };
}

/** A slot's editor as changed here. */
export interface SlotEdit {
  changed: boolean;
  /** Someone loses the slot by it: asked first. */
  loses: boolean;
  line: string | null;
  chips: SlotChip[];
  choices: UserRef[];
  placeholder: string;
  /** `false`: a request can't name it. */
  pathSafe: boolean;
}

export function slotEdit(t: Texts, world: SlotPlanData, ids: string[], open: boolean, people: UserRef[]): SlotEdit {
  const goes = world.userIds.some((id) => !ids.includes(id));
  const comes = ids.some((id) => !world.userIds.includes(id));
  return {
    changed: open !== world.open || goes || comes,
    loses: !open && (world.open || goes),
    line: playedLine(t, open, world.hosted),
    ...slotPlayers(t, ids, people),
    pathSafe: !dotSegment(world.name),
  };
}

export function hostedQuestions({ sessionAdmin: s }: Texts, { direct }: SlotPlanData): Question[] {
  return [
    question(s.hostedOnQuestion, s.yesHosted),
    question(s.hostedOffQuestion(direct), s.yesNotHosted),
    question(s.hostedOffSure, s.yesNotHosted),
  ];
}

/** Before a slot is saved that someone loses. */
export function slotLosesQuestion({ sessionAdmin: s }: Texts): Question {
  return question(s.slotLosesQuestion, s.slotLosesYes);
}

/** `POST`: who plays the slot, open to all, hosted. */
export function slotPath(id: string, slot: string): string {
  return managePath(id, `manage/slots/${pathSegment(slot)}`);
}

/** `hosted` `null`: as it is. */
export function slotBody(ids: string[], open: boolean, hosted: boolean | null): string {
  return body({ userIds: open ? [] : ids, open, hosted });
}

/** `POST …/invite`: an address invited to play. */
export function inviteBody(email: string): string {
  return body({ email: email.trim() });
}

/** The account invited. */
export function decodeUserRef(json: string): UserRef | null {
  return decode(userRef, json);
}

export function decodeUserRefs(json: string): UserRef[] | null {
  return decode(list(userRef), json);
}

/** How many accounts the picker lists at most: its search finds the others. */
const PICKER_MOST = 200;

/** The accounts whose name has `query`; none does, and it is an address: its invitation (`invite`). */
export function playerPicker(choices: UserRef[], query: string): { rows: UserRef[]; invite: string | null } {
  const rows = choices.filter(({ label }) => contains(label, query.trim())).slice(0, PICKER_MOST);
  const address = normalized(query);
  return { rows, invite: rows.length === 0 && emailReady(address) ? address : null };
}
