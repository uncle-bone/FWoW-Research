/**
 * Spells named in the reference's texts, so they can be shown as an icon with Wowhead's card: spell ID and game icon.
 * The numbers come from Warcraft Logs' ability lists and Wowhead's WoW: Forever search, and each one's name was
 * checked against Wowhead's tooltip. A player's spell is its highest rank there. A spell with no entry is left out.
 */
export type Spell = readonly [id: number, icon: string];

export const PLAYER_SPELLS: Record<string, Spell> = {
  'Adrenaline Rush': [13750, 'spell_shadow_shadowworddominate'], 'Arcane Intellect': [10157, 'spell_holy_magicalsentry'],
  'Arcane Missiles': [10274, 'spell_nature_starfall'], 'Arcane Power': [12042, 'spell_nature_lightning'],
  'Aspect of the Hawk': [25296, 'spell_nature_ravenform'], 'Auto Shot': [75, 'ability_whirlwind'],
  'Battle Stance': [2457, 'ability_warrior_offensivestance'], Berserking: [20554, 'racial_troll_berserk'],
  'Blessing of Kings': [20217, 'spell_magic_magearmor'], 'Blessing of Might': [25291, 'spell_holy_fistofjustice'],
  'Blessing of Protection': [10278, 'spell_holy_sealofprotection'],
  'Blessing of Wisdom': [25290, 'spell_holy_sealofwisdom'], 'Cat Form': [768, 'ability_druid_catform'],
  'Challenging Roar': [5209, 'ability_druid_challangingroar'], 'Challenging Shout': [1161, 'ability_bullrush'],
  Cleave: [20569, 'ability_warrior_cleave'], 'Cold Snap': [12472, 'spell_frost_wizardmark'],
  Combustion: [11129, 'spell_fire_sealoffire'], Conflagrate: [18932, 'spell_fire_fireball'],
  'Contingency Plan': [1277640, 'ability_priest_soulwarding'], 'Death Wish': [12328, 'spell_shadow_deathpact'],
  'Defensive Stance': [71, 'ability_warrior_defensivestance'],
  'Demonic Brand': [1293695, 'ability_demonhunter_chaoticimprint_fire'],
  'Desperate Prayer': [19243, 'spell_holy_restoration'], Deterrence: [19263, 'ability_whirlwind'],
  'Divine Intervention': [19752, 'spell_nature_timestop'], 'Divine Protection': [5573, 'spell_holy_restoration'],
  'Divine Shield': [1020, 'spell_holy_divineintervention'], 'Divine Spirit': [27841, 'spell_holy_divinespirit'],
  "Elune's Light": [1259799, 'spell_nature_moonglow'], Evasion: [5277, 'spell_shadow_shadowward'],
  Evocation: [12051, 'spell_nature_purge'], 'Expose Prey': [1310532, 'ability_hunter_swiftstrike'],
  'Fear Ward': [6346, 'spell_holy_excorcism'], 'Feign Death': [5384, 'ability_rogue_feigndeath'],
  'Fingers of Frost': [400647, 'ability_mage_wintersgrasp'], Fireball: [10151, 'spell_fire_flamebolt'],
  'Flash Heal': [10917, 'spell_holy_flashheal'], 'Frenzied Regeneration': [22842, 'ability_bullrush'],
  Frostbolt: [10181, 'spell_frost_frostbolt02'], 'Frostfire Bolt': [1237313, 'ability_mage_frostfirebolt'],
  'Greater Heal': [10965, 'spell_holy_greaterheal'], Heal: [6064, 'spell_holy_heal02'],
  'Heating Up': [400624, 'spell_fire_firebolt'], 'Holy Shield': [1239570, 'spell_holy_blessingofprotection'],
  'Holy Shock': [20930, 'spell_holy_searinglight'], 'Ice Block': [11958, 'spell_frost_frost'],
  Incinerate: [1293813, 'spell_fire_burnout'], Innervate: [29166, 'spell_nature_lightning'],
  'Last Stand': [12975, 'spell_holy_ashestoashes'], 'Lay on Hands': [10310, 'spell_holy_layonhands'],
  Lightwell: [27871, 'spell_holy_summonlightwell'], 'Maelstrom Weapon': [408498, 'spell_shaman_maelstromweapon'],
  'Mana Tide Totem': [1325256, 'spell_frost_summonwaterelemental'],
  'Mark of the Wild': [9885, 'spell_nature_regeneration'], 'Multi-Shot': [2643, 'ability_upgrademoonglaive'],
  "Nature's Swiftness": [16188, 'spell_nature_ravenform'], Nightfall: [18094, 'spell_shadow_twilight'],
  Penance: [1316991, 'spell_holy_penance'], 'Power Infusion': [10060, 'spell_holy_powerinfusion'],
  'Power Word: Fortitude': [10938, 'spell_holy_wordfortitude'], Preparation: [14185, 'spell_shadow_antishadow'],
  'Presence of Mind': [12043, 'spell_nature_enchantarmor'], 'Rage of the Farseer': [425336, 'spell_nature_bloodlust'],
  'Rapid Fire': [3045, 'ability_hunter_runningshot'], Readiness: [23989, 'ability_hunter_readiness'],
  Rebirth: [20748, 'spell_nature_reincarnation'], Recklessness: [1719, 'ability_criticalstrike'],
  Renew: [10929, 'spell_holy_renew'], Retaliation: [20230, 'ability_warrior_challange'],
  'Seal of Command': [20920, 'ability_warrior_innerrage'], 'Seal of Fury': [20423, 'spell_holy_retributionaura'],
  'Shadow and Flame': [426316, 'spell_fire_playingwithfire'], 'Shadow Bolt': [11661, 'spell_shadow_shadowbolt'],
  'Shadow Protection': [10958, 'spell_shadow_antishadow'], 'Shield Wall': [871, 'ability_warrior_shieldwall'],
  'Siphon Life': [18881, 'spell_shadow_requiem'], Smite: [10934, 'spell_holy_holysmite'],
  'Spirit of Zandalar': [24425, 'ability_creature_poison_05'], Stealth: [1787, 'ability_stealth'],
  "Templar's Bulwark": [1311015, 'ability_paladin_shieldofthetemplar'], Thorns: [9910, 'spell_nature_thorns'],
  Tranquility: [9863, 'spell_nature_tranquility'], 'Tremor Totem': [8143, 'spell_nature_tremortotem'],
  Wrack: [1316697, 'ability_deathknight_hemorrhagicfever'],
};

