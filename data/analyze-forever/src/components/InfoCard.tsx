import { useEffect, useLayoutEffect, useRef, useState, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { iconUrl } from '../wcl/api';
import { getWowheadInfo, wowheadUrl, type CardSource, type WowheadInfo } from '../wcl/wowhead';
import { useHoverCard } from './useHoverCard';
import './info-card.css';

type Load = { state: 'loading' | 'missing' | 'failed' | 'none' } | { state: 'ready'; info: WowheadInfo };

interface CardContent {
  /** What Wowhead should describe; leave out when the log does not say. */
  source?: CardSource;
  name?: string;
  /** Small line under the name. */
  subtitle?: ReactNode;
  /** Defaults to Wowhead's icon. */
  icon?: ReactNode;
  /** Links or other controls for a card that can receive focus. */
  actions?: ReactNode;
  /** What the log says about it. */
  children?: ReactNode;
}

/**
 * Hover card for a spell or item: what it does (Wowhead) above what it did here (the log,
 * passed as children). It sits left of its row so the list stays readable, and stays open
 * while the pointer is on it. Pair it with useHoverCard, or wrap one element in HoverInfo.
 */
export function InfoCard({ id = 'info-card', source, name, subtitle, icon, actions, anchor, onEnter, onLeave, children }: CardContent & {
  id?: string; anchor: HTMLElement; onEnter: () => void; onLeave: () => void;
}) {
  const [load, setLoad] = useState<Load>({ state: 'loading' });
  const card = useRef<HTMLDivElement>(null);
  const kind = source?.kind, sourceID = source?.id, enchant = source?.kind === 'item' ? source.enchant : undefined;

  useEffect(() => {
    // The log's ids for melee swings, falling and the like are other spells on Wowhead.
    if (!kind || !sourceID || (kind === 'spell' && sourceID < 10)) { setLoad({ state: 'none' }); return; }
    let live = true;
    setLoad({ state: 'loading' });
    getWowheadInfo(kind === 'item' ? { kind, id: sourceID, enchant } : { kind, id: sourceID }).then(
      info => { if (live) setLoad(info ? { state: 'ready', info } : { state: 'missing' }); },
      () => { if (live) setLoad({ state: 'failed' }); },
    );
    return () => { live = false; };
  }, [kind, sourceID, enchant]);

  // Runs after every render because the card's height changes once the text arrives.
  useLayoutEffect(() => {
    const element = card.current;
    if (!element) return;
    const gap = 10, row = anchor.getBoundingClientRect(), { width, height } = element.getBoundingClientRect();
    const beside = row.left - gap - width >= gap;
    const left = beside ? row.left - gap - width : Math.max(gap, Math.min(row.left, innerWidth - width - gap));
    const below = row.bottom + gap + height <= innerHeight ? row.bottom + gap : row.top - gap - height;
    const top = beside ? row.top - 8 : below;
    element.style.left = `${left}px`;
    element.style.top = `${Math.max(gap, Math.min(top, innerHeight - height - gap))}px`;
  });

  const info = load.state === 'ready' ? load.info : null;
  const text = kind === 'item' ? 'item text' : 'spell text';
  const picture = icon ?? (info?.icon && info.icon !== 'temp' ? <img src={iconUrl(info.icon)} alt="" /> : null);
  return createPortal(
    <div className="info-card" role={actions ? 'dialog' : 'tooltip'} aria-label={actions ? name : undefined}
      id={id} ref={card} onMouseEnter={onEnter} onMouseLeave={onLeave}>
      {name && (
        <header>
          {picture}
          <div><strong className={info?.quality !== undefined ? `quality-${info.quality}` : undefined}>{name}</strong>{subtitle && <span>{subtitle}</span>}</div>
        </header>
      )}
      {info && info.facts.length > 0 && <p className="info-card-facts">{info.facts.map(fact => <span key={fact}>{fact}</span>)}</p>}
      {info?.fromAura && <p className="info-card-label">While active</p>}
      {info && (info.description.length > 0
        ? <div className={`info-card-text ${kind}`}>
            {info.description.map((line, index) => <p key={index}>{line.map((part, i) => part.strong ? <b key={i}>{part.text}</b> : part.text)}</p>)}
          </div>
        // A shirt or a plain gray item has nothing beyond its level and slot.
        : kind === 'spell' && <p className="muted">Wowhead has no description for this spell.</p>)}
      {load.state === 'loading' && <p className="muted">Loading {text}…</p>}
      {load.state === 'missing' && <p className="muted">Wowhead has no entry for this {kind}.</p>}
      {load.state === 'failed' && <p className="muted">Could not load the {text} from Wowhead.</p>}
      {children && <section>{children}</section>}
      {actions ? <footer>{actions}</footer> : info && source &&
        <footer>{kind === 'item' ? 'Item' : 'Spell'} text from <a href={wowheadUrl(source)} target="_blank" rel="noreferrer">Wowhead ↗</a></footer>}
    </div>,
    // Full screen draws only what is inside its element.
    document.fullscreenElement ?? document.body,
  );
}

/** One element with its own card. `card` is the part from the log. */
export function HoverInfo({ card: content, children, ...about }: Omit<CardContent, 'children'> & { card?: ReactNode; children: ReactNode }) {
  const { card, cardProps, triggerProps } = useHoverCard<true>();
  return (
    <span className="hover-anchor" tabIndex={0} {...triggerProps(true)}>
      {children}
      {card && <InfoCard {...about} anchor={card.anchor} {...cardProps}>{content}</InfoCard>}
    </span>
  );
}
