import { useId, useLayoutEffect, useRef } from 'react';
import { InfoCard } from '../components/InfoCard';
import { useHoverCard } from '../components/useHoverCard';
import { itemPriceUrl } from '../wcl/prices';
import { wowheadUrl } from '../wcl/wowhead';
import { GameIcon } from './ui';

const siteIcons = import.meta.env.BASE_URL + 'reference-icons/';

export function ItemIcon({ id, name, icon }: { id: number; name: string; icon: string }) {
  const cardID = useId();
  const trigger = useRef<HTMLButtonElement>(null);
  const links = useRef<HTMLDivElement>(null);
  const firstLink = useRef<HTMLAnchorElement>(null);
  const focusLinks = useRef(false);
  const { card, cardProps, triggerProps, show, close } = useHoverCard<true>();
  const hover = triggerProps(true);
  const source = { kind: 'item', id } as const;

  useLayoutEffect(() => {
    if (card && focusLinks.current) {
      focusLinks.current = false;
      firstLink.current?.focus({ preventScroll: true });
    }
  }, [card]);

  return <>
    <button ref={trigger} className="ref-item-trigger" type="button" aria-label={'Item details for ' + name}
      aria-haspopup="dialog" aria-expanded={Boolean(card)} aria-controls={card ? cardID : undefined}
      onMouseEnter={hover.onMouseEnter} onKeyDown={hover.onKeyDown}
      onMouseLeave={() => { if (!links.current?.contains(document.activeElement)) hover.onMouseLeave(); }}
      onBlur={(event) => { if (!links.current?.contains(event.relatedTarget)) close(); }}
      onClick={(event) => {
        focusLinks.current = event.detail === 0;
        show(true, event.currentTarget);
      }}>
      <GameIcon icon={icon} />
    </button>
    {card && <InfoCard id={cardID} source={source} name={name} icon={<GameIcon icon={icon} />} anchor={card.anchor}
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
        <a href={itemPriceUrl(id)} target="_blank" rel="noreferrer" aria-label="Umbral Market" title="Umbral Market">
          <img src={siteIcons + 'umbral-market.png'} alt="" />
        </a>
      </div>} />}
  </>;
}
