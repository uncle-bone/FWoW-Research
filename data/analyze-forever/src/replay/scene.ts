import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { bossActorID, createPuckFace, createPuckOutline, markerStyle } from './markers';
import { createIconTextures, markAt, RAID_ICONS, worldMarksAt } from './raidMarkers';
import { animateModel, loadModel, loadRoom, modelFor, roomFor, toLocal, type Floor, type LoadedRoom } from './wowf';
import { createEffects, effectDrawsLine, hasEffect } from './effects';
import {
  YARDS, estimatedFootprint, impactPosition, mechanicColor, positionAt, recentMechanicHits,
  type Frame, type Mechanic, type Point, type ReplayData,
} from '../analysis/replay';
import { liftAt } from '../analysis/onyxia';
import type { Cooldowns } from '../analysis/cooldowns';
import { GLOW, cooldownIcons, cooldownsAt, createGlow } from './cooldownArt';
import type { Report } from '../types';

export type Bounds = Frame;
export type CameraCommand = 'raid' | 'full' | 'top';
export type View = { position: THREE.Vector3; target: THREE.Vector3; zoom: number };
export type CameraSync = {
  view?: View;
  listeners: Set<(view: View) => void>;
  /** The user turned, moved or zoomed the camera by hand. */
  onUserMove?: () => void;
};

/** Where the camera is gliding to. Without an offset it keeps its angle. */
interface Goal { target: THREE.Vector3; zoom: number; offset?: THREE.Vector3 }

/** One step of a critically damped spring: eases in and out, never overshoots. */
function glide(from: number, to: number, speed: { v: number }, time: number, dt: number) {
  const omega = 2/time, x = omega*dt;
  const decay = 1/(1+x+.48*x*x+.235*x*x*x);
  const change = from-to;
  const push = (speed.v+omega*change)*dt;
  speed.v = (speed.v-omega*push)*decay;
  return to+(change+push)*decay;
}
/** Seconds the glide takes to settle, roughly. Zooming in is slow, so the view does not breathe between casts. */
const PAN = .6, ZOOM_OUT = .55, ZOOM_IN = 1.8;

export interface StageFrame {
  time: number | null;
  bounds: Bounds;
  /** What to frame. */
  focus: Bounds;
  /** Keep gliding to `focus` as it changes. */
  follow?: boolean;
  mechanic?: Mechanic;
  names: boolean;
  trails: boolean;
  /** Damage dealers and the add each is on. */
  links?: { player: number; target: number }[];
  /** Major cooldowns to show on the packs, and how long an icon rises off one, in fight time. */
  cooldowns?: { all: Cooldowns; rise: number };
}

interface ActorPin {
  id: number;
  group: THREE.Group;
  radius: number;
  height: number;
  body: THREE.Mesh<THREE.CylinderGeometry, THREE.MeshStandardMaterial>;
  face: THREE.Mesh<THREE.CircleGeometry, THREE.MeshBasicMaterial>;
  ground: THREE.Mesh<THREE.RingGeometry, THREE.MeshBasicMaterial>;
  health: THREE.Line<THREE.BufferGeometry, THREE.LineBasicMaterial>;
  trail: THREE.Line<THREE.BufferGeometry, THREE.LineBasicMaterial>;
  label: THREE.Sprite;
  dead: THREE.LineSegments<THREE.BufferGeometry, THREE.LineBasicMaterial>;
  /** A player's puck where a boss is on screen: solid in front of it, an outline behind it. */
  overBoss?: { solid: THREE.Mesh<THREE.BufferGeometry, THREE.Material>[]; outline: THREE.Mesh<THREE.BufferGeometry, THREE.MeshBasicMaterial> };
  /** 3D model from the guide, turned to the logged facing. */
  model?: THREE.Group;
  /** Shown instead of `model` while the boss is off the ground. */
  air?: { model: THREE.Group; height: number; rise: number };
  turn: boolean;
  yaw: number;
  labelHeight: number;
}

function label(text: string) {
  const canvas = document.createElement('canvas');
  canvas.width = 512;
  canvas.height = 72;
  const ctx = canvas.getContext('2d')!;
  ctx.font = '600 30px Segoe UI, sans-serif';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.strokeStyle = '#09090b';
  ctx.lineWidth = 8;
  ctx.strokeText(text, 256, 36, 490);
  ctx.fillStyle = '#f0eff2';
  ctx.fillText(text, 256, 36, 490);
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  const sprite = new THREE.Sprite(new THREE.SpriteMaterial({ map: texture, depthTest: false, transparent: true }));
  sprite.scale.set(18, 2.5, 1);
  sprite.renderOrder = 5;
  return sprite;
}

/** How solid the outline of a player behind a boss is. */
const OUTLINE = .8;

/** Draws a material only on a boss's pixels, or only off them. */
function onStencil(material: THREE.Material, func: THREE.StencilFunc) {
  material.stencilWrite = true;
  material.stencilWriteMask = 0;
  material.stencilRef = 1;
  material.stencilFunc = func;
}

/** Marks where a boss model is on screen, for `onStencil`. */
function markPixels(model: THREE.Object3D) {
  model.traverse(object => {
    if (!(object instanceof THREE.Mesh)) return;
    const material = object.material as THREE.Material;
    material.stencilWrite = true;
    material.stencilRef = 1;
    material.stencilZPass = THREE.ReplaceStencilOp;
  });
}

