"""Writes the made-up combat log both readers are tested with (tools/import_clog.py, sync-app/lib/combatlog.js).
expected.json is checked by hand: python tests/clog/make.py only rewrites the log."""
import os

H = '12/27/2026 07:17:13.984-5  COMBAT_LOG_VERSION,22,ADVANCED_LOG_ENABLED,%d,BUILD_VERSION,%s,PROJECT_ID,18'
T = "12/27/2026 07:18:20.861-5  "
PL, PET = 'Player-1-00000001,"Bob, the Mage-Realm",0x511,0x80000000', 'Pet-0-7051-389-1-165189-0200000001,"Rex",0x1111,0x80000000'
P, NO, Z = PL.split(",")[0], "0000000000000000,nil,0x80000000,0x80000000", "0000000000000000"
D = ",107,118,-1,1,0,0,0,nil,nil,nil"


def C(npc, n, fl="0xa48", m=389):
    g = "Creature-0-7051-%d-1-%d-%010X" % (m, npc, n)
    return g, '%s,"A, B",%s,0x80000000' % (g, fl)


def info(g, x, y, lv=13, hp=921, own=Z):
    return ",%s,%s,814,%s,53,0,615,0,0,0,1,0,0,0,%s,%s,0,3.42,%s" % (g, own, hp, x, y, lv)


def E(ev, s, d, spell=None, inf="", tail=""):
    return T + ev + "," + s + "," + d + (',%d,"Flame, Shock",0x4' % spell if spell else "") + inf + tail


a, A = C(11320, 1); b, B = C(11320, 2); c, K = C(11319, 3); t, TT = C(3902, 4, "0x2111"); w, W = C(416, 5); mc, MC = C(11319, 6, "0x1148"); s, S = C(7367, 7)
IMM = ",IMMUNE,nil,ST"
L = [H % (1, "1.60.1"),
     E("SPELL_DAMAGE", PL, A, 10447, info(a, "-18.75", "-50.25"), D + ",ST"),                 # exactly between two: to the even one; a hit
     E("SWING_DAMAGE", A, PL, None, info(a, "1.0", "2.0"), D),                                # its second place doesn't count
     E("SPELL_DAMAGE", PL, A, 10447, info(a, "0.00", "0.00", 0, 777), D),                     # a line without details: no level, no health
     E("SPELL_MISSED", PL, A, 10413, "", IMM), E("SPELL_MISSED", PL, B, 10447, "", IMM), E("SPELL_MISSED", PL, B, 10447, "", IMM),
     E("SPELL_MISSED", PL, B, 10414, "", ",RESIST,nil,ST"), E("SWING_MISSED", PET, A, None, "", ",IMMUNE,nil"), E("DAMAGE_SHIELD_MISSED", PL, B, 782, "", IMM),
     E("SPELL_MISSED", K, A, 9999, "", IMM),                                                  # a creature's spell: nothing
     E("SWING_DAMAGE_LANDED", PL, B, None, info(b, "3.14", "-2.71", 14, 1000), D),
     E("SPELL_CAST_START", K, NO, 9532), E("SPELL_CAST_SUCCESS", K, PL, 9532, info(P, "9", "9", 60, 4000)), E("SPELL_CAST_SUCCESS", K, NO, 11986, info(c, "40.05", "0", 13, 868)),
     E("SPELL_AURA_APPLIED", K, PL, 1604, "", ",DEBUFF"), E("SPELL_DAMAGE", K, PL, 8050, info(P, "9", "9", 60, 4000), D),      # an aura, a hit: no cast
     E("SPELL_INTERRUPT", PL, K, 10413, "", ',11987,"Healing, Wave",8'),
     E("SPELL_SUMMON", K, S, 10407), E("SPELL_DAMAGE", S, PL, 5, info(s, "5", "6", 10, 5, own=c), D),    # called by a creature: its health, not its place
     E("SPELL_DAMAGE", TT, A, 6, info(t, "5", "6", 60, 5, own=P), D), E("SPELL_CAST_SUCCESS", TT, NO, 6),  # a player's totem: only that it hit A
     E("SPELL_CAST_SUCCESS", MC, NO, 9532, info(mc, "7", "8", 13, 868)),                      # mind controlled: nothing
     E("SPELL_ABSORBED", K, PL, 9533, ',Player-1-00000001,"Bob",0x511,0x80000000,17,"Shield",0x2,100,200,nil'),
     E("SPELL_CAST_SUCCESS", PL, A, 1459, info(P, "1", "2", 60, 4000)), E("SPELL_AURA_APPLIED", PL, W, 1459, "", ",BUFF"),
     T + "UNIT_DIED,%s,%s,0" % (NO, A), T + "SPELL_DAMAGE,cut,off", "junk", "",
     H % (0, "1.60.1"), E("SPELL_CAST_SUCCESS", K, NO, 1), H % (1, "1.15.7"), E("SPELL_CAST_SUCCESS", K, NO, 2),      # no advanced logging; another game
     H % (1, "1.60.1"), E("SPELL_CAST_SUCCESS", W, NO, 77, info(w, "-0.04", "0.05", 5, 60))]
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "WoWCombatLog-sample.txt"), "w", newline="").write("\r\n".join(L) + "\r\n")
