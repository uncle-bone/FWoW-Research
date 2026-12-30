import { useEffect, useId, useLayoutEffect, useRef, useState } from 'react';
import { ITEM_BY_SPELL, ITEM_ICON, itemName } from '../analysis/itemIds';
import { InfoCard } from '../components/InfoCard';
import { useHoverCard } from '../components/useHoverCard';
import { itemPriceUrl } from '../wcl/prices';
import { getWowheadInfo, wowheadUrl, type CardSource } from '../wcl/wowhead';
import { GameIcon } from './GameIcon';
import { SPELL_ICONS } from './spells';

const siteIcons = import.meta.env.BASE_URL + 'reference-icons/';

/** An icon that opens a card with Wowhead's text and links. */
function InfoIcon({ source, name, icon, src }: { source: CardSource; name: string; icon?: string; src?: string }) {
  const cardID = useId();
  const trigger = useRef<HTMLButtonElement>(null);
  const links = useRef<HTMLDivElement>(null);
  const firstLink = useRef<HTMLAnchorElement>(null);
  const focusLinks = useRef(false);
  const { card, cardProps, triggerProps, show, close } = useHoverCard<true>();
  const hover = triggerProps(true);

  useLayoutEffect(() => {
    if (card && focusLinks.current) {
      focusLinks.current = false;
      firstLink.current?.focus({ preventScroll: true });
    }
  }, [card]);

  return <>
    <button ref={trigger} className="ref-item-trigger" type="button" aria-label={(source.kind === 'item' ? 'Item' : 'Spell') + ' details for ' + name}
      aria-haspopup="dialog" aria-expanded={Boolean(card)} aria-controls={card ? cardID : undefined}
      onMouseEnter={hover.onMouseEnter} onKeyDown={hover.onKeyDown}
      onMouseLeave={() => { if (!links.current?.contains(document.activeElement)) hover.onMouseLeave(); }}
      onBlur={(event) => { if (!links.current?.contains(event.relatedTarget)) close(); }}
      onClick={(event) => {
        focusLinks.current = event.detail === 0;
        show(true, event.currentTarget);
      }}>
      <GameIcon icon={icon} src={src} />
    </button>
    {card && <InfoCard id={cardID} source={source} name={name} icon={<GameIcon icon={icon} src={src} />} anchor={card.anchor}
      onEnter={cardProps.onEnter} onLeave={() => { if (!links.current?.contains(document.activeElement)) cardProps.onLeave(); }}
      actions={<div className="info-card-actions" ref={links} onFocus={cardProps.onEnter}
        onBlur={(event) => { if (!event.currentTarget.contains(event.relatedTarget)) close(); }}
        onKeyDown={(event) => {
          if (event.key !== 'Escape' && !(event.key === 'Tab' && event.shiftKey && event.target === firstLink.current)) return;
          event.preventDefault();
          trigger.current?.focus({ preventScroll: true });
          close();
        }}>
        <a ref={firstLink} href={wowheadUrl(source)} target="_blank" rel="noreferrer" aria-label="Wowhead" title="Wowhead">
          <img src={siteIcons + 'wowhead.png'} alt="" />
        </a>
        {source.kind === 'item' && <a href={itemPriceUrl(source.id)} target="_blank" rel="noreferrer" aria-label="Umbral Market" title="Umbral Market">
          <img src={siteIcons + 'umbral-market.png'} alt="" />
        </a>}
      </div>} />}
  </>;
}

export const ItemIcon = ({ id, name, icon }: { id: number; name: string; icon: string }) =>
  <InfoIcon source={{ kind: 'item', id }} name={name} icon={icon} />;

/** A spell's icon and card. The spell of using an item, such as a potion, shows the item. `src` is a picture to use instead. */
export function SpellIcon({ id, name, src }: { id: number; name: string; src?: string }) {
  const item = ITEM_BY_SPELL[id];
  const known = SPELL_ICONS[id];
  const [loaded, setLoaded] = useState<{ id: number; icon?: string }>();
  const ask = Boolean(id) && !item && !known && !src;
  useEffect(() => {
    if (!ask) return;
    let active = true;
    getWowheadInfo({ kind: 'spell', id }).then((info) => { if (active) setLoaded({ id, icon: info?.icon }); }).catch(() => {});
    return () => { active = false; };
  }, [ask, id]);
  if (item) return <ItemIcon id={item} name={itemName(id) ?? name} icon={ITEM_ICON[item]!} />;
  return <InfoIcon source={{ kind: 'spell', id }} name={name} icon={known ?? (loaded?.id === id ? loaded.icon : undefined)} src={src} />;
}
