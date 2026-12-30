import { useState } from 'react';
import { calloutRulesFor, TURNED } from '../analysis/callouts';
import { mechanicRulesFor, RULE_TEXT } from '../analysis/mechanicRules';
import { CLASSES, opportunitiesFor, REACH, REACTION } from '../analysis/opportunities';
import { ENEMY_TYPES, namesOf, typesOf } from '../analysis/enemyTypes';
import { defaultAvoidable } from '../analysis/overview';
import { iconUrl } from '../wcl/api';
import { abilityArt, bossPortrait, ROOMS, scenePicture } from '../replay/rooms';
import { ABILITY_ICONS } from './abilityIcons';
import { bossItems, enemyRules } from './enemies';
import { GameIcon } from './GameIcon';
import { ItemLists } from './ItemLists';
import { SpellIcon } from './ItemIcon';
import { BOSS_SPELLS, linkSpells, OPPORTUNITY_SPELLS, PLAYER_SPELLS } from './spells';
import { findText, plainText, projectSource, referenceHref, slug, type ReferenceRoute, type Rule } from './model';
import { BreadCrumbs, ReferenceFlag, ReferenceHeading, ReportHint, RuleRow, SceneTile, Search } from './ui';

export const RAIDS = [
  { id: 'barrow-deeps', name: 'The Barrow Deeps', picture: 'barrow-deeps' },
  { id: 'hyjal-summit', name: 'Hyjal Summit', picture: 'hyjal-summit' },
  { id: 'onyxias-lair', name: 'Onyxia’s Lair', picture: 'onyxia' },
] as const;
type Room = (typeof ROOMS)[number];
const raidOf = (room: Room) => room.key === 'onyxia' ? RAIDS[2] : room.guide?.includes('/hyjal-summit/') ? RAIDS[1] : RAIDS[0];

const CALL_OUT = projectSource('src/analysis/callouts.ts');
const CALL_OUT_CHECKS = projectSource('docs/callouts.md', 'Warcraft Logs checks');
const CHILLHOWL_TICKS: Record<number, string> = {
  1302846: 'Snowlder Toss', 1305105: 'Stalagmite Upheaval',
  1304936: 'Furious Smash', 1305338: 'Snowdrift',
};

const OPPORTUNITY = projectSource('src/analysis/opportunities.ts');

/** What the replay's Opportunities can say about a boss, one rule per spell. */
function opportunityRules(room: Room, version: string): { ability: string; rule: Rule }[] {
  const found = opportunitiesFor(room.name, version);
  if (!found) return [];
  const { fears = [], dispels = {} } = found.guide;
  const shared = { sources: [OPPORTUNITY, CALL_OUT_CHECKS], version: found.version };
  const nameOf = (id: number) => OPPORTUNITY_SPELLS[id] ?? 'Spell ' + id;
  return [
    ...fears.map((id) => ({ ability: nameOf(id), rule: { ...shared, id: 'opportunity-tremor', title: 'Opportunity callout · had no Tremor Totem down',
      text: 'A player is feared while a living shaman has no Tremor Totem standing. When the fear hits fewer than ' + TURNED
        + ' players, shamans are named only if no Tremor Totem stood at all.' } })),
    ...(Object.keys(dispels) as (keyof typeof CLASSES)[]).flatMap((school) => [...new Set(dispels[school]!.map(nameOf))].map((ability) => ({ ability,
      rule: { ...shared, id: 'opportunity-dispel', title: 'Opportunity callout · could have dispelled it',
        text: school + ' effect. It stays on for more than ' + REACTION / 1000 + ' seconds and nobody casts a dispel on that player in that time. Cleansing totems that already stand are not counted. Names each '
          + CLASSES[school].join(', ').replace(/, ([^,]*)$/, ' or $1') + ' within ' + REACH + ' yards who was alive, free to act and not tanking.' } }))),
  ];
}

/** The room's own spells, and the two of players that its texts name. */
const spellsOf = (room: Room) => ({ 'Tremor Totem': PLAYER_SPELLS['Tremor Totem'], 'Fear Ward': PLAYER_SPELLS['Fear Ward'], ...BOSS_SPELLS[room.key] });