/** Two classes' guides name a Clearcasting, and each class has its own. */
export const CLEARCASTING: Record<string, Spell> = { Druid: [16870, 'spell_shadow_manaburn'], Shaman: [16246, 'spell_shadow_manaburn'] };

/** By room, because bosses share names: two of them cast a different Chain Lightning. */
export const BOSS_SPELLS: Record<string, Record<string, Spell>> = {
  chillhowl: {
    'Furious Smash': [1304936, 'ability_deathknight_pillaroffrost'], 'Snowlder Toss': [1302846, 'inv_ammo_snowball'],
    'Stalagmite Upheaval': [1305105, 'spell_frost_iceshard'], Snowdrift: [1305338, 'spell_frost_chillingblast'],
    'Rime Slam': [1302623, 'spell_frost_iceclaw'], Blizzard: [1311628, 'spell_frost_icestorm'],
    'Frigid Squall': [1302882, 'spell_shadow_soulleech_2'], 'Bitter Cold': [1302609, 'ability_mage_freeze'],
  },
  tangleclaw: {
    'Crushing Waters': [1301177, 'inv_elemental_primal_water'],
    'Chain Lightning': [1302131, 'spell_nature_chainlightning'], 'Flame Nova': [1298920, 'spell_shaman_improvedfirenova'],
    'Kindling Flame': [1298921, 'spell_shaman_improvedfirenova'],
  },
  amethrax: {
    'Crystal Breaker': [1322304, 'inv_weapon_hand_08'],
    'Unstable Amethyst': [1306262, 'inv_ability_spellslingermage_splinterspurple'],
    'Frost Nova': [1300193, 'spell_frost_frostnova'], 'Geode Pulse': [1305867, 'inv_datacrystal07'],
  },
  khalith: {
    'Coiled Gallows': [1308194, 'inv_misc_web_01'], 'Ruinous Blight': [1292328, 'inv_ability_poison_orb'],
    'Dreadful Pierce': [1292327, 'inv_minespider2_blood'],
  },
  well: {
    'Power Overwhelming': [1293537, 'inv_artifact_powerofthedarkside'],
    'Hydraulic Press': [1293599, 'shaman_pvp_ripplingwaters'], 'Merciless Flood': [1293569, 'shaman_pvp_ripplingwaters'],
  },
  dellynar: {
    'Arcane Orb': [1295752, 'spell_mage_arcaneorb'], 'Inexorable Advance': [1297898, 'ability_mage_massinvisibility'],
    'Arcane Cascade': [1295641, 'spell_shadow_teleport'], 'Runic Tempest': [1295651, 'spell_mage_nethertempest'],
  },
  ravus: {
    'Wicked Discharge': [1292412, 'ability_hunter_harass'], Ravish: [1292465, 'inv_misc_crop_01'],
    'Passion Nova': [1293180, 'inv_misc_greateressence'],
    'Out With a Bang': [1292406, 'sha_spell_warlock_demonsoul_nightborne'],
  },
  sonya: {
    'Trap of Night': [1305350, 'ability_ensnare'], 'Shadow Barrage': [1305053, 'spell_holy_circleofrenewal_shadow'],
    'Mark of the Raven': [1310753, 'inv_pet_wardenowl'], 'Shadow Strike': [1292387, 'ability_rogue_shadowstrike'],
    'Shadow Pool': [1305343, 'ability_rogue_envelopingshadows'], 'Forceful Kick': [1292753, 'ability_monk_roundhousekick'],
    Blink: [1292467, 'spell_arcane_blink'], 'Fan of Knives': [1292396, 'ability_rogue_fanofknives'],
  },
  onyxia: {
    'Tail Sweep': [15847, 'inv_misc_monsterscales_05'], 'Flame Breath': [18435, 'spell_fire_fire'],
    Cleave: [19983, 'ability_warrior_cleave'], 'Lava Eruption': [1297431, 'spell_fire_fire'],
    'Bellowing Roar': [22686, 'spell_shadow_charm'], 'Wing Buffet': [18500, 'inv_misc_monsterscales_14'],
    'Knock Away': [18945, 'inv_gauntlets_05'], Fireball: [18392, 'spell_fire_flamebolt'],
  },
  bandalar: {
    "Heaven's Wrath": [1250387, 'ability_vehicle_electrocharge'], 'Wild Slash': [1250494, 'inv_sword_1h_nature_d_01'],
    'Entangling Roots': [1250381, 'spell_nature_stranglevines'],
  },
  ancientofdecay: {
    'Spore Explosion': [1315458, 'inv_helm_armor_fungarian_d_01_red'],
    'Rotting Breath': [1258572, 'spell_deathknight_necroticplague'], 'Putrid Strike': [1258277, 'ability_smash'],
    Putrefaction: [1258974, 'ability_creature_poison_06'],
  },
  battalion: {
    'Boulder Toss': [1291088, 'inv_stone_14'], 'Arcane Bloom': [1313330, 'spell_mage_arcaneorb'],
    'Fel Kindling': [1290729, 'spell_fire_felimmolation'],
    'Curse of the Mountain': [1313152, 'spell_nature_stranglevines'], 'Slow Poison': [1294208, 'spell_nature_slowpoison'],
    'Chaos Brand': [1290793, 'ability_demonhunter_fierybrand'], 'Fel Fire': [1313148, 'spell_fire_felfire'],
    'Avalanche Wave': [1291107, 'spell_shaman_earthquake'], 'Prismatic Aegis': [1291152, 'spell_arcane_arcanetorrent'],
  },
  hippogryph: {
    Ruination: [1272973, 'ability_creature_cursed_03'], 'Rain of Arrows': [1272606, 'inv_ammo_arrow_01'],
    'Charged Shot': [1272771, 'ability_hunter_zenarchery'], Ricochet: [1272758, 'inv_ability_darkrangerhunter_blackarrow'],
    'Storm Leap': [1272962, 'ability_thunderking_thunderstruck'], Rupture: [1272982, 'ability_druid_ravage'],
  },
  gloomlurker: {
    'Renewing Fog': [1289927, 'ability_monk_renewingmists'], 'Mournful Blow': [1306438, 'ability_kick'],
    'Gruesome Wail': [1271848, 'spell_shadow_deathscream'], 'Writhing Agony': [1271867, 'spell_warlock_soulburn'],
  },
  gharalis: {
    'Reeking Miasma': [1298627, 'ability_creature_poison_01'], 'Vicious Bite': [1263129, 'ability_racial_cannibalize'],
    'Boiling Scream': [1263086, 'ability_ironmaidens_corruptedblood'],
    'Rotting Spit': [1263733, 'spell_yorsahj_bloodboil_purple'],
  },
  haunted: {
    Shriek: [1269546, 'spell_shadow_deathsembrace'], 'Tortured Mind': [1289435, 'spell_shadow_possession'],
    'Aura of Fear': [1294620, 'spell_shadow_possession'], 'Shrouding Bolt': [1269404, 'spell_shadow_shadowbolt'],
    Haunt: [1269554, 'ability_warlock_haunt'],
  },
  anara: {
    Starfall: [1294728, 'ability_druid_starfall'], 'Lunar Fire': [1270650, 'spell_nature_starfall'],
    'Lunar Mark': [1271351, 'spell_nature_moonglow'], 'Umbral Collapse': [1294914, 'inv_engineering_90_blackhole'],
    'Umbral Fire': [1270651, 'spell_nature_starfall'], 'Collapsing Star': [1271414, 'spell_nature_wispsplode'],
    'Lunar Cascade': [1288388, 'spell_arcane_starfire'],
  },
  minderel: {
    'Lucent Beam': [1300821, 'ability_druid_cresentburn'], Enfeeble: [1288558, 'spell_shadow_felmending'],
    Bloom: [1288559, 'spell_nature_nullifypoison'], Wither: [1288560, 'spell_druid_swarm'],
    'Lunar Rage': [1306794, 'inv_ability_eluneschosendruid_boundlessmoonlight'],
    'Cyclonic Winds': [1289941, 'ability_druid_cyclone'],
  },
  stillwind: {
    'Multi-Shot': [1289053, 'inv_111_hunter_ability_doubleknock'],
    'Freezing Arrow': [1288850, 'spell_hunter_exoticmunitions_frozen'],
    'Pierce Armor': [1288908, 'ability_warrior_riposte'], 'Chilling Blade': [1294273, 'spell_frost_frostbrand'],
    'Biting Chill': [1289375, 'spell_frost_arcticwinds'],
  },
  council: {
    Tranquility: [1280634, 'spell_nature_tranquility'], 'Mass Insect Swarm': [1289133, 'spell_nature_insectswarm'],
    Hurricane: [1289130, 'spell_nature_cyclone'], Moonfire: [1280468, 'spell_nature_starfall'],
    Rake: [1289140, 'ability_druid_disembowel'], Rip: [1289141, 'ability_ghoulfrenzy'],
    Maul: [1289144, 'ability_druid_maul'], Starsurge: [1280472, 'spell_arcane_invocation'],
    'Arcane Wrath': [1280471, 'spell_arcane_arcane03'],
  },
  nythus: {
    'Crushing Brambles': [1271000, 'spell_nature_stranglevines'],
    'Breath of Decay': [1315237, 'spell_deathknight_necroticplague'], 'Rootbound Agony': [1270257, 'inv_misc_root_02'],
  },
  wildking: {
    'Convoke the Spirits': [1269047, 'spell_nature_wispsplode'],
    'Chain Lightning': [1269904, 'spell_nature_chainlightning'], 'Savage Slam': [1269877, 'spell_frost_stun'],
    Assimilation: [1269532, 'spell_fire_moltenbloodgreen'], 'Dreadful Screech': [1269585, 'spell_nzinsanity_fearofdeath'],
    Malignancy: [1269624, 'ability_creature_poison_06'],
    'Dire Laceration': [1269603, 'ability_ironmaidens_corruptedblood'],
    'Cosmic Wrath': [1270178, 'spell_nature_lightning'], Dreamfall: [1269045, 'spell_druid_sunfall'],
  },
};

