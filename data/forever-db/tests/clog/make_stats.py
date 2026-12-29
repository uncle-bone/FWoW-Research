"""Writes the made-up log for the numbers (tools/clog_stats.py, sync-app/lib/logstats.js): one log, one answer.
expected-stats.json is checked by hand: this only rewrites the log. Read with DATA below."""
import json, os

DATA = {"res": [706, 11708], "procs": {"i100": [5001], "e55": [5002, 5003], "i101": [5004], "i102": [5004], "i103": [5005]}}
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


a, b, c, e, pet = C(9001, 1), C(9001, 2), C(9002, 3), C(9003, 4), C(9004, 5, "0x1148")
me1, me2 = info(P1, 60, 3000, 500), info(P2, 60, 3000, 500, -5, 12)
L.append("12/27/2026 23:58:00.000-5  COMBAT_LOG_VERSION,22,ADVANCED_LOG_ENABLED,1,BUILD_VERSION,1.60.1,PROJECT_ID,18")
L.append(at(0) + 'ZONE_CHANGE,229,"Blackrock, Spire",1')
# a: bare, three swings 2.0 s apart, a cast ends the row; then armor torn down: nothing more of it is its own
E(0, "SWING_DAMAGE", a, P1, tail=info(a, 60, 3500, 500) + dmg(80, 100))
E(2000, "SWING_DAMAGE", a, P1, tail=info(a, 60, 3500, 500) + dmg(90, 120, block=30))
E(2010, "SWING_MISSED", a, P1, tail=",DODGE,nil,ST")
E(500, "SPELL_CAST_SUCCESS", a, P1, 200, info(a, 60, 3500, 500))
E(1500, "SWING_DAMAGE", a, P1, tail=info(a, 60, 3500, 500) + dmg(200, 240, crit="1"))
E(7500, "SPELL_CAST_SUCCESS", a, P1, 200, info(a, 60, 3500, 500))                              # 9 s after the first
E(0, "SPELL_AURA_APPLIED", a, P1, 200, ",DEBUFF"); E(1, "SPELL_AURA_APPLIED", a, P1, 200, ",DEBUFF")      # once a creature
E(0, "SPELL_AURA_APPLIED", P1, a, 7386, ",DEBUFF")
E(100, "SWING_DAMAGE", a, P1, tail=info(a, 60, 3050, 400) + dmg(70, 99, crush="1"))
E(2000, "SWING_DAMAGE", a, P1, tail=info(a, 60, 3050, 400) + dmg(70, 99))
# b: another one of the kind, a weapon in each hand
E(100, "SWING_MISSED", b, P2, tail=",PARRY,1,ST"); E(900, "SWING_MISSED", b, P2, tail=",MISS,nil,ST"); E(100, "SPELL_DAMAGE", P1, b, 133, info(b, 60, 3500, 500) + dmg(90, 90, 4, 10), "0x4")
E(100, "SPELL_DAMAGE", P1, b, 133, info(b, 60, 3400, 500) + dmg(110, 100, 4, -10), "0x4"); E(0, "SPELL_MISSED", P1, b, 133, ",RESIST,nil,ST", "0x4")
E(0, "SPELL_DAMAGE", P1, b, 78, info(b, 60, 3500, 500) + dmg(110, 100, 1), "0x1")              # physical: no resistance
E(0, "SPELL_AURA_APPLIED", P1, b, 11708, ",DEBUFF"); E(10, "SPELL_DAMAGE", P1, b, 133, info(b, 60, 3500, 500) + dmg(150, 100, 4), "0x4")      # a curse: no more
E(0, "SPELL_DAMAGE_JUNK", P1, b, 133, ",x"); E(0, "SPELL_AURA_APPLIED", b, b, 300, ",BUFF")
# players' swings at c
for t in ("nil,nil,nil", "1,nil,nil", "nil,1,nil"):
    L.append(at(10) + "SWING_DAMAGE,%s,%s%s,50,70,-1,1,0,0,0,%s" % (P1, c, me1, t))
