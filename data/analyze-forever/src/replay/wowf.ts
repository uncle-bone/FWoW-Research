// Boss rooms, models and ability art from WoWF Guides (Barrow Deeps and
// Onyxia's Lair, https://wowfguides.com/), used with the author's permission.
// The files live in public/wowf; scripts that rebuild them are described in
// public/wowf/CREDITS.md.
//
// Coordinates: every room file is in yards, centred on the boss's map pin.
// Local x is east, local y is height over the pin, local z is south
// (z = -(north - pin north)). Warcraft Logs report positions are world
// east/north in hundredths of a yard, so a report point (x, y) sits at
// local (x/100 - pin east, -(y/100 - pin north)).
import * as THREE from 'three';
import { wowfBase as base, type ModelSpec, type OutdoorLook, type RoomInfo } from './rooms';

export { abilityArt, guideURL, modelFor, roomFor, toLocal, type BossKey, type ModelSpec, type RoomInfo } from './rooms';

// ---------- packed mesh files

interface MaterialPart { t: string; t2?: string | null; b?: number; i: string }
interface PackedMesh {
  q: number[]; p: string; n?: string; u?: string; u2?: string; w?: string; c?: string; us?: number; m: MaterialPart[];
  /** Textures packed into the file itself, by name (Hyjal Summit files). */
  tx?: Record<string, string>;
  /** Baked animation: vertex positions per frame (Int16, same scale as p), normals per frame, loop length in seconds. */
  f?: string[]; fn?: string[]; fd?: number;
  /** Degrees to turn it, clockwise seen from above (from the room table, not in the file). */
  turn?: number;
}

/** Hyjal Summit rooms are outdoor: a terrain disc, a platform model and placed props, with their textures inside. */
interface ArenaFile {
  wmo?: PackedMesh;
  platform?: PackedMesh;
  terrain?: { R: number; q: number[]; p: string; i: string; ring: string; tex: string };
  props?: { k: string; p: [number, number, number]; r: [number, number, number]; s: number }[];
  tx?: Record<string, string>;
}

/** The game's ground and buildings around a Hyjal Summit room, cut from the guide's zone map (build_zone.py). */
interface ZoneFile {
  /** Folder of the building textures. */
  tex: string;
  /** Height grid of the terrain around the room, in room coordinates; cells the room covers are holes. */
  terrain?: {
    x0: number; z0: number; s: number; nr: number; nc: number; hq: [number, number]; h: string; hole: string;
    /** Where the grid sits on the zone's ground picture: u, v, width, height. */
    uv: [number, number, number, number];
    tex: string;
    /** Folder of the ground picture, when it is not the building textures' one. */
    dir?: string;
  };
  parts: PackedMesh[];
}

function decode<T extends Int16Array | Int8Array | Uint8Array | Uint16Array | Float32Array>(text: string, Type: new (buffer: ArrayBuffer) => T): T {
  const binary = atob(text);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return new Type(bytes.buffer);
}

function positions(mesh: PackedMesh) {
  const packed = decode(mesh.p, Int16Array);
  const out = new Float32Array(packed.length);
  for (let i = 0; i < packed.length; i++) out[i] = packed[i]! * mesh.q[i % 3]! + mesh.q[3 + i % 3]!;
  return turned(out, mesh.turn);
}

/** Turn x, y, z triples about the vertical axis, in place. */
function turned(out: Float32Array, degrees = 0) {
  if (!degrees) return out;
  const cos = Math.cos(degrees * Math.PI / 180), sin = Math.sin(degrees * Math.PI / 180);
  for (let i = 0; i < out.length; i += 3) {
    const x = out[i]!, z = out[i + 2]!;
    out[i] = cos * x - sin * z;
    out[i + 2] = sin * x + cos * z;
  }
  return out;
}

