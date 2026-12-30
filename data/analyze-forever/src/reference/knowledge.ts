/**
 * Reads a page of the knowledge base (knowledge/, see its README) into an entry of the reference.
 * Anything it cannot read is an error, so a typo in a page fails the tests instead of showing on the site.
 */
import { linkItems } from './itemLinks';
import { slug, type ItemList, type ReferenceEntry, type Rule, type Source } from './model';
import { linkSpells, OTHER_SPELLS, PLAYER_SPELLS } from './spells';

/** What a page's {{name}} stands for: words or a number in a text, item lists, or whole sections. */
export type Block = string | number | { items: readonly ItemList[]; text: string } | readonly Rule[];

const SITE = 'https://analyzeforever.aroncreates.com/#/reference/';
const REPOSITORY = 'https://github.com/aronbodogai/AnalyzeForever/blob/main/';
const SPELLS = { ...PLAYER_SPELLS, ...OTHER_SPELLS };

function iconLink(name: string): string {
  const linked = [linkSpells(name, SPELLS), linkItems(name)].find((text) => text !== name);
  if (!linked) throw new Error(`[[${name}]] is not a spell or item the reference knows`);
  return linked;
}

/** The reference path a link in a page opens. */
function pathOf(url: string, category: string): string {
  if (url.startsWith(SITE)) return url.slice(SITE.length);
  const wowhead = /^https:\/\/www\.wowhead\.com\/forever\/(spell|item)=(\d+)$/.exec(url);
  if (wowhead) return wowhead[1] + '/' + wowhead[2];
  const page = /^(?:\.\.\/(\w+)\/)?([a-z0-9-]+)\.md$/.exec(url);
  if (!page) throw new Error(`${url} is not a page of the reference`);
  return (page[1] ?? category) + '/' + page[2];
}

const sourceUrl = (url: string) => url.startsWith('../../') ? REPOSITORY + url.slice(6) : url;

/** Lines of one paragraph or list item belong together; the page only breaks them to stay readable. */
const unwrap = (text: string) => text.split(/\n{2,}/).map((part) => part.replace(/\n(?!- )\s*/g, ' ').trim()).filter(Boolean).join('\n\n');

export function readKnowledge(category: 'items' | 'shared', id: string, page: string, blocks: Record<string, Block> = {}): ReferenceEntry {
  const fail = (problem: string): never => { throw new Error(`knowledge/${category}/${id}.md: ${problem}`); };
  const [, head = '', body = ''] = /^---\n([\s\S]*?)\n---\n([\s\S]*)$/.exec(page.replaceAll('\r\n', '\n')) ?? fail('has no header');
  const header = Object.fromEntries(head.split('\n').map((line) => { const at = line.indexOf(':'); return [line.slice(0, at), line.slice(at + 1).trim()]; }));
  const field = (name: string): string => header[name] || fail('has no ' + name);
  const blockOf = (name: string): Block => Object.hasOwn(blocks, name) ? blocks[name]! : fail(`{{${name}}} is unknown`);

  for (const name of Object.keys(blocks)) if (!body.includes(`{{${name}}}`)) fail(`{{${name}}} is set but not used`);

  const rules = body.split(/^## /m).slice(1).flatMap((section): Rule[] => {
    const end = section.indexOf('\n'), title = section.slice(0, end).trim();
    const lists: { items: readonly ItemList[]; text: string }[] = [], generated: Rule[] = [];
    let sources: Source[] = [];
    const words = section.slice(end)
      .replace(/^Sources: (.+)$/m, (_, line: string) => { sources = [...line.matchAll(/\[([^\]]+)\]\(([^)]+)\)/g)].map(([, name, url]) => ({ name: name!, url: sourceUrl(url!) })); return ''; })
      .replace(/\{\{(\w+)\}\}/g, (_, name: string) => {
        const block = blockOf(name);
        if (typeof block !== 'object') return String(block);
        if ('items' in block) lists.push(block); else generated.push(...block);
        return '';
      });
    if (!sources.length) fail(`"${title}" names no source`);
    const text = unwrap(words)
      .replace(/\[([^[\]]+)\]\(([^)]+)\)/g, (whole, label: string, url: string) => /^(https:|[a-z0-9-]+\.md$|\.\.)/.test(url) ? `[${label}](${pathOf(url, category)})` : whole)
      .replace(/\[\[([^\]]+)\]\]/g, (_, name: string) => iconLink(name));
    const rule: Rule = { id: slug(title), title, sources, text: [text, ...lists.map((list) => list.text)].filter(Boolean).join(' ') };
    return [lists.length ? { ...rule, items: lists.flatMap((list) => list.items), ...(text && { intro: text }) } : rule, ...generated];
  });
  return { id, title: field('title'), subtitle: field('subtitle'), icon: field('icon'), group: field('group'), ...(header.item && { itemID: Number(header.item) }), rules };
}
