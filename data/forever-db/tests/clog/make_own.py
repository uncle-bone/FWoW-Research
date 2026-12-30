"""Writes the made-up log for "own" (tools/clog_stats.py: which numbers are a creature's own while auras are on it), vehicles and
names. expected-own.json is checked by hand: this only rewrites the log. Spells: 100, 101 change nothing; 110 the swings; 200 attack
power, damage and swings; 300 armor, damage, swings; 301 armor only; 600 resistances and, as nobody knows it, everything else."""
import json, os

DATA = {"res": [600], "quiet": {"15": [100, 101], "7": [110], "1": [200], "2": [300], "14": [301]}, "procs": {}}
P1, P2 = 'Player-1-00000001,"Bob, the Mage-Realm",0x511,0x80000000', 'Player-1-00000002,"Ann-Realm",0x512,0x80000000'
NO, Z = "0000000000000000,nil,0x80000000,0x80000000", "0000000000000000"
L, now = [], [0]


def C(npc, n, fl="0xa48", m=229):
    return "Creature-0-7051-%d-1-%d-%010X,\"A, B\",%s,0x80000000" % (m, npc, n, fl)


def at(ms):
    now[0] += ms
    s, ms = divmod(now[0], 1000)
    return "12/27/2026 23:%02d:%02d.%03d-5  " % (58 + s // 60, s % 60, ms) if s < 120 else "12/28/2026 00:%02d:%02d.%03d-5  " % (s // 60 - 2, s % 60, ms)


def info(who, lv, armor, ap, x=100.5, y=-203.2, hp=1000, own=Z):
    return ",%s,%s,814,%s,%d,0,%d,0,0,0,1,0,0,0,%s,%s,0,3.42,%s" % (who.split(",")[0], own, hp, ap, armor, x, y, lv)


def dmg(n, raw, school=1, res=0, block=0, crit="nil", glance="nil", crush="nil"):
    return ",%d,%d,-1,%d,%d,%d,0,%s,%s,%s" % (n, raw, school, res, block, crit, glance, crush)


def E(ms, ev, s, d, spell=None, tail="", school="0x1"):
    L.append(at(ms) + ev + "," + s + "," + d + (',%d,"Flame, Shock",%s' % (spell, school) if spell else "") + tail)


def V(npc, n, name, kind="Creature", fl="0xa48"):
    return '%s-0-7051-%d-1-%d-%010X,"%s",%s,0x80000000' % (kind, 229, npc, n, name, fl)


def hit(ms, u, armor, ap, raw=100, **k):
    E(ms, "SWING_DAMAGE", u, P1, tail=info(u, 60, armor, ap) + dmg(raw - 20, raw, **k))


def on(ms, u, s, who=P1, ev="SPELL_AURA_APPLIED"):
    E(ms, ev, who, u, s, ",DEBUFF")


def off(ms, u, s, who=P1):
    on(ms, u, s, who, "SPELL_AURA_REMOVED")


me1 = info(P1, 60, 3000, 500)
L.append("12/27/2026 23:58:00.000-5  COMBAT_LOG_VERSION,22,ADVANCED_LOG_ENABLED,1,BUILD_VERSION,1.60.1,PROJECT_ID,18")
L.append(at(0) + 'ZONE_CHANGE,229,"Blackrock, Spire",1')
# 7001 auras that change nothing are on it before its first line: all of it is its own
a = V(7001, 1, "Big Boss")
on(0, a, 100); on(5, a, 101, P2); hit(10, a, 3700, 300, 500); hit(2000, a, 3700, 300, 520)
# one that slows its swings: they stop counting, the rest goes on; a second after it is gone they start anew
on(10, a, 110); hit(3000, a, 3700, 300, 540); off(10, a, 110); hit(500, a, 3700, 300, 560); hit(2000, a, 3700, 300, 580); hit(2100, a, 3700, 300, 600)
# armor torn down by two players: its own again a second after the last one went, not before
on(10, a, 300); on(10, a, 300, P2); hit(10, a, 3200, 300, 1); off(10, a, 300); hit(2000, a, 3200, 300, 2); off(10, a, 300, P2); hit(900, a, 3201, 300, 3); hit(200, a, 3700, 300, 620)
# less attack power: its armor still counts
b = V(7001, 2, "Big Boss")
on(0, b, 200); hit(10, b, 3700, 250, 4)
# refreshed without having come on: what else is on it nobody knows
c = V(7002, 3, "Old Friend")
on(0, c, 100, ev="SPELL_AURA_REFRESH"); hit(10, c, 5, 5, 5)
# damage bit by bit from the ground is no aura; one nobody knows that works without having come on is
d = V(7003, 4, "Fire Walker")
E(0, "SPELL_PERIODIC_DAMAGE", P1, d, 100, info(d, 60, 3000, 200) + dmg(5, 5, 4)); hit(10, d, 3000, 200, 300)
E(0, "SPELL_PERIODIC_DAMAGE", P1, d, 999, info(d, 60, 2000, 100) + dmg(5, 5, 4)); hit(10, d, 2000, 100, 6)
# resistances: not while 600 is on it (nobody knows what else that does), then again
e = V(7004, 5, "Rock")
E(0, "SPELL_DAMAGE", P1, e, 133, info(e, 60, 10, 20) + dmg(90, 90, 4, 10), "0x4"); on(10, e, 600); E(10, "SPELL_DAMAGE", P1, e, 133, info(e, 60, 1, 2) + dmg(150, 100, 4), "0x4")
off(10, e, 600); E(1000, "SPELL_DAMAGE", P1, e, 133, info(e, 60, 10, 20) + dmg(80, 80, 4, 20), "0x4")
# a boss that is a vehicle to the game; over midnight
v = V(7005, 6, "Abyssal", "Vehicle")
on(90000, v, 301); hit(10, v, 1, 400, 700); off(30000, v, 301); hit(3000, v, 4000, 400, 720); E(0, "SWING_MISSED", P1, v, tail=",DODGE,nil,ST"); E(0, "SPELL_CAST_SUCCESS", v, P1, 55, info(v, 60, 4000, 400))
# names: a pet's, a player's double, a test's, one kind with two names, one in other letters
E(10, "SWING_MISSED", V(7006, 7, "Fluffy"), P1, tail=",MISS,nil,ST"); E(0, "SPELL_CAST_SUCCESS", V(7006, 7, "Fluffy"), P1, 55, info(V(7006, 7, "Fluffy"), 60, 1, 1, own="Player-1-00000001"))
for i, (npc, n) in enumerate(((7007, "Shade of Ann"), (7008, "[DNT] Invisible Stalker"), (7009, "Guard"), (7009, "Guardian"), (7010, "Sh\u00e9 Wolf's Den-Mother"), (7011, "Unknown"))):
    E(10, "SWING_MISSED", V(npc, 20 + i, n), P1, tail=",MISS,nil,ST")

# a slow that comes and goes between two swings: that gap isn't its own
w = V(7012, 30, "Slow Hand")
hit(10, w, 100, 10, 50); on(500, w, 110); off(500, w, 110); hit(3000, w, 100, 10, 50); hit(2000, w, 100, 10, 50)
# nobody in front (no quotes): the names don't slip by one, a player seen like that first is known by his next line
P3 = 'Player-1-00000003,"Zed-Realm",0x512,0x80000000'
E(10, "SPELL_AURA_APPLIED", NO, P3, 100, ",DEBUFF"); E(0, "SPELL_AURA_APPLIED", NO, V(7013, 31, "Real Bear"), 100, ",BUFF"); E(10, "SWING_MISSED", V(7014, 32, "Shade of Zed"), P3, tail=",MISS,nil,ST")

if __name__ == "__main__":
    d = os.path.dirname(os.path.abspath(__file__))
    open(os.path.join(d, "WoWCombatLog-own.txt"), "w", newline="", encoding="utf-8").write("\r\n".join(L) + "\r\n")
    json.dump(DATA, open(os.path.join(d, "own-data.json"), "w"))
