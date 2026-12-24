"""Every build Forever Tiers sims, and how to load it from the WoWSims Forever presets (ui/specs).

src:
  siml       a SIML spec: the spec's defaults.siml, with `build` (a builds/*.siml) on top when given
  buildjson  a *.build.json player
  ts         a spec whose presets live in presets.ts: the fields are copied from it by hand
             (talents, gear, rotation, consumables as SIML lines, spec options, player options)
`apl` on a SIML build replaces a Simple rotation: the site turns Simple into an APL before simming, the CLI does not,
so a Simple build sims no rotation at all (Retribution picks Default or Holy Shock from its talents).

`spec` is the Forever Tiers spec id the build belongs to (assets/js/specs.js). A spec takes the best of its builds;
`exp` marks an experimental / off-meta build, shown as its own row.

`wh` = (spec id, index) points to a PvE build in data/talent-builds.json (the Wowhead Forever talent guides): the build
is simmed with that guide build's talents instead of the preset's, so the numbers match the talents the site
recommends. A build without `wh` (no matching guide build, e.g. ranged Survival) keeps its preset talents.
`pre` = the WoWSims pre-raid gear set to wear instead of the preset gear, for the specs whose preset wears raid gear: every
build is compared in pre-raid gear (run.py refuses a build with more than a couple of raid items).

`talents` below is then only the preset, kept for reference and as the fallback when the guide file is missing.
"""

WARRIOR_DPS_CONS = [
    'food smoked_desert_dumplings', 'explosive saf_t_clever_dynamite',
    'extra goblin_sapper_charge, juju_power, juju_might, bogling_root, r_o_i_d_s, dragonbreath_chili',
    'elixir elixir_of_the_mongoose', 'resource_pot mighty_rage_potion',
]
WARRIOR_DPS_OPTS = {'classOptions': {'queueDelay': 250, 'startingRage': 50, 'useBattleShout': True,
                                     'defaultStance': 'WarriorStanceBerserker', 'stanceSnapshot': True}}
WARRIOR_SIMPLE = {'sunderArmor': 'WarriorSunderHelp', 'useOverpower': True, 'useRend': True, 'useRecklessness': False,
                  'useStanceDance': True, 'useHamstring': True}
WARRIOR_PLAYER = {'race': 'RaceOrc', 'profession1': 'Engineering', 'profession2': 'Blacksmithing',
                  'distanceFromTarget': 25, 'reactionTimeMs': 150, 'reactionTimeMaxMs': 350}

ROGUE_CONS = [
    'food swiftstrike_steak', 'conjured thistle_tea', 'mh_imbue dense_weightstone', 'oh_imbue dense_sharpening_stone',
    'mh_weapon_imbue instant_poison_vi', 'oh_weapon_imbue deadly_poison_iv',
    'extra juju_might, ground_scorpok_assay, dragonbreath_chili',
    'elixir elixir_of_the_mongoose, elixir_of_greater_fortitude, elixir_of_greater_strength',
    'offensive_pot major_frenzy_potion',
]
ROGUE_PLAYER = {'race': 'RaceHuman', 'distanceFromTarget': 5, 'reactionTimeMs': 150, 'reactionTimeMaxMs': 350}

MAGE_CONS = [
    'flask flask_of_supreme_power',
    'elixir greater_arcane_elixir, elixir_of_the_whale, greater_mageblood_elixir, elixir_of_the_phalanx',
    'food lobster_stew', 'mh_imbue wizard_oil', 'resource_pot major_mana_potion',
]
MAGE_PLAYER = {'race': 'RaceGnome', 'profession1': 'Engineering', 'profession2': 'Tailoring', 'distanceFromTarget': 20,
               'channelClipDelayMs': 100, 'channelClipDelayMaxMs': 250, 'reactionTimeMs': 150, 'reactionTimeMaxMs': 350}
MAGE_OPTS = {'classOptions': {'defaultMageArmor': 'MageArmorMageArmor'}}

TANK_CONS_WARRIOR = [
    'food smoked_desert_dumplings', 'conjured major_healthstone', 'explosive saf_t_clever_dynamite',
    'mh_imbue heavy_weightstone',
    'extra goblin_sapper_charge, rumsey_rum, juju_power, juju_might, bogling_root, r_o_i_d_s, dragonbreath_chili',
    'elixir elixir_of_the_mongoose, gift_of_arthas, elixir_of_greater_fortitude, elixir_of_greater_defense',
    'offensive_pot major_frenzy_potion',
]