// How many room, model and texture files are still on their way, so the stage can say so.
let waiting = 0, busy = false, quiet = 0;
const listeners = new Set<() => void>();
function setBusy(value: boolean) {
  if (busy === value) return;
  busy = value;
  listeners.forEach(listener => listener());
}
function track(file: Promise<unknown>) {
  waiting++;
  clearTimeout(quiet);
  setBusy(true);
  const done = () => {
    // A model's textures are asked for only once its mesh is here, so wait a moment for them.
    if (!--waiting) quiet = window.setTimeout(() => setBusy(false),150);
  };
  file.then(done,done);
}
export const stageFiles = {
  subscribe: (listener: () => void) => { listeners.add(listener); return () => { listeners.delete(listener); }; },
  loading: () => busy,
};

const cache = new Map<string, Promise<unknown>>();
function json<T>(path: string): Promise<T> {
  let load = cache.get(path);
  if (!load) {
    load = fetch(base() + path).then(response => {
      if (!response.ok) throw new Error(path + ' ' + response.status);
      return response.json();
    });
    load.catch(() => cache.delete(path));
    cache.set(path, load);
    track(load);
  }
  return load as Promise<T>;
}

const textureLoader = new THREE.TextureLoader();
// Textures are shared between scenes (two pulls side by side) and never disposed.
const textures = new Map<string, { texture: THREE.Texture; ready: Promise<void> }>();
// Texture paths whose picture came packed inside a room or model file, as a data URL.
const packed = new Map<string, string>();
function registerPacked(dir: string, table?: Record<string, string>) {
  for (const [name, url] of Object.entries(table ?? {})) packed.set(dir + name, url);
}
function texture(path: string, onLoad: () => void) {
  let entry = textures.get(path);
  if (!entry) {
    let done!: () => void;
    const ready = new Promise<void>(resolve => { done = resolve; });
    const tex = textureLoader.load(packed.get(path) ?? base() + path, () => done(), undefined, () => done());
    tex.flipY = false;
    tex.colorSpace = THREE.SRGBColorSpace;
    tex.wrapS = tex.wrapT = THREE.RepeatWrapping;
    tex.anisotropy = 8;
    entry = { texture: tex, ready };
    textures.set(path, entry);
    track(ready);
  }
  void entry.ready.then(onLoad);
  return entry.texture;
}

interface BuildOptions {
  dir: string;
  onTexture: () => void;
  tint?: number;
  ghost?: string;
  /** Multiplies the colour; the surroundings are drawn darker than the room. */
  shade?: number;
  /** Texture swaps for a recoloured copy of a model. */
  swap?: Record<string, string>;
}

/** A model's baked loop, played by `animateModel`. */
interface Morph { frames: Float32Array[]; normals: Float32Array[] | null; position: THREE.BufferAttribute; normal?: THREE.BufferAttribute; duration: number }