/** The spells in opportunities.ts by name. */
export const OPPORTUNITY_SPELLS: Record<number, string> = {
  22686: 'Bellowing Roar', 1292328: 'Ruinous Blight', 1300193: 'Frost Nova', 1250381: 'Entangling Roots',
  1290729: 'Fel Kindling', 1313152: 'Curse of the Mountain', 1313153: 'Curse of the Mountain', 1294208: 'Slow Poison', 1272973: 'Ruination',
  1294620: 'Aura of Fear', 1289435: 'Tortured Mind', 1288558: 'Enfeeble', 1288559: 'Bloom', 1288560: 'Wither',
  1280468: 'Moonfire', 1289133: 'Mass Insect Swarm', 1269585: 'Dreadful Screech', 1269624: 'Malignancy',
};

/** Spells only the knowledge pages name. They stay out of PLAYER_SPELLS, because words such as Dash and Vanish are also plain English. */
export const OTHER_SPELLS: Record<string, Spell> = {
  'Cold Blood': [14177, 'spell_ice_lament'], 'Divine Grace': [1277378, 'ability_priest_savinggrace'],
  'Dark Sacrifice': [1277328, 'spell_holy_powerinfusion_shadow'], 'Intimidating Shout': [5246, 'ability_golemthunderclap'],
  Blind: [2094, 'spell_shadow_mindsteal'], Reincarnation: [20608, 'spell_nature_reincarnation'], 'Reckless Swings': [1329555, 'ability_warrior_bloodfrenzy'],
  'Inner Focus': [14751, 'spell_frost_windwalkon'], 'Amplify Curse': [18288, 'spell_shadow_contagion'], Dash: [9821, 'ability_druid_dash'],
  Sprint: [11305, 'ability_rogue_sprint'], Vanish: [1857, 'ability_vanish'], 'Will to Survive': [1259718, 'spell_shadow_charm'],
  Stoneform: [20594, 'spell_shadow_unholystrength'], 'Fel Domination': [18708, 'spell_nature_removecurse'],
  'Soulstone Resurrection': [20765, 'spell_shadow_soulgem'], "Nature's Swiftness (Druid)": [17116, 'spell_nature_ravenform'],
};

/** Icon by spell ID, so a named spell is drawn without asking Wowhead first. */
export const SPELL_ICONS: Record<number, string> = Object.fromEntries(
  [PLAYER_SPELLS, OTHER_SPELLS, CLEARCASTING, ...Object.values(BOSS_SPELLS)].flatMap((spells) => Object.values(spells)));

/** Writes every spell of the table that a text names as a link, which the page shows as the spell's icon. */
export function linkSpells(text: string, spells: Record<string, Spell | undefined>): string {
  const names = Object.keys(spells).sort((a, b) => b.length - a.length);
  if (!names.length) return text;
  // Longest first, so Flash Heal is not read as Heal. A plural counts, and a name that is already a link is left alone.
  // "Smite priests" is a build, not the spell.
  return text.replace(new RegExp(`(?<![\\w[])(${names.join('|')})s?(?![\\w\\]]| priests)`, 'g'),
    (found, name: string) => spells[name] ? `[${name}](spell/${spells[name][0]})` : found);
}
