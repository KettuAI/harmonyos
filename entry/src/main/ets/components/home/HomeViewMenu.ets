// What Home's list shows and how: by computer or flat, its order, what it is narrowed to, and what
// acts on many sessions at once.

import type { HomeOnly, HomeProjectSort, HostSummary } from '@kettu/kit';
import type { AppStore } from '../../state/AppStore';
import type { HomeWords } from '../../theme/HomeWords';
import { PopEntry, popSections } from '../PopMenu';
import { foldKeys, homeHosts, HomeData, idleBots } from './HomeData';
import type { HomeLinks } from './HomeLinks';
import type { HomeSheets } from './HomeSheets';

const SORTS: HomeProjectSort[] = ['custom', 'recent', 'name'];
const CHOICES: HomeOnly[] = ['all', 'waiting', 'running', 'unread'];

function sortName(sort: HomeProjectSort, words: HomeWords): string {
  return sort === 'recent' ? words.sortRecent : sort === 'name' ? words.sortName : words.sortCustomOrder;
}

function onlyName(only: HomeOnly, words: HomeWords): string {
  switch (only) {
    case 'waiting': return words.needsYou;
    case 'running': return words.running;
    case 'unread': return words.unread;
    default: return words.all;
  }
}

/** `leave` puts away the drawer the menu opened from, before a page opens. */
export function homeViewMenu(
  store: AppStore, words: HomeWords, links: HomeLinks, sheets: HomeSheets, leave: () => void,
): PopEntry[] {
  const hosts = homeHosts(store);
  const ways: PopEntry[] = store.hosts.length > 1 ? [
    PopEntry.row(words.byComputer, 'laptop', (): void => store.setHomeProjectLayout('computer'))
      .checked(store.homeProjectLayout === 'computer'),
    PopEntry.row(words.flat, 'list', (): void => store.setHomeProjectLayout('flat'))
      .checked(store.homeProjectLayout === 'flat'),
  ] : [];

  const sorts = SORTS.map((sort: HomeProjectSort): PopEntry =>
    PopEntry.row(sortName(sort, words), '', (): void => store.setHomeProjectSort(sort))
      .checked(store.homeProjectSort === sort));
  const only = CHOICES.map((choice: HomeOnly): PopEntry =>
    PopEntry.row(onlyName(choice, words), '', (): void => { store.homeOnly = choice; })
      .checked(store.homeOnly === choice));
  only.push(PopEntry.line(), PopEntry.row(words.emptyProjects, '', (): void =>
    store.setHomeShowEmptyProjects(!store.homeShowEmptyProjects)).checked(store.homeShowEmptyProjects).staying());
  const keys = foldKeys(store, new HomeData().board(store));
  const folded = keys.every((key: string): boolean => store.homeFolds[key] === false);
  const list: PopEntry[] = [
    PopEntry.further(words.sort, 'sort', sortName(store.homeProjectSort, words), sorts),
    PopEntry.further(words.onlyShow, 'filter', onlyName(store.homeOnly, words), only),
    PopEntry.row(folded ? words.expandAll : words.collapseAll, folded ? 'expand' : 'shrink',
      (): void => store.setHomeProjectFolds(keys, folded)),
  ];

  const many: PopEntry[] = [PopEntry.row(words.selectSessions, 'check-circle', (): void => {
    leave();
    sheets.selecting = true;
  })];
  const archived = (hostId: string): void => {
    leave();
    links.openArchived(hostId, null);
  };
  if (hosts.length === 1) {
    many.push(PopEntry.row(words.archivedSessions, 'archive-box', (): void => archived(hosts[0].id)));
  } else if (hosts.length > 1) {
    many.push(PopEntry.further(words.archivedSessions, 'archive-box', '', hosts.map((h: HostSummary): PopEntry =>
      PopEntry.host(h.name, h.platform, (): void => archived(h.id)))));
  }
  if (idleBots(store).length > 0) {
    many.push(PopEntry.row(words.cleanBots, 'bot', (): void => {
      leave();
      sheets.cleaningBots = true;
    }));
  }
  return popSections([ways, list, many]);
}
