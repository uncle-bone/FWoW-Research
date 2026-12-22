/** What a card is about: a spell, or an item with the enchant it carried. */
export type CardSource = { kind: 'spell'; id: number } | { kind: 'item'; id: number; enchant?: number };

/** Text from Wowhead's WoW: Forever database, as shown in its own tooltips. */
export interface WowheadInfo {
  name: string;
  icon?: string;
  /** Item rarity, 0 (poor) to 5 (legendary). */
  quality?: number;
  /** The short lines under the name: cast time and range, or item level and slot. */
  facts: string[];
  /** Description paragraphs, split so numbers and named effects can be highlighted. */
  description: SpellText[][];
  /** True when the spell itself has no description and this is the text of its buff or aura. */
  fromAura: boolean;
}
export interface SpellText { text: string; strong: boolean }

export const wowheadUrl = ({ kind, id }: CardSource) => `https://www.wowhead.com/forever/${kind}=${id}`;

const cache = new Map<string, Promise<WowheadInfo | null>>();

/** Null when Wowhead has no entry. A failed request is retried next time. */
export function getWowheadInfo(source: CardSource): Promise<WowheadInfo | null> {
  const { kind, id } = source;
  const path = `${kind}/${id}${source.kind === 'item' && source.enchant ? `?ench=${source.enchant}` : ''}`;
  let pending = cache.get(path);
  if (!pending) {
    pending = fetch(`https://nether.wowhead.com/forever/tooltip/${path}`).then(async response => {
      if (response.status === 404) return null;
      if (!response.ok) throw new Error(`Wowhead answered ${response.status}`);
      const body = await response.json() as { name?: string; icon?: string; quality?: number; tooltip?: string; buff?: string };
      if (!body.tooltip) return null;
      const about = { name: body.name ?? '', icon: body.icon };
      if (kind === 'item') return { ...about, quality: body.quality, ...parseItem(body.tooltip) };
      const info = { ...about, ...parseSpell(body.tooltip, body.buff) };
      // Some entries only point at another spell's description: $spelldesc<1293401>.
      const other = Number(/^\$spelldesc<?(\d+)>?$/.exec(info.description.flat().map(part => part.text).join('').trim())?.[1]);
      if (other) info.description = other === id ? [] : (await getWowheadInfo({ kind, id: other }))?.description ?? [];
      return info;
    });
    pending.catch(() => cache.delete(path));
    cache.set(path, pending);
  }
  return pending;
}

type TooltipText = Pick<WowheadInfo, 'facts' | 'description' | 'fromAura'>;

/** Reads the text out of Wowhead's tooltip HTML; none of the HTML itself is ever rendered. */
function parseSpell(html: string, buff = ''): TooltipText {
  const body = new DOMParser().parseFromString(html, 'text/html').body;
  const description: SpellText[][] = [[]];
  const breakLine = () => { if (description[description.length - 1]!.length) description.push([]); };
  const read = (node: Node, strong: boolean) => {
    // Computed values sit between an <!--esp...--> comment and an empty one.
    let inValue = false;
    for (const child of node.childNodes) {
      if (child.nodeType === Node.COMMENT_NODE) inValue = /^esp/.test(child.nodeValue ?? '');
      else if (child.nodeType === Node.TEXT_NODE) {
        if (child.nodeValue) description[description.length - 1]!.push({ text: child.nodeValue, strong: strong || inValue });
      } else if (child.nodeName === 'BR') breakLine();
      else read(child, strong || child.nodeName === 'SPAN');
    }
  };
  for (const block of body.querySelectorAll('div.q')) { breakLine(); read(block, false); }

  // The aura's second table holds its text, then the time left in a span.
  const aura = new DOMParser().parseFromString(buff, 'text/html').body.querySelectorAll('td')[1]!;
  const fromAura = !description[0]!.length && Boolean(aura);
  if (fromAura) {
    aura.querySelectorAll('span.q').forEach(time => time.remove());
    read(aura, false);
  }

  const facts: string[] = [];
  const walker = document.createTreeWalker(body, NodeFilter.SHOW_TEXT);
  while (walker.nextNode()) {
    const text = walker.currentNode.nodeValue?.trim();
    // Bold text is the spell's name and level.
    if (text && !walker.currentNode.parentElement?.closest('b, div.q')) facts.push(text);
  }
  return { facts, description: description.filter(line => line.length), fromAura };
}

/** Item lines that say what it is; the others say what it does. */
const ITEM_FACT = /^(item level|binds|unique|requires|durability|classes|races|\d+ charges?$|head|neck|shoulder|back|chest|shirt|tabard|wrist|hands|waist|legs|feet|finger|trinket|one-hand|two-hand|main hand|off hand|held in|ranged|thrown|relic|projectile)\b/i;

function parseItem(html: string): TooltipText {
  const body = new DOMParser().parseFromString(html, 'text/html').body;
  // The card shows the name itself. The set's piece list is long and says nothing about this item.
  body.querySelectorAll('td > b:first-child, .whtt-sellprice, .whtt-maxstack, div.q0.indent').forEach(element => element.remove());
  const lines: SpellText[][] = [[]];
  const breakLine = () => { if (lines[lines.length - 1]!.length) lines.push([]); };
  const read = (node: Node, strong: boolean) => {
    for (const child of node.childNodes) {
      if (child.nodeType === Node.TEXT_NODE) {
        const text = child.nodeValue?.replace(/\s+/g, ' ') ?? '';
        const line = lines[lines.length - 1]!;
        if (text.trim() || (text && line.length)) line.push({ text, strong });
      } else if (child.nodeName === 'BR') breakLine();
      else if (child instanceof Element) {
        // Green text is an effect or an enchant.
        const inner = strong || (child.classList.contains('q2') && child.nodeName === 'SPAN');
        const block = /^(TABLE|TR|DIV)$/.test(child.nodeName);
        if (block) breakLine();
        // A row's right-hand cell: armor type, or weapon speed.
        if (child.nodeName === 'TH' && child.textContent?.trim()) lines[lines.length - 1]!.push({ text: ' · ', strong });
        read(child, inner);
        if (block) breakLine();
      }
    }
  };
  read(body, false);

  const facts: string[] = [], description: SpellText[][] = [];
  for (const line of lines) {
    const text = line.map(part => part.text).join('').trim();
    if (!text) continue;
    if (ITEM_FACT.test(text)) facts.push(text);
    // Wowhead counts no worn pieces here, so its "(0/8)" would read as a fact about the player.
    else description.push(line.map(part => ({ ...part, text: part.text.replace(/\(0\/(\d+)\)/, '($1-piece set)') })));
  }
  return { facts, description, fromAura: false };
}
