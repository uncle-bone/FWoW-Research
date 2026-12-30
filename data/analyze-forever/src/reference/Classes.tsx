import { useState } from 'react';
import { BUILD_RULES } from '../analysis/rotation';
import { referenceFor, rotationSpecs, type RotationReference } from '../analysis/rotationReference';
import { statPriorityOf, statSpecs } from '../analysis/statPriorities';
import { groupOf, needAlternatives, preparationNeedsFor, profileOf, typePotionsFor, type PrepIdentity } from '../analysis/preparation';
import { assetURL } from '../replay/markers';
import { ItemLists } from './ItemLists';
import { SpellIcon } from './ItemIcon';
import { linkSpells, CLEARCASTING, PLAYER_SPELLS, type Spell } from './spells';
import { findText, PREP_GUIDE, projectSource, referenceHref, slug, WCL, type ReferenceRoute, type Rule } from './model';
import { BreadCrumbs, LinkedText, ReferenceFlag, ReferenceHeading, ReportHint, RuleRow, Search, Sources, Tile, type ReportEntry } from './ui';

const CLASS_ORDER = ['Warrior', 'Paladin', 'Hunter', 'Rogue', 'Priest', 'Shaman', 'Mage', 'Warlock', 'Druid'];
const displaySpec = (spec: string) => spec === 'BeastMastery' ? 'Beast Mastery' : spec;
const classIcon = (name: string) => CLASS_ORDER.includes(name) ? assetURL('classes/classicon_' + name.toLowerCase() + '.png') : undefined;
const prepRule = projectSource('src/analysis/preparation.ts');
const rotationRule = projectSource('src/analysis/rotation.ts');

function classEntries(version: string) {
  const keys = new Set([...rotationSpecs(version), ...statSpecs(version).map((key) => key.replace(':', ' '))]);
  const classes = new Map<string, string[]>();
  for (const key of keys) {
    const [name, spec] = key.split(' ', 2);
    if (!name || !spec) continue;
    const specs = classes.get(name) ?? [];
    classes.set(name, [...specs, spec]);
  }
  const names = [...new Set([...CLASS_ORDER.filter((name) => classes.has(name)), ...classes.keys()])];
  return names.map((name) => ({ name, id: slug(name), specs: classes.get(name)!.sort((a, b) => a.localeCompare(b)) }));
}

/** The spells a spec's guide lists, for the ones its own texts name. */
function guideSpells(reference: RotationReference, className: string): Record<string, Spell | undefined> {
  const listed = [...reference.auras, ...reference.cooldowns, ...reference.abilities]
    // The aura listed as Shadow is a school of magic in any other text.
    .filter(({ name, spell }) => spell && name !== 'Shadow').map(({ name, spell }) => [name, [spell, '']] as const);
  return { ...PLAYER_SPELLS, Clearcasting: CLEARCASTING[className], ...Object.fromEntries(listed) };
}

function SpellsTable({ reference, className, version, entry }: { className: string; reference: RotationReference; version: string; entry: ReportEntry }) {
  const sources = [{ name: 'SixtySim', url: reference.url }];
  const spells = guideSpells(reference, className);
  const caveat = reference.caveat && linkSpells(reference.caveat, spells);
  const head = { id: 'rotation', title: 'Rotation benchmark', version, text: caveat ?? 'A simulated rotation for one build and fight.', sources };
  return <section className="ref-panel" id="ref-rule-rotation">
    <div className="ref-panel-head"><h2>Rotation benchmark</h2><div className="ref-rule-actions"><Sources sources={sources} /><ReferenceFlag entry={entry} rule={head} /></div></div>
    <p className="ref-panel-note">
      {reference.talents && <>Simulated talent build <strong>{reference.talents}</strong> · </>}
      Guide from {version} · {reference.updated}
    </p>
    <div className="ref-table-scroll"><table className="ref-table">
      <thead><tr><th scope="col">Ability</th><th scope="col">Casts / min</th><th scope="col">Damage share</th><th scope="col">Use</th><th scope="col"><span className="ref-sr-only">Report an issue</span></th></tr></thead>
      <tbody>{reference.abilities.map((ability, index) => {
        const rule = { id: 'rotation-' + index, title: ability.name + ' benchmark', version,
          text: ability.perMinute + ' casts per minute. ' + (ability.damage == null ? '' : ability.damage + '% damage share. ') + linkSpells(ability.use, spells), sources };
        return <tr id={'ref-rule-' + rule.id} key={rule.id}>
          <th scope="row"><span className="ref-spell"><SpellIcon id={ability.spell} name={ability.name} />{ability.name}</span></th>
          <td className="ref-number">{ability.perMinute.toFixed(1)}</td><td className="ref-number">{ability.damage == null ? '—' : ability.damage.toFixed(1) + '%'}</td>
          <td><LinkedText text={linkSpells(ability.use, spells)} version={entry.route.version} /></td><td><ReferenceFlag entry={entry} rule={rule} /></td>
        </tr>;
      })}</tbody>
    </table></div>
    {caveat && <p className="ref-panel-note"><LinkedText text={caveat} version={entry.route.version} /></p>}
    {(reference.cooldowns.length > 0 || reference.auras.length > 0) && <details
      className="ref-expand" open={/^(cooldown|aura)-/.test(entry.route.rule ?? '') || undefined}>
      <summary>Cooldown timings and buff uptime</summary>
      {reference.cooldowns.map((cooldown, index) => <RuleRow key={'cooldown-' + index} entry={entry} rule={{
        id: 'cooldown-' + index, title: cooldown.name, spell: { id: cooldown.spell, name: cooldown.name }, version, sources,
        text: cooldown.at.length ? 'Simulated use at ' + cooldown.at.join(', ') + '.' : 'The simulation lists no use time.',
      }} />)}
      {reference.auras.map((aura, index) => <RuleRow key={'aura-' + index} entry={entry} rule={{
        id: 'aura-' + index, title: aura.name + ' uptime', spell: { id: aura.spell, name: aura.name }, version, sources,
        text: aura.uptime.toFixed(1) + '% simulated uptime. ' + linkSpells(aura.note, spells),
      }} />)}
    </details>}
  </section>;
}

