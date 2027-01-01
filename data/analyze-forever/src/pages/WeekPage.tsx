import { Fragment, useEffect, useMemo, useState, type ReactNode } from 'react';
import { navigate } from '../App';
import { change, compileWeek, GOLD_SHARE, nextWeek, ownPulls, sharedParses, TYPICAL_GOLD, weekFrom, weekName, weekStart, type Role, type Week, type WeekPlayer } from '../analysis/week';
import { parseColor } from '../components/Gameplay';
import { LoadError } from '../components/LoadError';
import { Loading } from '../components/Loading';
import { AskReport } from '../components/AskReport';
import { day } from '../components/WeekAnswer';
import { ReportProblem } from '../components/ReportProblem';
import { PlayerName } from '../components/Spend';
import { NotSignedIn } from '../wcl/api';
import { fmtGold, PRICE_CREDIT } from '../wcl/prices';
import { addPersonalLogs, findGuild, knownGuilds, loadGuild, loadLogList, loadRoster, loadWeek, type Guild, type Member, type WeekData } from '../wcl/week';
import './week.css';

const text = (e: unknown) => String((e as Error).message ?? e);
const ROLES: Record<Role, string> = { tank: 'Tank', healer: 'Healer', dps: 'Damage' };

// ---------- Picking a guild ----------

export function GuildPicker() {
  const [input, setInput] = useState('');
  const [error, setError] = useState<{ message: string; signIn?: string } | null>(null);
  const [busy, setBusy] = useState(false);
  const known = knownGuilds();
  const matching = known.filter((g) => g.name.toLowerCase().includes(input.trim().toLowerCase()));

  async function open() {
    if (!input.trim()) return;
    setBusy(true);
    setError(null);
    try {
      navigate(`/week/${await findGuild(input)}`);
    } catch (e) {
      setError({ message: text(e), signIn: e instanceof NotSignedIn ? e.host : undefined });
      setBusy(false);
    }
  }

  return (
    <div className="home">
      <h1 className="hero">Weekly report</h1>
      <p className="lead">
        Every raid a guild logged in a week, added up per player: the best parse on each boss, the gold spent on consumables and one score to compare.
      </p>
      <div className="analyze-row">
        <input aria-label="Guild" value={input} onChange={(e) => setInput(e.target.value)} onKeyDown={(e) => e.key === 'Enter' && !busy && void open()}
          placeholder="Link to the guild, one of its logs or a member" />
        <button className="primary" disabled={busy} onClick={() => void open()}>{busy ? 'Looking…' : 'Open ›'}</button>
      </div>
      {error && (error.signIn ? <LoadError message={error.message} signInTo={error.signIn} /> : <div className="error" role="alert">{error.message}</div>)}
      {known.length > 0 ? (
        <section className="examples">
          <h2>Guilds opened before</h2>
          <div className="home-actions">
            {(matching.length ? matching : known).map((g) => (
              <a key={g.id} className="example" href={`#/week/${g.id}`}><b>{g.name} ›</b><span>{g.region ?? 'Unknown region'}</span></a>
            ))}
          </div>
        </section>
      ) : <p className="muted small">Warcraft Logs cannot look up Forever guilds by name. Paste a link once and the guild can be found by name here.</p>}
    </div>
  );
}

// ---------- The report ----------

interface Loaded { guild: Guild; start: number; data: WeekData }
type State = { status: 'loading'; message: string } | { status: 'error'; message: string; signIn?: string } | ({ status: 'ok' } & Loaded);

const comparedInAddress = () => (new URLSearchParams(window.location.hash.split('?')[1]).get('compare') ?? '').split(',').filter(Boolean);

export function WeekPage({ guildID, week }: { guildID: number; week?: string }) {
  const [state, setState] = useState<State>({ status: 'loading', message: 'Loading the guild…' });
  const [run, setRun] = useState({ n: 0, fresh: false });

  useEffect(() => {
    let live = true;
    const say = (message: string) => live && setState({ status: 'loading', message });
    (async () => {
      say('Loading the guild…');
      const guild = await loadGuild(guildID);
      const asked = weekFrom(week, guild.region);
      let start = asked ?? weekStart(Date.now(), guild.region);
      let list = await loadLogList(guild.id, start);
      // Right after the reset the running week is empty, so the page opens on the one that just ended.
      if (!list.length && asked === null) list = await loadLogList(guild.id, start = nextWeek(start, -1));
      const data = await loadWeek(list, run.fresh, say);
      if (live) setState({ status: 'ok', guild, start, data });
    })().catch((e) => live && setState({ status: 'error', message: text(e), signIn: e instanceof NotSignedIn ? e.host : undefined }));
    return () => { live = false; };
  }, [guildID, week, run]);

  if (state.status === 'loading') return <Loading>{state.message}</Loading>;
  if (state.status === 'error') return <LoadError message={state.message} signInTo={state.signIn} onRetry={() => setRun({ n: run.n + 1, fresh: false })} />;
  return <WeekReport {...state} onData={(data) => setState({ ...state, data })} onRefresh={() => setRun({ n: run.n + 1, fresh: true })} />;
}