function buildMesh(mesh: PackedMesh, options: BuildOptions) {
  const group = new THREE.Group();
  registerPacked(options.dir, mesh.tx);
  const attributes: Record<string, THREE.BufferAttribute> = {
    position: new THREE.BufferAttribute(positions(mesh), 3),
  };
  if (mesh.n) {
    const n = decode(mesh.n, Int8Array);
    const normals = new Float32Array(n.length);
    for (let i = 0; i < n.length; i++) normals[i] = n[i]! / 127;
    attributes.normal = new THREE.BufferAttribute(turned(normals, mesh.turn), 3);
  }
  if (mesh.u) {
    const u = decode(mesh.u, Int16Array);
    const scale = mesh.us ?? 1 / 1024;
    const uv = new Float32Array(u.length);
    for (let i = 0; i < u.length; i++) uv[i] = u[i]! * scale;
    attributes.uv = new THREE.BufferAttribute(uv, 2);
  }
  if (mesh.u2 && mesh.w) {
    const u = decode(mesh.u2, Int16Array);
    const uv = new Float32Array(u.length);
    for (let i = 0; i < u.length; i++) uv[i] = u[i]! / 1024;
    attributes.uv2b = new THREE.BufferAttribute(uv, 2);
    const w = decode(mesh.w, Uint8Array);
    const weights = new Float32Array(w.length);
    for (let i = 0; i < w.length; i++) weights[i] = w[i]! / 255;
    attributes.blendw = new THREE.BufferAttribute(weights, 1);
  }
  if (mesh.c) {
    const c = decode(mesh.c, Uint8Array);
    const colors = new Float32Array(c.length);
    // Baked light, 0..255. Rooms and the raid map use the same mapping so their seam is not lit differently.
    for (let i = 0; i < c.length; i++) colors[i] = .5 + .5 * c[i]! / 255;
    attributes.color = new THREE.BufferAttribute(colors, 3);
  }
  if (mesh.f?.length) {
    const frames = mesh.f.map(text => {
      const p = decode(text, Int16Array), out = new Float32Array(p.length);
      for (let i = 0; i < p.length; i++) out[i] = p[i]! * mesh.q[i % 3]! + mesh.q[3 + i % 3]!;
      return out;
    });
    const normals = mesh.fn?.map(text => Float32Array.from(decode(text, Int8Array), v => v / 127)) ?? null;
    // Each copy of the model plays its own loop, so the attributes are not shared.
    attributes.position = attributes.position!.clone();
    if (attributes.normal) attributes.normal = attributes.normal.clone();
    group.userData.morph = { frames, normals, position: attributes.position, normal: attributes.normal, duration: mesh.fd || 1 } satisfies Morph;
  }
  const tint = new THREE.Color(options.tint ?? 0xffffff).multiplyScalar(options.shade ?? 1);
  for (const part of mesh.m) {
    const geometry = new THREE.BufferGeometry();
    for (const [name, attribute] of Object.entries(attributes)) geometry.setAttribute(name, attribute);
    geometry.setIndex(new THREE.BufferAttribute(decode(part.i, Uint16Array), 1));
    if (!attributes.normal) geometry.computeVertexNormals();
    const material = options.ghost
      ? new THREE.MeshLambertMaterial({
        color: new THREE.Color(options.ghost), emissive: new THREE.Color(0x3d7aa8), transparent: true, opacity: .62,
        depthWrite: false, side: THREE.DoubleSide,
      })
      : new THREE.MeshLambertMaterial({
        map: texture(options.dir + (options.swap?.[part.t] ?? part.t), options.onTexture), side: THREE.DoubleSide,
        vertexColors: Boolean(attributes.color), color: tint,
      });
    if (!options.ghost && part.t2 && attributes.uv2b) {
      // Two-layer ground: the second texture is blended in by a per-vertex weight.
      const second = texture(options.dir + part.t2, options.onTexture);
      material.onBeforeCompile = shader => {
        shader.uniforms.map2 = { value: second };
        shader.vertexShader = 'attribute vec2 uv2b;\nattribute float blendw;\nvarying vec2 vUv2b;\nvarying float vBlend;\n'
          + shader.vertexShader.replace('#include <uv_vertex>', '#include <uv_vertex>\nvUv2b = uv2b; vBlend = blendw;');
        shader.fragmentShader = 'uniform sampler2D map2;\nvarying vec2 vUv2b;\nvarying float vBlend;\n'
          + shader.fragmentShader.replace('#include <map_fragment>',
            '#ifdef USE_MAP\nvec4 sampledDiffuseColor = mix(texture2D(map, vMapUv), texture2D(map2, vUv2b), vBlend);\ndiffuseColor *= sampledDiffuseColor;\n#endif');
      };
      material.customProgramCacheKey = () => 'wowf-two-layer';
    }
    if (part.b === 1) material.alphaTest = .5;
    else if (part.b === 2) { material.transparent = true; material.depthWrite = false; }
    const object = new THREE.Mesh(geometry, material);
    if (part.b === 2) object.renderOrder = 2;
    if (mesh.f?.length) object.frustumCulled = false;
    group.add(object);
  }
  return group;
}

