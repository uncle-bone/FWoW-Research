import { findCallouts } from '../analysis/callouts';
import { findCooldowns } from '../analysis/cooldowns';
import { findOpportunities, totemsToLoad, type TotemCast } from '../analysis/opportunities';
import { createContext, useContext, useEffect, useMemo, useRef, useState, type MouseEvent } from 'react';
import { CLASS_COLORS, damageSources, fmtNum, fmtTime } from '../analysis/overview';
import {
  canReplay, distance, estimatedFootprint, fightDuration, mapBounds, matchingCast,
  isChillhowl, mechanicColor, positionAt, prepareReplay, raidBounds, TOSS, type Mechanic, type ReplayData,
} from '../analysis/replay';
import { getFight, type Async } from '../data';
import type { Bounds, CameraCommand, CameraSync } from '../replay/scene';
import { followBounds } from '../replay/follow';
import { abilityArt, guideURL, roomFor, type RoomInfo } from '../replay/wowf';
import type { Fight, FightData, Report } from '../types';
import { buildAddFocus, focusAt, waveOutcome, type AddFocus, type Roles } from '../analysis/adds';
import { iconUrl, loadCasts, loadPreparation } from '../wcl/api';
import { WaveDamage, waveName, waveSpan } from './AddPanel';
import { ReplayStage } from './ReplayStage';
import { InfoCard } from './InfoCard';
import { ReportProblem, type ReportContext } from './ReportProblem';
import { useHoverCard } from './useHoverCard';
import { isWrongHit, mechanicRule, RULE_TEXT, type MechanicRule } from '../analysis/mechanicRules';
import { GameVersionContext, OlderGuide } from './GameVersion';
import '../replay/theme.css';

const speeds = [.5, 1, 2, 4, 8];

const timeText = (t: number) => fmtTime(t) + '.' + Math.floor((t % 1000)/100);
const lastStep = (steps: Mechanic[], t: number) => {
  let index = steps.findIndex(step => step.start > t);
  if (index < 0) index = steps.length;
  return index - 1;
};

/** The guide's ability art when it has one, else the Warcraft Logs icon, else a question mark; a colour dot when no picture loads. */
function MechanicIcon({ id, report, fight }: { id: number; report: Report; fight: Fight }) {
  const ability = report.abilities[id];
  const sources = [abilityArt(fight, ability?.name ?? ''), iconUrl(ability?.icon), iconUrl()].filter((src): src is string => Boolean(src));
  const [failed, setFailed] = useState(0);
  const src = sources[failed];
  return src
    ? <img className="mechanic-icon" src={src} alt="" onError={() => setFailed(value => value + 1)} />
    : <span className="mechanic-dot" style={{ background:mechanicColor(id) }} aria-hidden="true" />;
}

/** Four corners, pointing out to enter full screen and in to leave it. */
function FullScreenIcon({ on }: { on: boolean }) {
  return <svg viewBox="0 0 16 16" aria-hidden="true">
    <path d={on ? 'M6 2v4H2M10 2v4h4M6 14v-4H2M10 14v-4h4' : 'M2 6V2h4M14 6V2h-4M2 10v4h4M14 10v4h-4'} />
  </svg>;
}

/** A panel on the right, filled while it is open. */
function SidePanelIcon({ open }: { open: boolean }) {
  return <svg viewBox="0 0 16 16" aria-hidden="true"><path d="M2 3h12v10H2zM10 3v10" />{open && <path d="M10 3h4v10h-4z" fill="currentColor" />}</svg>;
}

/** After a mouse click, Space should play and pause again instead of pressing the clicked button. */
const releaseFocus = (event: MouseEvent<HTMLElement>) => { if (event.detail) event.currentTarget.blur(); };

/** The whole room, widened to take in everywhere the raid went. */
function roomView(room: RoomInfo, raid: Bounds): Bounds {
  const half = room.radius + 7;
  const raidHalf = raid.span / 2;
  const minX = Math.min(room.pin[0] - half, raid.x/100 - raidHalf), maxX = Math.max(room.pin[0] + half, raid.x/100 + raidHalf);
  const minY = Math.min(room.pin[1] - half, raid.y/100 - raidHalf), maxY = Math.max(room.pin[1] + half, raid.y/100 + raidHalf);
  return { x: (minX + maxX) * 50, y: (minY + maxY) * 50, span: Math.max(maxX - minX, maxY - minY) };
}

/** Players' roles in the shown pull, so names can carry a tank or healer mark. */
const RolesContext = createContext<Roles | null>(null);
/** The shown encounter's name, which picks the guide rules for its abilities. */
const EncounterContext = createContext<string>('');

/** The guide rule for a cast and, per player it hit, whether that hit broke it. */
function useHitRule(step: Mechanic) {
  const roles = useContext(RolesContext);
  const found = mechanicRule(useContext(EncounterContext), step.name, useContext(GameVersionContext));
  const rule = found?.guide;
  const target = step.targetEstimated ? null : step.targetID;
  return { rule, version: found?.version, wrong: (id: number) => isWrongHit(rule, id, roles?.get(id), target) };
}

