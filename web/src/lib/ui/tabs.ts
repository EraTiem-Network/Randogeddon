// The IDs that tie a tab (Tabs.svelte) to what it shows (TabPanel.svelte): `tabs` is the switch's own ID.

/** The way a switch last went, by its ID: 1 to a tab further right, -1 to one further left. */
export const tabMoves = new Map<string, number>();

export const tabId = (tabs: string, value: unknown) => `${tabs}-${value}`;
export const tabPanelId = (tabs: string, value: unknown) => `${tabs}-${value}-panel`;
