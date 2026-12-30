import { useState } from 'react';
import { ITEMS_REFERENCE } from './items';
import { SHARED_REFERENCE } from './shared';
import { ItemIcon } from './ItemIcon';
import { ItemLists } from './ItemLists';
import { findText, plainText, referenceHref, type ReferenceRoute } from './model';
import { GameIcon } from './GameIcon';
import { Filter, ReferenceFlag, ReferenceHeading, ReportHint, RuleRow, Search } from './ui';

const ALL = 'All';

export function Entries({ route }: { route: ReferenceRoute }) {
  const isItems = route.category === 'items';
  const entries = isItems ? ITEMS_REFERENCE : SHARED_REFERENCE;
  const [query, setQuery] = useState('');
  const [filter, setFilter] = useState(ALL);
  const groups = [...new Set(entries.map((entry) => entry.group))];
  const visible = entries.filter((entry) => (filter === ALL || entry.group === filter)
    && findText([entry.title, entry.subtitle, entry.group, ...entry.rules.map((rule) => rule.title + ' ' + plainText(rule.text))], query));
  const selected = visible.find((entry) => entry.id === route.entry) ?? visible[0];
  const reportEntry = selected && {
    route: { ...route, entry: selected.id },
    title: selected.title,
    rules: selected.rules,
    sources: selected.rules.flatMap((rule) => rule.sources).filter((source, i, all) => all.findIndex((other) => other.url === source.url) === i),
  };

  return <>
    <ReferenceHeading route={route} title={isItems ? 'Items & Consumables' : 'Shared Rules'}
      subtitle={isItems ? 'See how we recognize consumables, infer their use, and decide what to price.' : 'Decisions that apply across encounters, classes, and reports.'} />
    {route.entry && !entries.some((entry) => entry.id === route.entry) && <p className="ref-empty">This reference entry could not be found.</p>}
    <div className="ref-controls">
      <Search label={isItems ? 'Search items, buffs, or rules' : 'Search rules'} value={query} onChange={setQuery} />
      <Filter label={isItems ? 'Item groups' : 'Rule groups'} value={filter} options={[ALL, ...groups]} onChange={setFilter} />
    </div>
    {selected && reportEntry ? <div className="ref-split ref-entry-browser">
      <nav className="ref-entry-list" aria-label={isItems ? 'Items and consumable rules' : 'Shared rules'}>
        {groups.map((group) => {
          const members = visible.filter((entry) => entry.group === group);
          return members.length > 0 && <div key={group} className="ref-entry-group">
            <h2>{group}</h2>
            {members.map((entry) => <div className="ref-entry-row" key={entry.id}>
              {entry.itemID ? <ItemIcon id={entry.itemID} name={entry.title} icon={entry.icon} /> : <GameIcon icon={entry.icon} />}
              <a className="ref-entry-link" href={referenceHref({ ...route, entry: entry.id, detail: undefined, rule: undefined })}
                aria-current={entry.id === selected.id ? 'page' : undefined}>
                <span><strong>{entry.title}</strong><small>{entry.subtitle}</small></span><i aria-hidden="true">›</i>
              </a>
            </div>)}
          </div>;
        })}
      </nav>
      <div className="ref-panel">
        <div className="ref-detail-head">
          {selected.itemID ? <ItemIcon key={selected.id} id={selected.itemID} name={selected.title} icon={selected.icon} /> : <GameIcon icon={selected.icon} />}
          <div><h2>{selected.title}</h2><p>{selected.subtitle}</p></div>
          <ReferenceFlag entry={reportEntry} prominent /></div>
        <ReportHint />
        {selected.rules.map((rule) => <RuleRow key={rule.id} entry={reportEntry} rule={rule}>
          {rule.items && <ItemLists lists={rule.items} />}
        </RuleRow>)}
      </div>
    </div> : <p className="ref-empty" role="status">No entries match your search.</p>}
  </>;
}

