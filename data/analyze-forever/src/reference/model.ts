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
export interface Rule {
  id: string;
  title: string;
  text: string;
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

