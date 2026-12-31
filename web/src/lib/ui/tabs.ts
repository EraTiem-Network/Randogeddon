// The IDs that tie a tab (Tabs.svelte) to what it shows (TabPanel.svelte): `tabs` is the switch's own ID.

export const tabId = (tabs: string, value: unknown) => `${tabs}-${value}`;
export const tabPanelId = (tabs: string, value: unknown) => `${tabs}-${value}-panel`;