function RuleLine({ rule, version }: { rule: MechanicRule; version?: string }) {
  return (
    <div className="mechanic-rule">
      <OlderGuide version={version} /><strong>Should hit: {RULE_TEXT[rule.rule]}.</strong> {rule.advice}{' '}
      <span className="muted">Source: {rule.sources.map((source, i) => (
        <span key={source.url}>{i > 0 && ', '}<a href={source.url} target="_blank" rel="noreferrer">{source.name}</a></span>
      ))}</span>
    </div>
  );
}

function useRoles(report: Report, data: FightData | null): Roles | null {
  const [roles, setRoles] = useState<Roles | null>(null);
  useEffect(() => {
    if (!data) return;
    let live = true;
    loadPreparation(report.code, data.fight.id).then(
      players => live && setRoles(new Map(players.map(player => [player.id, player.role]))),
      () => live && setRoles(null),
    );
    return () => { live = false; };
  }, [report, data]);
  return roles;
}

const ROLE_MARK = {
  tank: { label: 'Tank', path: 'M8 1 2 3.5V8c0 3.3 2.6 6 6 7 3.4-1 6-3.7 6-7V3.5Z' },
  healer: { label: 'Healer', path: 'M6 2h4v4h4v4h-4v4H6v-4H2V6h4Z' },
} as const;

/** A player's name in class colour, with a small mark for tanks and healers. */
function PlayerName({ id, report, wrong = false }: { id: number; report: Report; wrong?: boolean }) {
  const roles = useContext(RolesContext);
  const actor = report.actors[id];
  const role = roles?.get(id);
  const mark = role === 'tank' || role === 'healer' ? ROLE_MARK[role] : null;
  return (
    <span className={`player-name ${wrong ? 'wrong-hit' : ''}`} style={{ color: CLASS_COLORS[actor?.subType ?? ''] }} title={wrong ? 'Should not have been hit' : undefined}>
      {mark && <svg className={`role-mark ${role}`} viewBox="0 0 16 16" role="img" aria-label={mark.label}><title>{mark.label}</title><path d={mark.path} /></svg>}
      {actor?.name ?? 'Unknown'}
    </span>
  );
}

/** Damage a cast did to each player it hit, largest first. */
function hitsByPlayer(step: Mechanic) {
  const totals = new Map<number, number>();
  for (const event of step.impacts) totals.set(event.targetID, (totals.get(event.targetID) ?? 0) + (event.amount ?? 0) + (event.absorbed ?? 0));
  return [...totals].sort((a, b) => b[1] - a[1]);
}

const shortNum = (n: number) => n >= 1000 ? (n / 1000).toFixed(n >= 10_000 ? 0 : 1) + 'k' : String(Math.round(n));

function HitLine({ step, report, limit = 3 }: { step: Mechanic; report: Report; limit?: number }) {
  const hits = hitsByPlayer(step);
  const { wrong } = useHitRule(step);
  if (!hits.length) return null;
  return (
    <span className="mechanic-hits">
      {hits.slice(0, limit).map(([id, amount]) => {
        return <span key={id} className="mechanic-hit"><PlayerName id={id} report={report} wrong={wrong(id)} /> {shortNum(amount)}</span>;
      })}
      {hits.length > limit && <span className="muted"> +{hits.length - limit}</span>}
    </span>
  );
}

/** What one cast did, for the hover card. */
function CastSummary({ step, report }: { step: Mechanic; report: Report }) {
  const hits = hitsByPlayer(step), limit = 6;
  const { rule, version, wrong } = useHitRule(step);
  const target = step.targetID == null ? null : report.actors[step.targetID];
  return (
    <>
      <div className="info-card-cast">
        <span>Cast at {fmtTime(step.start)}{target && <> on <PlayerName id={step.targetID!} report={report} />{step.targetEstimated && ' (likely)'}</>}</span>
        <span>{hits.length ? `${hits.length} hit` : 'No hits logged'}</span>
      </div>
      {rule && <RuleLine rule={rule} version={version} />}
      {hits.length > 0 && <ul>
        {hits.slice(0, limit).map(([id, amount]) => (
          <li key={id}><PlayerName id={id} report={report} wrong={wrong(id)} /><span>{fmtNum(amount)}</span></li>
        ))}
        {hits.length > limit && <li className="muted">and {hits.length - limit} more</li>}
      </ul>}
    </>
  );
}

function RuleFact({ step }: { step: Mechanic }) {
  const { rule, version } = useHitRule(step);
  return rule ? <div className="mechanic-facts-hits"><dt>Should hit</dt><dd><RuleLine rule={rule} version={version} /></dd></div> : null;
}

