import { useState } from 'react';
import { calloutRulesFor, TURNED } from '../analysis/callouts';
import { mechanicRulesFor, RULE_TEXT } from '../analysis/mechanicRules';
import { CLASSES, opportunitiesFor, REACH, REACTION } from '../analysis/opportunities';
import { defaultAvoidable } from '../analysis/overview';
import { abilityArt, bossPortrait, ROOMS } from '../replay/rooms';
import { ABILITY_ICONS } from './abilityIcons';
import { findText, projectSource, referenceHref, slug, type ReferenceRoute, type Rule } from './model';
import { BreadCrumbs, Filter, GameIcon, ReferenceFlag, ReferenceHeading, ReportHint, RuleRow, Search, Tile } from './ui';

const ALL_RAIDS = 'All raids';
const RAIDS = ['The Barrow Deeps', 'Hyjal Summit', 'Onyxia’s Lair'];
type Room = (typeof ROOMS)[number];
const raidOf = (room: Room) => room.key === 'onyxia' ? RAIDS[2]! : room.guide?.includes('/hyjal-summit/') ? RAIDS[1]! : RAIDS[0]!;

const CALL_OUT = projectSource('src/analysis/callouts.ts');
const CALL_OUT_CHECKS = projectSource('docs/callouts.md', 'Warcraft Logs checks');
const CHILLHOWL_TICKS: Record<number, string> = {
  1302846: 'Snowlder Toss', 1302989: 'Stalagmite Upheaval', 1305105: 'Stalagmite Upheaval',
  1304936: 'Furious Smash', 1305338: 'Snowdrift',
};

const OPPORTUNITY = projectSource('src/analysis/opportunities.ts');
/** The spells in opportunities.ts by name, as docs/callouts.md lists them. */
const OPPORTUNITY_SPELLS: Record<number, string> = {
  22686: 'Bellowing Roar', 1292328: 'Ruinous Blight', 1300193: 'Frost Nova', 1250381: 'Entangling Roots',
  1290729: 'Fel Kindling', 1313152: 'Curse of the Mountain', 1294208: 'Slow Poison', 1272973: 'Ruination',
  1294620: 'Aura of Fear', 1289435: 'Tortured Mind', 1288558: 'Enfeeble', 1288559: 'Bloom', 1288560: 'Wither',
  1280468: 'Moonfire', 1289133: 'Mass Insect Swarm', 1269585: 'Dreadful Screech', 1269624: 'Malignancy',
};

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
    ...(Object.keys(dispels) as (keyof typeof CLASSES)[]).flatMap((school) => dispels[school]!.map((id) => ({ ability: nameOf(id),
      rule: { ...shared, id: 'opportunity-dispel', title: 'Opportunity callout · could have dispelled it',
        text: school + ' effect. It stays on for more than ' + REACTION / 1000 + ' seconds and nobody casts a dispel on that player. Names each '
          + CLASSES[school].join(', ').replace(/, ([^,]*)$/, ' or $1') + ' within ' + REACH + ' yards who was alive, free to act and not tanking.' } }))),
  ];
}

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
    return { name, id: slug(name), rules };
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
    text: 'Overview starts with ' + abilities.join(', ') + ' ticked, because nobody should be hit by them. Readers can change this per boss.',
    sources: [projectSource('src/analysis/overview.ts'), projectSource('src/analysis/mechanicRules.ts', 'Boss guide rules')] };
  return <div className="ref-panel ref-extra"><RuleRow entry={{ route, title: room.name }} rule={rule} /></div>;
}

export function Bosses({ route }: { route: ReferenceRoute }) {
  const [query, setQuery] = useState('');
  const [raid, setRaid] = useState(ALL_RAIDS);
  const base = { ...route, entry: undefined, detail: undefined, rule: undefined };
  const room = ROOMS.find((item) => item.key === route.entry);

  if (room) {
    const all = bossRules(room, route.version);
    const shown = all.find((item) => item.id === route.detail) ?? all[0];
    const current = { ...base, entry: room.key, detail: shown?.id };
    const iconFor = (name: string) => ABILITY_ICONS[name];
    const artFor = (name: string) => iconFor(name) ? undefined : abilityArt(room, name);
    const entry = shown && { route: current, title: room.name + ' · ' + abilityName(shown.name), rules: shown.rules,
      sources: shown.rules.flatMap((rule) => rule.sources) };

    return <>
      <BreadCrumbs links={[{ text: 'Boss Mechanics', href: referenceHref(base) }]} title={room.name} />
      <ReferenceHeading title={room.name} subtitle={raidOf(room)} route={current} src={bossPortrait(room)} />
      {shown && entry ? <div className="ref-split">
        <nav className="ref-panel ref-list ref-mechanics" aria-label="Abilities">
          <h2>Abilities</h2>
          {all.map((item) => <a key={item.id} href={referenceHref({ ...current, detail: item.id })} aria-current={item.id === shown.id ? 'page' : undefined}>
            <GameIcon icon={iconFor(item.name)} src={artFor(item.name)} /><span>{abilityName(item.name)}</span><i aria-hidden="true">›</i>
          </a>)}
        </nav>
        <div className="ref-panel">
          <div className="ref-detail-head">
            <GameIcon icon={iconFor(shown.name)} src={artFor(shown.name)} />
            <h2>{abilityName(shown.name)}</h2>
            <ReferenceFlag entry={entry} prominent />
          </div>
          <ReportHint />
          {shown.rules.map((rule) => <RuleRow key={rule.id} rule={rule} entry={entry} />)}
        </div>
      </div> : <p className="ref-empty">No published hit rules or mistake callouts for this encounter on {route.version}.</p>}
      <OverviewDefaults room={room} route={current} />
    </>;
  }

  return <>
    <ReferenceHeading title="Boss Mechanics" subtitle="See who should be hit, how to handle each ability, and what the replay calls out." route={base} />
    {route.entry && <p className="ref-empty">This encounter could not be found.</p>}
    <div className="ref-controls"><Search label="Search bosses or abilities" value={query} onChange={setQuery} />
      <Filter label="Raids" value={raid} options={[ALL_RAIDS, ...RAIDS]} onChange={setRaid} /></div>
    {(() => {
      const results = RAIDS.filter((group) => raid === ALL_RAIDS || raid === group).flatMap((group) => {
        const rooms = ROOMS.filter((item) => raidOf(item) === group).flatMap((item) => {
          const abilities = bossRules(item, route.version);
          const names = abilities.map((ability) => abilityName(ability.name));
          if (!findText([item.name, group, ...names, ...abilities.flatMap((ability) => ability.rules.map((rule) => rule.text))], query)) return [];
          const match = query.trim() ? abilities.find((ability) => findText([abilityName(ability.name)], query)) : undefined;
          return [{ item, names, detail: match?.id }];
        });
        return rooms.length ? [{ group, rooms }] : [];
      });
      return results.length ? results.map(({ group, rooms }) => <section key={group} className="ref-tile-group">
        <h2>{group} <small>{rooms.length} {rooms.length === 1 ? 'encounter' : 'encounters'}</small></h2>
        <div className="ref-tiles">{rooms.map(({ item, names, detail }) => <Tile key={item.key}
          title={item.name} subtitle={names.slice(0, 2).join(' · ') || 'No published rules'} src={bossPortrait(item)}
          href={referenceHref({ ...base, entry: item.key, detail })} />)}</div>
      </section>) : <p className="ref-empty" role="status">No encounters match your search.</p>;
    })()}
  </>;
}