BUILDS = [
    # ---------------- DPS: SIML specs ----------------
    dict(id='hunter-bm', wh=('hunter-beast-mastery', 0), spec='hunter-beast-mastery', name='Beast Mastery', src='siml', sim='hunter', dir='hunter/dps', build='builds/bm.siml'),
    dict(id='hunter-mm', wh=('hunter-marksmanship', 0), spec='hunter-marksmanship', name='Marksmanship', src='siml', sim='hunter', dir='hunter/dps', build='builds/mm.siml'),
    dict(id='hunter-sv', spec='hunter-survival', name='Survival', src='siml', sim='hunter', dir='hunter/dps', build='builds/sv.siml'),
    dict(id='hunter-sv-weave', wh=('hunter-survival', 1), spec='hunter-survival', name='Survival (melee weave)', src='siml', sim='hunter', dir='hunter/dps', build='builds/sv_weave.siml'),
    dict(id='hunter-sv-melee', wh=('hunter-survival', 0), spec='hunter-survival', name='Survival Melee', exp=True, src='siml', sim='hunter', dir='hunter/dps', build='builds/sv_melee.siml'),
    dict(id='paladin-ret-uw', wh=('paladin-retribution', 0), spec='paladin-retribution', name='Retribution (Unsealed Wrath)', src='siml', sim='retribution_paladin', dir='paladin/retribution', build='builds/unsealed_wrath.siml', apl='apls/default.apl.siml', pre='gear_sets/default.gear.siml'),
    dict(id='paladin-ret-hs', wh=('paladin-retribution', 1), spec='paladin-retribution', name='Retribution (Holy Shock)', exp=True, src='siml', sim='retribution_paladin', dir='paladin/retribution', build='builds/holy_shock.siml', apl='apls/holy_shock.apl.siml', pre='gear_sets/holy_shock.gear.siml'),
    dict(id='druid-balance', wh=('druid-balance', 1), spec='druid-balance', name='Balance', src='siml', sim='balance_druid', dir='druid/balance', pre='gear_sets/pre_raid.gear.siml'),
    dict(id='priest-shadow', wh=('priest-shadow', 0), spec='priest-shadow', name='Shadow', src='siml', sim='dps_priest', dir='priest/dps', pre='gear_sets/pre_raid.gear.siml'),
    dict(id='shaman-ele', wh=('shaman-elemental', 1), spec='shaman-elemental', name='Elemental', src='siml', sim='elemental_shaman', dir='shaman/elemental', pre='gear_sets/pre_raid.gear.siml'),
    dict(id='shaman-enh', wh=('shaman-enhancement', 0), spec='shaman-enhancement', name='Enhancement', src='siml', sim='enhancement_shaman', dir='shaman/enhancement', pre='gear_sets/pre_raid.gear.siml'),
    # ---------------- DPS: build JSON ----------------
    dict(id='warlock-aff', wh=('warlock-affliction', 0), spec='warlock-affliction', name='Affliction (Wrack)', src='buildjson', sim='warlock', dir='warlock/dps', file='builds/aff_wrack.build.json', pre='gear_sets/aff_wrack_preraid.gear.json'),
    dict(id='warlock-demo-fire', wh=('warlock-demonology', 0), spec='warlock-demonology', name='Demonology (Fire Brand)', src='buildjson', sim='warlock', dir='warlock/dps', file='builds/demo_fire_brand.build.json', pre='gear_sets/demo_fire_brand_preraid.gear.json'),
    dict(id='warlock-demo-shadow', wh=('warlock-demonology', 1), spec='warlock-demonology', name='Demonology (Shadow Brand)', src='buildjson', sim='warlock', dir='warlock/dps', file='builds/demo_shadow_brand.build.json', pre='gear_sets/demo_shadow_brand_preraid.gear.json'),
    dict(id='warlock-destro', wh=('warlock-destruction', 0), spec='warlock-destruction', name='Destruction', src='buildjson', sim='warlock', dir='warlock/dps', file='builds/destro.build.json', pre='gear_sets/destro_preraid.gear.json'),
    # ---------------- DPS: presets.ts ----------------
    dict(id='rogue-sub', wh=('rogue-subtlety', 0), spec='rogue-subtlety', name='Subtlety (Death Mark)', src='ts', sim='rogue', dir='rogue/dps',
         talents='00530301-320003-025210231321101151', gear='gear_sets/hemo/hemo_preraid.gear.json',
         apl='apls/default.apl.json', cons=ROGUE_CONS,
         opts={'classOptions': {}}, player=ROGUE_PLAYER),
    dict(id='rogue-hemo-sf', wh=('rogue-subtlety', 1), spec='rogue-subtlety', name='Hemo Seal Fate', src='ts', sim='rogue', dir='rogue/dps',
         talents='0053031121135102-02-0052030313210001', gear='gear_sets/hemo/hemo_preraid.gear.json',
         apl='apls/default.apl.json', cons=ROGUE_CONS,
         opts={'classOptions': {}}, player=ROGUE_PLAYER),
    dict(id='rogue-asn', wh=('rogue-assassination', 0), spec='rogue-assassination', name='Assassination (Mutilate)', src='ts', sim='rogue', dir='rogue/dps',
         talents='00530311231251031-32030302020103-001', gear='gear_sets/muti/muti_preraid.gear.json',
         apl='apls/default.apl.json', cons=ROGUE_CONS,
         opts={'classOptions': {}}, player=ROGUE_PLAYER),
    dict(id='rogue-combat-ss', wh=('rogue-combat', 0), spec='rogue-combat', name='Combat (Sinister Strike)', src='ts', sim='rogue', dir='rogue/dps',
         talents='00530320201-3200132202012321551', gear='gear_sets/sinister/sinister_preraid.gear.json',
         apl='apls/default.apl.json', cons=ROGUE_CONS,
         opts={'classOptions': {}}, player=ROGUE_PLAYER),
    dict(id='rogue-combat-bs', wh=('rogue-combat', 1), spec='rogue-combat', name='Combat (Backstab)', src='ts', sim='rogue', dir='rogue/dps',
         talents='005303002-3203030202012321351-005', gear='gear_sets/backstab/backstab_preraid.gear.json',
         apl='apls/default.apl.json', aplvars={'Use Backstab': 'true'}, cons=ROGUE_CONS,
         opts={'classOptions': {}}, player=ROGUE_PLAYER),
    dict(id='rogue-combat-venom', wh=('rogue-combat', 2), spec='rogue-combat', name='Combat Venom', src='ts', sim='rogue', dir='rogue/dps',
         talents='00530320241001-320013220201232115', gear='gear_sets/sinister/sinister_preraid.gear.json',
         apl='apls/default.apl.json', cons=ROGUE_CONS,
         opts={'classOptions': {}}, player=ROGUE_PLAYER),
    dict(id='mage-arcane', spec='mage-arcane', name='Arcane', src='ts', sim='mage', dir='mage/dps',
         talents='050205223101311531-5500003-003', gear='gear_sets/preraid.gear.json', apl='apls/arcane.apl.json',
         cons=MAGE_CONS + ['mh_weapon_imbue scroll_of_imbue_precision'], opts=MAGE_OPTS, player=MAGE_PLAYER),
    dict(id='mage-arcane-fire', wh=('mage-arcane', 0), spec='mage-arcane', name='Arcane Fire', src='ts', sim='mage', dir='mage/dps',
         talents='050205203100311531-525000012001-003', gear='gear_sets/preraid.gear.json', apl='apls/arcaneFireFill.apl.json',
         cons=MAGE_CONS + ['mh_weapon_imbue scroll_of_imbue_precision'], opts=MAGE_OPTS, player=MAGE_PLAYER),
    dict(id='mage-fire', wh=('mage-fire', 0), spec='mage-fire', name='Fire', src='ts', sim='mage', dir='mage/dps',
         talents='0502052001001-55500001230133031-003', gear='gear_sets/preraidFire.gear.json', apl='apls/deepFire.apl.json',
         cons=MAGE_CONS + ['mh_weapon_imbue scroll_of_imbue_greater_flame'], opts=MAGE_OPTS, player=MAGE_PLAYER),
    dict(id='mage-fire-scorch', wh=('mage-fire', 1), spec='mage-fire', name='Fire (Scorch)', src='ts', sim='mage', dir='mage/dps',
         talents='0502052001002-50500301230133131-003', gear='gear_sets/preraidFire.gear.json', apl='apls/deepFire.apl.json',
         cons=MAGE_CONS + ['mh_weapon_imbue scroll_of_imbue_greater_flame'], opts=MAGE_OPTS, player=MAGE_PLAYER),
    dict(id='mage-ffb', wh=('mage-fire', 2), spec='mage-frost', name='Frostfire Bolt', exp=True, src='ts', sim='mage', dir='mage/dps',
         talents='-5550000123011303-2035010311013002', gear='gear_sets/preraidFire.gear.json', apl='apls/ffb.apl.json',
         cons=MAGE_CONS + ['mh_weapon_imbue scroll_of_imbue_greater_flame'], opts=MAGE_OPTS, player=MAGE_PLAYER),
    dict(id='mage-frost', wh=('mage-frost', 0), spec='mage-frost', name='Frost', src='ts', sim='mage', dir='mage/dps',
         talents='203205-5-053500011121331251', gear='gear_sets/preraidFrost.gear.json', apl='apls/frost.apl.json',
         cons=MAGE_CONS + ['mh_weapon_imbue scroll_of_imbue_greater_frost'], opts=MAGE_OPTS,
         player=dict(MAGE_PLAYER, distanceFromTarget=28)),
    dict(id='warrior-fury', wh=('warrior-fury', 0), spec='warrior-fury', name='Fury (dual wield)', src='ts', sim='dps_warrior', dir='warrior/dps',
         talents='30303213002-050530045122100231', gear='gear_sets/prebis_fury.gear.json',
         apl='apls/fury.apl.json',
         cons=WARRIOR_DPS_CONS + ['mh_imbue dense_weightstone', 'oh_imbue dense_sharpening_stone'],
         opts=WARRIOR_DPS_OPTS, player=WARRIOR_PLAYER),
    dict(id='warrior-fury-2h', wh=('warrior-fury', 1), spec='warrior-fury', name='Fury (two-hander)', src='ts', sim='dps_warrior', dir='warrior/dps',
         talents='30303213032-050500350122110231', gear='gear_sets/prebis_fury_2h.gear.json', apl='apls/fury_2h.apl.json',
         cons=WARRIOR_DPS_CONS + ['mh_imbue dense_sharpening_stone'], opts=WARRIOR_DPS_OPTS, player=WARRIOR_PLAYER),
    dict(id='warrior-arms', wh=('warrior-arms', 0), spec='warrior-arms', name='Arms', src='ts', sim='dps_warrior', dir='warrior/dps',
         talents='30303213132215201-55050000002-2', gear='gear_sets/prebis_arms.gear.json',
         apl='apls/arms.apl.json',
         cons=WARRIOR_DPS_CONS + ['mh_imbue dense_sharpening_stone'], opts=WARRIOR_DPS_OPTS, player=WARRIOR_PLAYER),
    dict(id='druid-cat', wh=('druid-feral-dps', 0), spec='druid-feral-dps', name='Feral (Cat)', src='ts', sim='feral_cat_druid', dir='druid/feralcat',
         talents='050021-53200032123012125001-055', gear='gear_sets/cat.gear.siml', apl='apls/adaptive.apl.siml',
         cons=['flask flask_of_natural_aggression', 'food swiftstrike_steak', 'conjured demonic_rune',
               'explosive ez_thro_dark_bomb', 'mh_imbue dense_weightstone',
               'extra juju_might, ground_scorpok_assay, goblin_sapper_charge, juju_power, rumsey_rum_black_label, dragonbreath_chili',
               'elixir elixir_of_the_mongoose, elixir_of_the_phalanx, greater_mageblood_elixir, gift_of_arthas',
               'resource_pot major_mana_potion', 'offensive_pot mighty_rage_potion'],
         opts={'assumeBleedActive': True, 'classOptions': {}},
         player={'race': 'RaceTauren', 'profession1': 'Engineering', 'profession2': 'Enchanting',
                 'distanceFromTarget': 25, 'reactionTimeMs': 150, 'reactionTimeMaxMs': 350}),
    # ---------------- Tanks ----------------
    dict(id='warrior-prot-bal', wh=('warrior-protection', 0), spec='warrior-protection', name='Protection (Balanced)', role='tank', src='ts', sim='protection_warrior', dir='warrior/protection',
         talents='05-05050005-150531120300001351', gear='gear_sets/prebis_balanced.gear.json', apl='apls/default.apl.json',
         cons=TANK_CONS_WARRIOR,
         opts={'classOptions': {'queueDelay': 250, 'useBattleShout': True, 'defaultStance': 'WarriorStanceDefensive', 'stanceSnapshot': True}},
         player={'race': 'RaceOrc', 'profession1': 'Engineering', 'profession2': 'Blacksmithing', 'distanceFromTarget': 0,
                 'reactionTimeMs': 150, 'reactionTimeMaxMs': 350, 'inFrontOfTarget': True}),
    dict(id='warrior-prot-off', wh=('warrior-protection', 4), spec='warrior-protection', name='Protection (Offensive)', role='tank', src='ts', sim='protection_warrior', dir='warrior/protection',
         talents='3-0505000501-050032120331021351', gear='gear_sets/prebis_offensive.gear.json', apl='apls/default.apl.json',
         cons=TANK_CONS_WARRIOR,
         opts={'classOptions': {'queueDelay': 250, 'useBattleShout': True, 'defaultStance': 'WarriorStanceDefensive', 'stanceSnapshot': True}},
         player={'race': 'RaceOrc', 'profession1': 'Engineering', 'profession2': 'Blacksmithing', 'distanceFromTarget': 0,
                 'reactionTimeMs': 150, 'reactionTimeMaxMs': 350, 'inFrontOfTarget': True}),
    dict(id='paladin-prot', wh=('paladin-protection', 0), spec='paladin-protection', name='Protection', role='tank', src='siml', sim='protection_paladin', dir='paladin/protection'),
    dict(id='druid-bear', wh=('druid-feral-tank', 0), spec='druid-feral-tank', name='Feral (Bear)', role='tank', src='ts', sim='feral_bear_druid', dir='druid/feralbear',
         talents='-50230332123110125511-055', gear='gear_sets/bear.gear.siml', apl='apls/adaptive.apl.siml',
         cons=['flask flask_of_the_titans', 'food savory_turtle_stew', 'conjured major_healthstone',
               'extra goblin_sapper_charge, juju_might, lung_juice_cocktail, juju_power, rumsey_rum_black_label',
               'elixir gift_of_arthas, elixir_of_the_phalanx, elixir_of_the_mongoose, trolls_blood_elixir',
               'defensive_pot greater_stoneshield_potion', 'offensive_pot mighty_rage_potion'],
         opts={'classOptions': {}, 'assumeBleedActive': True},
         player={'race': 'RaceTauren', 'profession1': 'Engineering', 'profession2': 'Blacksmithing',
                 'distanceFromTarget': 25, 'inFrontOfTarget': True, 'reactionTimeMs': 150, 'reactionTimeMaxMs': 350}),
    # ---------------- Healers ----------------
    dict(id='priest-disc', wh=('priest-discipline', 0), spec='priest-discipline', name='Discipline', role='healer', exp=False, testing=True, src='buildjson', sim='healer_priest', dir='priest/healer', file='builds/disc_testing.build.json', gear='gear_sets/preraid.gear.json',
         talents='005005031330011531-335020030301'),  # DiscTalents in priest/healer/presets.ts: the build file carries none
    dict(id='priest-holy', wh=('priest-holy', 0), spec='priest-holy', name='Holy', role='healer', testing=True, src='buildjson', sim='healer_priest', dir='priest/healer', file='builds/holy_testing.build.json', gear='gear_sets/preraid.gear.json',
         talents='00500502103-33505003030121531'),  # HolyTalents in priest/healer/presets.ts
    dict(id='paladin-holy', wh=('paladin-holy', 0), spec='paladin-holy', name='Holy', role='healer', testing=True, src='buildjson', sim='holy_paladin', dir='paladin/holy', file='builds/holy_testing.build.json', gear='gear_sets/default.gear.json',
         talents='55320015022101251-503020005001'),  # HolyTalents in paladin/holy/presets.ts
]