function MechanicFacts({ replay, step, report, onSeek }: { replay: ReplayData; step: Mechanic; report: Report; onSeek: (time:number)=>void }) {
  const target = step.targetID == null ? null : report.actors[step.targetID];
  const track = step.targetID == null ? undefined : replay.data.tracks[step.targetID];
  const atStart = positionAt(track,step.start);
  const atEnd = step.success == null ? null : positionAt(track,step.success);
  const displacement = atStart && atStart.quality !== 'last seen' && atEnd && atEnd.quality !== 'last seen' && step.success !== step.start
    ? distance(atStart,atEnd) : null;
  const victims = new Set(step.impacts.map(event => event.targetID));
  const damage = step.impacts.reduce((sum,event) => sum+(event.amount ?? 0)+(event.absorbed ?? 0),0);
  const footprint = estimatedFootprint(replay,step);
  const castEnd = step.end ?? step.success;
  const impact = step.impacts[0];
  return (
    <dl className="mechanic-facts">
      <div><dt>Caster</dt><dd>{report.actors[step.sourceID]?.name ?? 'Unknown'}</dd></div>
      <div><dt>{step.end != null ? 'Channel' : 'Cast'}</dt><dd>{timeText(step.start)}{castEnd != null && castEnd !== step.start ? ' → ' + timeText(castEnd) : ''}</dd></div>
      {(target || step.abilityID === TOSS) && <div><dt>{step.targetEstimated ? 'Likely target' : 'Target'}</dt><dd>{target?.name ?? 'Unknown'}{step.targetEstimated && <span className="muted small"> · boss facing</span>}</dd></div>}
      {displacement != null && <div><dt>Net movement</dt><dd>≈ {displacement.toFixed(1)} yd</dd></div>}
      <div><dt>Logged hits</dt><dd>{victims.size} {victims.size === 1 ? 'player' : 'players'}{damage ? ' · ' + fmtNum(damage) + ' damage' : ''}</dd></div>
      <RuleFact step={step} />
      {victims.size > 0 && <div className="mechanic-facts-hits"><dt>Hit</dt><dd><HitLine step={step} report={report} limit={20} /></dd></div>}
      {impact && <div><dt>First impact</dt><dd><button type="button" className="impact-jump" onClick={()=>onSeek(impact.t)}>{timeText(impact.t)} ↗</button></dd></div>}
      {footprint && <div><dt>Estimated area</dt><dd>{footprint.radius} yd radius</dd></div>}
    </dl>
  );
}

function DamageSummary({ report, replay, time, pull }: { report: Report; replay: ReplayData; time: number | null; pull: number }) {
  const at = time == null ? null : Math.floor(time / 250) * 250;
  const sources = useMemo(() => at == null ? [] : damageSources(report,replay.data,at),[at,report,replay]);
  const total = sources.reduce((sum,item) => sum + item.total,0);
  return (
    <div>
      <div className="facts-pull muted">Pull {pull}</div>
      {!sources.length ? <span className="muted small">{time == null ? "Outside recorded pull" : "No damage yet"}</span> :
        <ul className="replay-damage-sources">
          {sources.slice(0,6).map(item => (
            <li key={item.abilityID}>
              <span>{item.name}</span><meter min="0" max={total || 1} value={item.total} aria-label={item.name + " share"} />
              <span>{total ? (100 * item.total / total).toFixed(0) : "0"}%</span>
            </li>
          ))}
        </ul>}
    </div>
  );
}

function useComparison(report: Report, fight: Fight | undefined): Async<FightData> | null {
  const [state,setState] = useState<{id:number; result:Async<FightData>} | null>(null);
  useEffect(() => {
    if (!fight) return;
    let live = true;
    const id = fight.id;
    setState({id,result:{status:'loading'}});
    getFight(report,fight,msg => {
      if (live) setState({id,result:{status:'loading',msg}});
    })
      .then(value => live && setState({id,result:{status:'ok',value}}))
      .catch(error => live && setState({id,result:{status:'error',error:String(error?.message ?? error)}}));
    return () => { live = false; };
  },[report,fight]);
  if (!fight) return null;
  if (state?.id === fight.id) return state.result;
  return {status:'loading'} as const;
}

/** Full screen for one element. The state comes from the browser, which also leaves by itself (Esc, F11, switching apps). */
function useFullScreen<T extends HTMLElement>() {
  const element = useRef<T>(null);
  const [on, setOn] = useState(false);
  useEffect(() => {
    const read = () => setOn(document.fullscreenElement != null && document.fullscreenElement === element.current);
    document.addEventListener('fullscreenchange', read);
    return () => document.removeEventListener('fullscreenchange', read);
  }, []);
  const toggle = () => {
    // A refused request changes nothing, and the button keeps showing the real state.
    const change = document.fullscreenElement ? document.exitFullscreen() : element.current?.requestFullscreen();
    change?.catch(() => {});
  };
  return { element, on, toggle };
}

/** Adds and who is on them. Waits for the players' roles, which decide who counts. */
function useAddFocus(report: Report, data: FightData | null): AddFocus | undefined {
  const [loaded, setLoaded] = useState<{ data: FightData; roles: Roles | null } | null>(null);
  useEffect(() => {
    if (!data) return;
    let live = true;
    loadPreparation(report.code, data.fight.id).then(
      players => live && setLoaded({ data, roles: new Map(players.map(player => [player.id, player.role])) }),
      () => live && setLoaded({ data, roles: null }),
    );
    return () => { live = false; };
  }, [report, data]);
  return useMemo(() => {
    const focus = data && loaded?.data === data ? buildAddFocus(report, data, loaded.roles) : undefined;
    return focus?.waves.length ? focus : undefined;
  }, [report, data, loaded]);
}