const abilityName = (name: string) => name === 'Breath' ? 'Deep Breath' : name;

export function bossRules(room: Room, version: string) {
  const mechanics = mechanicRulesFor(room.name, version);
  const hits = mechanics?.guide ?? {};
  const callouts = calloutRulesFor(room.name, version);
  const conditions = callouts?.guide ?? [];
  const guideSources = Object.values(hits)[0]?.sources ?? [];
  const opportunities = opportunityRules(room, version);
  const names = [...new Set([...conditions.map((condition) => condition.ability), ...opportunities.map(({ ability }) => ability), ...Object.keys(hits)])];
  return names.map((name) => {
    const rules: Rule[] = [];
    const mechanic = hits[name];
    if (mechanic) {
      rules.push({ id: 'hit-target', title: 'Who should be hit', text: RULE_TEXT[mechanic.rule], sources: mechanic.sources, version: mechanics?.version });
      rules.push({ id: 'handling', title: 'How to handle it', text: mechanic.advice, sources: mechanic.sources, version: mechanics?.version });
    }
    for (const condition of conditions.filter((candidate) => candidate.ability === name)) {
      rules.push({
        id: 'callout-' + slug(condition.did), title: 'Mistake callout · ' + condition.did,
        text: condition.when + ' ' + condition.advice + '.', version: callouts?.version,
        sources: [CALL_OUT, ...guideSources, CALL_OUT_CHECKS],
      });
    }
    rules.push(...opportunities.filter(({ ability }) => ability === name).map(({ rule }) => rule));
    return { name, id: slug(name), rules: rules.map((rule) => ({ ...rule, text: linkSpells(rule.text, spellsOf(room)) })) };
  });
}

/** What Overview ticks by itself: its built-in list, and every ability the boss guide says should hit nobody. */
function OverviewDefaults({ room, route }: { room: Room; route: ReferenceRoute }) {
  const builtIn = [...defaultAvoidable(room.encounterID, route.version)].map((id) => CHILLHOWL_TICKS[id]);
  const guide = mechanicRulesFor(room.name, route.version)?.guide ?? {};
  const avoidable = Object.keys(guide).filter((name) => guide[name]!.rule === 'nobody').map(abilityName);
  const abilities = [...new Set([...builtIn, ...avoidable].filter(Boolean))];
  if (!abilities.length) return null;
  const rule = { id: 'overview-defaults', title: 'Overview damage selection',
    text: 'Overview starts with ' + linkSpells(abilities.join(', '), spellsOf(room)) + ' ticked, because nobody should be hit by them. Readers can change this per boss.',
    sources: [projectSource('src/analysis/overview.ts'), projectSource('knowledge/bosses', 'Boss guide rules')] };
  return <div className="ref-panel ref-extra"><RuleRow entry={{ route, title: room.name }} rule={rule} /></div>;
}

/** The types of enemies in the fight, and the items that do more against each. */
function Enemies({ room, route }: { room: Room; route: ReferenceRoute }) {
  const rules = enemyRules(room.key);
  const entry = { route, title: room.name + ' · Enemy types', rules, sources: rules.flatMap((rule) => rule.sources) };
  return <div className="ref-panel ref-extra ref-enemies">
    <h2>Enemy types and what helps against them</h2>
    {rules.map((rule) => <RuleRow key={rule.id} entry={entry} rule={rule}>
      <ItemLists lists={bossItems(ENEMY_TYPES.find((type) => type === rule.title)!)} />
    </RuleRow>)}
  </div>;
}