function WeekReport({ guild, start, data, onData, onRefresh }: Loaded & { onData: (data: WeekData) => void; onRefresh: () => void }) {
  const week = useMemo(() => compileWeek(data.logs, data.details, data.only), [data]);
  const [last, setLast] = useState<{ week?: Week; data?: WeekData; note: string }>({ note: 'Loading the week before, to show who went up or down…' });
  const [compared, setCompared] = useState(comparedInAddress);
  const [search, setSearch] = useState('');
  const [members, setMembers] = useState<{ list?: Member[]; error?: string }>({});
  const [personal, setPersonal] = useState<Record<string, string>>({});

  useEffect(() => {
    let live = true;
    loadRoster(guild.id).then((list) => live && setMembers({ list }), (e) => live && setMembers({ error: text(e) }));
    return () => { live = false; };
  }, [guild.id]);

  useEffect(() => {
    // After this week is on screen: it costs as much again the first time.
    let live = true;
    const before = nextWeek(start, -1);
    loadLogList(guild.id, before).then((list) => loadWeek(list, false, () => {})).then((old) => {
      if (!live) return;
      const { length } = old.failed;
      setLast({ week: compileWeek(old.logs, old.details), data: old, note: !old.entries.length ? 'No logs the week before to compare with.'
        : `▲ and ▼ show the change since the week before.${length ? ` ${length} of its logs could not be read, so some changes may be off: ${old.failed[0]!.error}` : ''}` });
    }).catch((e) => live && setLast({ note: `Could not compare with the week before: ${text(e)}` }));
    return () => { live = false; };
  }, [guild.id, start]);
  // Personal logs were added to this week only, so for those players the two weeks do not hold the same raids.
  const mixed = new Set([...data.only.values()].flatMap((names) => [...names]));
  const before: Before = (name) => mixed.has(name) ? undefined : last.week?.players.find((p) => p.name === name);

  const address = `#/week/${guild.id}/${weekName(start)}`;
  useEffect(() => {
    // Written without a page change, so the link can be shared and nothing loads again.
    history.replaceState(null, '', address + (compared.length ? `?${new URLSearchParams({ compare: compared.join(',') })}` : ''));
  }, [address, compared]);

  const toggle = (name: string) => setCompared((list) => list.includes(name) ? list.filter((n) => n !== name) : [...list, name]);
  const wanted = search.trim().toLowerCase();
  const found = week.players.filter((p) => p.name.toLowerCase().includes(wanted));
  const absent = wanted.length < 2 ? [] : (members.list ?? []).filter((m) => m.name.toLowerCase().includes(wanted) && !week.players.some((p) => p.name === m.name)).slice(0, 8);
  const chosen = compared.flatMap((name) => week.players.find((p) => p.name === name) ?? []);

  /** One search at a time: two would each add to the same old data, and one would be lost. */
  const [busy, setBusy] = useState(false);
  async function findPersonal(name: string, character: number) {
    setBusy(true);
    setPersonal((all) => ({ ...all, [name]: 'Looking through their logs…' }));
    let result: string;
    try {
      const { data: next, added } = await addPersonalLogs(data, { character, name }, start);
      onData(next);
      const unread = next.failed.length - data.failed.length;
      result = (added ? `Added ${added} log${added === 1 ? '' : 's'} from outside the guild.` : 'No other raids this week.') + (unread ? ` ${unread} could not be read.` : '');
    } catch (e) {
      result = `Could not look: ${text(e)}`;
    }
    setPersonal((all) => ({ ...all, [name]: result }));
    setBusy(false);
  }
  const personalButton = (name: string, character?: number) => (
    <span className="week-personal">
      {character && !personal[name] && <button className="secondary" disabled={busy} title="Raids they logged themselves or did with another group" onClick={() => void findPersonal(name, character)}>Look for raids outside the guild's logs</button>}
      <span className="muted small" role="status">{personal[name]}</span>
    </span>
  );

  const problem = (section: string) => data.logs[0] && (
    <ReportProblem players={week.players.map((p) => p.name)} context={{
      reportCode: data.logs[0].code, tab: 'Weekly report', section,
      snapshot: () => ({ guild: guild.id, week: weekName(start), logs: data.logs.map((l) => l.code), players: week.players.map(({ name, score, parse, copper, ratio, pulls }) => ({ name, score, parse, copper, ratio, pulls })) }),
    }} />
  );
  const running = nextWeek(start) > Date.now();
  const comparison = chosen.length > 0 && <Compare players={chosen} before={before} week={week} onRemove={toggle} onClear={() => setCompared([])} />;

  return (
    <div className="week-page">
      <div className="page-head">
        <nav className="report-nav" aria-label="Weekly report">
          <a className="nav-button" href="#/week" title="Pick another guild" aria-label="Pick another guild">
            <svg viewBox="0 0 16 16" aria-hidden="true"><path d="M13.5 8h-11M7 3.5 2.5 8 7 12.5" /></svg>
          </a>
          <a className="nav-button" href={`https://forever.warcraftlogs.com/guild/id/${guild.id}`} target="_blank" rel="noreferrer" title="Open this guild on Warcraft Logs in a new tab" aria-label="Open this guild on Warcraft Logs in a new tab">
            <img src="/warcraft-logs.png" alt="" width={24} height={24} />
          </a>
        </nav>
        <div>
          <h2>{guild.name}</h2>
          <div className="muted">Raid week {day(start)} to {day(nextWeek(start))}{running && ', still running'}</div>
        </div>
        <div className="week-steps">
          <a className="nav-link" href={`#/week/${guild.id}/${weekName(nextWeek(start, -1))}`}>‹ Week before</a>
          {!running && <a className="nav-link" href={`#/week/${guild.id}/${weekName(nextWeek(start))}`}>Week after ›</a>}
          <button className="ghost" onClick={onRefresh} title="Reads every log again. This uses a large part of your hourly Warcraft Logs allowance.">Read again</button>
        </div>
      </div>

      {data.failed.length > 0 && (
        <div className="error" role="alert">
          Not counted, because they could not be read:
          <ul>{data.failed.map(({ entry, error }) => <li key={entry.code}>{entry.title}, {day(entry.startTime)}: {error}</li>)}</ul>
        </div>
      )}
      {!week.players.length && !data.failed.length && <p className="muted">This guild has no raid logs in this week.</p>}

      <div className="week-search">
        <input type="search" aria-label="Find a player" placeholder="Find a player" value={search} onChange={(e) => setSearch(e.target.value)} />
        <span className="muted small">
          {members.error ? `Members without a log cannot be searched: ${members.error}` : 'Tick players to compare them.'} <span role="status">{last.note}</span>
        </span>
      </div>
      {absent.length > 0 && (
        <ul className="week-absent">
          {absent.map((m) => <li key={m.id}><b>{m.name}</b> <span className="muted">is in the guild but in none of its logs this week.</span> {personalButton(m.name, m.id)}</li>)}
        </ul>
      )}

      {!wanted && week.players.length > 0 && <AskReport key={guild.id} region={guild.region} report={{ guild: guild.id, start, shown: data, before: last.data, compared, onCompare: toggle }} />}

      {!wanted && comparison}

      {week.players.length > 0 && (
        <section className="card table-card">
          <h3 className="prep-title">Players{problem('Players')}</h3>
          <PlayerTable players={found} searching={!!wanted} week={week} data={data} before={before} compared={compared} onCompare={toggle} personal={personalButton} />
          <p className="muted small week-note">
            The score is {100 - GOLD_SHARE * 100}% average best parse and {GOLD_SHARE * 100}% gold. Spending as much per pull as the median raider of the same raid gives {TYPICAL_GOLD} gold points, twice as much gives 100.
            Bosses killed is not part of it. Tanks are measured by damage only, so their score says little. <a href="#/reference/shared/week-score">How the score works</a> · <a href={PRICE_CREDIT.href} target="_blank" rel="noreferrer">{PRICE_CREDIT.text}</a>
          </p>
        </section>
      )}
      {/* While searching, the matches come first: the comparison is taller than the screen. */}
      {wanted && comparison}
      {data.logs.length > 0 && <LogTable data={data} />}
    </div>
  );
}

const Percent = ({ value }: { value: number }) => <b className="parse" style={{ color: parseColor(Math.floor(value)) }}>{Math.floor(value)}</b>;
const Dash = () => <span className="muted">–</span>;
const gold = (copper?: number) => copper === undefined ? <Dash /> : <span className="gold-amount">{fmtGold(copper)}</span>;
const times = (ratio?: number) => ratio === undefined ? <Dash /> : `${ratio.toFixed(2)}×`;

/** The same player in the week before; undefined when there is nothing fair to compare with. */
type Before = (name: string) => WeekPlayer | undefined;
const tenth = (value: number) => Math.round(value * 10) / 10;
const hundredth = (value: number) => Math.round(value * 100) / 100;

/** Up in green or down in red since the week before. Keeps its room when empty, so the numbers stay in line. */
function Trend({ now, before, show, digits }: { now?: number; before?: number; show: (value: number) => number; digits: number }) {
  const moved = change(now, before, show), size = moved === undefined ? '' : Math.abs(moved).toFixed(digits);
  if (moved === undefined) return <span className="week-trend" />;
  if (!Number(size)) return <span className="week-trend muted" title="The same as the week before">=</span>;
  const way = moved > 0 ? 'Up' : 'Down';
  return (
    <span className={`week-trend ${moved > 0 ? 'ok' : 'bad'}`} title={`${way} ${size} from ${show(before!).toFixed(digits)} the week before`}>
      <span aria-hidden="true">{moved > 0 ? '▲' : '▼'}</span><span className="sr-only">{way} </span>{size}
    </span>
  );
}
const bossCount = (p: WeekPlayer) => Object.keys(p.best).length;

// ---------- Side by side ----------

function Compare({ players, before, week, onRemove, onClear }: { players: WeekPlayer[]; before: Before; week: Week; onRemove: (name: string) => void; onClear: () => void }) {
  const shared = sharedParses(players);
  const bosses = week.bosses.filter((b) => players.some((p) => p.best[b.encounterID]));
  const row = (label: ReactNode, values: (number | undefined)[], show: (value: number, i: number) => ReactNode, best = true) => {
    const top = Math.max(...values.map((v) => v ?? -1));
    return (
      <tr>
        <th scope="row">{label}</th>
        {values.map((v, i) => (
          <td key={players[i]!.name} className="num">
            {v === undefined ? <><Dash /><span className="week-trend" /></> : show(v, i)}
            {best && players.length > 1 && v === top && <span className="week-top" title="Highest here" aria-label="highest here">★</span>}
          </td>
        ))}
      </tr>
    );
  };
  return (
    <section className="card table-card">
      <h3 className="prep-title">Compare<button className="report-btn" onClick={onClear}>Clear</button></h3>
      <table className="players week-compare">
        <thead><tr><td />{players.map((p) => (
          <th key={p.name} scope="col" className="num">
            <PlayerName p={p} /> <button className="week-remove" aria-label={`Remove ${p.name}`} title="Remove" onClick={() => onRemove(p.name)}>×</button>
            <div className="muted small">{p.spec} {p.className}</div>
          </th>
        ))}</tr></thead>
        <tbody>
          {row('Score', players.map((p) => p.score), (v, i) => <><b>{v.toFixed(1)}</b><Trend now={v} before={before(players[i]!.name)?.score} show={tenth} digits={1} /></>)}
          {row('Average best parse', players.map((p) => p.parse), (v, i) => <>{v.toFixed(1)}<Trend now={v} before={before(players[i]!.name)?.parse} show={tenth} digits={1} /></>)}
          {players.length > 1 && row(`Same, on the ${shared.bosses.length} boss${shared.bosses.length === 1 ? '' : 'es'} all of them killed`, shared.averages, (v) => <>{v.toFixed(1)}<span className="week-trend" /></>)}
          {row('Bosses killed', players.map(bossCount), (v) => <>{v}<span className="week-trend" /></>)}
          {row('Gold spent', players.map((p) => p.copper), (v) => <>{gold(v)}<span className="week-trend" /></>, false)}
          {row('Gold per pull', players.map((p) => p.copperPerPull), (v) => <>{gold(v)}<span className="week-trend" /></>, false)}
          {row('Compared with the median raider', players.map((p) => p.ratio), (v, i) => <>{times(v)}<Trend now={v} before={before(players[i]!.name)?.ratio} show={hundredth} digits={2} /></>)}
          <tr className="week-group"><th colSpan={players.length + 1}>Best parse per boss</th></tr>
          {bosses.map((b) => <Fragment key={b.encounterID}>{row(b.name, players.map((p) => p.best[b.encounterID]?.percent), (v, i) => {
            const best = players[i]!.best[b.encounterID]!;
            return <><a href={`#/report/${best.code}/fight/${best.fight}`} title={`${best.spec}. Open the kill`}><Percent value={v} /></a><Trend now={v} before={before(players[i]!.name)?.best[b.encounterID]?.percent} show={Math.floor} digits={0} /></>;
          })}</Fragment>)}
        </tbody>
      </table>
    </section>
  );
}

// ---------- Everyone ----------

const COLUMNS: { key: string; label: string; title?: string; value: (p: WeekPlayer) => number | undefined }[] = [
  { key: 'score', label: 'Score', value: (p) => p.score },
  { key: 'parse', label: 'Avg. best parse', title: 'Average of the best parse on each boss', value: (p) => p.parse },
  { key: 'bosses', label: 'Bosses', title: 'Different bosses killed', value: bossCount },
  { key: 'pulls', label: 'Pulls', title: 'Boss pulls, wipes included', value: (p) => p.pulls },
  { key: 'gold', label: 'Gold', title: 'Consumables used, wipes included', value: (p) => p.copper },
  { key: 'perPull', label: 'Gold per pull', value: (p) => p.copperPerPull },
  { key: 'ratio', label: 'vs. median', title: 'Gold compared with the median raider on the same pulls', value: (p) => p.ratio },
];

/** One lucky kill can top the list, so players with fewer bosses than this are hidden until asked for. */
const FEW = 3;

interface TableProps { players: WeekPlayer[]; /** Whoever is searched for is shown, however few bosses they killed. */ searching: boolean; week: Week; data: WeekData; before: Before; compared: string[]; onCompare: (name: string) => void; personal: (name: string, character?: number) => ReactNode }

function PlayerTable({ players, searching, week, data, before, compared, onCompare, personal }: TableProps) {
  const [sort, setSort] = useState({ key: 'score', down: true });
  const [role, setRole] = useState<Role | ''>('');
  const killed = week.bosses.filter((b) => b.kills);
  const [least, setLeast] = useState(Math.min(FEW, killed.length));
  const [open, setOpen] = useState<string | null>(null);
  const value = COLUMNS.find((c) => c.key === sort.key)!.value;
  const shown = players.filter((p) => (!role || p.role === role) && (searching || bossCount(p) >= least))
    .sort((a, b) => {
      const x = value(a), y = value(b);
      // Players without a value stay at the end either way.
      return x === undefined || y === undefined ? Number(x === undefined) - Number(y === undefined) : (sort.down ? y - x : x - y) || a.name.localeCompare(b.name);
    });
  return (
    <>
      <div className="week-filters">
        <label>Role <select value={role} onChange={(e) => setRole(e.target.value as Role | '')}>
          <option value="">All</option>
          {(Object.keys(ROLES) as Role[]).map((r) => <option key={r} value={r}>{ROLES[r]}</option>)}
        </select></label>
        <label>Bosses killed <select value={least} onChange={(e) => setLeast(Number(e.target.value))}>
          <option value={0}>Any</option>
          {killed.map((_, i) => <option key={i} value={i + 1}>At least {i + 1}</option>)}
        </select></label>
        <span className="muted small">{shown.length} of {week.players.length} players</span>
      </div>
      <div className="week-scroll">
        <table className="players spend-table">
          <thead>
            <tr>
              <th><span className="sr-only">Compare</span></th>
              <th>Player</th>
              <th>Spec</th>
              {COLUMNS.map((c) => (
                <th key={c.key} className={`num${sort.key === c.key ? ' sorted' : ''}`} title={c.title} aria-sort={sort.key === c.key ? (sort.down ? 'descending' : 'ascending') : undefined}>
                  <button className="sort-btn" onClick={() => setSort({ key: c.key, down: sort.key === c.key ? !sort.down : true })}>{c.label}{sort.key === c.key && (sort.down ? ' ▾' : ' ▴')}</button>
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {shown.map((p) => ({ p, old: before(p.name) })).map(({ p, old }) => (
              <Fragment key={p.name}>
                <tr>
                  <td><input type="checkbox" aria-label={`Compare ${p.name}`} checked={compared.includes(p.name)} onChange={() => onCompare(p.name)} /></td>
                  <td>
                    <button type="button" className="player-toggle" aria-expanded={open === p.name} onClick={() => setOpen(open === p.name ? null : p.name)}>
                      <PlayerName p={p} /><small>{open === p.name ? '▾' : '▸'}</small>
                    </button>
                  </td>
                  <td className="muted">{p.spec ?? ''}{p.role === 'tank' && <span className="tag" title="Parses measure a tank's damage only">Tank</span>}</td>
                  <td className="num"><b>{p.score?.toFixed(1) ?? <Dash />}</b><Trend now={p.score} before={old?.score} show={tenth} digits={1} /></td>
                  <td className="num">{p.parse?.toFixed(1) ?? <Dash />}<Trend now={p.parse} before={old?.parse} show={tenth} digits={1} /></td>
                  <td className="num">{bossCount(p)}<span className="muted"> / {killed.length}</span></td>
                  <td className="num">{p.pulls}</td>
                  <td className="num">{gold(p.copper)}</td>
                  <td className="num">{gold(p.copperPerPull)}</td>
                  <td className="num">{times(p.ratio)}<Trend now={p.ratio} before={old?.ratio} show={hundredth} digits={2} /></td>
                </tr>
                {open === p.name && <tr className="week-detail"><td colSpan={3 + COLUMNS.length}><PlayerDetail player={p} old={old} week={week} data={data}>{personal(p.name, p.character)}</PlayerDetail></td></tr>}
              </Fragment>
            ))}
            {!shown.length && <tr><td colSpan={3 + COLUMNS.length} className="muted">No player matches.</td></tr>}
          </tbody>
        </table>
      </div>
    </>
  );
}

function PlayerDetail({ player, old, week, data, children }: { player: WeekPlayer; old?: WeekPlayer; week: Week; data: WeekData; children: ReactNode }) {
  return (
    <>
      <div className="week-bosses">
        {week.bosses.filter((b) => b.kills).map((b) => {
          const best = player.best[b.encounterID];
          return best ? (
            <span key={b.encounterID}>
              <a href={`#/report/${best.code}/fight/${best.fight}`} title={`${best.spec}. Open the kill`}><Percent value={best.percent} /> {b.name}</a>
              <Trend now={best.percent} before={old?.best[b.encounterID]?.percent} show={Math.floor} digits={0} />
            </span>
          ) : <span key={b.encounterID} className="muted">– {b.name}</span>;
        })}
      </div>
      <ul className="week-raids">
        {player.raids.map((r) => ({ r, log: data.logs.find((l) => l.code === r.code)! })).sort((a, b) => a.log.startTime - b.log.startTime).map(({ r, log }) => {
          return (
            <li key={r.code}>
              <a href={`#/report/${r.code}`}>{log.title}</a> <span className="muted">{day(log.startTime)} · {r.pulls} pull{r.pulls === 1 ? '' : 's'}{data.only.has(r.code) && ' · outside the guild\'s logs'}</span>{' '}
              {gold(r.copper)} {r.typical !== undefined && <span className="muted">(median raider {fmtGold(r.typical)})</span>}
            </li>
          );
        })}
      </ul>
      {children}
    </>
  );
}

// ---------- The logs behind it ----------

function LogTable({ data }: { data: WeekData }) {
  const own = useMemo(() => ownPulls(data.logs, new Set(data.only.keys())), [data]);
  return (
    <section className="card table-card">
      <h3 className="prep-title">Logs of this week</h3>
      <table className="players spend-table">
        <thead><tr><th>Log</th><th>Logged by</th><th>Started</th><th className="num">Bosses killed</th><th className="num">Pulls</th><th className="num">Pulls counted</th></tr></thead>
        <tbody>
          {[...data.logs].sort((a, b) => a.startTime - b.startTime).map((log) => (
            <tr key={log.code}>
              <td><a href={`#/report/${log.code}`}>{log.title}</a></td>
              <td>{log.owner ?? <Dash />}</td>
              <td>{new Date(log.startTime).toLocaleString(undefined, { weekday: 'short', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' })}</td>
              <td className="num">{new Set(log.pulls.filter((p) => p.kill).map((p) => p.encounterID)).size}</td>
              <td className="num">{log.pulls.length}</td>
              <td className="num">{own.get(log.code)?.size ?? 0}</td>
            </tr>
          ))}
        </tbody>
      </table>
      <p className="muted small week-note">A raid logged by several players counts once: each pull is read from one log only. Dungeon bosses are left out.</p>
    </section>
  );
}

export default function WeekRoute({ guildID, week }: { guildID?: number; week?: string }) {
  return guildID ? <WeekPage guildID={guildID} week={week} /> : <GuildPicker />;
}
