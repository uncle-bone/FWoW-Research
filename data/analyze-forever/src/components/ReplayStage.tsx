import { useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react';
import { fmtTime } from '../analysis/overview';
import { YARDS, activeChannel, fightDuration, impactPosition, positionAt, recentMechanicHits, type Mechanic, type ReplayData } from '../analysis/replay';
import type { AddFocus } from '../analysis/adds';
import type { Report } from '../types';
import type { Callout } from '../analysis/callouts';
import { AddPanel } from './AddPanel';
import { Callouts } from './Callouts';
import { GLOW, cooldownIcons, cooldownsAt, createGlow } from '../replay/cooldownArt';
import { createReplayScene, type Bounds, type CameraCommand, type CameraSync, type StageFrame } from '../replay/scene';
import { bossActorID, createPuckFace, markerStyle } from '../replay/markers';
import { loadFloor, roomFor, stageFiles, type Floor } from '../replay/wowf';

let flatGlow: HTMLCanvasElement | undefined;
type FallbackPuck = ReturnType<typeof createPuckFace> & { radius: number };

function drawFallback(canvas: HTMLCanvasElement, frame: StageFrame, replay: ReplayData, report: Report, pucks: Map<number,FallbackPuck>, floor: Floor | null) {
  const width = canvas.clientWidth;
  const height = canvas.clientHeight;
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  if (!width || !height) return;
  if (canvas.width !== Math.round(width * dpr) || canvas.height !== Math.round(height * dpr)) {
    canvas.width = Math.round(width * dpr);
    canvas.height = Math.round(height * dpr);
  }
  const ctx = canvas.getContext('2d');
  if (!ctx) return;
  ctx.setTransform(dpr,0,0,dpr,0,0);
  ctx.fillStyle = '#07090d';
  ctx.fillRect(0,0,width,height);
  const { focus:bounds, time } = frame;
  const scale = Math.min(width,height) / bounds.span;
  const room = roomFor(replay.data.fight);
  const project = (x: number,y: number) => [width/2+(x-bounds.x)*scale/YARDS,height/2-(y-bounds.y)*scale/YARDS] as const;
  if (room && floor) {
    // Walkable floor of the room, one cell per yard, lighter where it is higher.
    const cell = Math.max(1,scale);
    for (let j=0;j<floor.size;j++) for (let i=0;i<floor.size;i++) {
      const k = j*floor.size+i;
      if (!floor.kind[k]) continue;
      const [x,y] = project((room.pin[0]+i-floor.reach)*YARDS,(room.pin[1]-(j-floor.reach))*YARDS);
      const light = Math.max(0,Math.min(1,(floor.heights[k]!+6)/14));
      ctx.fillStyle = floor.kind[k] === 2 ? `rgb(${38+30*light},${50+30*light},${64+30*light})` : '#1b232c';
      ctx.fillRect(x-cell/2,y-cell/2,cell+.5,cell+.5);
    }
  } else {
    const half = Math.max(50,Math.ceil(frame.bounds.span/10)*10)*YARDS/2;
    const [left,top] = project(frame.bounds.x-half,frame.bounds.y+half);
    const [right,bottom] = project(frame.bounds.x+half,frame.bounds.y-half);
    ctx.fillStyle = '#131A23'; ctx.fillRect(left,top,right-left,bottom-top);
    ctx.strokeStyle = '#283244'; ctx.beginPath(); ctx.lineWidth = 1;
    for (let i=0;i<=12;i++) {
      const dx = (right-left)*i/12, dy = (bottom-top)*i/12;
      ctx.moveTo(left+dx,top); ctx.lineTo(left+dx,bottom);
      ctx.moveTo(left,top+dy); ctx.lineTo(right,top+dy);
    }
    ctx.stroke();
  }
  if (time == null) return;
  for (const hit of recentMechanicHits(replay,time)) {
    const sample = impactPosition(replay,hit);
    if (!sample) continue;
    const [x,y] = project(sample.x,sample.y);
    ctx.strokeStyle = '#F08B88';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(x,y,Math.max(11,2.1*scale),0,Math.PI*2);
    ctx.stroke();
  }
  const cooldowns = frame.cooldowns && cooldownsAt(frame.cooldowns.all,time,frame.cooldowns.rise);
  const badges = frame.cooldowns && new Map(cooldownIcons(frame.cooldowns.all,report).map(({id,badge}) => [id,badge.canvas]));
  for (const [id,puck] of pucks) {
    const sample = positionAt(replay.data.tracks[id],time);
    const actor = report.actors[id];
    if (!sample || !actor) continue;
    const [x,y] = project(sample.x,sample.y);
    const dead = (replay.actorChanges.get(id) ?? []).filter(e => e.t <= time).at(-1)?.type === 'death';
    ctx.globalAlpha = sample.quality === 'last seen' && time - sample.t > 4000 ? .45 : 1;
    const radius = Math.max(8,puck.radius*scale);
    ctx.fillStyle = '#F08B88';
    if (dead) {
      ctx.font = '15px system-ui';
      ctx.fillText('×',x-4,y+4);
    } else {
      const active = cooldowns?.get(id)?.active ?? [], glow = radius*GLOW, badge = radius*1.1;
      if (active.length) ctx.drawImage(flatGlow ??= createGlow(),x-glow,y-glow,glow*2,glow*2);
      ctx.drawImage(puck.canvas,x-radius,y-radius,radius*2,radius*2);
      active.forEach((spell,i) => {
        const icon = badges?.get(spell);
        if (icon) ctx.drawImage(icon,x+radius*.3+i*badge*.85,y-radius*1.35,badge,badge);
      });
    }
    for (const {abilityID,age} of cooldowns?.get(id)?.floating ?? []) {
      const icon = badges?.get(abilityID), side = radius*1.7, alpha = ctx.globalAlpha;
      if (!icon) continue;
      ctx.globalAlpha = Math.min(1,(1-age)*2.5);
      ctx.drawImage(icon,x-side/2,y-radius*(1.5+2*age)-side,side,side);
      ctx.globalAlpha = alpha;
    }
    if (frame.names || frame.mechanic?.targetID === id || actor.type === 'NPC') {
      ctx.fillStyle = '#f0eff2';
      ctx.font = '12px system-ui';
      ctx.fillText(actor.name,x+radius+4,y+3);
    }
    ctx.globalAlpha = 1;
  }
}

/** Small line icons for what the mouse does to the camera: turn around an axis, move on X and Y, zoom. */
const CAMERA_ICONS = {
  rotate: <><path d="M8 1.5v13" strokeDasharray="1.5 1.5" /><path d="M10.7 5.6c2.2.4 3.8 1.3 3.8 2.4 0 1.5-2.9 2.7-6.5 2.7S1.5 9.5 1.5 8c0-1.1 1.6-2 3.8-2.4" /><path d="m3.6 4 2 1.5-1.3 2.1" /></>,
  move: <path d="M8 1.5v13M1.5 8h13M6.2 3.3 8 1.5l1.8 1.8M6.2 12.7 8 14.5l1.8-1.8M3.3 6.2 1.5 8l1.8 1.8M12.7 6.2 14.5 8l-1.8 1.8" />,
  zoom: <><circle cx="6.8" cy="6.8" r="4.8" /><path d="m10.4 10.4 4.1 4.1M6.8 4.7v4.2M4.7 6.8h4.2" /></>,
};
function CameraHint({ icon, children }: { icon: keyof typeof CAMERA_ICONS; children: string }) {
  return <span><svg viewBox="0 0 16 16" aria-hidden="true">{CAMERA_ICONS[icon]}</svg>{children}</span>;
}

export function ReplayStage({ replay, report, chillhowl, sync, frame, step, pull, command, adds, callouts, linger, onFollow }: {
  replay: ReplayData;
  report: Report;
  chillhowl: boolean;
  sync: CameraSync;
  frame: StageFrame;
  step?: Mechanic;
  pull: number;
  command?: { id: number; action: CameraCommand; focus: Bounds };
  adds?: AddFocus;
  callouts?: Callout[];
  /** How long an add's breakdown and a callout stay, in fight time. */
  linger: number;
  /** Turns camera following on or off. Only the first stage shows the controls. */
  onFollow?: (on: boolean) => void;
}) {
  const host = useRef<HTMLDivElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const scene = useRef<ReturnType<typeof createReplayScene> | null>(null);
  const lastFrame = useRef(frame);
  const [fallback,setFallback] = useState(false);
  const loading = useSyncExternalStore(stageFiles.subscribe,stageFiles.loading);
  const [hovered,setHovered] = useState<number | null>(null);
  const [floor,setFloor] = useState<Floor | null>(null);
  useEffect(() => {
    const room = fallback ? roomFor(replay.data.fight) : null;
    if (!room) return;
    let live = true;
    void loadFloor(room).then(result => { if (live) setFloor(result); }).catch(() => {});
    return () => { live = false; };
  },[fallback,replay]);
  const pucks = useMemo(() => {
    const result = new Map<number,FallbackPuck>();
    if (!fallback) return result;
    const fight = replay.data.fight;
    const boss = bossActorID(report,fight);
    for (const id of [...fight.friendlyPlayers,...fight.enemyNPCs]) {
      const actor = report.actors[id];
      if (!actor || !replay.data.tracks[id]?.length) continue;
      const marker = markerStyle(actor,id===boss);
      result.set(id,{...createPuckFace(marker),radius:marker.radius});
    }
    return result;
  },[fallback,replay,report]);

  useEffect(() => {
    const node = host.current;
    if (!node) return;
    try {
      const current = createReplayScene(node,replay,report,chillhowl,sync);
      scene.current = current;
      setFallback(false);
      current.update(lastFrame.current);
      return () => { current.dispose(); scene.current = null; };
    } catch {
      setFallback(true);
    }
  },[replay,report,chillhowl,sync]);

  useEffect(() => {
    lastFrame.current = frame;
    scene.current?.update(frame);
    if (fallback && canvas.current) drawFallback(canvas.current,frame,replay,report,pucks,floor);
  },[frame,replay,report,fallback,pucks,floor]);

  useEffect(() => {
    if (!fallback || !canvas.current) return;
    const element = canvas.current;
    let active = true;
    const draw = () => { if (active) drawFallback(element,lastFrame.current,replay,report,pucks,floor); };
    const observer = new ResizeObserver(draw);
    observer.observe(element);
    for (const puck of pucks.values()) void puck.ready.then(loaded => { if (loaded) draw(); });
    return () => { active = false; observer.disconnect(); };
  },[fallback,replay,report,pucks,floor]);

  useEffect(() => { if (command) scene.current?.reset(command.action,command.focus); },[command]);

  const { fight } = replay.data;
  const touch = window.matchMedia('(pointer: coarse)').matches;
  const time = frame.time;
  const channel = time == null ? undefined : activeChannel(replay,time);
  const cast = channel ?? step;
  const castEnd = cast?.end ?? cast?.success;
  const castActive = time != null && cast && castEnd != null && cast.start < castEnd && time >= cast.start && time < castEnd;
  const hits = time == null ? [] : recentMechanicHits(replay,time);
  const hitNames = [...new Set(hits.map(hit=>report.abilities[hit.abilityID]?.name ?? 'Mechanic'))];
  const hazards = time == null ? [] : recentMechanicHits(replay,time,1150,replay.hazardHits);
  const pulses = time == null ? [] : recentMechanicHits(replay,time,1150,replay.pulseHits);
  const otherNames = (list: typeof hits) => [...new Set(list.map(hit=>report.abilities[hit.abilityID]?.name ?? 'Damage'))].join(' · ');
  const hoverActor = hovered == null ? null : report.actors[hovered];
  const hoverSample = hovered != null && time != null ? positionAt(replay.data.tracks[hovered],time) : null;
  return (
    <section className="replay-stage" aria-label={'Positioning for pull ' + pull}>
      <div className="replay-drawing" ref={host} onPointerLeave={()=>setHovered(null)}
        onPointerMove={event=>setHovered(event.buttons ? null : scene.current?.actorAt(event.clientX,event.clientY) ?? null)}>
        {fallback && <canvas className="fallback-map" ref={canvas} aria-hidden="true" />}
      </div>
      {loading && <div className="stage-loading" role="status"><span className="spinner" aria-hidden="true" />Loading room and models…</div>}
      <div className="stage-head">
        <div className="stage-kicker">
          <span>Pull {pull}</span>
          <span className={'badge ' + (fight.kill ? 'kill' : 'wipe')}>{fight.kill ? 'Kill' : 'Wipe'}</span>
        </div>
        <div className="stage-clock">{time == null ? '—' : fmtTime(time)} <span>/ {fmtTime(fightDuration(replay.data))}</span></div>
        <strong>{time == null ? 'Outside recorded pull' : step?.name ?? 'Pull start'}</strong>
      </div>
      {castActive && (
        <div className="stage-cast">
          <span>{cast.name}</span><progress value={time-cast.start} max={castEnd-cast.start} aria-label={cast.name+' cast progress'} />
          <span>{((castEnd-time)/1000).toFixed(1)} s</span>
        </div>
      )}
      {(!!hits.length || !!hazards.length || !!pulses.length) && <div className="stage-hit-list">
        {!!hits.length && <div className="stage-hits">{hitNames.join(' · ')} · {hits.length} {hits.length === 1 ? 'logged hit' : 'logged hits'}</div>}
        {!!hazards.length && <div className="stage-hits hazard">{otherNames(hazards)} · {new Set(hazards.map(h=>h.targetID)).size} hit</div>}
        {!!pulses.length && <div className="stage-hits pulse">{otherNames(pulses)} · raid-wide · {new Set(pulses.map(h=>h.targetID)).size} hit</div>}
      </div>}
      {hoverActor && hoverSample && <div className="stage-inspect">
        {hoverActor.name}{hoverSample.hp != null && ' · '+Math.round(hoverSample.hp)+'% HP'}
        {hoverSample.quality === 'last seen' && ' · last seen '+fmtTime(hoverSample.t)}
      </div>}
      {adds && time != null && <AddPanel focus={adds} data={replay.data} report={report} time={time} linger={linger} hovered={hovered} />}
      {callouts && time != null && <Callouts callouts={callouts} report={report} time={time} linger={linger} />}
      {onFollow && <div className="stage-footer">
        <label title="Locks the camera on the raid and its mechanics: it pans and zooms with them. Turns off when you move the camera yourself.">
          <input type="checkbox" checked={Boolean(frame.follow)} onChange={event=>onFollow(event.target.checked)} /> Lock camera
        </label>
        <div className="camera-hints">
          {fallback ? <span>Top down</span> : touch ? <span>Drag rotates · two fingers move</span> : <>
            <CameraHint icon="rotate">Left-click and drag to rotate</CameraHint>
            <CameraHint icon="move">Right-click and drag to move</CameraHint>
            <CameraHint icon="zoom">Scroll to zoom</CameraHint>
          </>}
        </div>
      </div>}
    </section>
  );
}
