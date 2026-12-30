import { useEffect } from 'react';
import { Bosses } from '../reference/Bosses';
import { Classes } from '../reference/Classes';
import { Entries } from '../reference/Entries';
import { CATEGORIES, parseReference, referenceHref, type Category } from '../reference/model';
import { GameIcon } from '../reference/GameIcon';
import './reference.css';

export default function ReferencePage({ hash }: { hash: string }) {
  const route = parseReference(hash);
  useEffect(() => {
    if (!route.rule) return;
    const target = document.getElementById('ref-rule-' + route.rule);
    target?.scrollIntoView({ block: 'center' });
    target?.classList.add('ref-linked-rule');
    return () => target?.classList.remove('ref-linked-rule');
  }, [hash, route.rule]);

  return <div className="ref-frame">
    <nav className="ref-nav" aria-label="Analysis Reference">
      {(Object.keys(CATEGORIES) as Category[]).map((category) => <a key={category}
        href={referenceHref({ category, version: route.version })} aria-current={route.category === category ? 'page' : undefined}>
        <GameIcon icon={CATEGORIES[category].icon} />{CATEGORIES[category].label}
      </a>)}
    </nav>
    <div className="ref-page">
      {route.category === 'bosses' && <Bosses route={route} />}
      {route.category === 'classes' && <Classes route={route} />}
      {(route.category === 'items' || route.category === 'shared') && <Entries key={route.category} route={route} />}
    </div>
  </div>;
}