export function disposeGroup(group: THREE.Object3D) {
  const geometries = new Set<THREE.BufferGeometry>();
  group.traverse(object => {
    if (!(object instanceof THREE.Mesh)) return;
    let shared = false;
    for (let o: THREE.Object3D | null = object; o && o !== group.parent; o = o.parent) if (o.userData.shared) shared = true;
    if (shared) return;
    geometries.add(object.geometry);
    // Materials are per mesh; their textures stay cached for the next scene.
    for (const material of [object.material].flat()) material.dispose();
  });
  for (const geometry of geometries) geometry.dispose();
}

// ---------- floor heights

/** Walkable heights on a 1 yd grid around the room centre. */
export interface Floor {
  reach: number;
  size: number;
  heights: Float32Array;
  /** 1 where there is floor, 2 where it comes from the detailed room. */
  kind: Uint8Array;
  heightAt(x: number, z: number): number;
}

const FLOOR_REACH = 112;
/** Hyjal raids kite far past the room; the zone ground reaches this far. */
const ZONE_REACH = 360;

function rasterFloor(floor: Floor, points: Float32Array, index: ArrayLike<number>, accept: (y: number) => boolean, kind: number,
  keep?: (cell: number, h: number) => boolean) {
  const { size, reach, heights } = floor;
  for (let t = 0; t < index.length; t += 3) {
    const a = index[t]! * 3, b = index[t + 1]! * 3, c = index[t + 2]! * 3;
    const ay = points[a + 1]!, by = points[b + 1]!, cy = points[c + 1]!;
    if (!accept(Math.max(ay, by, cy))) continue;
    const ux = points[b]! - points[a]!, uy = by - ay, uz = points[b + 2]! - points[a + 2]!;
    const vx = points[c]! - points[a]!, vy = cy - ay, vz = points[c + 2]! - points[a + 2]!;
    const ny = uz * vx - ux * vz;
    if (Math.abs(ny) / (Math.hypot(uy * vz - uz * vy, ny, ux * vy - uy * vx) || 1) < .6) continue;
    const ax = points[a]! + reach, az = points[a + 2]! + reach;
    const bx = points[b]! + reach, bz = points[b + 2]! + reach;
    const cx = points[c]! + reach, cz = points[c + 2]! + reach;
    const det = (bz - cz) * (ax - cx) + (cx - bx) * (az - cz);
    if (Math.abs(det) < 1e-9) continue;
    for (let i = Math.max(0, Math.floor(Math.min(ax, bx, cx))); i <= Math.min(size - 1, Math.ceil(Math.max(ax, bx, cx))); i++) {
      for (let j = Math.max(0, Math.floor(Math.min(az, bz, cz))); j <= Math.min(size - 1, Math.ceil(Math.max(az, bz, cz))); j++) {
        const l1 = ((bz - cz) * (i - cx) + (cx - bx) * (j - cz)) / det;
        const l2 = ((cz - az) * (i - cx) + (ax - cx) * (j - cz)) / det;
        const l3 = 1 - l1 - l2;
        if (l1 < -.02 || l2 < -.02 || l3 < -.02) continue;
        const h = l1 * ay + l2 * by + l3 * cy;
        const cell = j * size + i;
        if (keep && !keep(cell, h)) continue;
        // The detailed room wins over the map; within one source keep the highest walkable top.
        if (floor.kind[cell]! > kind) continue;
        if (floor.kind[cell]! < kind || h > heights[cell]!) { heights[cell] = h; floor.kind[cell] = kind; }
      }
    }
  }
}

