import { useEffect, useRef, useState, type FocusEvent, type KeyboardEvent, type MouseEvent } from 'react';

/** Closes the card that is open now; each table cell has its own hook, but only one card shows. */
let closeOpenCard: (() => void) | null = null;

/**
 * Opens a card for the hovered or keyboard-focused element. Spread `triggerProps(value)` on
 * each element that has a card and `cardProps` on the card itself.
 */
export function useHoverCard<T>() {
  const [card, setCard] = useState<{ value: T; anchor: HTMLElement } | null>(null);
  const timer = useRef(0);
  const keep = () => window.clearTimeout(timer.current);
  const show = (value: T, anchor: HTMLElement) => {
    keep();
    if (closeOpenCard !== close) closeOpenCard?.();
    closeOpenCard = close;
    setCard({ value, anchor });
  };
  const open = (value: T, anchor: HTMLElement) => {
    keep();
    timer.current = window.setTimeout(() => show(value, anchor), 120);
  };
  // Leaving waits a moment, so the mouse can cross the gap between element and card.
  const leave = () => { keep(); timer.current = window.setTimeout(() => setCard(null), 220); };
  const close = () => { keep(); setCard(null); };
  useEffect(() => () => window.clearTimeout(timer.current), []);

  // The card has a fixed position, so scrolling anything but the card would strand it.
  const isOpen = card !== null;
  useEffect(() => {
    if (!isOpen) return;
    const onScroll = (event: Event) => {
      if (event.target instanceof Element && event.target.closest('.info-card')) return;
      window.clearTimeout(timer.current);
      setCard(null);
    };
    window.addEventListener('scroll', onScroll, true);
    return () => window.removeEventListener('scroll', onScroll, true);
  }, [isOpen]);

  return {
    card,
    show,
    close,
    cardProps: { onEnter: keep, onLeave: leave },
    triggerProps: (value: T) => ({
      onMouseEnter: (event: MouseEvent<HTMLElement>) => open(value, event.currentTarget),
      onMouseLeave: leave,
      onFocus: (event: FocusEvent<HTMLElement>) => { if (event.target.matches(':focus-visible')) open(value, event.currentTarget); },
      onBlur: close,
      onKeyDown: (event: KeyboardEvent<HTMLElement>) => { if (event.key === 'Escape') close(); },
    }),
  };
}
