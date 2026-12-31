// Where the dashboard's parts get a slot's detail and the long lists: a share link's repository (watch/) or a session's
// for the logged-in user (session/).
import type { PackLogicJs, PackMapJs, PlayerDetailJs } from '#lib/shared.ts';

/**
 * The game's maps of a slot from its tracker pack: found, none (its game has no pack in use: not asked again), or
 * failed (asked again while the map is shown).
 */
export type PackAnswer = { kind: 'found'; map: PackMapJs } | { kind: 'none' } | { kind: 'failed' };

export interface SessionSource {
  /** [slot]'s detail; `null`: not had (asked again with the next change). */
  player(slot: number): Promise<PlayerDetailJs | null>;

  /**
   * A range of a long list under the session's path ([path]: a range route with its own query), the rows from
   * [from], at most [count], [q] searched for, decoded by [decode]; `null`: it failed.
   */
  range<T>(
    path: string,
    from: number,
    count: number,
    q: string,
    decode: (json: string) => T | null | undefined,
  ): Promise<T | null>;

  /** The finished session's replay, as the server says it; `null`: it failed. */
  replay(): Promise<string | null>;

  /**
   * Sets which logic counts [slot]'s available checks (`PACK` or `OURS`) for everyone who sees it: whether the server
   * took it. Absent where nobody may (a share link).
   */
  availableBy?(slot: number, by: string): Promise<boolean>;

  /** [slot]'s maps from its game's tracker pack. Absent where there are none (a share link: the generated map). */
  pack?(slot: number): Promise<PackAnswer>;

  /**
   * The pack's own logic for [slot] now, with its item grid's states where [items]; `null`: none (no pack, or it
   * failed). Absent with [pack].
   */
  packLogic?(slot: number, items: boolean): Promise<PackLogicJs | null>;
}