function makeFloor(reach = FLOOR_REACH): Floor {
  const size = reach * 2 + 1;
  const floor: Floor = {
    reach, size, heights: new Float32Array(size * size), kind: new Uint8Array(size * size),
    heightAt(x, z) {
      const fx = Math.max(0, Math.min(size - 1.001, x + reach)), fz = Math.max(0, Math.min(size - 1.001, z + reach));
      const i = Math.floor(fx), j = Math.floor(fz), u = fx - i, v = fz - j;
      const h = (k: number) => floor.kind[k] ? floor.heights[k] : 0;
      return (h(j * size + i)! * (1 - u) + h(j * size + i + 1)! * u) * (1 - v)
        + (h((j + 1) * size + i)! * (1 - u) + h((j + 1) * size + i + 1)! * u) * v;
    },
  };
  return floor;
}

function closeHoles(floor: Floor) {
  const { size, kind, heights } = floor;
  for (let pass = 0; pass < 4; pass++) {
    const fill: number[] = [];
    for (let j = 1; j < size - 1; j++) for (let i = 1; i < size - 1; i++) {
      if (kind[j * size + i]) continue;
      let n = 0, sum = 0;
      for (let dj = -1; dj <= 1; dj++) for (let di = -1; di <= 1; di++) {
        const k = (j + dj) * size + i + di;
        if ((di || dj) && kind[k]) { n++; sum += heights[k]!; }
      }
      if (n >= 5) fill.push(j * size + i, sum / n);
    }
    if (!fill.length) break;
    for (let k = 0; k < fill.length; k += 2) { const cell = fill[k]!; kind[cell] = 1; heights[cell] = fill[k + 1]!; }
  }
}

// ---------- rooms and models

export interface LoadedRoom {
  root: THREE.Group;
  floor: Floor;
  dispose(): void;
}

/** Load the room and its surroundings. `onTexture` fires as textures arrive. */
export async function loadRoom(room: RoomInfo, onTexture: () => void): Promise<LoadedRoom> {
  const dir = `3d/${room.key}/`;
  const [arena, context, zone] = await Promise.all([
    json<ArenaFile>(dir + 'arena.json'),
    room.standalone ? null : json<PackedMesh>(dir + 'context.json').catch(() => null),
    room.outdoor ? json<ZoneFile>(dir + 'context.json').catch(() => null) : null,
  ]);
  registerPacked(dir, arena.tx);
  if (arena.wmo) arena.wmo.turn = room.turn;
  const root = new THREE.Group();
  const floor = makeFloor(zone ? ZONE_REACH : FLOOR_REACH);
  if (zone) root.add(buildZone(zone, room, floor, onTexture));
  if (arena.terrain) root.add(buildTerrain(arena.terrain, room, dir, floor, onTexture));
  if (arena.wmo) root.add(buildMesh(arena.wmo, { dir, onTexture, tint: room.tint }));
  if (arena.platform) root.add(buildMesh(arena.platform, { dir, onTexture }));
  // With the zone's ground around it the disc needs a cliff edge only where that ground is missing or drops away.
  if (room.outdoor) root.add(buildEdge(arena, room, zone?.terrain ? (x, z, top) => {
    const cell = Math.round(z + floor.reach) * floor.size + Math.round(x + floor.reach);
    return !floor.kind[cell] || floor.heights[cell]! < top - 1.5;
  } : undefined));
  if (room.outdoor?.cover) root.add(buildCover(room.outdoor.cover, dir, onTexture));
  if (room.outdoor?.water) root.add(buildWater(room.outdoor.water, arena.terrain?.R ?? room.radius));
  if (arena.props?.length) void addProps(root, arena.props, onTexture);
  if (context) root.add(buildMesh(context, { dir: '3d/map/', onTexture, tint: room.tint, shade: room.contextShade }));
  if (context) {
    const p = positions(context);
    for (const part of context.m) rasterFloor(floor, p, decode(part.i, Uint16Array), y => y < 6 && y > -12, 1);
  }
  for (const mesh of [arena.wmo, arena.platform]) {
    if (!mesh) continue;
    const p = positions(mesh);
    for (const part of mesh.m) rasterFloor(floor, p, decode(part.i, Uint16Array), y => y <= (room.walk ?? 5), 2);
  }
  if (room.outdoor?.cover) coverFloor(floor, room.outdoor.cover);
  closeHoles(floor);
  return { root, floor, dispose: () => disposeGroup(root) };
}