export function Bosses({ route }: { route: ReferenceRoute }) {
  const [query, setQuery] = useState('');
  const base = { ...route, entry: undefined, detail: undefined, rule: undefined };
  const room = ROOMS.find((item) => item.key === route.entry);

  if (room) {
    const all = bossRules(room, route.version);
    const shown = all.find((item) => item.id === route.detail) ?? all[0];
    const current = { ...base, entry: room.key, detail: shown?.id };
    const iconFor = (name: string) => ABILITY_ICONS[name];
    const artFor = (name: string) => iconFor(name) ? undefined : abilityArt(room, name);
    const spell = shown && BOSS_SPELLS[room.key]?.[shown.name];
    const entry = shown && { route: current, title: room.name + ' · ' + abilityName(shown.name), rules: shown.rules,
      sources: shown.rules.flatMap((rule) => rule.sources) };

    return <>
      <BreadCrumbs links={[{ text: 'Boss Mechanics', href: referenceHref(base) }, { text: raidOf(room).name, href: referenceHref({ ...base, entry: raidOf(room).id }) }]} title={room.name} />
      <ReferenceHeading title={room.name} subtitle={raidOf(room).name} route={current} src={bossPortrait(room)} />
      {shown && entry ? <div className="ref-split">
        <nav className="ref-panel ref-list ref-mechanics" aria-label="Abilities">
          <h2>Abilities</h2>
          {all.map((item) => <a key={item.id} href={referenceHref({ ...current, detail: item.id })} aria-current={item.id === shown.id ? 'page' : undefined}>
            <GameIcon icon={iconFor(item.name)} src={artFor(item.name)} /><span>{abilityName(item.name)}</span><i aria-hidden="true">›</i>
          </a>)}
        </nav>
        <div className="ref-panel">
          <div className="ref-detail-head">
            {spell ? <SpellIcon id={spell[0]} name={shown.name} src={artFor(shown.name) ?? iconUrl(iconFor(shown.name))} />
              : <GameIcon icon={iconFor(shown.name)} src={artFor(shown.name)} />}
            <h2>{abilityName(shown.name)}</h2>
            <ReferenceFlag entry={entry} prominent />
          </div>
          <ReportHint />
          {shown.rules.map((rule) => <RuleRow key={rule.id} rule={rule} entry={entry} />)}
        </div>
      </div> : <p className="ref-empty">No hit rules or mistake callouts for this encounter on {route.version} yet.</p>}
      <Enemies room={room} route={current} />
      <OverviewDefaults room={room} route={current} />
    </>;
  }

  const raid = RAIDS.find((item) => item.id === route.entry);
  const inRaid = (group: (typeof RAIDS)[number]) => ROOMS.filter((item) => raidOf(item) === group);
  // The first page shows the raids. Searching there looks through the bosses of all of them.
  const bosses = raid || query.trim() ? (raid ? inRaid(raid) : RAIDS.flatMap(inRaid)).flatMap((item) => {
    const abilities = bossRules(item, route.version);
    const names = abilities.map((ability) => abilityName(ability.name));
    if (!findText([item.name, raidOf(item).name, ...names, ...typesOf(item.key).flatMap((type) => [type, ...namesOf(item.key, type)]), ...abilities.flatMap((ability) => ability.rules.map((rule) => plainText(rule.text)))], query)) return [];
    const match = query.trim() ? abilities.find((ability) => findText([abilityName(ability.name)], query)) : undefined;
    return [{ item, names, detail: match?.id }];
  }) : null;

  return <>
    {raid && <BreadCrumbs links={[{ text: 'Boss Mechanics', href: referenceHref(base) }]} title={raid.name} />}
    <ReferenceHeading title={raid?.name ?? 'Boss Mechanics'} route={{ ...base, entry: raid?.id }}
      subtitle="See who should be hit, how to handle each ability, and what the replay calls out." />
    {route.entry && !raid && <p className="ref-empty">This encounter could not be found.</p>}
    <div className="ref-controls"><Search label="Search bosses or abilities" value={query} onChange={setQuery} /></div>
    {!bosses ? <div className="ref-tiles">{RAIDS.map((group) => {
      const count = inRaid(group).length;
      return <SceneTile key={group.id} title={group.name} subtitle={count + (count === 1 ? ' boss' : ' bosses')}
        picture={scenePicture(group.picture)} href={referenceHref({ ...base, entry: group.id })} />;
    })}</div>
      : bosses.length ? <div className="ref-tiles">{bosses.map(({ item, names, detail }) => <SceneTile key={item.key}
        title={item.name} subtitle={names.slice(0, 2).join(' · ') || 'No published rules'} src={bossPortrait(item)}
        picture={scenePicture(item.key)} href={referenceHref({ ...base, entry: item.key, detail })} />)}</div>
        : <p className="ref-empty" role="status">No encounters match your search.</p>}
  </>;
}