function ClassRules({ identity, entry, reference }: { identity: PrepIdentity; entry: ReportEntry; reference?: RotationReference }) {
  const { className, spec, role } = identity;
  const build = Object.hasOwn(BUILD_RULES, className) ? BUILD_RULES[className] : undefined;
  const needs = preparationNeedsFor(identity, entry.route.version);
  const preparation = needs?.guide.map((item, index): Rule => {
    const alternatives = needAlternatives(item);
    const listed = alternatives.length && !(alternatives.length === 1 && alternatives[0] === item.label);
    const amount = item.optional ? 'Nice to have' : 'Expected';
    return { id: 'prep-' + index, title: item.column === 'weapon' ? 'Weapon oil or stone' : item.optional && item.column === 'food' ? 'Extra food or drink' : item.label, version: needs.version, sources: [prepRule, PREP_GUIDE],
      text: [item.optional ? 'Optional.' : 'Expected for this profile.', listed ? 'Can be met by ' + alternatives.join(', ') + '.' : '', item.unsure].filter(Boolean).join(' '),
      items: [{ label: alternatives.length > 1 ? amount + ', one of' : amount, names: alternatives, note: item.unsure }] };
  }) ?? [];
  const potions = typePotionsFor(identity);
  if (needs && potions.length) preparation.push({ id: 'prep-enemy-type', title: 'Potion against the enemy type', version: needs.version, sources: [prepRule],
    text: potions.map(({ name, type }) => name + ' against ' + type).join(', ') + '.',
    items: potions.map(({ name, type }) => ({ label: 'Against ' + type, names: [name] })) });
  const classification: Rule = {
    id: 'profile', title: 'Role and preparation profile', sources: [WCL, prepRule],
    text: 'Shown here as ' + role + ' · ' + groupOf(identity) + '. Preparation uses the ' + profileOf(identity)
      + ' profile for this combination. All profiles are under [What each role should bring](items/role-needs). A tank or healer role in the report takes precedence.',
  };
  return <>
    <section className="ref-panel ref-extra">
      <div className="ref-panel-head"><h2>How we read the log</h2></div>
      <RuleRow entry={entry} rule={classification} />
      {build && <RuleRow entry={entry} rule={{ id: 'alternate-spec', title: 'When the guide switches to ' + build.spec, text: linkSpells(build.explanation, PLAYER_SPELLS), sources: [rotationRule] }} />}
      {className === 'Priest' && spec !== 'Shadow' && <RuleRow entry={entry} rule={{ id: 'penance', title: 'How Penance is counted',
        spell: { id: PLAYER_SPELLS.Penance![0], name: 'Penance' },
        text: 'The log writes a cast for each of its three bolts. We combine them into one cast.', sources: [projectSource('src/analysis/gameplay.ts'), WCL] }} />}
      {className === 'Mage' && <RuleRow entry={entry} rule={{ id: 'arcane-missiles', title: 'How Arcane Missiles is counted',
        spell: { id: PLAYER_SPELLS['Arcane Missiles']![0], name: 'Arcane Missiles' },
        text: 'Combine the missiles in one channel so the log does not count them as separate casts.', sources: [projectSource('src/analysis/gameplay.ts'), WCL] }} />}
      {reference?.cooldowns.filter((cooldown) => cooldown.buff || cooldown.logged?.length).map((cooldown, index) => <RuleRow
        key={index} entry={entry} rule={{ id: 'log-cooldown-' + index, title: 'How ' + cooldown.name + ' is counted', spell: { id: cooldown.spell, name: cooldown.name }, sources: [rotationRule, WCL],
          text: cooldown.buff ? 'Use its buff application when a cast event is missing or cannot identify the cooldown.'
            : 'Also recognize the logged names ' + cooldown.logged!.join(', ') + '.' }} />)}
    </section>
    {preparation.length > 0 && <section className="ref-panel ref-extra"><div className="ref-panel-head"><h2>Preparation expectations</h2></div>
      {preparation.map((rule) => <RuleRow key={rule.id} rule={rule} entry={entry}><ItemLists lists={rule.items!} /></RuleRow>)}
    </section>}
  </>;
}

