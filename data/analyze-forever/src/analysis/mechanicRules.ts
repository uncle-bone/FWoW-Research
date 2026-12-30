/**
 * Who each boss ability should hit, from WoW Forever boss guides (knowledge/bosses/). A hit outside the rule is
 * shown as a mistake. Abilities the guides do not cover have no rule and are never judged.
 */
import barrowDeeps from '../../knowledge/bosses/barrow-deeps.md';
import hyjalSummit from '../../knowledge/bosses/hyjal-summit.md';
import onyxiasLair from '../../knowledge/bosses/onyxias-lair.md';
import { guideFor, type Guide, type Guides } from './gameVersion';

export type HitRule =
  | 'tank'      // only tanks should take it (frontal cones, tank hits)
  | 'nobody'    // avoidable: nobody should be hit
  | 'target'    // only the cast's own target; anyone else was too close
  | 'everyone'; // unavoidable raid-wide damage

export interface MechanicRule { rule: HitRule; advice: string; sources: Source[] }
export interface Source { name: string; url: string }

const HITS: Record<string, HitRule> = { 'tanks only': 'tank', nobody: 'nobody', 'its target only': 'target', everyone: 'everyone' };

/**
 * A raid's page of the knowledge base: bosses by the encounter's name, then abilities by the name the log
 * gives them. What it cannot read is an error, so a typo fails the tests instead of judging players wrongly.
 */
export function readBossRules(page: string): Record<string, Record<string, MechanicRule>> {
  const sections = (text: string, mark: RegExp) => text.split(mark).slice(1).map((part): [string, string] => {
    const end = part.indexOf('\n');
    return [part.slice(0, end).trim(), part.slice(end)];
  });
  return Object.fromEntries(sections(page.replaceAll('\r\n', '\n'), /^# /m).map(([boss, body]) => {
    const sources = [...(/^Sources: (.+)$/m.exec(body.split(/^## /m)[0]!)?.[1] ?? '').matchAll(/\[([^\]]+)\]\(([^)]+)\)/g)].map(([, name, url]) => ({ name: name!, url: url! }));
    if (!sources.length) throw new Error(`${boss} names no source`);
    return [boss, Object.fromEntries(sections(body, /^## /m).map(([ability, text]): [string, MechanicRule] => {
      const [, hit = '', words = ''] = /^\s*Should hit: (.+)\n([\s\S]*)$/.exec(text) ?? [];
      const rule = HITS[hit.trim()], advice = words.replace(/\s+/g, ' ').trim();
      if (!rule || !advice) throw new Error(`${boss}, ${ability}: needs "Should hit: ${Object.keys(HITS).join(' / ')}" and a text`);
      return [ability, { rule, advice, sources }];
    }))];
  }));
}

/**
 * Abilities whose guide gives no clear rule, or that pick several players at once (so the cast's one target
 * is not the only legitimate victim), are left out of the pages rather than judged wrongly.
 */
const V1_60_1 = { ...readBossRules(onyxiasLair), ...readBossRules(barrowDeeps), ...readBossRules(hyjalSummit) };

/** A newer version replaces a boss's whole list. */
const RULES: Guides<Record<string, MechanicRule>> = { '1.60.1': V1_60_1 };

export const mechanicRulesFor = (encounter: string, version: string) => guideFor(RULES, encounter, version);

export function mechanicRule(encounter: string, ability: string, version: string): Guide<MechanicRule> | undefined {
  const rules = mechanicRulesFor(encounter, version);
  const guide = rules?.guide[ability];
  return guide && { guide, version: rules.version };
}

export const RULE_TEXT: Record<HitRule, string> = {
  tank: 'Tanks only',
  nobody: 'Nobody (avoidable)',
  target: 'Its target only',
  everyone: 'Everyone (unavoidable)',
};

/** Whether hitting this player breaks the rule. */
export function isWrongHit(rule: MechanicRule | undefined, playerID: number, role: string | undefined, castTarget: number | null | undefined): boolean {
  if (!rule) return false;
  switch (rule.rule) {
    case 'tank': return role != null && role !== 'tank';
    case 'nobody': return true;
    case 'target': return castTarget != null && playerID !== castTarget;
    case 'everyone': return false;
  }
}
