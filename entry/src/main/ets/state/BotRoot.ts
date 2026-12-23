// The Bot page that stands under every other page beside the list in a wide window. A phone has
// none: there a Bot's page is one more page on the stack. A page may only stand here when it was
// opened as the root itself, or closing the chat above it would uncover a page nobody opened.

export interface BotRoot {
  hostId: string;
  botId: string;
}

export const NO_BOT_ROOT: BotRoot = { hostId: '', botId: '' };

export function hasBotRoot(root: BotRoot): boolean {
  return root.botId.length > 0;
}

/** After a Bot's own page was asked for. */
export function botRootAfterPage(split: boolean, hostId: string, botId: string): BotRoot {
  return split ? { hostId, botId } : NO_BOT_ROOT;
}

/** After a Bot's chat was opened: its own page stays under it, another Bot's does not. */
export function botRootAfterChat(root: BotRoot, split: boolean, hostId: string, botId: string): BotRoot {
  return split && root.hostId === hostId && root.botId === botId ? root : NO_BOT_ROOT;
}

/** After a Bot was deleted. */
export function botRootAfterDelete(root: BotRoot, hostId: string, botId: string): BotRoot {
  return root.hostId === hostId && root.botId === botId ? NO_BOT_ROOT : root;
}