/** Mistakes and opportunities are off until someone turns them on, because they name players for what went wrong. */
const CALLOUT_KINDS = { mistakes: ['af.callouts','off'], opportunities: ['af.callouts.opportunities','off'], cooldowns: ['af.callouts.cooldowns','on'] } as const;
type CalloutKind = keyof typeof CALLOUT_KINDS;
const savedCallouts = () => Object.fromEntries(Object.entries(CALLOUT_KINDS).map(([kind,[key,first]]) => [kind,(localStorage.getItem(key) ?? first) === 'on'])) as Record<CalloutKind,boolean>;

/** A pull's callouts of every kind. */
function useCallouts(report: Report, data: FightData | null, version: string) {
  const [before,setBefore] = useState<{ data: FightData; casts: TotemCast[] } | null>(null);
  useEffect(() => {
    if (!data) return;
    const totems = totemsToLoad(report,data,version);
    if (!totems.length) return;
    let live = true;
    // Without them, a shaman who may have put Tremor down before the pull is left out.
    loadCasts(report.code,totems,Math.max(...report.fights.map(fight => fight.endTime))).then(
      casts => live && setBefore({ data, casts:casts.filter(e => e.timestamp < data.fight.startTime)
        .map(e => ({ t:e.timestamp-data.fight.startTime, sourceID:e.sourceID, abilityID:e.abilityGameID })) }),
      () => {},
    );
    return () => { live = false; };
  },[report,data,version]);
  return useMemo(() => data ? {
    mistakes: findCallouts(report,data,version),
    opportunities: findOpportunities(report,data,version,before?.data === data ? before.casts : undefined)?.map(callout => ({ ...callout, missed:true })),
    cooldowns: findCooldowns(report,data),
  } : undefined,[report,data,version,before]);
}