E(10, "SWING_DAMAGE", P1, c, tail=me1 + dmg(20, 70, block=30)); E(10, "SWING_MISSED", P1, c, tail=",DODGE,nil,ST"); E(10, "SWING_MISSED", P1, c, tail=",IMMUNE,nil,ST")
E(10, "SWING_MISSED", P1, c, tail=",ABSORB,nil,50,ST"); E(10, "SWING_MISSED", P1, c, tail=",constructor,nil,ST")
E(0, "SPELL_DAMAGE", P1, c, 133, info(c, 60, 3500, 500) + ",50,200,-1,4,50,0,100,nil,nil,nil", "0x4")          # a shield took part of it: not counted
E(0, "SPELL_AURA_REMOVED", P1, c, 7386, ",DEBUFF"); E(0, "SPELL_DAMAGE", P1, c, 133, info(c, 60, 1000, 500) + dmg(90, 100, 4, 10), "0x4")      # something was on it: its armor isn't its own
E(10, "SWING_DAMAGE", pet, P1, tail=info(pet, 60, 10, 10) + dmg(5, 5))                         # mind controlled: a player's
# a boss fight over midnight: gear with procs; two things that set off 5004; a thing worn twice
E(60000, "SWING_MISSED", P2, c, tail=",MISS,nil,ST")
L.append(at(0) + 'ENCOUNTER_START,1,"Boss, the",9,40,229')
gear = lambda *x: "[" + ",".join(["(0,0,(),(),())"] + ["(%d,60,(%s),(),())" % i for i in x]) + "]"
L.append(at(0) + "COMBATANT_INFO,Player-1-00000001,0,1,2,3,[(1,2)],%s,[]" % gear((100, "55,,"), (101, ""), (102, ""), (103, ""), (103, "")))
E(1000, "SWING_DAMAGE", P1, e, tail=me1 + dmg(50, 70)); E(0, "SPELL_DAMAGE", P1, e, 5001, me1 + dmg(9, 9, 8)); E(50, "SPELL_DAMAGE", P1, c, 5001, me1 + dmg(9, 9, 8))
E(60, "SPELL_AURA_APPLIED", P1, P1, 5001, ",BUFF"); E(900, "SPELL_HEAL", P1, P1, 5003, me1 + ",10,10,0,0,nil"); E(0, "SPELL_DAMAGE", P1, e, 5004, me1 + dmg(9, 9, 8)); E(0, "SPELL_DAMAGE", P1, e, 5005, me1 + dmg(9, 9, 8))
E(0, "SPELL_DAMAGE", P2, e, 5001, me2 + dmg(9, 9, 8))
E(20000, "SPELL_CAST_SUCCESS", P1, NO, 1, me1)
L.append(at(500) + 'ENCOUNTER_END,1,"Boss, the",9,40,1,20000')
# deaths: by e, by another player, feigned, long after his last line, by nothing known
E(100, "SPELL_CAST_SUCCESS", P2, NO, 1, me2); E(0, "SWING_DAMAGE", e, P2, tail=info(e, 62, 5000, 900) + dmg(5000, 9000)); L.append(at(10) + "UNIT_DIED,%s,%s,0" % (NO, P2))
E(100, "SPELL_CAST_SUCCESS", P2, NO, 1, me2); E(0, "SWING_DAMAGE", P1, P2, tail=me1 + dmg(5000, 9000)); L.append(at(10) + "UNIT_DIED,%s,%s,0" % (NO, P2))
E(100, "SPELL_CAST_SUCCESS", P2, NO, 1, me2); E(0, "SPELL_PERIODIC_DAMAGE", P1, P2, 172, me1 + dmg(5000, 9000, 32)); L.append(at(10) + "UNIT_DIED,%s,%s,0" % (NO, P2))
E(100, "SPELL_CAST_SUCCESS", P2, NO, 1, me2); L.append(at(10) + "UNIT_DIED,%s,%s,1" % (NO, P2)); L.append(at(10000) + "UNIT_DIED,%s,%s,0" % (NO, P2))
E(100, "SPELL_CAST_SUCCESS", P1, NO, 1, me1); E(0, "SWING_DAMAGE", e, P1, tail=info(e, 62, 5000, 900) + dmg(5, 9)); L.append(at(3000) + "ENVIRONMENTAL_DAMAGE,%s,%s%s,Falling,4000,4000,0,1,0,0,0,nil,nil,nil" % (NO, P1, me1)); L.append(at(10) + "UNIT_DIED,%s,%s,0" % (NO, P1)); L.append(at(10) + "UNIT_DIED,%s,%s,0" % (NO, a)); L.append(at(0) + "UNIT_DIED,cut")

if __name__ == "__main__":
    d = os.path.dirname(os.path.abspath(__file__))
    open(os.path.join(d, "WoWCombatLog-stats.txt"), "w", newline="").write("\r\n".join(L) + "\r\n")
    json.dump(DATA, open(os.path.join(d, "stats-data.json"), "w"))
