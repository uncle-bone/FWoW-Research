// What else a combat log proves about creatures, procs and deaths. The same rules as tools/clog_stats.py, which says what each
// table holds (one test log, one answer: tests/clog). Numbers only: no names (those are combatlog.js's), no ids of players, no times.
"use strict";
const WHOLE = /^\d{1,8}$/, SIGNED = /^-?\d{1,8}$/, SPELL = /^[1-9]\d{0,7}$/, COORD = /^-?\d+(\.\d+)?$/;
const GEAR = /\((\d+),\d+,\((\d*)(?:,(\d*))?(?:,(\d*))?\),/g;
const SCHOOLS = new Set(["1", "2", "4", "8", "16", "32", "64"]);
const MISSES = new Map([["MISS", "m"], ["DODGE", "d"], ["PARRY", "p"], ["BLOCK", "b"], ["ABSORB", "a"]]);
const AURAS = new Set(["SPELL_AURA_APPLIED", "SPELL_AURA_REFRESH", "SPELL_AURA_APPLIED_DOSE", "SPELL_AURA_REMOVED", "SPELL_AURA_REMOVED_DOSE", "SPELL_AURA_BROKEN", "SPELL_AURA_BROKEN_SPELL",
  "SPELL_PERIODIC_DAMAGE", "SPELL_PERIODIC_HEAL"]);          // an aura comes, goes or works: there is (or was) one
const PROCS = new Set(["SPELL_DAMAGE", "SPELL_AURA_APPLIED", "SPELL_AURA_REFRESH", "SPELL_HEAL", "SPELL_ENERGIZE", "SPELL_EXTRA_ATTACKS"]);
const SWING_MAX = 60, CAST_MAX = 120, HIT_AGO = 10, FIGHT_MIN = 10, SETTLED = 1000;      // tenths of a second, seconds, seconds, seconds
const BY_PLAYER = 0x100, DAY = 86400000;
const ARMOR = 1, POWER = 2, DAMAGE = 4, SWING = 8, RESIST = 16, BITS = [1, 2, 4, 8, 16];           // what an aura can change (the first four as in logdata.json)

// "12/27/2026 07:18:20.861-5" -> the time of the day in thousandths, or null
function clock(t) {
  const m = /^\S+ (\d\d?):(\d\d):(\d\d)\.(\d{3})/.exec(t);
  return m ? ((Number(m[1]) * 60 + Number(m[2])) * 60 + Number(m[3])) * 1000 + Number(m[4]) : null;
}
function outcome(d) { return d[9] !== "nil" ? "x" : d[7] !== "nil" ? "c" : d[8] !== "nil" ? "g" : Number(d[5]) > 0 ? "b" : "h"; }

class Stats {
  // found(table, key, kind, what, value): value 1, or a table of numbers to add up (lo / hi: the least / the most)
  // more = only what the rule before 2026-12-30 left out ("own" in tools/clog_stats.py), for logs that were read by it
  constructor(data, found, more = false) {
    this.res = new Set(((data && data.res) || []).map(String));
    this.procs = (data && data.procs) || {};
    this.quiet = new Map(Object.entries((data && data.quiet) || {}).flatMap(([k, l]) => l.map((s) => [String(s), Number(k)])));
    this.found = found; this.more = more;
    this.had = () => true;                               // (more: did the earlier reading note this of the creature?)
    this.reset();
  }
  reset() { this.st = new Map(); this.pl = new Map(); this.map = null; this.fight = null; }
  // what this reading knows of a creature: bare / res = the old rule's; on = its auras (spell -> whose), loud = for each number the auras
  // that change it now, since = when the last one went, never = numbers whose story isn't known; its last swing, the last use of each spell
  of(u, fresh) {
    let s = this.st.get(u);
    if (!s) { s = { bare: fresh, res: fresh, on: new Map(), loud: new Map(), since: new Map(), never: fresh ? 0 : 31, sw: null, c: new Map() }; this.st.set(u, s); }
    return s;
  }
  // to be counted? more = only what the old rule left out: that, and creatures the game calls vehicles, which it didn't see at all
  left(u, old = true) { return !this.more || !old || !!u.v; }
  num(u, kind, key, v = 1, old = true) { if (this.left(u, old)) this.found("cstat", u.n, kind, key, v); }
  // what this aura may change
  changes(spell) { return (15 & ~(this.quiet.get(spell) || 0)) | (this.res.has(spell) ? RESIST : 0); }
  // an aura came on this creature, went, or did something
  aura(x, t, ev, spell, who) {
    const by = this.changes(spell), on = x.on.get(spell), id = spell + " " + who;
    if (by & SWING) x.sw = null;                          // (also one that comes and goes between two swings)
    if (ev === "SPELL_AURA_APPLIED") {
      if (on) on.add(who); else x.on.set(spell, new Set([who]));
      for (const b of BITS) if (by & b) { if (!x.loud.has(b)) x.loud.set(b, new Set()); x.loud.get(b).add(id); }
    } else if (ev === "SPELL_AURA_REMOVED") {
      if (on && on.has(who)) {
        on.delete(who);
        if (!on.size) x.on.delete(spell);
        for (const b of BITS) {
          const l = x.loud.get(b);
          if (l && l.delete(id) && !l.size) { x.since.set(b, t); if (t === null) x.never |= b; }
        }
      } else if (!on) x.never |= 15 | by;
    } else if (ev === "SPELL_PERIODIC_DAMAGE" || ev === "SPELL_PERIODIC_HEAL") {
      if (!on) x.never |= by;                             // (fire on the ground isn't an aura: one that changes nothing says nothing)
    } else if (!on) x.never |= 15 | by;
  }
  // are these numbers of the creature its own now?
  own(x, bits, t) {
    if (x.never & bits) return false;
    for (const b of BITS) {
      if (!(bits & b)) continue;
      const l = x.loud.get(b);
      if (l && l.size) return false;
      const since = x.since.get(b);
      if (since !== undefined && since !== null && (t === null || (t - since + DAY) % DAY < SETTLED)) return false;
    }
    return true;
  }
  player_(g) { let p = this.pl.get(g); if (!p) { p = {}; this.pl.set(g, p); } return p; }

  // lines that aren't about a creature
  other(t, ev, rest) {
    if (ev === "ZONE_CHANGE") {
      const m = rest.split(",", 1)[0];
      this.map = WHOLE.test(m) ? m : null;
      this.pl.clear();
    } else if (ev === "ENCOUNTER_START") this.fight = { at: t, who: new Map() };
    else if (ev === "ENCOUNTER_END") this.end(t);
    else if (ev === "COMBATANT_INFO" && this.fight) {
      const worn = new Map(), by = new Map();
      for (const m of rest.matchAll(GEAR)) {
        for (const k of ["i" + m[1], ...m.slice(2).filter((e) => e && e !== "0").map((e) => "e" + e)]) {
          if (Object.hasOwn(this.procs, k)) worn.set(k, worn.has(k) ? null : this.procs[k]);          // (worn twice: nobody knows which one)
        }
      }
      for (const [k, spells] of worn) for (const x of this.procs[k]) by.set(String(x), by.has(String(x)) || !spells ? null : k);   // (two things that set off the same)
      this.fight.who.set(rest.split(",", 1)[0], { worn: [...worn].filter((e) => e[1]).map((e) => e[0]), by, hits: 0, n: new Map(), last: new Map() });
    }
  }
  end(t) {
    const f = this.fight;
    this.fight = null;
    if (!f || t === null || f.at === null) return;
    const sec = Math.floor(((t - f.at + 86400000) % 86400000) / 1000);
    if (sec < FIGHT_MIN || sec > 3600) return;
    for (const w of f.who.values()) {
      for (const k of w.worn) {
        const mine = [...w.by].filter((e) => e[1] === k).map((e) => e[0]);
        if (!mine.length || this.more) continue;
        const v = { f: 1, s: sec, h: w.hits };
        for (const x of mine) v["p" + x] = w.n.get(x) || 0;
        this.found("cproc", k, null, null, v);
      }
    }
  }
  // UNIT_DIED of a player: where he stood last, and what hit him last
  died(t, f) {
    if (f.length < 9 || !f[4].startsWith("Player-") || f[8] !== "0") return;          // (1 = only looks dead: Feign Death)
    const p = this.pl.get(f[4]);
    this.pl.delete(f[4]);
    if (!p || t === null || p.t === undefined || p.t === null || !(t - p.t >= 0 && t - p.t <= HIT_AGO * 1000)) return;
    const u = p.hat !== undefined && p.hat !== null && t - p.hat >= 0 && t - p.hat <= HIT_AGO * 1000 ? p.hit : null;
    if (u === "player") return;
    const m = u ? String(u.m) : this.map;
    if (m !== null && !this.more) this.found("cdead", m, null, p.x + "," + p.y, 1);
    if (u && p.lv) this.num(u, "k", p.lv);
  }

  // a fall, fire, water: whoever hit him before didn't kill him
  nature(t, f) {
    if (!f[4].startsWith("Player-")) return;
    this.player(t, "ENVIRONMENTAL_DAMAGE", f, 8);
    const p = this.player_(f[4]);
    p.hat = t; p.hit = null; p.lv = null;
  }

  // a line of a player or a creature: f fields, k where the unit's details begin, src / dst creatures (or null), ws / wd wild,
  // u whose details they are, sf / df flags, fresh(unit) first seen in this reading, fact(unit, key) once per creature
  line(t, ev, f, k, src, dst, ws, wd, u, sf, df, fresh, fact) {
    const swing = k === 8, spell = swing ? null : f[8];
    const s = src && ws ? this.of(src, fresh(src)) : null, d = dst && wd ? this.of(dst, fresh(dst)) : null;
    const lvl = u ? f[k + 18] : "";
    const details = !!u && /^\d{1,3}$/.test(lvl) && Number(lvl) >= 1 && Number(lvl) <= 99 && WHOLE.test(f[k + 6]) && WHOLE.test(f[k + 4]) && WHOLE.test(f[k + 3]);
    const lv = details ? String(Number(lvl)) : null;
    // an aura counts before anything else of its line does
    if (dst && AURAS.has(ev)) {
      const x = d || this.of(dst, false);
      this.aura(x, t, ev, spell, f[0]);
      x.bare = false;
      if (this.res.has(spell)) x.res = false;
    }
    if (details) {
      const x = u === src ? s : d;
      if (x && Number(f[k + 3]) > 0) {
        for (const [b, key] of [[ARMOR, "a" + lv + ":" + Number(f[k + 6])], [POWER, "p" + lv + ":" + Number(f[k + 4])]]) {
          if (x.bare && !this.left(u)) {                             // (the old rule had it - if not, that reading knew the creature from before)
            if (this.had(u, key)) u.f.add(key); else { x.bare = false; x.never = 31; }
          }
          else if (this.own(x, b, t)) fact(u, key);
        }
      }
    }
    let dmg = (ev === "SWING_DAMAGE" || ev === "SPELL_DAMAGE") && f.length >= k + 29 ? f.slice(k + 19, k + 29) : null;
    if (dmg && ![0, 1, 4, 5, 6].every((i) => SIGNED.test(dmg[i]))) dmg = null;
    const missed = ev === "SWING_MISSED" ? f[8] : null;
    const did = swing && (dmg || missed);
    // its swings
    if (s && did && f[4].startsWith("Player-")) {
      const c = missed ? MISSES.get(missed) : outcome(dmg);
      if (c) this.num(src, "u", c);
      if (missed && f[9] === "1" && this.left(src)) fact(src, "o1");
      if (dmg && this.own(s, POWER | DAMAGE, t) && u === src && lv && dmg[7] === "nil" && dmg[8] === "nil" && dmg[9] === "nil" && Number(dmg[1]) > 0) {
        const r = Number(dmg[1]);
        this.num(src, "m", lv + ":" + Number(f[k + 4]), { n: 1, s: r, lo: r, hi: r }, s.bare);
      }
    }
    if (s && did) {
      const mine = this.own(s, SWING, t);
      if (mine && s.sw !== null && t !== null) {
        const g = Math.floor((t - s.sw + 50) / 100);
        if (g >= 3 && g <= SWING_MAX) this.num(src, "w", Math.floor(g / 10) + "." + (g % 10), 1, s.bare);
      }
      s.sw = mine ? t : null;                             // (both swings have to be its own)
    }
    if (s && !swing) {
      if (ev === "SPELL_CAST_START" || ev === "SPELL_CAST_SUCCESS") s.sw = null;
      if (ev === "SPELL_CAST_SUCCESS" && SPELL.test(spell)) {
        const was = s.c.get(spell);
        if (was !== undefined && was !== null && t !== null) {
          const g = Math.floor((t - was + 500) / 1000);
          if (g >= 1 && g <= CAST_MAX) this.num(src, "t", spell + ":" + g);
        }
        s.c.set(spell, t);
      }
      if (ev === "SPELL_AURA_APPLIED" && SPELL.test(spell) && f.length > 11 && this.left(src)) {
        if (f[11] === "DEBUFF" && f[4].startsWith("Player-")) fact(src, "d" + spell);
        else if (f[11] === "BUFF" && dst === src) fact(src, "b" + spell);
      }
    }
    // players at it
    if (d && sf & BY_PLAYER && f[0].startsWith("Player-")) {
      if (did) {
        const c = missed ? MISSES.get(missed) : outcome(dmg);
        if (c) this.num(dst, "v", c);
      } else if (!swing && dmg && SCHOOLS.has(dmg[3]) && dmg[3] !== "1" && this.own(d, RESIST, t)) {
        const a = Number(dmg[0]), r = Number(dmg[4]);
        if (a + r > 0 && Number(dmg[6]) === 0) this.num(dst, "r", dmg[3], { h: 1, r, a: a + r, f: 0 }, d.res);
      } else if (ev === "SPELL_MISSED" && this.own(d, RESIST, t) && f[11] === "RESIST" && /^0x[0-9a-f]+$/.test(f[10]) && f[10] !== "0x1" && SCHOOLS.has(String(parseInt(f[10], 16)))) {
        this.num(dst, "r", String(parseInt(f[10], 16)), { h: 0, r: 0, a: 0, f: 1 }, d.res);
      }
    }
    // who hit a player last
    if (f[4].startsWith("Player-") && ev.endsWith("_DAMAGE")) {
      const p = this.player_(f[4]), was = p.hit;
      p.hat = t;
      p.hit = sf & BY_PLAYER ? "player" : s ? src : null;
      p.lv = u && u === src && lv ? lv : src && was === src ? p.lv || null : null;
    }
  }

  // any line with a player's details, or one of his hits: his place, his procs
  player(t, ev, f, k) {
    if (f.length > k + 18 && f[k].startsWith("Player-") && (f[k] === f[0] || f[k] === f[4]) && COORD.test(f[k + 14]) && COORD.test(f[k + 15])) {
      const x = Number(f[k + 14]), y = Number(f[k + 15]);
      if ((x || y) && Math.abs(x) < 17100 && Math.abs(y) < 17100) {
        const p = this.player_(f[k]);
        p.x = Math.floor(x / 10) * 10 || 0; p.y = Math.floor(y / 10) * 10 || 0; p.t = t;
      }
    }
    const w = this.fight && this.fight.who.get(f[0]);
    if (!w) return;
    if (ev === "SWING_DAMAGE") w.hits++;
    else if (k === 11 && PROCS.has(ev) && w.by.get(f[8])) {
      // (one proc can hit several and give an aura as well: one within a tenth of a second)
      const last = w.last.get(f[8]);
      if (last === undefined || last === null || t === null || !(t - last >= 0 && t - last <= 100)) w.n.set(f[8], (w.n.get(f[8]) || 0) + 1);
      w.last.set(f[8], t);
    }
  }
}
// two tables of numbers together: they add up, lo / hi are the least / the most
function plus(a, b) {
  for (const [k, v] of Object.entries(b)) a[k] = !Object.hasOwn(a, k) ? v : k === "lo" ? Math.min(a[k], v) : k === "hi" ? Math.max(a[k], v) : a[k] + v;
  return a;
}
module.exports = { Stats, clock, plus };