export function Replay({ report, data }: { report: Report; data: FightData }) {
  const primary = useMemo(() => prepareReplay(report,data),[report,data]);
  const casters = useMemo(() => new Set(primary.casts.map(step => step.sourceID)).size,[primary]);
  const siblings = useMemo(() => report.fights.filter(fight => fight.encounterID === data.fight.encounterID),[report,data]);
  const primaryPull = siblings.findIndex(fight=>fight.id===data.fight.id)+1;
  const choices = siblings.filter(fight=>fight.id!==data.fight.id);
  const chillhowl = isChillhowl(data);
  const room = roomFor(data.fight);
  const duration = fightDuration(data);
  const [t,setT] = useState(0);
  const [playing,setPlaying] = useState(false);
  const [speed,setSpeed] = useState(2);
  const [compareID,setCompareID] = useState<number | null>(null);
  const [anchorIndex,setAnchorIndex] = useState<number | null>(null);
  const [manualIndex,setManualIndex] = useState<number | null>(null);
  const [names,setNames] = useState(false);
  const [trails,setTrails] = useState(true);
  const [showAdds,setShowAdds] = useState(true);
  const [calling,setCalling] = useState(savedCallouts);
  // The camera glides after the raid and its mechanics until the user moves it.
  const [follow,setFollow] = useState(true);
  const [command,setCommand] = useState<{id:number;action:CameraCommand;focus:Bounds}>();
  const [replayKey,setReplayKey] = useState(0);
  const ready = canReplay(data);
  const camera = useMemo<CameraSync>(() => ({ listeners:new Set() }),[replayKey]);
  const compareFight = choices.find(fight=>fight.id===compareID);
  const comparison = useComparison(report, compareFight);
  const secondaryData = comparison?.status === 'ok' ? comparison.value : null;
  const secondary = useMemo(() => secondaryData && canReplay(secondaryData) ? prepareReplay(report,secondaryData) : null,[secondaryData,report]);
  const roles = useRoles(report,data);
  const adds = useAddFocus(report,data);
  const version = useContext(GameVersionContext);
  const callouts = useCallouts(report,data,version);
  const addsB = useAddFocus(report,secondary ? secondaryData : null);
  const calloutsB = useCallouts(report,secondaryData,version);
  const bounds = useMemo(() => mapBounds(secondary ? [primary,secondary] : [primary]),[primary,secondary]);
  const openingBounds = useMemo(() => raidBounds(secondary ? [{replay:primary,time:0},{replay:secondary,time:0}] : [{replay:primary,time:0}]),[primary,secondary]);
  const selected = anchorIndex == null ? undefined : primary.casts[anchorIndex];
  const matched = selected && secondary ? matchingCast(primary,secondary,selected) : null;
  const manual = manualIndex == null ? null : secondary?.casts[manualIndex];
  const anchorB = manual ?? matched;
  const matchAvailable = Boolean(selected && anchorB);
  const rawTimeB = t + (selected && anchorB ? anchorB.start-selected.start : 0);
  const timeB = secondary && rawTimeB >= 0 && rawTimeB <= fightDuration(secondary.data) ? rawTimeB : null;
  const views = secondary ? [{replay:primary,time:t},{replay:secondary,time:timeB}] : [{replay:primary,time:t}];
  // Held while the camera is the user's, so nothing moves under them.
  const held = useRef<Bounds | null>(null);
  if (follow && ready) held.current = followBounds(views) ?? held.current;
  const focus = held.current ?? openingBounds ?? bounds;
  camera.onUserMove = () => setFollow(false);
  const currentIndex = lastStep(primary.casts,t);
  const active = primary.casts[currentIndex];
  const activeB = secondary && timeB != null ? secondary.casts[lastStep(secondary.casts,timeB)] : undefined;
  const currentButton = useRef<HTMLButtonElement>(null);
  const [damageOpen,setDamageOpen] = useState(false);
  const fullScreen = useFullScreen<HTMLDivElement>();
  // Only full screen can hide the side panel; on the page it always shows.
  const [sideOpen,setSideOpen] = useState(true);

  function seek(time: number) { setT(Math.min(duration,Math.max(0,time))); }
  function jump(index: number) {
    const next = primary.casts[index];
    if (!next) return;
    setAnchorIndex(index);
    setManualIndex(null);
    seek(next.start);
  }
  function toggle() {
    if (!ready || !duration) return;
    if (t >= duration) seek(0);
    setPlaying(value=>!value);
  }
  function selectComparison(id: number | null) {
    setCompareID(id);
    setManualIndex(null);
    setReplayKey(key => key+1);
    if (id && anchorIndex == null) {
      const toss = primary.casts.findIndex(step => step.abilityID === TOSS || /snowball/i.test(step.name));
      const first = toss >= 0 ? toss : 0;
      jump(first);
    }
  }

  useEffect(() => {
    if (!playing) return;
    let raf = 0;
    let previous: number | undefined;
    function frame(now: number) {
      if (previous != null) {
        const elapsed = Math.min(now-previous,80)*speed;
        setT(time => Math.min(duration,time+elapsed));
      }
      previous=now;
      raf=requestAnimationFrame(frame);
    }
    raf=requestAnimationFrame(frame);
    return () => cancelAnimationFrame(raf);
  },[playing,speed,duration]);

  useEffect(() => {
    if (playing && t >= duration) setPlaying(false);
  },[playing,t,duration]);

  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if (event.altKey || event.metaKey || event.ctrlKey) return;
      if (event.target instanceof Element && event.target.closest('button,input,select,textarea,a,[contenteditable]')) return;
      if (!ready || !duration) return;
      if (event.code === 'Space') {
        event.preventDefault();
        if (event.repeat) return;
        setT(time => time >= duration ? 0 : time);
        setPlaying(value => !value);
      }
      if (event.key === 'ArrowLeft' || event.key === 'ArrowRight') {
        event.preventDefault();
        const seconds = event.key === 'ArrowLeft' ? -5000 : 5000;
        setT(time => Math.min(duration,Math.max(0,time+seconds)));
      }
    };
    window.addEventListener('keydown',onKey);
    return () => window.removeEventListener('keydown',onKey);
  },[ready,duration]);

  const { card, cardProps, triggerProps } = useHoverCard<number>();
  const cardStep = card && primary.casts[card.value];
  const addCard = useHoverCard<number>();
  const cardWave = addCard.card && adds?.waves[addCard.card.value];

  useEffect(() => {
    // An open card is being read; scrolling its row away would close it.
    if (!playing || card || !currentButton.current) return;
    const button = currentButton.current;
    const list = button.closest('.mechanic-list');
    if (!list) return;
    const item = button.getBoundingClientRect();
    const viewport = list.getBoundingClientRect();
    if (item.top < viewport.top || item.bottom > viewport.bottom) list.scrollTop += item.top - viewport.top - 8;
  },[currentIndex,playing,card,sideOpen,fullScreen.on]);

  if (!ready) return (
    <div className="card">
      <h3>No position data</h3>
      <p className="muted">This pull has no player coordinates. Position replay needs Advanced Combat Logging.</p>
    </div>
  );

  function moveCamera(action: CameraCommand) {
    // Looking at the whole room and following the raid are opposites; the other two views go with it.
    if (action === 'full') setFollow(false);
    const to = action === 'full' ? room ? roomView(room,bounds) : bounds : raidBounds(views) ?? focus;
    if (!follow || action === 'full') held.current = to;
    setCommand(previous=>({id:(previous?.id ?? 0)+1,action,focus:to}));
  }

  const links = showAdds && adds ? focusAt(adds,t) : undefined;
  const linksB = showAdds && addsB && timeB != null ? focusAt(addsB,timeB) : undefined;
  // About five seconds of reading at the chosen speed.
  const linger = Math.max(8000,5000*speed);
  const showB = Boolean(secondary);
  const lines = (found: typeof callouts) => {
    const list = [...(calling.mistakes && found?.mistakes || []),...(calling.opportunities && found?.opportunities || [])];
    return list.length ? list.sort((a,b) => a.t-b.t) : undefined;
  };
  // About two seconds to rise off the pack at the chosen speed.
  const cooldowns = (found: typeof callouts) => calling.cooldowns && found ? { all:found.cooldowns, rise:2000*speed } : undefined;
  const calloutOption = (kind: CalloutKind, text: string, title: string) => callouts?.[kind] && (
    <label title={title}><input type="checkbox" checked={calling[kind]} onChange={event=>{
      const on = event.target.checked;
      setCalling(kinds => ({ ...kinds,[kind]:on }));
      localStorage.setItem(CALLOUT_KINDS[kind][0],on ? 'on' : 'off');
    }} /> {text}</label>
  );
  const previous = lastStep(primary.casts,t-350);
  const next = primary.casts.findIndex(step=>step.start>t);
  const percent = duration > 0 ? 100*t/duration : 0;
  const showDetail = selected ?? active;
  const comparedDetail = selected ? anchorB : activeB;
  const firstB = choices.find(fight=>fight.kill!==data.fight.kill) ?? choices[0];
  const pullNumberB = siblings.findIndex(fight=>fight.id===compareID)+1;
  const elapsed = selected == null ? '' : (t-selected.start < 0 ? '−' : '+') + (Math.abs(t-selected.start)/1000).toFixed(1) + ' s';

  const cast = (step: Mechanic) => ({
    name: step.name, abilityID: step.abilityID, start: step.start, success: step.success, end: step.end,
    caster: report.actors[step.sourceID]?.name, target: step.targetID == null ? undefined : report.actors[step.targetID]?.name, targetEstimated: step.targetEstimated,
    hits: hitsByPlayer(step).map(([id,amount]) => ({ player:report.actors[id]?.name, amount })),
  });
  const where = (section: string, snapshot: () => object): ReportContext => ({
    reportCode: report.code, fightID: data.fight.id, fightName: data.fight.name, tab: 'Positioning replay', section: `${section} at ${fmtTime(t)}`,
    snapshot: () => ({ time: Math.round(t), comparedWith: secondary ? { fightID: secondary.data.fight.id, time: timeB == null ? null : Math.round(timeB) } : undefined, ...snapshot() }),
  });
  // Paused, so the page keeps showing the moment being reported.
  const reportProps = { players: data.fight.friendlyPlayers.map(id => report.actors[id]?.name).filter((name): name is string => Boolean(name)), onOpen: () => setPlaying(false) };
  const replayState = () => ({
    current: active && cast(active), names, trails, follow, addFocus: showAdds,
    casts: primary.casts.map(step => ({ start:step.start, name:step.name, hits:hitsByPlayer(step).length })),
    adds: adds?.waves.map(wave => ({ name:waveName(wave), start:wave.start, end:wave.end, total:wave.total })),
    deaths: primary.deaths.map(death => ({ t:death.t, player:report.actors[death.targetID]?.name })),
  });

  return (
    <RolesContext.Provider value={roles}>
    <EncounterContext.Provider value={data.fight.name}>
    <div className="position-review">
      <h3 className="prep-title replay-title">Positioning replay<ReportProblem context={where('Replay',replayState)} {...reportProps} /></h3>
      <div className="replay-toolbar">
        <div className="replay-toolbar-group">
          {firstB && <button className="ghost compare-button" type="button" aria-pressed={Boolean(compareID)} onClick={() => selectComparison(compareID ? null : firstB.id)}>Compare pulls</button>}
          {compareFight && (
            <label className="select-inline">Compare with
              <select value={compareID ?? ''} onChange={event => selectComparison(Number(event.target.value))}>
                {choices.map(fight => <option key={fight.id} value={fight.id}>Pull {siblings.indexOf(fight)+1} · {fight.kill ? 'Kill' : 'Wipe'}</option>)}
              </select>
            </label>
          )}
          {compareFight && selected && secondary && (
            <label className="select-inline">Sync point
              <select value={manualIndex ?? 'auto'} onChange={event => setManualIndex(event.target.value === 'auto' ? null : Number(event.target.value))}>
                <option value="auto">{matched ? 'Same cast' : 'Pull start (no match)'}</option>
                {secondary.casts.map((step,index) => <option key={index} value={index}>{timeText(step.start)} · {step.name}</option>)}
              </select>
            </label>
          )}
        </div>
        <div className="replay-toolbar-group replay-options">
          <label><input type="checkbox" checked={names} onChange={event=>setNames(event.target.checked)} /> Names</label>
          <label><input type="checkbox" checked={trails} onChange={event=>setTrails(event.target.checked)} /> Trails</label>
          {adds && <label title="Lines from damage dealers to the add they are on, and damage per player when it dies"><input type="checkbox" checked={showAdds} onChange={event=>setShowAdds(event.target.checked)} /> Add focus</label>}
          <fieldset className="callout-options"><legend>Call out</legend>
            {calloutOption('mistakes','Mistakes',"Failed mechanics as the replay plays, from this boss's own list of major mistakes")}
            {calloutOption('opportunities','Opportunities','Fears with no Tremor Totem down, and debuffs left on for more than 1.5 seconds while someone could dispel them')}
            {calloutOption('cooldowns','Cooldowns','Major cooldowns of 3 minutes or more: the icon rises off the pack when used, and stays on it while the effect lasts')}
          </fieldset>
          <button type="button" className="ghost" onClick={()=>moveCamera("raid")}>Fit raid</button>
          <button type="button" className="ghost" onClick={()=>moveCamera("top")}>Top down</button>
          <button type="button" className="ghost" onClick={()=>moveCamera("full")}>{room ? "Whole room" : "Full pull"}</button>
        </div>
      </div>
      {comparison?.status === 'loading' && <p className="replay-message muted" role="status">{comparison.msg ?? 'Loading comparison pull…'}</p>}
      {comparison?.status === 'error' && <p className="replay-message error" role="alert">{comparison.error}</p>}
      {secondaryData && !secondary && <p className="replay-message muted" role="status">Pull {pullNumberB} has no player coordinates.</p>}
      {showB && <div className="replay-sync small">
        <span className="sync-dot" aria-hidden="true" />
        {matchAvailable ? (manual ? 'Manual sync · ' : 'Synced to ') + selected?.name : 'Synced to pull start'}
        {matchAvailable && <span className="muted sync-offset">{elapsed} from cast</span>}
        {selected && !matchAvailable && <span className="muted">Choose a sync point to align this mechanic.</span>}
      </div>}
      <div className={'replay-layout' + (sideOpen ? '' : ' side-closed')} ref={fullScreen.element}>
        <div className={'replay-maps' + (showB ? ' comparing' : '')}>
          <ReplayStage replay={primary} report={report} chillhowl={chillhowl} sync={camera} pull={primaryPull}
            frame={{time:t,bounds,focus,follow,mechanic:active,names,trails,links,cooldowns:cooldowns(callouts)}} step={active} command={command}
            adds={showAdds ? adds : undefined} callouts={lines(callouts)} linger={linger} onFollow={setFollow} />
          {secondary && <ReplayStage replay={secondary} report={report} chillhowl={chillhowl} sync={camera} pull={pullNumberB}
            frame={{time:timeB,bounds,focus,mechanic:activeB,names,trails,links:linksB,cooldowns:cooldowns(calloutsB)}} step={activeB}
            adds={showAdds ? addsB : undefined} callouts={lines(calloutsB)} linger={linger} />}
        </div>
        <div className="replay-transport" aria-label="Playback controls">
          <button type="button" className="ghost transport-icon" aria-label="Previous mechanic" disabled={previous<0} onClick={()=>jump(previous)}>‹</button>
          <button type="button" className="primary transport-icon" aria-label={playing?'Pause':'Play'} onClick={toggle}>{playing?'Ⅱ':'▶'}</button>
          <button type="button" className="ghost transport-icon" aria-label="Next mechanic" disabled={next<0} onClick={()=>jump(next)}>›</button>
          <div className="replay-scrub">
            <div className="replay-track" aria-hidden="true">
              <div className="replay-progress" style={{ width:percent+'%' }} />
              {duration > 0 && primary.casts.map((step,i) => <i key={i} style={{ background:mechanicColor(step.abilityID), left:100*step.start/duration+'%' }} />)}
              {duration > 0 && primary.deaths.map((death,i) => <i key={'death-'+i} className="death-mark" style={{ left:100*death.t/duration+'%' }} />)}
            </div>
            <input aria-label="Pull time" aria-valuetext={timeText(t)} type="range" min="0" max={duration || 1} step="1" value={Math.floor(t)}
              onChange={event=>seek(Number(event.target.value))}
              onKeyDown={event=>{
                if (event.key!=='ArrowLeft' && event.key!=='ArrowRight') return;
                event.preventDefault();
                seek(t+(event.key==='ArrowLeft'?-5000:5000));
              }} />
          </div>
          <output className="transport-time" aria-live="off">{fmtTime(t)} <span className="muted">/ {fmtTime(duration)}</span></output>
          <select aria-label="Playback speed" value={speed} onChange={event=>setSpeed(Number(event.target.value))}>
            {speeds.map(value => <option key={value} value={value}>{value}×</option>)}
          </select>
          {fullScreen.on && <button type="button" className="ghost transport-icon" aria-label="Mechanics list" aria-expanded={sideOpen} aria-controls="replay-sidebar"
            title={sideOpen ? 'Hide mechanics list' : 'Show mechanics list'}
            onClick={event=>{ releaseFocus(event); setSideOpen(open=>!open); }}><SidePanelIcon open={sideOpen} /></button>}
          {document.fullscreenEnabled && <button type="button" className="ghost transport-icon" aria-label={fullScreen.on ? 'Exit full screen' : 'Full screen'}
            title={fullScreen.on ? 'Exit full screen' : 'Full screen'}
            onClick={event=>{ releaseFocus(event); fullScreen.toggle(); }}><FullScreenIcon on={fullScreen.on} /></button>}
        </div>
        <aside className="replay-sidebar" id="replay-sidebar">
          <div className="mechanic-list-head"><h3>Mechanics</h3><span className="muted small">{primary.casts.length} casts</span></div>
          <div className="mechanic-list">
            {/* Name the caster when more than one enemy casts (Ravus and Darlissa, adds). */}
            {!primary.casts.length && <p className="muted empty-events">No boss casts in this pull.</p>}
            {primary.casts.map((step,index) => (
              <button type="button" key={index} ref={index===currentIndex ? currentButton : undefined}
                className={'mechanic-row'+(index===anchorIndex ? ' anchor' : '')}
                aria-current={index===currentIndex ? 'step' : undefined} onClick={()=>jump(index)}
                aria-describedby={card?.value===index ? 'info-card' : undefined} {...triggerProps(index)}>
                <span className="event-time">{fmtTime(step.start)}</span><MechanicIcon key={step.abilityID} id={step.abilityID} report={report} fight={data.fight} />
                <span className="event-name">{step.name}{casters > 1 && <span className="muted small"> · {report.actors[step.sourceID]?.name ?? 'Unknown'}</span>}
                  <HitLine step={step} report={report} /></span>
              </button>
            ))}
          </div>
          {card && cardStep && (
            <InfoCard source={{ kind: 'spell', id: cardStep.abilityID }} name={cardStep.name} anchor={card.anchor} {...cardProps}
              subtitle={report.actors[cardStep.sourceID]?.name ?? 'Unknown'}
              icon={<MechanicIcon key={cardStep.abilityID} id={cardStep.abilityID} report={report} fight={data.fight} />}>
              <CastSummary step={cardStep} report={report} />
            </InfoCard>
          )}
          {adds && <div className="death-list add-list">
            <h3>Adds</h3>
            {adds.waves.map((wave,index) => (
              <button type="button" className="mechanic-row add-row" key={wave.ids[0]} onClick={()=>{ const at = wave.end ?? wave.start; seek(at); }}
                aria-current={wave.start <= t && (wave.end ?? Infinity) > t ? 'step' : undefined}
                aria-describedby={addCard.card?.value===index ? 'add-card' : undefined} {...addCard.triggerProps(index)}>
                <span className="event-time">{fmtTime(wave.end ?? wave.start)}</span>
                <span className="event-name">{waveName(wave)}<span className="muted small"> · {waveOutcome(wave)}</span>
                  <span className="mechanic-hits">{wave.players.filter(player=>player.total>0).slice(0,3).map(player => (
                    <span key={player.id} className="mechanic-hit"><PlayerName id={player.id} report={report} /> {shortNum(player.total)}</span>
                  ))}</span></span>
              </button>
            ))}
          </div>}
          {addCard.card && cardWave && (
            <InfoCard id="add-card" name={waveName(cardWave)} subtitle={waveSpan(cardWave)} anchor={addCard.card.anchor} {...addCard.cardProps}>
              <WaveDamage wave={cardWave} report={report} />
            </InfoCard>
          )}
          <div className="death-list">
            <h3>Deaths</h3>
            {primary.deaths.length ? primary.deaths.map((event,index) => (
              <button type="button" className="mechanic-row death-row" key={index} onClick={()=>seek(event.t)}>
                <span className="event-time">{fmtTime(event.t)}</span><span className="death-symbol" aria-hidden="true">▾</span>
                <span className="event-name">{report.actors[event.targetID]?.name ?? 'Player'}</span>
              </button>
            )) : <p className="muted small">No deaths</p>}
          </div>
        </aside>
      </div>
      {showDetail && (
        <section className="replay-details card" aria-label="Mechanic details">
          <div className="prep-title">
            <h3><MechanicIcon key={showDetail.abilityID} id={showDetail.abilityID} report={report} fight={data.fight} /> {showDetail.name}</h3>
            <ReportProblem context={where(showDetail.name,() => ({ mechanic:cast(showDetail), compared:secondary && comparedDetail ? cast(comparedDetail) : undefined }))} {...reportProps} />
          </div>
          <div className={'replay-comparison-facts' + (secondary && comparedDetail ? ' comparing' : '')}>
            <div><div className="facts-pull muted">Pull {primaryPull}</div><MechanicFacts replay={primary} step={showDetail} report={report} onSeek={seek} /></div>
            {secondary && comparedDetail && <div><div className="facts-pull muted">Pull {pullNumberB} · {comparedDetail.name}</div>
              <MechanicFacts replay={secondary} step={comparedDetail} report={report} onSeek={time=>seek(time-(rawTimeB-t))} /></div>}
          </div>
        </section>
      )}
      <details className="card replay-details replay-damage" onToggle={event=>setDamageOpen(event.currentTarget.open)}>
        <summary>Raid damage up to playhead</summary>
        {damageOpen && <ReportProblem context={where('Raid damage up to playhead',() => ({ sources:damageSources(report,primary.data,t) }))} {...reportProps} />}
        {damageOpen && <div className={"replay-comparison-facts" + (secondary ? " comparing" : "")}>
          <DamageSummary report={report} replay={primary} time={t} pull={primaryPull} />
          {secondary && <DamageSummary report={report} replay={secondary} time={timeB} pull={pullNumberB} />}
        </div>}
      </details>
      <footer className="replay-help muted small">
  <span>Scroll to zoom · Space to play · ← → to seek 5 seconds</span>
  <span>Red rings mark logged hits from a cast, amber rings other logged hits (pools, totems, adds), small violet rings raid-wide pulses. Shaded areas with a dashed edge are ground a mechanic left behind (ice patches, pools, void zones), drawn for as long as it lasts. A player behind a boss shows as an outline.{adds && ' Add focus is an estimate: the log does not record targets, so lines follow each damage dealer\'s aimed casts, then their damage, over the last 3 seconds.'}{' Spell effects and model animations follow the logged casts and hits; their shapes are illustrative.'}</span>
  {room && <span>Room, models and ability art: <a href={guideURL(room)} target="_blank" rel="noreferrer">WoWF Guides {room.name} guide ↗</a></span>}
</footer>
    </div>
    </EncounterContext.Provider>
    </RolesContext.Provider>
  );
}

