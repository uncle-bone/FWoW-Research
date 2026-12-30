import { GAME_VERSIONS } from '../analysis/gameVersion';

export const CATEGORIES = {
  classes: { label: 'Classes & Specs', icon: 'ability_dualwield' },
  bosses: { label: 'Boss Mechanics', icon: 'inv_misc_bone_skull_01' },
  items: { label: 'Items & Consumables', icon: 'inv_potion_54' },
  shared: { label: 'Shared Rules', icon: 'inv_misc_book_09' },
} as const;

export type Category = keyof typeof CATEGORIES;
export interface ReferenceRoute {
  category: Category;
  entry?: string;
  detail?: string;
  version: string;
  rule?: string;
}
export interface Source { name: string; url: string }
/** Items shown as icons, by in-game name. */
export interface ItemList {
  label?: string;
  names: readonly string[];
  /** The same items with their numbers, when the names alone do not find them. */
  items?: readonly { id: number; name: string; icon: string; /** Shown next to the icon, one item per line. */ effect?: string }[];
  note?: string;
}
/** A line that opens another page of the reference, with a picture before it. No path: just a line. */
export interface PageLink { label: string; path?: string; note?: string; icon?: string; src?: string }
export interface Rule {
  id: string;
  title: string;
  /**
   * What the row says: paragraphs with an empty line between them, and lists of lines that start with "- ".
   * With `items` or `links`, only search and problem reports use it.
   * A page of the reference is always linked: [Elixir groups](items/elixir-groups).
   * A spell is an icon: [Holy Shock](spell/20930). linkSpells in spells.ts writes those.
   */
  text: string;
  /** Shown above `items`, when the row has both words and a list. */
  intro?: string;
  items?: readonly ItemList[];
  links?: readonly PageLink[];
  /** The spell the row is about, shown as an icon before its title. */
  spell?: { id: number; name: string };
  sources: readonly Source[];
  version?: string;
}
export interface ReferenceEntry {
  id: string;
  title: string;
  subtitle: string;
  icon: string;
  itemID?: number;
  group: string;
  rules: readonly Rule[];
}

export const LATEST_VERSION = GAME_VERSIONS[GAME_VERSIONS.length - 1]!.id;

export function parseReference(hash: string): ReferenceRoute {
  const [path = '', search] = hash.replace(/^#\/?/, '').split('?', 2);
  const [, category, entry, detail] = path.split('/');
  const params = new URLSearchParams(search);
  const version = GAME_VERSIONS.find((item) => item.id === params.get('version'))?.id ?? LATEST_VERSION;
  return { category: category && Object.hasOwn(CATEGORIES, category) ? category as Category : 'bosses',
    entry, detail, version, rule: params.get('rule') ?? undefined };
}

export function referenceHref({ category, entry, detail, version, rule }: ReferenceRoute, pinVersion = false): string {
  const path = ['reference', category, entry, entry && detail].filter(Boolean).join('/');
  const search = new URLSearchParams();
  if (pinVersion || version !== LATEST_VERSION || rule) search.set('version', version);
  if (rule) search.set('rule', rule);
  const query = search.toString();
  return '#/' + path + (query ? '?' + query : '');
}

/** Splits a rule's text at its links: text, then label and path in turns. */
export const splitLinks = (text: string) => text.split(/\[([^\]]+)\]\(([a-z0-9/-]+)\)/);
/** A rule's text without the link paths, for search and problem reports. */
export const plainText = (text: string) => text.replace(/\[([^\]]+)\]\([a-z0-9/-]+\)/g, '$1');

/** A length of time in words: "2 hours", "30 minutes", "1.5 seconds". */
export function timeText(ms: number): string {
  const [amount, unit] = ms % 3_600_000 === 0 ? [ms / 3_600_000, 'hour'] : ms % 60_000 === 0 ? [ms / 60_000, 'minute'] : [ms / 1000, 'second'];
  return `${amount} ${unit}${amount === 1 ? '' : 's'}`;
}
export const slug = (name: string) => name.toLowerCase().replace(/['’]/g, '').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');

export const projectSource = (path: string, name = 'AnalyzeForever rule'): Source => ({
  name, url: 'https://github.com/aronbodogai/AnalyzeForever/blob/main/' + path,
});

export const DECISIONS = projectSource('docs/DECISIONS.md', 'AnalyzeForever decisions');
export const WCL: Source = { name: 'Warcraft Logs', url: 'https://www.warcraftlogs.com/' };
export const MARKET: Source = { name: 'Umbral Market', url: 'https://umbralmarket.com/forever' };
export const PREP_GUIDE: Source = { name: 'Wowhead', url: 'https://www.wowhead.com/forever/guide/consumables-elixirs-stacking-overview-guide' };

export const wowheadItem = (id: number): Source => ({ name: 'Wowhead', url: 'https://www.wowhead.com/forever/item=' + id });
export const findText = (values: string[], query: string) =>
  query.trim().toLowerCase().split(/\s+/).every((part) => values.join(' ').toLowerCase().includes(part));