export function createReplayScene(
  host: HTMLElement, replay: ReplayData, report: Report, _chillhowl: boolean, sync: CameraSync,
) {
  const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: false, stencil: true });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.setClearColor(0x07090d);
  renderer.domElement.setAttribute('aria-hidden', 'true');
  host.append(renderer.domElement);
  const owned = new Set<{ dispose(): void }>();
  const own = <T extends { dispose(): void }>(object: T): T => { owned.add(object); return object; };
  const scene = new THREE.Scene();
  scene.add(new THREE.HemisphereLight(0xcfdbea, 0x4b3b32, 2.0));
  const key = new THREE.DirectionalLight(0xffe6c6, 2.3);
  key.position.set(-25,40,15);
  scene.add(key);
  const camera = new THREE.OrthographicCamera(-32,32,28,-28,.1,10_000);
  const controls = new OrbitControls(camera, renderer.domElement);
  controls.enableDamping = false;
  controls.minPolarAngle = Math.PI / 120;
  controls.maxPolarAngle = Math.PI / 2.32;
  controls.minZoom = .32;
  controls.maxZoom = 6;
  controls.zoomToCursor = true;

  let current: StageFrame | undefined;
  let disposed = false;
  let applying = false;

  // Bosses with a guide room get their real room; anything else an open floor with a grid.
  const room = roomFor(replay.data.fight);
  const baseMaterial = own(new THREE.MeshStandardMaterial({color:0x131a23,roughness:1}));
  const ground = new THREE.Mesh(own(new THREE.PlaneGeometry(1,1)),baseMaterial);
  const grid = new THREE.GridHelper(1,12,0x354151,0x283244);
  ground.rotation.x = -Math.PI / 2;
  ground.position.y = -.08;
  scene.add(ground,grid);
  own(grid.geometry); own(grid.material);
  let loadedRoom: LoadedRoom | null = null;
  let floor: Floor | null = null;
  const roomRoot = new THREE.Group();
  scene.add(roomRoot);
  if (room) {
    ground.visible = grid.visible = false;
    void loadRoom(room,() => render()).then(loaded => {
      if (disposed) { loaded.dispose(); return; }
      loadedRoom = loaded;
      floor = loaded.floor;
      roomRoot.add(loaded.root);
      placeRoom();
      // The floor height is known now, so the opening view can be set right at once.
      if (current?.follow) snap(framing(current.focus));
      else render();
    }).catch(() => {
      if (disposed) return;
      ground.visible = grid.visible = true;
      render();
    });
  }
  /** Floor height under a report position, in yards. */
  const floorAt = (p: Point) => {
    if (!room || !floor) return 0;
    const [x,z] = toLocal(room,p.x,p.y);
    return floor.heightAt(x,z);
  };
  function placeRoom() {
    if (!room || !current) return;
    roomRoot.position.set(room.pin[0]-current.bounds.x/YARDS,0,current.bounds.y/YARDS-room.pin[1]);
  }

  const players = new Set(replay.data.fight.friendlyPlayers);
  const bossID = bossActorID(report,replay.data.fight);
  const bodyGeometry = own(new THREE.CylinderGeometry(1,1,.34,48));
  const faceGeometry = own(new THREE.CircleGeometry(1,48).rotateX(-Math.PI/2));
  const ringGeometry = own(new THREE.RingGeometry(.95,1,48));
  const crossGeometry = own(new THREE.BufferGeometry().setFromPoints([
    new THREE.Vector3(-.6,.1,-.6),new THREE.Vector3(.6,.1,.6),
    new THREE.Vector3(.6,.1,-.6),new THREE.Vector3(-.6,.1,.6),
  ]));
  const pins: ActorPin[] = [];
  for (const id of [...replay.data.fight.friendlyPlayers, ...replay.data.fight.enemyNPCs]) {
    const actor = report.actors[id];
    if (!actor || !replay.data.tracks[id]?.length) continue;
    const player = players.has(id);
    const marker = markerStyle(actor,id===bossID);
    const { color, radius } = marker;
    const boss = id === bossID || (!player && actor.subType === 'Boss');
    const height = id === bossID ? .52 : .34;
    const group = new THREE.Group();
    const body = new THREE.Mesh(bodyGeometry,own(new THREE.MeshStandardMaterial({
      color:new THREE.Color(color).multiplyScalar(.48), emissive:color, emissiveIntensity:.09,
      roughness:.74, transparent:true,
    })));
    body.scale.set(radius,height/.34,radius);
    body.position.y = height/2;
    const puck = createPuckFace(marker);
    const map = own(new THREE.CanvasTexture(puck.canvas));
    map.colorSpace = THREE.SRGBColorSpace;
    const face = new THREE.Mesh(faceGeometry,own(new THREE.MeshBasicMaterial({
      map, transparent:true, alphaTest:.02,
    })));
    face.position.y = height+.01;
    face.scale.setScalar(radius);
    void puck.ready.then(loaded => {
      if (!loaded || disposed) return;
      map.needsUpdate = true;
      render();
    });
    const ring = new THREE.Mesh(ringGeometry,own(new THREE.MeshBasicMaterial({
      color:0xf0c783, transparent:true, side:THREE.DoubleSide,
    })));
    ring.rotation.x = -Math.PI / 2;
    ring.position.y = .07;
    ring.scale.setScalar(radius+.13);
    const health = new THREE.Line(own(new THREE.BufferGeometry()),own(new THREE.LineBasicMaterial({
      color:0x76c99a, transparent:true,
    })));
    const trail = new THREE.Line(own(new THREE.BufferGeometry()),own(new THREE.LineBasicMaterial({
      color, transparent:true, opacity:.42,
    })));
    const name = label(actor.name);
    name.position.y = height+(player ? 1.65 : 2.45);
    own(name.material.map!); own(name.material);
    const dead = new THREE.LineSegments(crossGeometry,own(new THREE.LineBasicMaterial({ color:0xf08b88 })));
    group.add(body,face,ring,health,name,dead);
    let overBoss: ActorPin['overBoss'];
    if (player) {
      // Players stay visible through walls and arches (the Umbrinoth room
      // hides most of the raid otherwise).
      for (const part of [body,face,ring,dead]) {
        (part.material as THREE.Material).depthTest = false;
        part.renderOrder = 4;
      }
      // On a boss's pixels depth decides: solid in front of the boss, an outline behind it.
      const solid = [body,face].map(part => {
        onStencil(part.material,THREE.NotEqualStencilFunc);
        const copy = new THREE.Mesh<THREE.BufferGeometry, THREE.Material>(part.geometry,own(part.material.clone()));
        copy.position.copy(part.position);
        copy.scale.copy(part.scale);
        copy.renderOrder = 4;
        copy.material.depthTest = true;
        copy.material.depthWrite = false;
        onStencil(copy.material,THREE.EqualStencilFunc);
        return copy;
      });
      const outlineMap = own(new THREE.CanvasTexture(createPuckOutline(marker)));
      outlineMap.colorSpace = THREE.SRGBColorSpace;
      const outline = new THREE.Mesh(faceGeometry,own(new THREE.MeshBasicMaterial({
        map:outlineMap, transparent:true, opacity:OUTLINE, depthWrite:false, depthFunc:THREE.GreaterDepth,
      })));
      onStencil(outline.material,THREE.EqualStencilFunc);
      outline.position.copy(face.position);
      outline.scale.copy(face.scale);
      outline.renderOrder = 4;
      group.add(...solid,outline);
      overBoss = { solid, outline };
    }
    scene.add(group,trail);
    const spec = modelFor(room,actor);
    const pin: ActorPin = {
      id,radius,height,group,body,face,overBoss,ground:ring,health,trail,label:name,dead,
      turn:spec?.turn !== false, yaw:spec?.yaw ?? 0, labelHeight:name.position.y,
    };
    pins.push(pin);
    if (room && spec) {
      void loadModel(room,spec,() => render()).then(model => {
        if (disposed) return;
        model.userData.baseScale = model.scale.x;
        model.rotation.order = 'YZX';
        pin.model = model;
        if (boss) markPixels(model);
        pin.labelHeight = spec.height + 1.2;
        name.position.y = pin.labelHeight;
        group.add(model);
        render();
      }).catch(() => {});
      const { air } = spec;
      if (air) void loadModel(room,air,() => render()).then(model => {
        if (disposed) return;
        model.userData.baseScale = model.scale.x;
        model.rotation.order = 'YZX';
        model.visible = false;
        // She is above the ground effects, so she is drawn after them (they ignore depth).
        model.traverse(object => {
          if (!(object instanceof THREE.Mesh)) return;
          object.renderOrder = 3;
          (object.material as THREE.Material).transparent = true;
        });
        if (boss) markPixels(model);
        pin.air = { model, height:air.height, rise:air.rise };
        group.add(model);
        render();
      }).catch(() => {});
    }
  }

  const bossFacing = new THREE.Mesh(own(new THREE.RingGeometry(2.28,4.35,36,1,-.29,.58)),
    own(new THREE.MeshBasicMaterial({color:0xf08b88,transparent:true,opacity:.22,side:THREE.DoubleSide,depthWrite:false})));
  const facingRoot = new THREE.Group();
  bossFacing.rotation.x = -Math.PI / 2;
  facingRoot.add(bossFacing);
  scene.add(facingRoot);

  const targetLine = new THREE.Line(own(new THREE.BufferGeometry()), own(new THREE.LineDashedMaterial({
    color:0xe4b66b,dashSize:.73,gapSize:.42,transparent:true,opacity:.85,
  })));
  const footprint = new THREE.Mesh(own(new THREE.RingGeometry(.96,1,48)),own(new THREE.MeshBasicMaterial({
    color:0xe4b66b,transparent:true,opacity:.68,side:THREE.DoubleSide,depthWrite:false,
  })));
  footprint.rotation.x = -Math.PI / 2;
  scene.add(targetLine,footprint);
  // One line per damage dealer, to the add they are on.
  const focusShape = own(new THREE.CylinderGeometry(.11,.11,1,6));
  const up = new THREE.Vector3(0,1,0);
  const focusLines = new Map(replay.data.fight.friendlyPlayers.map(id => {
    const actor = report.actors[id];
    const line = new THREE.Mesh(focusShape,own(new THREE.MeshBasicMaterial({
      color:actor ? markerStyle(actor,false).color : 0xffffff,transparent:true,opacity:.85,depthTest:false,
    })));
    line.renderOrder = 3;
    line.visible = false;
    scene.add(line);
    return [id,line] as const;
  }));
  // How many damage dealers are on an add, above it. Made when first needed.
  const countLabels = new Map<string,THREE.Sprite>();
  const countLabel = (id: number,count: number) => {
    const key = id+':'+count;
    let sprite = countLabels.get(key);
    if (!sprite) {
      sprite = label(count+' on it');
      own(sprite.material.map!); own(sprite.material);
      scene.add(sprite);
      countLabels.set(key,sprite);
    }
    return sprite;
  };
  // Raid target icons over units, and ground markers placed during the pull.
  const iconTextures = createIconTextures().map(own);
  const iconSprites = new Map<number,THREE.Sprite>();
  const iconSprite = (id: number) => {
    let sprite = iconSprites.get(id);
    if (!sprite) {
      sprite = new THREE.Sprite(own(new THREE.SpriteMaterial({ depthTest:false, transparent:true })));
      sprite.scale.set(2.4,2.4,1);
      sprite.renderOrder = 6;
      scene.add(sprite);
      iconSprites.set(id,sprite);
    }
    return sprite;
  };
  // Major cooldowns: a glow around the pack and badges at its edge while the effect lasts, and the icon rising off it when used.
  const glowMap = own(new THREE.CanvasTexture(createGlow()));
  glowMap.colorSpace = THREE.SRGBColorSpace;
  const badgeMaps = new Map<number,THREE.CanvasTexture>();
  const badgeMap = (id: number) => {
    let map = badgeMaps.get(id);
    if (!map && current?.cooldowns) {
      for (const { id:spell, badge } of cooldownIcons(current.cooldowns.all,report)) {
        if (badgeMaps.has(spell)) continue;
        const texture = own(new THREE.CanvasTexture(badge.canvas));
        texture.colorSpace = THREE.SRGBColorSpace;
        badgeMaps.set(spell,texture);
        void badge.ready.then(loaded => {
          if (!loaded || disposed) return;
          texture.needsUpdate = true;
          render();
        });
      }
      map = badgeMaps.get(id);
    }
    return map;
  };
  // Like the packs: always drawn off a boss, and on a boss's pixels only in front of it.
  const twin = <M extends THREE.Material>(make: () => M): [M,M] => {
    const open = own(make()), over = own(make());
    open.depthTest = open.depthWrite = over.depthWrite = false;
    onStencil(open,THREE.NotEqualStencilFunc);
    onStencil(over,THREE.EqualStencilFunc);
    return [open,over];
  };
  const packGlows = new Map<number,THREE.Mesh<THREE.BufferGeometry,THREE.MeshBasicMaterial>[]>();
  const packGlow = (id: number) => {
    let meshes = packGlows.get(id);
    if (!meshes) {
      meshes = twin(() => new THREE.MeshBasicMaterial({ map:glowMap, transparent:true })).map(material => {
        const mesh = new THREE.Mesh(faceGeometry,material);
        mesh.renderOrder = 3;
        scene.add(mesh);
        return mesh;
      });
      packGlows.set(id,meshes);
    }
    return meshes;
  };
  // Sprites are reused from frame to frame, in the order they are asked for.
  const badgeSprites: THREE.Sprite[][] = [], risingSprites: THREE.Sprite[] = [];
  const badgePair = (i: number) => badgeSprites[i] ??= twin(() => new THREE.SpriteMaterial({ transparent:true })).map(material => {
    const sprite = new THREE.Sprite(material);
    sprite.renderOrder = 5;
    scene.add(sprite);
    return sprite;
  });
  const risingSprite = (i: number) => {
    let sprite = risingSprites[i];
    if (!sprite) {
      sprite = risingSprites[i] = new THREE.Sprite(own(new THREE.SpriteMaterial({ transparent:true, depthTest:false, depthWrite:false })));
      sprite.renderOrder = 7;
      scene.add(sprite);
    }
    return sprite;
  };
  const right = new THREE.Vector3(), above = new THREE.Vector3();
  function drawCooldowns(t: number) {
    for (const meshes of packGlows.values()) for (const mesh of meshes) mesh.visible = false;
    for (const sprite of [...badgeSprites.flat(),...risingSprites]) sprite.visible = false;
    if (!current?.cooldowns || current.time == null) return;
    let badges = 0, rising = 0;
    right.setFromMatrixColumn(camera.matrixWorld,0);
    above.setFromMatrixColumn(camera.matrixWorld,1);
    const show = (sprite: THREE.Sprite, map: THREE.Texture, opacity: number, size: number) => {
      if (sprite.material.map !== map) { sprite.material.map = map; sprite.material.needsUpdate = true; }
      sprite.material.opacity = opacity;
      sprite.scale.set(size,size,1);
      sprite.visible = true;
    };
    for (const [id,{ active, floating }] of cooldownsAt(current.cooldowns.all,t,current.cooldowns.rise)) {
      const pin = pins.find(other => other.id === id);
      if (!pin?.group.visible) continue;
      const stale = pin.face.material.opacity < 1;
      if (active.length && pin.face.visible) {
        const pulse = reducedMotion.matches ? 1 : .86+.14*Math.sin(t*.004);
        for (const mesh of packGlow(id)) {
          mesh.position.copy(pin.group.position);
          mesh.position.y += pin.height;
          mesh.scale.setScalar(pin.radius*GLOW);
          mesh.material.opacity = (stale ? .4 : 1)*pulse;
          mesh.visible = true;
        }
        active.forEach((spell,i) => {
          const map = badgeMap(spell);
          if (!map) return;
          for (const sprite of badgePair(badges)) {
            sprite.position.copy(pin.group.position).addScaledVector(right,pin.radius*.8+i*1.3).addScaledVector(above,pin.radius*.8);
            sprite.position.y += pin.height;
            show(sprite,map,stale ? .5 : 1,1.55);
          }
          badges++;
        });
      }
      floating.forEach(({ abilityID, age },i) => {
        const map = badgeMap(abilityID);
        if (!map) return;
        const sprite = risingSprite(rising++);
        const climb = reducedMotion.matches ? 1 : 1-(1-age)**2;
        sprite.position.copy(pin.group.position).addScaledVector(above,pin.radius+1.2+climb*3.4).addScaledVector(right,(i-(floating.length-1)/2)*2.5);
        show(sprite,map,Math.min(1,(1-age)*2.5),2.5);
      });
    }
  }
  const markGeometry = own(new THREE.PlaneGeometry(4,4).rotateX(-Math.PI/2));
  const markRing = own(new THREE.RingGeometry(2.6,2.95,48).rotateX(-Math.PI/2));
  const markBeam = own(new THREE.CylinderGeometry(.07,.07,7,8).translate(0,3.5,0));
  const worldMarks = (replay.data.worldMarks ?? []).map(mark => {
    const color = new THREE.Color(RAID_ICONS[mark.icon-1]?.color ?? '#ffffff');
    const group = new THREE.Group();
    const flat = new THREE.Mesh(markGeometry,own(new THREE.MeshBasicMaterial({
      map:iconTextures[mark.icon-1], transparent:true, depthWrite:false, depthTest:false,
    })));
    const ring = new THREE.Mesh(markRing,own(new THREE.MeshBasicMaterial({
      color, transparent:true, opacity:.85, side:THREE.DoubleSide, depthWrite:false, depthTest:false,
    })));
    const beam = new THREE.Mesh(markBeam,own(new THREE.MeshBasicMaterial({ color, transparent:true, opacity:.45, depthWrite:false })));
    for (const part of [flat,ring]) part.renderOrder = 2;
    group.add(flat,ring,beam);
    group.visible = false;
    scene.add(group);
    return { mark, group };
  });
  const hitRing = own(new THREE.RingGeometry(1.7,2.25,48));
  const hitRings = Array.from({length:Math.max(1, replay.data.fight.friendlyPlayers.length * 3)}, () => {
    // Drawn over models and walls so a hit is never hidden; red enough to read on snow.
    const hit = new THREE.Mesh(hitRing,own(new THREE.MeshBasicMaterial({
      color:0xff4f4a,side:THREE.DoubleSide,transparent:true,opacity:.95,depthWrite:false,depthTest:false,
    })));
    hit.renderOrder = 6;
    hit.rotation.x = -Math.PI / 2;
    scene.add(hit);
    return hit;
  });
  // Spell effects, weather and model poses from the guide, driven by the log.
  const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
  const effects = createEffects(scene,replay,room?.key ?? null,
    room?.standalone ? { x:room.pin[0]*YARDS, y:room.pin[1]*YARDS } : undefined);

  const point = (p: Point, bounds: Bounds, height = .16) =>
    new THREE.Vector3((p.x - bounds.x)/YARDS,floorAt(p)+height,-(p.y - bounds.y)/YARDS);

  function render() {
    if (!current || disposed) return;
    const { bounds, time, mechanic, names, trails } = current;
    const focusID = mechanic?.targetID;
    const t = time ?? -1;
    let bossPoint: THREE.Vector3 | undefined;
    const capAngle = Math.atan2(camera.position.x-controls.target.x,camera.position.z-controls.target.z);
    for (const pin of pins) {
      const track = replay.data.tracks[pin.id];
      // Players and bosses are there from the pull: before their first logged position
      // they show where they were first seen. Adds spawn later, so an add first seen
      // more than 3 s into the pull stays hidden until then, and a dead add is cleared
      // 5 s after it dies.
      const add = !players.has(pin.id) && pin.id !== bossID;
      const spawnsLater = add && Boolean(track?.length) && track![0]!.t > 3000;
      const sample = positionAt(track,t) ?? (track?.length && t >= 0 && t < track[0]!.t && !spawnsLater
        ? { ...track[0]!, quality: 'interpolated' as const } : null);
      const lastChange = (replay.actorChanges.get(pin.id) ?? []).filter(e=>e.t<=t).at(-1);
      const cleared = add && lastChange?.type === 'death' && t - lastChange.t > 5000;
      pin.group.visible = Boolean(sample) && !cleared;
      pin.trail.visible = false;
      if (!sample || cleared) continue;
      const isBoss = pin.id === bossID;
      const dead = lastChange?.type === 'death';
      const stale = sample.quality === 'last seen' && t - sample.t > 4000;
      pin.group.position.copy(point(sample,bounds,0));
      pin.body.visible = !dead && !pin.model;
      pin.face.visible = !dead && !pin.model;
      if (pin.model) {
        // Dead models stay, fallen over by the death pose.
        // Logged facing is hundredths of a radian, clockwise from east; models face +x.
        let yaw = pin.model.userData.yaw ?? pin.yaw;
        if (pin.turn && sample.facing != null) yaw = -sample.facing/(replay.tracksInRadians ? 1 : 100);
        else if (!pin.turn) yaw = pin.yaw;
        pin.model.userData.yaw = yaw;
        const pose = effects.poseAt(pin.id,t);
        const jitter = reducedMotion.matches ? 0 : pose.shake*.08;
        const lift = pin.air ? liftAt(replay.flights,pin.id,t) : 0;
        const model = pin.air && lift > 0 ? pin.air.model : pin.model;
        pin.model.visible = model === pin.model;
        if (pin.air) pin.air.model.visible = model === pin.air.model;
        // The flying model has its height built in: it starts lowered to the floor, and
        // leans less because it turns about a point on the ground far below it.
        const drop = pin.air && lift > 0 ? (1-lift)*pin.air.rise : 0;
        const hover = lift > 0 && !reducedMotion.matches ? Math.sin(t*.0022)*.5*lift : 0;
        pin.label.position.y = lift > 0 ? pin.air!.height-drop+1.2 : pin.labelHeight;
        model.rotation.set(pose.roll,yaw+pose.spin,pose.lean*(lift > 0 ? .3 : 1));
        model.position.set(Math.cos(yaw)*pose.fwd + Math.sin(t*.05)*jitter,pose.dy-pose.sink-drop+hover,
          -Math.sin(yaw)*pose.fwd + Math.cos(t*.043)*jitter);
        model.scale.setScalar(model.userData.baseScale*pose.sc);
        // Baked loops (the Wind's wing beats) play on the replay clock, in seconds.
        animateModel(model,t/1000);
      }
      pin.face.rotation.y = capAngle;
      if (pin.overBoss) {
        const { solid, outline } = pin.overBoss;
        for (const part of solid) {
          part.visible = pin.face.visible;
          part.material.opacity = stale ? .32 : 1;
        }
        solid[1]!.rotation.y = outline.rotation.y = capAngle;
        outline.visible = pin.face.visible;
        outline.material.opacity = stale ? OUTLINE*.5 : OUTLINE;
      }
      pin.ground.visible = !dead && pin.id === focusID;
      pin.dead.visible = dead;
      const enemy = !players.has(pin.id);
      pin.label.visible = names || isBoss || pin.id === focusID || (enemy && !pin.model);
      pin.body.material.opacity = stale ? .32 : 1;
      pin.face.material.opacity = stale ? .45 : 1;
      pin.ground.material.opacity = stale ? .32 : 1;
      pin.label.material.opacity = stale ? .56 : 1;
      pin.health.visible = !dead && sample.hp != null && !stale;
      if (pin.health.visible) {
        const arc = Math.max(0,Math.min(1,sample.hp! / 100));
        const hpRadius = pin.radius+.26;
        const arcPoints = Array.from({length:21},(_,i) => new THREE.Vector3(
          Math.cos(arc * Math.PI * 2 * i/20) * hpRadius,.075,Math.sin(arc * Math.PI * 2 * i/20) * hpRadius,
        ));
        pin.health.geometry.setFromPoints(arcPoints);
        pin.health.material.color.setHex(arc > .5 ? 0x76c99a : arc > .25 ? 0xe4b66b : 0xf08b88);
      }
      if (trails && !stale && !dead && players.has(pin.id)) {
        const positions: THREE.Vector3[] = [];
        for (let i=0; i<=12; i++) {
          const old = positionAt(replay.data.tracks[pin.id],t - (12-i)*180);
          if (!old || old.quality === 'last seen') positions.length = 0;
          else positions.push(point(old,bounds,.035));
        }
        if (positions.length > 1) {
          pin.trail.geometry.setFromPoints(Array.from({length:13},(_,i)=>positions[Math.min(i,positions.length-1)]!));
          pin.trail.visible = true;
          pin.trail.frustumCulled = false;
        }
      }
      if (!isBoss) continue;
      bossPoint = pin.group.position;
      const radians = (sample.facing ?? 0) / (replay.tracksInRadians ? 1 : 100);
      facingRoot.position.copy(bossPoint);
      facingRoot.position.y += .09;
      facingRoot.rotation.y = -radians;
      facingRoot.visible = sample.facing !== undefined && !stale;
    }
    if (!bossPoint) facingRoot.visible = false;

    const standing = new Set(worldMarksAt(replay.data.worldMarks,t));
    for (const { mark, group } of worldMarks) {
      group.visible = standing.has(mark);
      if (group.visible) group.position.copy(point(mark,bounds,.05));
    }
    drawCooldowns(t);
    const iconLift = new Map<number,number>();
    for (const pin of pins) {
      const icon = pin.group.visible ? markAt(replay.data.marks?.[pin.id],t) : 0;
      const shown = iconSprites.get(pin.id);
      if (!icon) { if (shown) shown.visible = false; continue; }
      const sprite = iconSprite(pin.id);
      if (sprite.material.map !== iconTextures[icon-1]) {
        sprite.material.map = iconTextures[icon-1]!;
        sprite.material.needsUpdate = true;
      }
      const lift = pin.label.position.y+(pin.label.visible ? 1.8 : .4);
      sprite.position.copy(pin.group.position);
      sprite.position.y += lift;
      sprite.visible = true;
      iconLift.set(pin.id,2.4);
    }

    for (const line of focusLines.values()) line.visible = false;
    for (const sprite of countLabels.values()) sprite.visible = false;
    const attackers = new Map<number,number>();
    for (const link of current.links ?? []) attackers.set(link.target,(attackers.get(link.target) ?? 0)+1);
    for (const [id,count] of attackers) {
      const pin = pins.find(other => other.id === id);
      if (!pin?.group.visible) continue;
      const sprite = countLabel(id,count);
      sprite.position.copy(pin.group.position);
      sprite.position.y += pin.labelHeight+(pin.label.visible ? 1.9 : 0)+(iconLift.get(id) ?? 0);
      sprite.visible = true;
    }
    for (const link of current.links ?? []) {
      const line = focusLines.get(link.player);
      const from = pins.find(pin => pin.id === link.player)?.group, to = pins.find(pin => pin.id === link.target)?.group;
      if (!line || !from?.visible || !to?.visible) continue;
      const start = from.position.clone().setY(from.position.y+.5);
      const along = to.position.clone().setY(to.position.y+1).sub(start);
      const length = along.length();
      if (length < .1) continue;
      line.position.copy(start).addScaledVector(along,.5);
      line.scale.set(1,length,1);
      line.quaternion.setFromUnitVectors(up,along.normalize());
      line.visible = true;
    }

    const castActive = mechanic && time != null && t >= mechanic.start &&
      t <= (mechanic.end ?? mechanic.success ?? mechanic.start + 1000) + 850;
    const estimated = castActive ? estimatedFootprint(replay,mechanic) : null;
    const target = castActive && mechanic.targetID != null
      ? positionAt(replay.data.tracks[mechanic.targetID],mechanic.start) : null;
    const castSource = castActive ? positionAt(replay.data.tracks[mechanic.sourceID],t) : null;
    targetLine.visible = Boolean(target && target.quality !== 'last seen' && castSource && castSource.quality !== 'last seen')
      && !effectDrawsLine(mechanic!.abilityID);
    if (targetLine.visible && target && castSource && mechanic) {
      targetLine.material.color.set(mechanicColor(mechanic.abilityID));
      targetLine.geometry.setFromPoints([point(castSource,bounds,1.3),point(target,bounds,.15)]);
      targetLine.computeLineDistances();
      targetLine.frustumCulled = false;
    }
    footprint.visible = Boolean(estimated) && !hasEffect(mechanic!.abilityID);
    if (estimated) {
      footprint.position.copy(point(estimated.position,bounds,.12));
      footprint.scale.set(estimated.radius,estimated.radius,1);
    }
    // Red: hits from a listed cast. Amber: hazards no cast explains (pools, totems, adds).
    type Impact = {position:Point; age:number; id:number; hitAt:number};
    const impacts = new Map<number,Impact>();
    const hazards = new Map<number,Impact>();
    const pulses = new Map<number,Impact>();
    if (time != null) {
      for (const [list, into] of [[replay.mechanicHits, impacts], [replay.hazardHits, hazards], [replay.pulseHits, pulses]] as const) {
        for (const event of recentMechanicHits(replay,t,1150,list)) {
          const position = impactPosition(replay,event);
          if (position) into.set(event.targetID,{position,age:(t-event.t)/1150,id:event.targetID,hitAt:event.t});
        }
      }
    }
    const points = [...[...impacts.values()].map(impact => ({...impact, kind:0})),
      ...[...hazards.values()].map(impact => ({...impact, kind:1})),
      ...[...pulses.values()].map(impact => ({...impact, kind:2}))];
    // Development only: lets an in-browser check confirm each drawn ring sits on the hit player.
    if (import.meta.env.DEV) (window as unknown as Record<string, unknown>).__replayProbe = {
      t, rings: points.map(impact => ({ kind: impact.kind, id: impact.id, hitAt: impact.hitAt, at: point(impact.position,bounds,0),
        then: (() => { const p = positionAt(replay.data.tracks[impact.id],impact.hitAt); return p ? point(p,bounds,0) : null; })() })),
      pins: pins.filter(pin => pin.group.visible).map(pin => ({ id: pin.id, at: pin.group.position.clone() })),
    };
    hitRings.forEach((hit,i) => {
      const impact = points[i];
      hit.visible = Boolean(impact);
      if (!impact) return;
      // Red: hit from a listed cast. Amber: hazard. Violet, small and faint: raid-wide pulse.
      hit.material.color.set([0xff4f4a,0xffb43c,0xa98bff][impact.kind]!);
      hit.position.copy(point(impact.position,bounds,[.23,.21,.19][impact.kind]));
      const motion = reducedMotion.matches ? 0 : impact.age;
      const pulse = impact.kind === 2;
      hit.scale.setScalar((pulse ? .62 : 1)+motion*(pulse ? .3 : .78));
      hit.material.opacity = (pulse ? .55 : .95)-motion*(pulse ? .4 : .73);
    });
    const fx = effects.frame({
      time:t, reducedMotion:reducedMotion.matches,
      posOf:(id,at) => { const p = positionAt(replay.data.tracks[id],at); return p ? point(p,bounds,0) : null; },
      hitAt:event => { const p = impactPosition(replay,event); return p ? point(p,bounds,0) : null; },
      ground:p => point(p,bounds,0),
      facingOf:(id,at) => { const p = positionAt(replay.data.tracks[id],at); return p?.facing == null ? null : p.facing/(replay.tracksInRadians ? 1 : 100); },
    });
    // A short camera shake on heavy hits, undone right after the frame is drawn.
    camera.position.x += fx.shake.x; camera.position.z += fx.shake.y;
    renderer.render(scene,camera);
    camera.position.x -= fx.shake.x; camera.position.z -= fx.shake.y;
  }

  function applyCamera(view: View) {
    applying = true;
    camera.position.copy(view.position);
    controls.target.copy(view.target);
    camera.zoom = view.zoom;
    camera.updateProjectionMatrix();
    controls.update();
    applying = false;
    render();
  }

  let goal: Goal | null = null;
  let raf = 0, last = 0;
  const speeds = Array.from({length:7},() => ({v:0}));

  /** The view that frames `focus` from an angle, the current one unless given. */
  function framing(focus: Bounds, offset = camera.position.clone().sub(controls.target)): Goal {
    const { bounds } = current!;
    const target = point(focus,bounds,0);
    // The cast bar and hit labels cover the bottom of the stage, so frame the
    // raid a little above centre: move the target toward the camera on the ground.
    const down = offset.clone().setY(0);
    if (down.lengthSq() < 1e-6) down.set(0,0,1);
    down.normalize();
    if (!focus.points?.length) {
      target.add(down.multiplyScalar(focus.span*.1));
      return { target, zoom:bounds.span/focus.span };
    }
    // Measure the points along the screen's own axes, as seen from this angle.
    const back = offset.clone().normalize();
    const right = new THREE.Vector3(down.z,0,-down.x);
    const above = back.clone().cross(right);
    let minU = Infinity, maxU = -Infinity, minV = Infinity, maxV = -Infinity;
    for (const place of focus.points) {
      const p = point(place,bounds,place.height ?? 0);
      const u = p.dot(right), v = p.dot(above);
      minU = Math.min(minU,u); maxU = Math.max(maxU,u);
      minV = Math.min(minV,v); maxV = Math.max(maxV,v);
    }
    const aspect = Math.max(1,host.clientWidth)/Math.max(1,host.clientHeight);
    const tall = Math.max(1,1/aspect);
    const size = Math.max(34,(maxU-minU)/Math.max(1,aspect),(maxV-minV)/.84/tall)+14;
    const u = (minU+maxU)/2, v = (minV+maxV)/2-size*tall*.08;
    target.addScaledVector(right,u-target.dot(right));
    target.addScaledVector(down,(v-target.dot(above))/down.dot(above));
    return { target, zoom:bounds.span/size };
  }

  function stop() {
    goal = null;
    cancelAnimationFrame(raf);
    raf = 0;
    for (const speed of speeds) speed.v = 0;
  }

  function show(target: THREE.Vector3, offset: THREE.Vector3, zoom: number) {
    controls.maxZoom = Math.max(6,zoom*2);
    applyCamera({position:target.clone().add(offset),target,zoom});
    shareCamera(false);
  }

  function snap(next: Goal) {
    stop();
    show(next.target,next.offset ?? camera.position.clone().sub(controls.target),next.zoom);
  }

  function glideTo(next: Goal) {
    if (reducedMotion.matches) {
      // No gliding: hold still, and re-frame at once when the raid leaves the frame.
      const wide = current!.bounds.span/camera.zoom, off = next.target.distanceTo(controls.target);
      const ratio = next.zoom/camera.zoom;
      if (next.offset || !current!.follow || off > wide*.25 || ratio < .85 || ratio > 1.8) snap(next);
      return;
    }
    goal = next;
    if (raf) return;
    last = performance.now();
    raf = requestAnimationFrame(tick);
  }

  function tick(now: number) {
    raf = 0;
    if (!goal || disposed) return;
    const dt = Math.min(.05,Math.max(.001,(now-last)/1000));
    last = now;
    const offset = camera.position.clone().sub(controls.target);
    const target = controls.target.clone();
    const axes = ['x','y','z'] as const;
    let left = 0;
    axes.forEach((axis,i) => {
      target[axis] = glide(target[axis],goal!.target[axis],speeds[i]!,PAN,dt);
      left = Math.max(left,Math.abs(target[axis]-goal!.target[axis]),Math.abs(speeds[i]!.v)*.1);
      if (!goal!.offset) return;
      offset[axis] = glide(offset[axis],goal!.offset[axis],speeds[i+3]!,PAN,dt);
      left = Math.max(left,Math.abs(offset[axis]-goal!.offset[axis]),Math.abs(speeds[i+3]!.v)*.1);
    });
    const size = Math.log(camera.zoom), wanted = Math.log(goal.zoom);
    const zoom = glide(size,wanted,speeds[6]!,wanted < size || !current?.follow ? ZOOM_OUT : ZOOM_IN,dt);
    left = Math.max(left,Math.abs(zoom-wanted)*20,Math.abs(speeds[6]!.v)*2);
    if (left < .02) {
      const end = goal;
      snap({...end, offset:end.offset ?? offset});
      return;
    }
    raf = requestAnimationFrame(tick);
    show(target,offset,Math.exp(zoom));
  }

  function shareCamera(draw = true) {
    if (applying || disposed) return;
    sync.view = {position:camera.position.clone(),target:controls.target.clone(),zoom:camera.zoom};
    for (const listener of sync.listeners) if (listener !== onShared) listener(sync.view);
    if (draw) render();
  }
  function onShared(view: View) {
    stop();
    applyCamera(view);
  }
  sync.listeners.add(onShared);
  // Changes made by code happen while `applying`, so what is left is the user's hand.
  controls.addEventListener('change',() => {
    if (applying || disposed) return;
    stop();
    if (current) current.follow = false;
    sync.onUserMove?.();
    shareCamera();
  });

  /** Moves to a fixed view: the raid from the current angle, the area from the default angle, or straight down. */
  function reset(action: CameraCommand, focus: Bounds) {
    if (!current) return;
    const span = current.bounds.span;
    if (action === 'raid') glideTo(framing(focus));
    else if (action === 'top') glideTo({
      // While following, the next frame sets the target and zoom and keeps this angle.
      target:controls.target.clone(),zoom:camera.zoom,offset:new THREE.Vector3(0,span*1.55,span*.024),
    });
    else glideTo({
      target:point(focus,current.bounds,0),zoom:span/focus.span,offset:new THREE.Vector3(span*.49,span*1.42,span*.77),
    });
  }

  /** The bounds are the scene's origin and scale; when they change, keep looking at the same place. */
  function rebase(from: Bounds, to: Bounds) {
    const ratio = to.span/from.span;
    const target = controls.target.clone();
    target.x += (from.x-to.x)/YARDS;
    target.z -= (from.y-to.y)/YARDS;
    snap({target,zoom:camera.zoom*ratio,offset:camera.position.clone().sub(controls.target).multiplyScalar(ratio)});
  }

  function resize() {
    if (!current || disposed) return;
    const width = Math.max(1,host.clientWidth);
    const height = Math.max(1,host.clientHeight);
    const span = current.bounds.span;
    const aspect = width / height;
    controls.maxZoom = Math.max(6,span/current.focus.span*2);
    const horizontal = span/2 * Math.max(1,aspect);
    const vertical = span/2 * Math.max(1,1/aspect);
    camera.left = -horizontal; camera.right = horizontal;
    camera.top = vertical; camera.bottom = -vertical;
    camera.updateProjectionMatrix();
    renderer.setSize(width,height,false);
    render();
  }
  const observer = new ResizeObserver(resize);
  observer.observe(host);

  // Development probe for checking framing across a whole fight from the browser console:
  // how many visible players are inside the view, and how large a yard is on screen.
  if (import.meta.env.DEV) {
    const probes = ((window as unknown as {__replayProbes?: (() => unknown)[]}).__replayProbes ??= []);
    probes.length = 0;
    probes.push(() => {
      const rect = renderer.domElement.getBoundingClientRect();
      const screen = new THREE.Vector3();
      let inside = 0, total = 0;
      const boss = pins.find(pin => pin.id === bossID);
      let bossInside: boolean | null = null;
      for (const pin of pins) {
        if (!pin.group.visible) continue;
        screen.copy(pin.group.position).project(camera);
        const ok = Math.abs(screen.x) <= 1 && Math.abs(screen.y) <= 1;
        if (pin === boss) bossInside = ok;
        if (!players.has(pin.id)) continue;
        total++; if (ok) inside++;
      }
      return { inside, total, bossInside, pixelsPerYard: rect.width*camera.zoom/(camera.right-camera.left),
        target: controls.target.toArray(), zoom: camera.zoom, angle: controls.getAzimuthalAngle(), polar: controls.getPolarAngle() };
    });
  }

  return {
    update(frame: StageFrame) {
      const first = !current;
      const before = current?.bounds;
      const changed = before !== frame.bounds;
      current = {...frame};
      if (changed) {
        const scale = Math.max(50,Math.ceil(frame.bounds.span/10)*10);
        ground.scale.set(scale,scale,1);
        grid.scale.set(scale,1,scale);
        placeRoom();
        resize();
      }
      if (first) {
        const { span } = frame.bounds;
        if (sync.view) applyCamera(sync.view);
        else {
          camera.position.copy(controls.target).add(new THREE.Vector3(span*.49,span*1.42,span*.77));
          snap(framing(frame.focus));
        }
      } else if (before && changed) rebase(before,frame.bounds);
      if (frame.follow) glideTo({...framing(frame.focus,goal?.offset),offset:goal?.offset});
      // A glide draws every frame itself.
      if (!raf) render();
    },
    reset,
    actorAt(clientX: number,clientY: number) {
      const time = current?.time;
      if (time == null) return null;
      const rect = renderer.domElement.getBoundingClientRect();
      const screen = new THREE.Vector3();
      let nearest: number | null = null;
      let nearestDistance = Infinity;
      const pixelsPerYard = rect.width * camera.zoom / (camera.right-camera.left);
      for (const pin of pins) {
        if (!pin.group.visible) continue;
        screen.copy(pin.group.position);
        screen.y += pin.height;
        screen.project(camera);
        const x = rect.left + (screen.x+1)*rect.width/2;
        const y = rect.top + (1-screen.y)*rect.height/2;
        const distance = Math.hypot(x-clientX,y-clientY);
        if (distance < nearestDistance && distance <= pin.radius*pixelsPerYard+5) {
          nearest = pin.id;
          nearestDistance = distance;
        }
      }
      return nearest;
    },
    dispose() {
      disposed = true;
      observer.disconnect();
      controls.dispose();
      cancelAnimationFrame(raf);
      sync.listeners.delete(onShared);
      loadedRoom?.dispose();
      effects.dispose();
      for (const model of pins.flatMap(pin => [pin.model,pin.air?.model])) model?.traverse(object => {
        if (object instanceof THREE.Mesh) { object.geometry.dispose(); (object.material as THREE.Material).dispose(); }
      });
      for (const resource of owned) resource.dispose();
      renderer.dispose();
      renderer.forceContextLoss();
      renderer.domElement.remove();
    },
  };
}
