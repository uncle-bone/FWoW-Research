/**
 * Game icons of boss abilities that have no picture in the replay's room table (rooms.ts). Read from the
 * ability lists of saved logs, or from Wowhead's spell page where no log has the ability.
 */
export const ABILITY_ICONS: Record<string, string> = {
  // The Barrow Deeps
  'Snowlder Toss': 'inv_ammo_snowball', 'Furious Smash': 'ability_deathknight_pillaroffrost',
  'Stalagmite Upheaval': 'spell_frost_iceshard', Snowdrift: 'spell_frost_chillingblast',
  'Rime Slam': 'spell_frost_iceclaw', Blizzard: 'spell_frost_icestorm',
  'Wicked Discharge': 'ability_hunter_harass',
  'Trap of Night': 'ability_ensnare', 'Shadow Pool': 'ability_rogue_envelopingshadows',
  'Forceful Kick': 'ability_monk_roundhousekick', Blink: 'spell_arcane_blink',
  // Onyxia's Lair
  Cleave: 'ability_warrior_cleave', 'Lava Eruption': 'spell_fire_fire', 'Knock Away': 'inv_gauntlets_05',
  // Hyjal Summit
  'Arcane Bloom': 'spell_mage_arcaneorb', 'Fel Fire': 'spell_fire_felfire', Rupture: 'ability_rogue_rupture',
  'Writhing Agony': 'spell_warlock_soulburn',
  'Umbral Collapse': 'inv_engineering_90_blackhole', 'Collapsing Star': 'spell_nature_wispsplode',
  'Lucent Beam': 'ability_druid_cresentburn',
  'Pierce Armor': 'ability_warrior_riposte', 'Chilling Blade': 'spell_frost_frostbrand',
  'Mass Insect Swarm': 'spell_nature_insectswarm', Rake: 'ability_druid_disembowel', Rip: 'ability_ghoulfrenzy',
  Maul: 'ability_druid_maul', Moonfire: 'spell_nature_starfall', 'Arcane Wrath': 'spell_arcane_arcane03',
  'Rootbound Agony': 'inv_misc_root_02',
  'Chain Lightning': 'spell_nature_chainlightning', Assimilation: 'spell_fire_moltenbloodgreen',
  'Dreadful Screech': 'spell_nzinsanity_fearofdeath', Malignancy: 'ability_creature_poison_06',
  'Dire Laceration': 'ability_ironmaidens_corruptedblood',
  // Named only by an opportunity callout
  'Bellowing Roar': 'spell_shadow_charm', 'Ruinous Blight': 'inv_ability_poison_orb', 'Frost Nova': 'spell_frost_frostnova',
  'Entangling Roots': 'spell_nature_stranglevines', 'Fel Kindling': 'spell_fire_felimmolation',
  'Curse of the Mountain': 'spell_nature_stranglevines', 'Slow Poison': 'spell_nature_slowpoison',
  'Aura of Fear': 'spell_shadow_possession', Enfeeble: 'spell_shadow_felmending', Bloom: 'spell_nature_nullifypoison',
  Wither: 'spell_druid_swarm',
  // Neither source has these two, so they borrow the icon of a similar spell.
  'Fire Totem': 'spell_fire_searingtotem', 'Biting Chill': 'spell_frost_frostshock',
};