// ---------- outdoor rooms (port of the guide's buildArena)

/** The zone's ground and buildings past the room's disc, so a raid that leaves the room stands on real ground. */
function buildZone(zone: ZoneFile, room: RoomInfo, floor: Floor, onTexture: () => void) {
  const group = new THREE.Group();
  const t = zone.terrain;
  let ground: Float32Array | null = null, hasGround: Uint8Array | null = null;
  if (t) {
    const { nr, nc } = t, heights = decode(t.h, Int16Array), holes = decode(t.hole, Uint8Array);
    const p = new Float32Array(nr * nc * 3), uv = new Float32Array(nr * nc * 2);
    for (let i = 0; i < nr; i++) for (let j = 0; j < nc; j++) {
      const k = i * nc + j;
      p[k * 3] = t.x0 + j * t.s; p[k * 3 + 1] = heights[k]! * t.hq[0] + t.hq[1]; p[k * 3 + 2] = t.z0 + i * t.s;
      uv[k * 2] = t.uv[0] + j / (nc - 1) * t.uv[2]; uv[k * 2 + 1] = t.uv[1] + i / (nr - 1) * t.uv[3];
    }
    const index: number[] = [];
    for (let i = 0; i < nr - 1; i++) for (let j = 0; j < nc - 1; j++) {
      if (holes[i * (nc - 1) + j]) continue;
      const a = i * nc + j, b = a + 1, c = a + nc, d = c + 1;
      index.push(a, c, b, b, c, d);
    }
    const geometry = new THREE.BufferGeometry();
    geometry.setAttribute('position', new THREE.BufferAttribute(p, 3));
    geometry.setAttribute('uv', new THREE.BufferAttribute(uv, 2));
    geometry.setIndex(index);
    geometry.computeVertexNormals();
    const map = texture((t.dir ?? zone.tex) + t.tex, onTexture);
    map.wrapS = map.wrapT = THREE.ClampToEdgeWrapping;
    const shade = new THREE.Color(room.tint ? linear(room.tint) : 0xffffff).multiplyScalar(room.contextShade ?? 1);
    group.add(new THREE.Mesh(geometry, new THREE.MeshLambertMaterial({
      map, color: shade,
      // The grid is coarse and runs a little under the room's edge; the room wins where they meet.
      polygonOffset: true, polygonOffsetFactor: 2, polygonOffsetUnits: 8,
    })));
    rasterFloor(floor, p, index, () => true, 1);
    ground = floor.heights.slice();
    hasGround = floor.kind.slice();
  }
  for (const part of zone.parts) {
    group.add(buildMesh(part, { dir: zone.tex, onTexture, tint: room.tint, shade: room.contextShade }));
    const p = positions(part);
    for (const m of part.m) {
      const index = decode(m.i, Uint16Array);
      // Bridges and ledges just over the ground carry the raid; roofs and canopies do not. Underground rooms
      // have no terrain, so their cave floors are taken near the room's own height.
      if (ground) rasterFloor(floor, p, index, () => true, 1, (cell, h) => !hasGround![cell] || h < ground![cell]! + 6);
      else rasterFloor(floor, p, index, y => y < 6 && y > -12, 1);
    }
  }
  return group;
}

const linear = (color: number) => new THREE.Color(color).convertSRGBToLinear();

