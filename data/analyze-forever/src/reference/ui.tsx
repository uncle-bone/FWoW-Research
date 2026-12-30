import type { ReactNode } from 'react';
import { ReportProblem } from '../components/ReportProblem';
import { GAME_VERSIONS } from '../analysis/gameVersion';
import { GameIcon } from './GameIcon';
import { ItemIcon, SpellIcon } from './ItemIcon';
import { linkedItemIcon } from './itemLinks';
import { CATEGORIES, parseReference, plainText, referenceHref, splitLinks, type ReferenceRoute, type Rule, type Source } from './model';

export function Sources({ sources }: { sources: readonly Source[] }) {
  return <span className="ref-sources">{sources.map((source) => <a key={source.url + source.name} href={source.url}
    target="_blank" rel="noreferrer">{source.name} <span aria-hidden="true">↗</span></a>)}</span>;
}

/** A text with its links: other pages of the reference as words, items and spells as icons with their card. */
export function LinkedText({ text, version }: { text: string; version: string }) {
  const parts = splitLinks(text);
  return <>{parts.map((part, i) => {
    if (i % 3 === 0) return part;
    if (i % 3 === 2) return null;
    const path = parts[i + 1]!;
    if (path.startsWith('item/')) return <ItemIcon key={i} id={Number(path.slice(5))} name={part} icon={linkedItemIcon(Number(path.slice(5)))!} />;
    return path.startsWith('spell/') ? <SpellIcon key={i} id={Number(path.slice(6))} name={part} />
      : <a key={i} href={referenceHref({ ...parseReference('#/reference/' + path), version })}>{part}</a>;
  })}</>;
}

/** A rule's text: paragraphs, and lists of lines that start with "- ". */
function RuleText({ text, version }: { text: string; version: string }) {
  return <>{text.split(/\n+(?=- )|\n{2,}/).reduce<string[][]>((blocks, part) => {
    const last = blocks.at(-1);
    if (part.startsWith('- ') && last?.[0]!.startsWith('- ')) last.push(part); else blocks.push([part]);
    return blocks;
  }, []).map((parts, i) => parts[0]!.startsWith('- ')
    ? <ul key={i} className={parts[0]!.includes('](spell/') ? 'ref-spell-list' : undefined}>{parts.map((part) => <li key={part}><LinkedText text={part.slice(2)} version={version} /></li>)}</ul>
    : <p key={i}><LinkedText text={parts[0]!} version={version} /></p>)}</>;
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
    snapshot: () => ({ selectedVersion: entry.route.version, rules: (rule ? [rule] : entry.rules)?.map((r) => ({ ...r, text: plainText(r.text) })), sources }),
  }} />;
}

export function RuleRow({ rule, entry, children }: { rule: Rule; entry: ReportEntry; children?: ReactNode }) {
  return <section className="ref-rule" id={'ref-rule-' + rule.id}>
    <div className="ref-rule-head">
      <h3>{rule.spell && <SpellIcon {...rule.spell} />}{rule.title}</h3>
      <div className="ref-rule-actions"><Sources sources={rule.sources} /><ReferenceFlag entry={entry} rule={rule} /></div>
    </div>
    {rule.version && rule.version !== entry.route.version && <p className="ref-carried">Guide from {rule.version}</p>}
    {(!rule.items && !rule.links || rule.intro) && <RuleText text={rule.intro ?? rule.text} version={entry.route.version} />}
    {rule.links && <ul className="ref-links">{rule.links.map(({ label, path, note, icon, src }) => <li key={label}>
      <GameIcon icon={icon} src={src} />
      <span>{path ? <a href={referenceHref({ ...parseReference('#/reference/' + path), version: entry.route.version })}>{label}</a> : <strong>{label}</strong>}
        {note && <small>{note}</small>}</span>
    </li>)}</ul>}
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

/** A tile with a wide picture on top, for a raid or a boss. */
export function SceneTile({ title, subtitle, picture, src, href }: { title: string; subtitle: string; picture: string; src?: string; href: string }) {
  return <a className="ref-scene-tile" href={href}>
    <img className="ref-scene" src={picture} alt="" width={640} height={360} loading="lazy" />
    <span className="ref-scene-name">{src && <GameIcon src={src} />}<span><strong>{title}</strong><small>{subtitle}</small></span><i aria-hidden="true">›</i></span>
  </a>;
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