export function Classes({ route }: { route: ReferenceRoute }) {
  const [query, setQuery] = useState('');
  const base = { ...route, entry: undefined, detail: undefined, rule: undefined };
  const classes = classEntries(route.version);
  const selected = classes.find((item) => item.id === route.entry);
  const spec = selected?.specs.find((name) => slug(displaySpec(name)) === route.detail) ?? selected?.specs[0];

  if (selected && spec) {
    const reference = referenceFor(selected.name, spec, route.version);
    const stats = statPriorityOf(selected.name, spec, route.version);
    const title = displaySpec(spec) + ' ' + selected.name;
    const current = { ...base, entry: selected.id, detail: slug(displaySpec(spec)), rule: route.rule };
    const entry = { route: current, title };
    const hit = stats?.guide.hit;
    const source = stats && { name: 'Timesaver', url: stats.guide.url };
    const identity: PrepIdentity = { className: selected.name, spec, role: reference?.guide.healer ? 'healer'
      : spec === 'Protection' || spec === 'Guardian' ? 'tank' : 'dps' };

    return <>
      <BreadCrumbs links={[{ text: 'Classes & Specs', href: referenceHref(base) }, { text: selected.name, href: referenceHref({ ...base, entry: selected.id }) }]} title={displaySpec(spec)} />
      <ReferenceHeading route={current} title={title} subtitle="Rotation, stat priorities, and log interpretation" src={classIcon(selected.name)} />
      <nav className="ref-spec-tabs" aria-label="Specializations">{selected.specs.map((name) => <a key={name}
        href={referenceHref({ ...current, detail: slug(displaySpec(name)), rule: undefined })}
        aria-current={name === spec ? 'page' : undefined}>{displaySpec(name)}</a>)}</nav>
      <ReportHint />
      <div className="ref-spec-columns">
        {reference && <SpellsTable entry={entry} className={selected.name} reference={reference.guide} version={reference.version} />}
        {stats && source && <section className="ref-panel">
          <div className="ref-panel-head"><h2>Stat priorities</h2><Sources sources={[source]} /></div>
          {hit && <>
            <RuleRow entry={entry} rule={{ id: 'hit-target', title: 'Hit target',
              text: hit.target + '% ' + hit.kind + ' hit.', sources: [source], version: stats.version }} />
            <RuleRow entry={entry} rule={{ id: 'gear-target', title: 'Hit from gear',
              text: hit.gear + '% from gear' + (hit.talents ? ' with ' + hit.talents : '') + '.', sources: [source], version: stats.version }} />
          </>}
          <RuleRow entry={entry} rule={{ id: 'stat-order', title: 'Priority order', text: stats.guide.priority.join(' → '), sources: [source], version: stats.version }}>
            {stats.guide.note && <p className="ref-secondary">{stats.guide.note}</p>}
          </RuleRow>
        </section>}
      </div>
      <ClassRules identity={identity} entry={entry} reference={reference?.guide} />
    </>;
  }

  const visible = classes.filter((item) => findText([item.name, ...item.specs.map(displaySpec)], query));
  return <>
    <ReferenceHeading route={base} title="Classes & Specs" subtitle="Browse rotation benchmarks, stat priorities, and how AnalyzeForever interprets a spec’s casts." />
    {route.entry && <p className="ref-empty">This class could not be found.</p>}
    <div className="ref-controls"><Search label="Search classes, specs, or alternate builds" value={query} onChange={setQuery} /></div>
    {!visible.length ? <p className="ref-empty" role="status">No classes or specs match your search.</p> : <section className="ref-tile-group">
      <h2>Classes <small>{visible.length}</small></h2>
      <div className="ref-tiles">{visible.map((item) => {
        const match = query.trim() ? item.specs.find((name) => findText([displaySpec(name)], query)) : undefined;
        return <Tile key={item.id} title={item.name} subtitle={item.specs.map(displaySpec).join(' · ')} src={classIcon(item.name)}
          href={referenceHref({ ...base, entry: item.id, detail: match && slug(displaySpec(match)) })} />;
      })}</div>
    </section>}
  </>;
}