function buildTerrain(terrain: NonNullable<ArenaFile['terrain']>, room: RoomInfo, dir: string, floor: Floor, onTexture: () => void) {
  const p = positions(terrain as unknown as PackedMesh), R = terrain.R;
  // The ground picture is laid over the whole disc from above.
  const uv = new Float32Array(p.length / 3 * 2);
  for (let i = 0, j = 0; i < p.length; i += 3, j += 2) { uv[j] = (p[i]! + R) / (2 * R); uv[j + 1] = (p[i + 2]! + R) / (2 * R); }
  const index = decode(terrain.i, Uint16Array);
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.BufferAttribute(p, 3));
  geometry.setAttribute('uv', new THREE.BufferAttribute(uv, 2));
  geometry.setIndex(new THREE.BufferAttribute(index, 1));
  geometry.computeVertexNormals();
  const map = texture(dir + terrain.tex, onTexture);
  map.wrapS = map.wrapT = THREE.ClampToEdgeWrapping;
  rasterFloor(floor, p, index, () => true, 2);
  return new THREE.Mesh(geometry, new THREE.MeshLambertMaterial({ map, color: room.tint ? linear(room.tint) : 0xffffff }));
}

/** The cliff around the disc, from its rim heights down to the base, shaded from `edgeTop` to dark. */
function buildEdge(arena: ArenaFile, room: RoomInfo, needed?: (x: number, z: number, top: number) => boolean) {
  const n = 360, outdoor = room.outdoor!, R = arena.terrain?.R ?? room.radius, water = outdoor.water;
  const ring = arena.terrain ? decode(arena.terrain.ring, Float32Array) : new Float32Array(n).fill(water ? water.y : 0);
  const base = outdoor.base ?? -7, top = linear(outdoor.edgeTop ?? 0x4a3a2a), bottom = linear(0x0e1415);
  const vertices: number[] = [], colors: number[] = [], index: number[] = [];
  for (let k = 0; k <= n; k++) {
    const a = k / n * Math.PI * 2, h = Math.max(ring[k % n]!, water ? water.y : -1e9) + .04;
    const x = Math.cos(a) * (R + .03), z = Math.sin(a) * (R + .03);
    vertices.push(x, h, z, x, base, z);
    colors.push(top.r, top.g, top.b, bottom.r, bottom.g, bottom.b);
    const show = (j: number) => {
      if (!needed) return true;
      const a2 = j / n * Math.PI * 2;
      return needed(Math.cos(a2) * (R + 3), Math.sin(a2) * (R + 3), ring[j % n]!);
    };
    if (k < n && (show(k) || show(k + 1))) { const b = k * 2; index.push(b, b + 1, b + 2, b + 1, b + 3, b + 2); }
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute('position', new THREE.Float32BufferAttribute(vertices, 3));
  geometry.setAttribute('color', new THREE.Float32BufferAttribute(colors, 3));
  geometry.setIndex(index);
  geometry.computeVertexNormals();
  const group = new THREE.Group();
  group.add(new THREE.Mesh(geometry, new THREE.MeshLambertMaterial({ vertexColors: true, side: THREE.DoubleSide })));
  if (!arena.terrain) {
    const bed = new THREE.Mesh(new THREE.CircleGeometry(R, 96), new THREE.MeshLambertMaterial({ color: linear(0x101718) }));
    bed.rotation.x = -Math.PI / 2;
    bed.position.y = base + .02;
    group.add(bed);
  }
  return group;
}

function buildWater(water: NonNullable<OutdoorLook['water']>, R: number) {
  const mesh = new THREE.Mesh(new THREE.CircleGeometry(R + .02, 120), new THREE.MeshPhongMaterial({
    color: linear(water.color), transparent: true, opacity: water.opacity ?? .62, shininess: 40, specular: 0x223030, depthWrite: false,
  }));
  mesh.rotation.x = -Math.PI / 2;
  mesh.position.y = water.y;
  mesh.renderOrder = 1;
  return mesh;
}

/** A closed disc drawn over a platform model that is open on one side (Bandalar). */
function buildCover(cover: NonNullable<OutdoorLook['cover']>, dir: string, onTexture: () => void) {
  const geometry = new THREE.CircleGeometry(cover.r, 72), uv = geometry.attributes.uv!, p = geometry.attributes.position!;
  for (let i = 0; i < uv.count; i++) uv.setXY(i, p.getX(i) / cover.yd, p.getY(i) / cover.yd);
  const mesh = new THREE.Mesh(geometry, new THREE.MeshLambertMaterial({
    map: texture(dir + cover.tex, onTexture), polygonOffset: true, polygonOffsetFactor: -1, polygonOffsetUnits: -2,
  }));
  mesh.rotation.x = -Math.PI / 2;
  mesh.position.y = cover.y;
  return mesh;
}

function coverFloor(floor: Floor, cover: NonNullable<OutdoorLook['cover']>) {
  const { size, reach } = floor;
  for (let j = 0; j < size; j++) for (let i = 0; i < size; i++) {
    if (Math.hypot(i - reach, j - reach) > cover.r) continue;
    const cell = j * size + i;
    if (floor.kind[cell] !== 2 || floor.heights[cell]! < cover.y) { floor.heights[cell] = cover.y; floor.kind[cell] = 2; }
  }
}

const propFiles = new Map<string, Promise<THREE.Group>>();
async function addProps(root: THREE.Group, props: NonNullable<ArenaFile['props']>, onTexture: () => void) {
  const kinds = [...new Set(props.map(prop => prop.k))];
  const sources = new Map<string, THREE.Group>();
  await Promise.all(kinds.map(async kind => {
    let load = propFiles.get(kind);
    if (!load) {
      load = json<PackedMesh>(`3d/props/${kind}.json`).then(mesh => buildMesh(mesh, { dir: '3d/props/', onTexture }));
      load.catch(() => propFiles.delete(kind));
      propFiles.set(kind, load);
    }
    const source = await load.catch(() => null);
    if (source) sources.set(kind, source);
  }));
  const d = Math.PI / 180;
  for (const prop of props) {
    const source = sources.get(prop.k);
    if (!source) continue;
    // Props share geometry and materials with the cached source; disposing the room must not free them.
    const copy = source.clone(true);
    copy.userData.shared = true;
    copy.position.set(...prop.p);
    copy.rotation.set(-prop.r[2] * d, (prop.r[1] - 90) * d, prop.r[0] * d, 'YZX');
    copy.scale.setScalar(prop.s);
    root.add(copy);
  }
  onTexture();
}

/** Floor cells only, for the flat fallback map. */
export async function loadFloor(room: RoomInfo): Promise<Floor> {
  const loaded = await loadRoom(room, () => {});
  loaded.dispose();
  return loaded.floor;
}

export async function loadModel(room: RoomInfo, spec: Pick<ModelSpec, 'file' | 'scale' | 'ghost' | 'tex'>, onTexture: () => void) {
  const dir = `3d/${room.key}/`;
  const mesh = await json<PackedMesh>(dir + spec.file);
  const model = buildMesh(mesh, { dir, onTexture, ghost: spec.ghost, swap: spec.tex });
  model.scale.setScalar(spec.scale);
  return model;
}

/** Play a model's baked loop (wing beats) at `seconds`; models without one are left alone. */
export function animateModel(model: THREE.Object3D, seconds: number) {
  const morph = model.userData.morph as Morph | undefined;
  if (!morph) return false;
  const n = morph.frames.length, x = ((seconds / morph.duration) % 1 + 1) % 1 * n;
  const i = Math.floor(x) % n, j = (i + 1) % n, f = x - Math.floor(x);
  const blend = (out: THREE.BufferAttribute, a: Float32Array, b: Float32Array) => {
    const array = out.array as Float32Array;
    for (let k = 0; k < array.length; k++) array[k] = a[k]! + (b[k]! - a[k]!) * f;
    out.needsUpdate = true;
  };
  blend(morph.position, morph.frames[i]!, morph.frames[j]!);
  if (morph.normals && morph.normal) blend(morph.normal, morph.normals[i]!, morph.normals[j]!);
  return true;
}
