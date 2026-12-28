import { useEffect, useState, type ReactNode } from 'react';
import { ReportProblem } from '../components/ReportProblem';
import { GAME_VERSIONS } from '../analysis/gameVersion';
import { iconUrl } from '../wcl/api';
import { getWowheadInfo } from '../wcl/wowhead';
import { CATEGORIES, referenceHref, type ReferenceRoute, type Rule, type Source } from './model';

export function GameIcon({ icon, src }: { icon?: string; src?: string }) {
  const primary = src ?? iconUrl(icon);
  const [failed, setFailed] = useState<{ primary: string; attempt: number }>();
  const attempt = failed?.primary === primary ? failed.attempt : 0;
  const image = attempt === 0 ? primary : iconUrl();
  return attempt < 2 ? <img className="ref-icon" src={image} alt="" onError={() => setFailed({ primary, attempt: attempt + 1 })} /> :
    <span className="ref-icon ref-icon-empty" aria-hidden="true">?</span>;
}

export function SpellIcon({ id }: { id: number }) {
  const [loaded, setLoaded] = useState<{ id: number; icon?: string }>();
  useEffect(() => {
    if (!id) return;
    let active = true;
    getWowheadInfo({ kind: 'spell', id }).then((info) => { if (active) setLoaded({ id, icon: info?.icon }); }).catch(() => {});
    return () => { active = false; };
  }, [id]);
  return <GameIcon icon={loaded?.id === id ? loaded.icon : undefined} />;
}

export function Sources({ sources }: { sources: readonly Source[] }) {
  return <span className="ref-sources">{sources.map((source) => <a key={source.url + source.name} href={source.url}
    target="_blank" rel="noreferrer">{source.name} <span aria-hidden="true">↗</span></a>)}</span>;
}

export interface ReportEntry {
  route: ReferenceRoute;
  title: string;
  sources?: readonly Source[];
  rules?: readonly Rule[];
}

export function ReferenceFlag({ entry, rule, prominent = false }: { entry: ReportEntry; rule?: Rule; prominent?: boolean }) {
  const sources = rule?.sources ?? entry.sources ?? [];
  const href = referenceHref({ ...entry.route, rule: rule?.id }, true);
  return <ReportProblem key={href} prominent={prominent} compact={!prominent} context={{
    tab: 'Analysis Reference › ' + CATEGORIES[entry.route.category].label,
    section: rule?.title ?? entry.title,
    reference: { entry: entry.title, rule: rule?.title, version: entry.route.version,
      guideVersion: rule?.version !== entry.route.version ? rule?.version : undefined,
      sources: [...new Set(sources.map((source) => source.name))].join(', '), href },
    snapshot: () => ({ selectedVersion: entry.route.version, rules: rule ? [rule] : entry.rules, sources }),
  }} />;
}

export function RuleRow({ rule, entry, children }: { rule: Rule; entry: ReportEntry; children?: ReactNode }) {
  return <section className="ref-rule" id={'ref-rule-' + rule.id}>
    <div className="ref-rule-head">
      <h3>{rule.title}</h3>
      <div className="ref-rule-actions"><Sources sources={rule.sources} /><ReferenceFlag entry={entry} rule={rule} /></div>
    </div>
    {rule.version && rule.version !== entry.route.version && <p className="ref-carried">Guide from {rule.version}</p>}
    <p>{rule.text}</p>
    {children}
  </section>;
}

export const ReportHint = () => <p className="ref-report-hint"><strong>See an issue?</strong> Use the flag next to a rule to report it.</p>;

export function VersionPicker({ route }: { route: ReferenceRoute }) {
  return <label className="ref-version">Game version <select value={route.version}
    onChange={(event) => { location.hash = referenceHref({ ...route, version: event.currentTarget.value, rule: undefined }); }}>
    {GAME_VERSIONS.map(({ id }) => <option key={id}>{id}</option>)}
  </select></label>;
}

export function Filter({ label, value, options, onChange }: { label: string; value: string; options: string[]; onChange: (value: string) => void }) {
  return <div className="ref-filters" role="group" aria-label={label}>{options.map((option) => <button key={option} type="button"
    aria-pressed={option === value} onClick={() => onChange(option)}>{option}</button>)}</div>;
}

export function Search({ label, value, onChange }: { label: string; value: string; onChange: (value: string) => void }) {
  return <input className="ref-search" type="search" aria-label={label} placeholder={label} value={value}
    onChange={(event) => onChange(event.currentTarget.value)} />;
}

export function Tile({ title, subtitle, icon, src, href }: { title: string; subtitle: string; icon?: string; src?: string; href: string }) {
  return <a className="ref-tile" href={href}><GameIcon icon={icon} src={src} /><span><strong>{title}</strong><small>{subtitle}</small></span><i aria-hidden="true">›</i></a>;
}

export function BreadCrumbs({ links, title }: { links: { href: string; text: string }[]; title: string }) {
  return <nav className="ref-crumbs" aria-label="Breadcrumb">{links.map(({ href, text }) =>
    <span key={href}><a href={href}>{text}</a><i aria-hidden="true">›</i></span>)}<strong aria-current="page">{title}</strong></nav>;
}

export function ReferenceHeading({ title, subtitle, route, icon, src }: { title: string; subtitle: string; route: ReferenceRoute; icon?: string; src?: string }) {
  return <div className={'ref-heading' + (icon || src ? ' ref-hero' : '')}>
    {(icon || src) && <GameIcon icon={icon} src={src} />}
    <div><h1>{title}</h1><p>{subtitle}</p></div>
    <VersionPicker route={route} />
  </div>;
}

