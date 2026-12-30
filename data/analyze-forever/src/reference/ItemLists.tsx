import { ITEM_BY_NAME, ITEM_ICON } from '../analysis/itemIds';
import { ItemIcon } from './ItemIcon';
import type { ItemList } from './model';

/** Items as icons with their hover cards, one row per list, or one line per item when they say what they do. A list with no exact item says "Any". */
export function ItemLists({ lists }: { lists: readonly ItemList[] }) {
  return <dl className="ref-item-lists">{lists.map(({ label, names, items: given, note }, i) => {
    const items = given ?? names.flatMap((name) => {
      const id = ITEM_BY_NAME[name];
      return id ? [{ id, name, icon: ITEM_ICON[id]! }] : [];
    });
    const listed = items.some((item) => 'effect' in item && item.effect);
    return <div key={i} className={listed ? 'ref-item-effects' : undefined}>
      {label && <dt>{label}</dt>}
      <dd>{listed ? <ul>{items.map((item) => <li key={item.id}><ItemIcon id={item.id} name={item.name} icon={item.icon} /><span>{'effect' in item && item.effect}</span></li>)}</ul>
        : items.length ? items.map((item) => <ItemIcon key={item.id} {...item} />) : 'Any'}</dd>
      {note && <dd className="ref-item-note">{note}</dd>}
    </div>;
  })}</dl>;
}
