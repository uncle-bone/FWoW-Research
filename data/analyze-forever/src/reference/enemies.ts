import { ENEMIES, ENEMY_TYPES, namesOf, typesOf, type EnemyType } from '../analysis/enemyTypes';
import { bossPortrait, ROOMS, type BossKey } from '../replay/rooms';
import { projectSource, slug, type ItemList, type PageLink, type ReferenceEntry, type Rule, type Source } from './model';

/** `against` says what the item does to each type it works on. */
interface Counter { id: number; name: string; icon: string; row: string; against: Partial<Record<EnemyType, string>> }
/**
 * Items that do more against one type, and a few that control it or protect from it, from Wowhead's WoW: Forever data.
 * Wowhead's own text search misses "Attack Power against ..." and similar stats, so the texts of all 4,193 rare and epic
 * items for level 45 and up were read instead. Left out: item level under 50, and rewards of Naxxramas. A class set is
 * listed by its chest piece. The effects are Wowhead's texts, shortened. "Doubled" and "tripled" are against that type only.
 */
export const COUNTERS: readonly Counter[] = [
  { id: 9224, name: 'Potion of Demon Slaying', icon: 'inv_potion_27', row: 'Consumables, attackers', against: { Demon: '+180 Attack Power for 5 min' } },
  { id: 250955, name: 'Potion of Beast Slaying', icon: 'inv_alchemy_80_potion02yellow', row: 'Consumables, attackers', against: { Beast: '+180 Attack Power for 5 min' } },
  { id: 23122, name: 'Consecrated Sharpening Stone', icon: 'inv_stone_sharpeningstone_02', row: 'Consumables, attackers', against: { Undead: '+100 Attack Power for 1 hour' } },
  { id: 250954, name: 'Potion of Elemental Purging', icon: 'inv_alchemy_80_potion02blue', row: 'Consumables, casters', against: { Elemental: '+105 spell damage for 5 min' } },
  { id: 23123, name: 'Blessed Wizard Oil', icon: 'inv_potion_26', row: 'Consumables, casters', against: { Undead: '+60 spell damage for 1 hour' } },
  { id: 20620, name: 'Holy Mightstone', icon: 'inv_stone_15', row: 'Consumables, anyone', against: { Undead: '+300 Attack Power and +400 Holy spell damage for 10 min' } },
  { id: 13180, name: 'Stratholme Holy Water', icon: 'inv_potion_75', row: 'Consumables, anyone', against: { Undead: '438 to 562 damage to all within 10 yards' } },
  { id: 11164, name: 'Formula: Enchant Weapon - Lesser Beastslayer', icon: 'inv_misc_note_01', row: 'Weapon enchants', against: { Beast: '6 more damage per hit' } },
  { id: 11165, name: 'Formula: Enchant Weapon - Lesser Elemental Slayer', icon: 'inv_misc_note_01', row: 'Weapon enchants', against: { Elemental: '6 more damage per hit' } },
  { id: 11208, name: 'Formula: Enchant Weapon - Demonslaying', icon: 'inv_misc_note_01', row: 'Weapon enchants', against: { Demon: 'Chance on hit: a stun and heavy damage' } },
  { id: 13246, name: 'Argent Avenger', icon: 'inv_sword_05', row: 'Weapons, attackers', against: { Undead: '+12 Attack Power. Chance on hit: 200 more for 10 sec' } },
  { id: 278678, name: 'Drazhuul, Harvester of Empires', icon: 'inv_spear_03', row: 'Weapons, attackers', against: { Demon: '+75 Attack Power' } },
  { id: 276786, name: "Quel'Shalla, the Perfect Darkness", icon: 'inv_sword_1h_raidbarrowc60_d_01', row: 'Weapons, attackers', against: { Demon: 'Chance on hit: +60 Attack Power for 10 sec, doubled' } },
  { id: 278478, name: 'Temerabor, Greatsword of Reckoning', icon: 'inv_sword_2h_raidhyjalc60_d_01', row: 'Weapons, attackers', against: { Humanoid: '+60 Attack Power' } },
  { id: 13044, name: 'Demonslayer', icon: 'inv_sword_03', row: 'Weapons, attackers', against: { Demon: '+48 Attack Power' } },
  { id: 275742, name: 'Demonbane Blade', icon: 'inv_sword_07', row: 'Weapons, attackers', against: { Demon: '+45 Attack Power' } },
  { id: 278227, name: 'Dreadmire Hatchet', icon: 'inv_axe_1h_raidhyjalc60_d_01', row: 'Weapons, attackers', against: { Elemental: '+42 Attack Power' } },
  { id: 278555, name: 'Deepscar Knucklebreaker', icon: '8095489', row: 'Weapons, attackers', against: { Humanoid: '+42 Attack Power' } },
  { id: 278614, name: 'Strataspike', icon: 'inv_polearm_2h_raidbarrowc60_d_01', row: 'Weapons, attackers', against: { Giant: '+42 Attack Power' } },
  { id: 282085, name: 'Dragonblood Greatsword', icon: 'inv_sword_28', row: 'Weapons, attackers', against: { Dragonkin: '+42 Attack Power' } },
  { id: 10698, name: 'Enchanted Azsharite Felbane Staff', icon: 'inv_staff_13', row: 'Weapons, attackers', against: { Demon: '+39 Attack Power' } },
  { id: 11907, name: 'Beastslayer', icon: 'inv_axe_10', row: 'Weapons, attackers', against: { Beast: '+36 Attack Power' } },
  { id: 18502, name: 'Monstrous Glaive', icon: 'inv_weapon_halberd_09', row: 'Weapons, attackers', against: { Humanoid: '+36 Attack Power' } },
  { id: 22314, name: "Huntsman's Harpoon", icon: 'inv_spear_06', row: 'Weapons, attackers', against: { Beast: '+36 Attack Power' } },
  { id: 280206, name: 'Abysswalker Greathammer', icon: 'inv_mace_2h_raidbarrowc60_d_01', row: 'Weapons, attackers', against: { Demon: 'Chance on hit: 151 to 185 Holy damage, tripled', Undead: '+36 Attack Power. Chance on hit: 151 to 185 Holy damage, tripled' } },
  { id: 18520, name: 'Barbarous Blade', icon: 'inv_sword_11', row: 'Weapons, attackers', against: { Humanoid: '+33 Attack Power' } },
  { id: 278670, name: 'Edge of Obsession', icon: 'inv_knife_1h_raidbarrowc60_d_01', row: 'Weapons, attackers', against: { Demon: '+33 Attack Power' } },
  { id: 279910, name: "Beastslayer's Trident", icon: 'inv_spear_04', row: 'Weapons, attackers', against: { Beast: '+33 Attack Power' } },
  { id: 12709, name: "Pip's Skinner", icon: 'inv_sword_33', row: 'Weapons, attackers', against: { Beast: '+30 Attack Power' } },
  { id: 18202, name: "Eskhandar's Left Claw", icon: 'inv_misc_monsterclaw_04', row: 'Weapons, attackers', against: { Humanoid: '+30 Attack Power with 2 pieces of its set' } },
  { id: 18203, name: "Eskhandar's Right Claw", icon: 'inv_misc_monsterclaw_04', row: 'Weapons, attackers', against: { Humanoid: '+30 Attack Power with 2 pieces of its set' } },
  { id: 18420, name: 'Bonecrusher', icon: 'inv_mace_02', row: 'Weapons, attackers', against: { Undead: '+30 Attack Power' } },
  { id: 18484, name: "Cho'Rush's Blade", icon: 'inv_weapon_shortblade_04', row: 'Weapons, attackers', against: { Humanoid: '+30 Attack Power' } },
  { id: 278217, name: "Wyr'raendor, the Rotcleaver", icon: 'inv_axe_2h_raidhyjalc60_d_01', row: 'Weapons, attackers', against: { Elemental: '+30 Attack Power', Undead: 'Chance on hit: 105 to 147 Nature damage, tripled' } },
  { id: 228165, name: "Dragonslayer's Javelin", icon: 'inv_spear_07', row: 'Weapons, attackers', against: { Dragonkin: '+27 Attack Power' } },
  { id: 286641, name: "Cannibal's Cleaver", icon: 'inv_axe_04', row: 'Weapons, attackers', against: { Humanoid: '+25 Attack Power' } },
  { id: 278222, name: 'Beastbreaker', icon: 'inv_mace_1h_raidhyjalc60_d_01', row: 'Weapons, attackers', against: { Beast: '+24 Attack Power' } },
  { id: 18758, name: "Specter's Blade", icon: 'inv_weapon_shortblade_18', row: 'Weapons, attackers', against: { Undead: '+21 Attack Power' } },
  { id: 276403, name: 'Scarlet Bonebreaker', icon: 'inv_mace_13', row: 'Weapons, attackers', against: { Undead: '+21 Attack Power' } },
  { id: 276738, name: "Katerina's Shanker", icon: 'inv_weapon_shortblade_19', row: 'Weapons, attackers', against: { Humanoid: '+21 Attack Power' } },
  { id: 18310, name: 'Fiendish Machete', icon: 'inv_sword_18', row: 'Weapons, attackers', against: { Elemental: '+18 Attack Power' } },
  { id: 18481, name: 'Skullcracking Mace', icon: 'inv_mace_05', row: 'Weapons, attackers', against: { Undead: '+18 Attack Power' } },
  { id: 10696, name: 'Enchanted Azsharite Felbane Sword', icon: 'inv_weapon_shortblade_26', row: 'Weapons, attackers', against: { Demon: '+15 Attack Power' } },
  { id: 10697, name: 'Enchanted Azsharite Felbane Dagger', icon: 'inv_sword_31', row: 'Weapons, attackers', against: { Demon: '+15 Attack Power' } },
  { id: 10805, name: 'Eater of the Dead', icon: 'inv_axe_12', row: 'Weapons, attackers', against: { Undead: '+15 Attack Power. Chance on hit: steals 21 life, with tripled damage' } },
  { id: 15782, name: 'Beaststalker Blade', icon: 'inv_sword_33', row: 'Weapons, attackers', against: { Beast: '+15 Attack Power' } },
  { id: 15783, name: 'Beasthunter Dagger', icon: 'inv_weapon_shortblade_14', row: 'Weapons, attackers', against: { Beast: '+15 Attack Power' } },
  { id: 276398, name: 'Scarlet Malice', icon: 'inv_hammer_11', row: 'Weapons, attackers', against: { Undead: '+15 Attack Power' } },
  { id: 286613, name: "King Mosh's Tooth", icon: 'inv_weapon_shortblade_10', row: 'Weapons, attackers', against: { Beast: '+15 Attack Power' } },
  { id: 11628, name: "Houndmaster's Bow", icon: 'inv_weapon_bow_04', row: 'Weapons, attackers', against: { Beast: '+12 Attack Power' } },
  { id: 11629, name: "Houndmaster's Rifle", icon: 'inv_weapon_rifle_07', row: 'Weapons, attackers', against: { Beast: '+12 Attack Power' } },
  { id: 12061, name: 'Blade of Reckoning', icon: 'inv_sword_26', row: 'Weapons, attackers', against: { Dragonkin: '+12 Attack Power' } },
  { id: 18737, name: 'Bone Slicing Hatchet', icon: 'inv_axe_11', row: 'Weapons, attackers', against: { Undead: '+9 Attack Power' } },
  { id: 278260, name: 'Wraithfang Knives', icon: 'inv_throwingknife_04', row: 'Weapons, attackers', against: { Undead: '+9 Attack Power' } },
  { id: 18323, name: "Satyr's Bow", icon: 'inv_weapon_bow_03', row: 'Weapons, attackers', against: { Elemental: '+6 Attack Power' } },
  { id: 22322, name: 'The Jaw Breaker', icon: 'inv_mace_15', row: 'Weapons, attackers', against: { Humanoid: '+6 Attack Power' } },
  { id: 11920, name: 'Wraith Scythe', icon: 'inv_axe_13', row: 'Weapons, attackers', against: { Undead: 'Chance on hit: steals 49 life, with doubled damage' } },
  { id: 12463, name: 'Drakefang Butcher', icon: 'inv_sword_19', row: 'Weapons, attackers', against: { Dragonkin: 'Chance on hit: 161 bleed damage over 7 sec, doubled' } },
  { id: 18348, name: "Quel'Serrar", icon: 'inv_sword_01', row: 'Weapons, attackers', against: { Dragonkin: 'Warrior and paladin. Chance on hit: +66 Attack Power, 300 armor and 13 defense for 10 sec' } },
  { id: 276419, name: 'Lightcrest Hammer', icon: 'inv_hammer_23', row: 'Weapons, attackers', against: { Undead: 'Chance on hit: 105 Holy damage, doubled' } },
  { id: 278461, name: "Secare'alas, Edge of Shattering Skies", icon: 'inv_weapon_shortblade_39', row: 'Weapons, attackers', against: { Dragonkin: 'Chance on hit: 51 to 71 Nature damage, tripled' } },
  { id: 278454, name: 'Astralthorn Dagger', icon: 'inv_knife_1h_raidhyjalc60_d_01', row: 'Weapons, casters', against: { Elemental: '+28 spell damage' } },
  { id: 278209, name: "Bandalar's Grasp", icon: 'inv_hand_1h_raidhyjalc60_d_01', row: 'Weapons, casters', against: { Demon: '+26 spell damage' } },
  { id: 278221, name: 'Eventide Blade', icon: 'inv_sword_1h_raidhyjalc60_d_01', row: 'Weapons, casters', against: { Undead: '+26 spell damage' } },
  { id: 278668, name: 'The Tangleclaw', icon: 'inv_misc_monsterclaw_03', row: 'Weapons, casters', against: { Beast: '+19 spell damage' } },
  { id: 13249, name: 'Argent Crusader', icon: 'inv_staff_13', row: 'Weapons, casters', against: { Undead: '+11 spell damage' } },
  { id: 278229, name: 'Soulrip Staff', icon: 'inv_staff_2h_raidhyjalc60_d_01', row: 'Weapons, casters', against: { Undead: 'Chance on harmful spells: 82 to 114 Shadow damage, tripled, and drains 98 mana' } },
  { id: 278524, name: 'Moon Guard Warhelm', icon: 'inv_helmet_43', row: 'Armor, attackers', against: { Demon: '+63 Attack Power' } },
  { id: 278960, name: 'Crown of the Blackmaw', icon: 'inv_helmet_20', row: 'Armor, attackers', against: { Beast: '+60 Attack Power' } },
  { id: 278944, name: 'Waistguard of the Inexorable', icon: 'inv_belt_34', row: 'Armor, attackers', against: { Humanoid: '+51 Attack Power' } },
  { id: 278511, name: 'Kaldorei Resistance Leggings', icon: 'inv_pants_06', row: 'Armor, attackers', against: { Demon: '+45 Attack Power' } },
  { id: 278544, name: 'Wildfang Chainmail', icon: 'inv_chest_chain_05', row: 'Armor, attackers', against: { Beast: '+45 Attack Power' } },
  { id: 278655, name: 'Felclaw Gauntlets', icon: 'inv_gauntlets_12', row: 'Armor, attackers', against: { Humanoid: '+45 Attack Power' } },
  { id: 278394, name: 'Drake Root Pauldrons', icon: 'inv_shoulder_15', row: 'Armor, attackers', against: { Dragonkin: '+39 Attack Power' } },
  { id: 278435, name: 'Bands of the Abyss', icon: 'inv_bracer_leather_raidroguehyjalc60_d_01', row: 'Armor, attackers', against: { Undead: '+39 Attack Power' } },
  { id: 278449, name: 'Tunic of the Restless', icon: 'inv_chest_leather_03', row: 'Armor, attackers', against: { Undead: '+39 Attack Power' } },
  { id: 278473, name: 'Sky-Shorn Bracers', icon: 'inv_bracer_mail_raidhunterhyjalc60_d_01', row: 'Armor, attackers', against: { Dragonkin: '+39 Attack Power' } },
  { id: 278919, name: 'Pulsewalker Boots', icon: 'inv_boots_chain_05', row: 'Armor, attackers', against: { Elemental: '+39 Attack Power' } },
  { id: 278266, name: 'Legionstriders', icon: 'inv_boots_chain_06', row: 'Armor, attackers', against: { Demon: '+36 Attack Power' } },
  { id: 278421, name: 'Spaulders of Lost Paths', icon: 'inv_shoulder_12', row: 'Armor, attackers', against: { Elemental: '+36 Attack Power' } },
  { id: 278264, name: "Vaelorian's Clutches", icon: 'inv_gauntlets_22', row: 'Armor, attackers', against: { Demon: '+33 Attack Power' } },
  { id: 278918, name: "Gemcutter's Grips", icon: 'inv_gauntlets_17', row: 'Armor, attackers', against: { Elemental: '+33 Attack Power' } },
  { id: 278925, name: 'Skullforged Pauldrons', icon: 'inv_shoulder_71', row: 'Armor, attackers', against: { Demon: '+33 Attack Power' } },
  { id: 278937, name: 'Flickerstep Treads', icon: 'inv_boots_chain_10', row: 'Armor, attackers', against: { Elemental: '+33 Attack Power' } },
  { id: 278973, name: 'Warhide Vest', icon: 'inv_chest_chain_17', row: 'Armor, attackers', against: { Demon: '+33 Attack Power' } },
  { id: 284091, name: "Scarlet Forgemaster's Bindings", icon: 'inv_bracer_17', row: 'Armor, attackers', against: { Undead: '+33 Attack Power' } },
  { id: 18204, name: "Eskhandar's Pelt", icon: 'inv_misc_cape_07', row: 'Armor, attackers', against: { Humanoid: '+15 Attack Power, and 30 more with 2 pieces of its set' } },
  { id: 278214, name: 'Rootbreaker Boots', icon: 'inv_boots_plate_02', row: 'Armor, attackers', against: { Elemental: '+30 Attack Power' } },
  { id: 278410, name: "Spaulders of the King's Hunt", icon: 'inv_shoulder_10', row: 'Armor, attackers', against: { Beast: '+30 Attack Power' } },
  { id: 278553, name: "Prestor's Stride", icon: 'inv_pant_mail_raidshamanhyjalc60_d_01', row: 'Armor, attackers', against: { Humanoid: '+30 Attack Power' } },
  { id: 286590, name: "Silithid Queen's Husk", icon: 'inv_chest_plate08', row: 'Armor, attackers', against: { Humanoid: '+29 Attack Power' } },
  { id: 278537, name: 'Great-Horn Gauntlets', icon: 'inv_gauntlets_31', row: 'Armor, attackers', against: { Beast: '+27 Attack Power' } },
  { id: 278390, name: 'Godhunter Grips', icon: 'inv_gauntlets_19', row: 'Armor, attackers', against: { Beast: '+24 Attack Power' } },
  { id: 13957, name: 'Gargoyle Slashers', icon: 'inv_gauntlets_09', row: 'Armor, attackers', against: { Undead: '+18 Attack Power' } },
  { id: 14537, name: 'Corpselight Greaves', icon: 'inv_boots_plate_09', row: 'Armor, attackers', against: { Undead: '+18 Attack Power' } },
  { id: 18694, name: 'Shadowy Mail Greaves', icon: 'inv_boots_01', row: 'Armor, attackers', against: { Humanoid: '+18 Attack Power' } },
  { id: 18394, name: 'Demon Howl Wristguards', icon: 'inv_bracer_05', row: 'Armor, attackers', against: { Demon: '+12 Attack Power' } },
  { id: 11745, name: 'Fists of Phalanx', icon: 'inv_gauntlets_22', row: 'Armor, attackers', against: { Elemental: '+6 Attack Power' } },
  { id: 278964, name: "Darlissa's Embrace", icon: 'inv_chest_cloth_17', row: 'Armor, casters', against: { Demon: '+35 spell damage' } },
  { id: 278976, name: 'Footpads of Final Judgment', icon: 'inv_boots_cloth_01', row: 'Armor, casters', against: { Humanoid: '+30 spell damage' } },
  { id: 278659, name: 'Webwoven Sash', icon: 'inv_belt_07', row: 'Armor, casters', against: { Beast: '+28 spell damage' } },
  { id: 287037, name: "Shaper's Robe", icon: 'inv_chest_cloth_51', row: 'Armor, casters', against: { Beast: '+26 spell damage' } },
  { id: 18346, name: 'Threadbare Trousers', icon: 'inv_pants_09', row: 'Armor, casters', against: { Undead: '+23 spell damage' } },
  { id: 13954, name: 'Verdant Footpads', icon: 'inv_boots_08', row: 'Armor, casters', against: { Undead: '+21 spell damage' } },
  { id: 278541, name: 'Vest of Unshackled Beasts', icon: 'inv_chest_cloth_01', row: 'Armor, casters', against: { Humanoid: '+21 spell damage' } },
  { id: 278254, name: 'Footwraps of the Fallen Watch', icon: 'inv_boots_cloth_19', row: 'Armor, casters', against: { Undead: '+19 spell damage' } },
  { id: 278251, name: 'Blightbark Hauberk', icon: 'inv_chest_chain_04', row: 'Armor, casters', against: { Elemental: '+16 spell damage' } },
  { id: 10787, name: "Atal'ai Gloves", icon: 'inv_bracer_18', row: 'Armor, casters', against: { Humanoid: '+14 spell damage' } },
  { id: 10796, name: 'Drakestone', icon: 'inv_misc_orb_03', row: 'Armor, casters', against: { Dragonkin: '+11 spell damage' } },
  { id: 22336, name: 'Draconian Aegis of the Legion', icon: 'inv_shield_02', row: 'Armor, casters', against: { Dragonkin: '+9 spell damage' } },
  { id: 278487, name: "Wild God's Favor", icon: 'icon_upgradestone_beast_legendary', row: 'Trinkets and jewelry, attackers', against: { Beast: '+90 Attack Power' } },
  { id: 13209, name: 'Seal of the Dawn', icon: 'inv_misc_armorkit_18', row: 'Trinkets and jewelry, attackers', against: { Undead: '+78 Attack Power' } },
  { id: 278504, name: "Gharalis' Nightmare", icon: 'spell_shadow_evileye', row: 'Trinkets and jewelry, attackers', against: { Undead: '+51 Attack Power and +30 spell damage' } },
  { id: 278980, name: "Hunter's Trophy", icon: 'inv_jewelry_necklace_06', row: 'Trinkets and jewelry, attackers', against: { Humanoid: '+33 Attack Power' } },
  { id: 280071, name: 'Flamebreak Talisman', icon: 'inv_misc_qirajicrystal_02', row: 'Trinkets and jewelry, attackers', against: { Elemental: 'On use: +66 Agility for 30 sec if one is nearby, otherwise 33' } },
  { id: 18205, name: "Eskhandar's Collar", icon: 'inv_belt_12', row: 'Trinkets and jewelry, attackers', against: { Humanoid: '+27 Attack Power, and 30 more with 2 pieces of its set' } },
  { id: 10659, name: 'Shard of the Splithooves', icon: 'inv_misc_gem_diamond_02', row: 'Trinkets and jewelry, attackers', against: { Demon: '+21 Attack Power' } },
  { id: 287043, name: 'Predaceous Band', icon: 'inv_jewelry_ring_14', row: 'Trinkets and jewelry, attackers', against: { Beast: '+18 Attack Power' } },
  { id: 13382, name: 'Cannonball Runner', icon: 'inv_misc_bomb_04', row: 'Trinkets and jewelry, attackers', against: { Undead: 'On use: a cannon that deals 85 to 139 Holy damage, doubled' } },
  { id: 280573, name: 'Right Tusk of Umbrinoth', icon: 'inv_misc_horn_03', row: 'Trinkets and jewelry, attackers', against: { Demon: 'Chance on attacks: 368 to 416 Shadowflame damage' } },
  { id: 17064, name: 'Shard of the Scale', icon: 'inv_misc_monsterscales_15', row: 'Trinkets and jewelry, casters', against: { Dragonkin: '+33 spell damage, and 53 more with both pieces of its set' } },
  { id: 278476, name: 'Bark of the Scale', icon: 'inv_misc_herb_nightmareseed', row: 'Trinkets and jewelry, casters', against: { Dragonkin: '+33 spell damage, and 53 more with both pieces of its set' } },
  { id: 291869, name: "Wild God's Blessing", icon: 'icon_upgradestone_beast_epic', row: 'Trinkets and jewelry, casters', against: { Beast: '+53 spell damage' } },
  { id: 19812, name: 'Rune of the Dawn', icon: 'inv_misc_rune_06', row: 'Trinkets and jewelry, casters', against: { Undead: '+46 spell damage' } },
  { id: 22268, name: 'Draconic Infused Emblem', icon: 'inv_jewelry_talisman_09', row: 'Trinkets and jewelry, casters', against: { Dragonkin: 'Chance on harmful spells: +35 spell damage for 10 sec, doubled' } },
  { id: 278419, name: 'Old Gloomlurker Eye', icon: 'inv_elemental_primal_life', row: 'Trinkets and jewelry, casters', against: { Elemental: '+35 spell damage' } },
  { id: 278395, name: 'Band of the Bound Wyrm', icon: 'inv_jewelry_ring_41', row: 'Trinkets and jewelry, casters', against: { Demon: '+28 spell damage' } },
  { id: 287035, name: "Demon Worshipper's Necklace", icon: 'inv_jewelry_necklace_07', row: 'Trinkets and jewelry, casters', against: { Demon: '+11 spell damage' } },
  { id: 279833, name: "Courier's Clasp", icon: 'inv_jewelry_necklace_15', row: 'Trinkets and jewelry, casters', against: { Humanoid: '+10 spell damage' } },
  { id: 278990, name: 'Left Tusk of Umbrinoth', icon: 'inv_misc_horn_05', row: 'Trinkets and jewelry, casters', against: { Demon: 'Chance on harmful spells: 368 to 416 Shadowflame damage' } },
  { id: 18465, name: "Royal Seal of Eldre'Thalas", icon: 'inv_jewelry_talisman_10', row: 'One class only', against: { Humanoid: 'Rogue: +45 Attack Power' } },
  { id: 18473, name: "Royal Seal of Eldre'Thalas", icon: 'inv_jewelry_talisman_10', row: 'One class only', against: { Demon: 'Hunter: +45 Attack Power' } },
  { id: 18715, name: "Lok'delar, Stave of the Ancient Keepers", icon: 'inv_staff_21', row: 'One class only', against: { Demon: 'Hunter: +45 Attack Power' } },
  { id: 18467, name: "Royal Seal of Eldre'Thalas", icon: 'inv_jewelry_talisman_10', row: 'One class only', against: { Demon: 'Warlock: +18 spell damage, doubled' } },
  { id: 18471, name: "Royal Seal of Eldre'Thalas", icon: 'inv_jewelry_talisman_10', row: 'One class only', against: { Demon: 'Shaman: +18 spell damage, doubled' } },
  { id: 278278, name: 'Libram of the Wild Sky', icon: 'inv_misc_book_02', row: 'One class only', against: { Beast: 'Paladin: Judgement takes 1 sec off the cooldown of Holy Strike' } },
  { id: 278460, name: 'Idol of the Wild Court', icon: 'inv_relics_idolofrejuvenation', row: 'One class only', against: { Beast: 'Druid: Wrath critical strikes make Insect Swarm last 3 sec longer, instead of 1' } },
  { id: 278963, name: 'Totem of Elders', icon: 'inv_relics_totemofrebirth', row: 'One class only', against: { Beast: 'Shaman: Fire Nova makes Flame Shock last 3 sec longer, instead of 1' } },
  { id: 278969, name: 'Idol of Primal Attraction', icon: 'inv_relics_idolofferocity', row: 'One class only', against: { Demon: 'Druid: Shred makes Rake last 3 sec longer, instead of 1' } },
  { id: 278440, name: 'Totem of The Undergrove', icon: 'spell_nature_diseasecleansingtotem', row: 'One class only', against: { Undead: 'Shaman: shocks take 0.5 sec off the cooldown of Stormstrike' } },
  { id: 280879, name: 'Grimstitch Chestpiece', icon: 'inv_robe_leather_raidroguehyjalc60_d_01', row: 'Class sets', against: { Humanoid: 'Rogue: +36 Attack Power' } },
  { id: 280896, name: "Wildstalker's Breastplate", icon: 'inv_chest_mail_raidhunterhyjalc60_d_01', row: 'Class sets', against: { Beast: 'Hunter: +36 Attack Power' } },
  { id: 280902, name: 'Breastplate of Glory', icon: 'inv_chest_plate_raidwarriorhyjalc60_d_01', row: 'Class sets', against: { Humanoid: 'Warrior: +36 Attack Power' } },
  { id: 280928, name: 'Justice Breastplate', icon: 'inv_chest_plate_raidpaladinhyjalc60_d_01', row: 'Class sets', against: { Undead: 'Paladin: +36 Attack Power' } },
  { id: 280955, name: 'Spiritcaller Armor', icon: 'inv_chest_mail_raidshamanhyjalc60_d_01', row: 'Class sets', against: { Elemental: 'Shaman: +36 Attack Power' } },
  { id: 280994, name: 'Grovekeeper Leathers', icon: 'inv_robe_leather_raiddruidhyjalc60_d_01', row: 'Class sets', against: { Demon: 'Druid: +36 Attack Power' } },
  { id: 280450, name: 'Manaflare Robes', icon: 'inv_chest_cloth_raidmagehyjalc60_d_01', row: 'Class sets', against: { Elemental: 'Mage: +21 spell damage' } },
  { id: 280883, name: 'Demonheart Robes', icon: 'inv_chest_cloth_raidwarlockhyjalc60_d_01', row: 'Class sets', against: { Demon: 'Warlock: +21 spell damage' } },
  { id: 280919, name: 'Garb of Conviction', icon: 'inv_robe_cloth_raidpriesthyjalc60_d_01', row: 'Class sets', against: { Undead: 'Priest: +21 spell damage' } },
  { id: 280961, name: 'Spiritcaller Embrace', icon: 'inv_chest_mail_raidshamanhyjalc60_d_01', row: 'Class sets', against: { Elemental: 'Shaman: +21 spell damage' } },
  { id: 281000, name: 'Grovekeeper Vest', icon: 'inv_robe_leather_raiddruidhyjalc60_d_01', row: 'Class sets', against: { Demon: 'Druid: +21 spell damage' } },
  { id: 8708, name: 'Hammer of Expertise', icon: 'inv_hammer_24', row: 'Some of them only', against: { Elemental: 'Chance on hit: 112 Fire damage, tripled against earth and fire elementals', Giant: 'Chance on hit: 112 Fire damage, tripled against mountain giants' } },
  { id: 18388, name: 'Stoneshatter', icon: 'inv_weapon_crossbow_08', row: 'Some of them only', against: { Elemental: 'Chance on hit: 49 Physical damage, tripled against earth elementals and golems' } },
  { id: 13243, name: 'Argent Defender', icon: 'inv_shield_05', row: 'Control and defense', against: { Undead: 'Chance when struck: +18% block for 10 sec, twice as likely' } },
  { id: 4852, name: 'Flash Bomb', icon: 'inv_misc_ammo_bullet_01', row: 'Control and defense', against: { Beast: 'All within 5 yards run away for 10 sec' } },
  { id: 10726, name: 'Gnomish Mind Control Cap', icon: 'inv_helmet_49', row: 'Control and defense', against: { Humanoid: 'Tries to control the mind of one for 20 sec' } },
  { id: 19991, name: 'Devilsaur Eye', icon: 'inv_misc_eye_01', row: 'Control and defense', against: { Beast: 'Hunter: your next attack roots it for 2.5 sec, or 5 sec if it was moving' } },
  { id: 219326, name: 'Seed of Renewal', icon: 'ability_druid_giftoftheearthmother', row: 'Control and defense', against: { Beast: 'Chance on hit: if it dies within 30 sec, a healing flower grows', Dragonkin: 'Chance on hit: if it dies within 30 sec, a healing flower grows', Humanoid: 'Chance on hit: if it dies within 30 sec, a healing flower grows' } },
  { id: 219345, name: 'Infernal Lasso', icon: 'spell_nature_slow', row: 'Control and defense', against: { Beast: 'Roots it for 6 sec, and deals 504 Fire damage over 12 sec', Demon: 'Roots it for 6 sec, and deals 504 Fire damage over 12 sec' } },
  { id: 275347, name: 'Lichbane', icon: 'inv_jewelry_talisman_06', row: 'Control and defense', against: { Undead: 'Stuns one for 6 sec' } },
  { id: 275633, name: 'Foxtail Ward', icon: 'inv_misc_monstertail_02', row: 'Control and defense', against: { Beast: 'All within 10 yards run away for 10 sec' } },
  { id: 276337, name: "Thaelemaches' Talisman", icon: 'inv_jewelry_talisman_09', row: 'Control and defense', against: { Demon: 'All within 15 yards flee for 6 sec' } },
  { id: 284231, name: 'Sayaad Charm', icon: 'spell_shadow_charm', row: 'Control and defense', against: { Humanoid: 'Charms one for up to 15 sec, until it takes damage' } },
];

const NOTES: Record<string, string> = {
  'Class sets': 'The icon is the chest of the set. The bonus needs four pieces.',
  'Some of them only': 'These work on earth elementals, mountain giants or golems, as their text says. We do not know which raid enemies count as one.',
  'Control and defense': 'These add no damage. Raid bosses are usually immune to control, so think of the smaller enemies.',
};

export const countersOf = (type: EnemyType) => COUNTERS.filter((item) => item.against[type]);

const rowsOf = (type: EnemyType, items: readonly Counter[], label: (row: string) => string): ItemList[] => [...new Set(items.map((item) => label(item.row)))].map((row) => {
  const found = items.filter((item) => label(item.row) === row);
  return { label: row, names: found.map((item) => item.name), items: found.map((item) => ({ ...item, effect: item.against[type] })), note: NOTES[row] };
});

/** Everything that helps against a type, with what each item does to it. */
export const counterItems = (type: EnemyType) => rowsOf(type, countersOf(type), (row) => row);

/** The short version for a boss page: what anyone can bring for more damage. */
export const bossItems = (type: EnemyType) => rowsOf(type, countersOf(type).filter(({ row }) => row === 'Weapon enchants' || row.includes(', ')),
  (row) => row.startsWith('Consumables') ? 'Consumables' : row.endsWith('casters') ? 'Casters' : 'Attackers');

const typePage = (type: EnemyType) => 'items/enemy-' + slug(type);
const RULE = projectSource('src/reference/enemies.ts');
const npcSource = (id: number): Source => ({ name: 'Wowhead', url: 'https://www.wowhead.com/forever/npc=' + id });
/** Lists the same bonuses with simulated DPS. Its lists showed us what Wowhead's search had missed. */
const gearSource = (type: EnemyType): Source => ({ name: 'Classic WoW Forever',
  url: 'https://classicwowforever.com/bis-list/boss-types/' + (type === 'Giant' ? '' : slug(type) + '/') });

/** One row for each type of enemy in a boss fight, with who is of that type. */
export const enemyRules = (key: BossKey): Rule[] => typesOf(key).map((type) => ({
  id: 'enemy-' + slug(type), title: type,
  text: namesOf(key, type).join(', ') + '. [Everything against ' + type + '](' + typePage(type) + ')',
  sources: [RULE, npcSource(ENEMIES[key].find((enemy) => enemy[2] === type)![0])],
}));

const ICONS: Record<EnemyType, string> = {
  Beast: 'ability_hunter_beasttaming', Demon: 'spell_shadow_summonfelhunter', Dragonkin: 'inv_misc_head_dragon_01',
  Elemental: 'spell_fire_elemental_totem', Giant: 'ability_golemstormbolt', Humanoid: 'spell_holy_prayerofhealing', Undead: 'spell_shadow_raisedead',
};

const typeEntry = (type: EnemyType): ReferenceEntry => {
  const rooms = ROOMS.filter((room) => typesOf(room.key).includes(type));
  const links: PageLink[] = rooms.map((room) => {
    const others = namesOf(room.key, type).filter((name) => name !== room.name);
    const boss = others.length < namesOf(room.key, type).length;
    return { label: room.name, path: 'bosses/' + room.key, src: bossPortrait(room), note: [...(boss ? ['The boss'] : []), ...others].join(', ') };
  });
  if (type === 'Undead') links.push({ label: 'Stratholme and Scholomance', icon: ICONS.Undead, note: 'Most enemies there' });
  return {
    id: 'enemy-' + slug(type), title: 'Against ' + type, icon: ICONS[type], group: 'Enemy types',
    subtitle: rooms.length + (rooms.length === 1 ? ' boss fight' : ' boss fights') + ' · ' + countersOf(type).length + ' items',
    rules: [
      { id: 'counters', title: 'What helps against them', sources: [RULE, gearSource(type)],
        text: countersOf(type).map((item) => item.name + ': ' + item.against[type]).join('; ') + '.', items: counterItems(type) },
      { id: 'where', title: 'Where you meet them', sources: [RULE, npcSource(ENEMIES[rooms[0]!.key].find((enemy) => enemy[2] === type)![0])],
        text: links.map(({ label, path, note }) => (path ? '[' + label + '](' + path + ')' : label) + ' (' + note + ')').join('; ') + '.', links },
    ],
  };
};

export const ENEMY_REFERENCE: readonly ReferenceEntry[] = [
  {
    id: 'enemy-types', title: 'Enemy types by boss', subtitle: 'Which items do more in which fight', icon: 'ability_hunter_snipershot', group: 'Enemy types',
    rules: [
      { id: 'reading', title: 'How to use this', sources: [RULE],
        text: 'Every enemy has a type, such as Dragonkin or Undead. Some potions, oils, weapons and trinkets do more against one type and nothing extra against the rest. Pick a type below to see its items. An item listed here is not always better than your usual one. [Preparation](items/enemy-potions) checks the potions.' },
      ...ROOMS.map((room): Rule => ({
        id: 'boss-' + room.key, title: room.name, sources: [RULE, npcSource(ENEMIES[room.key][0]![0])],
        text: typesOf(room.key).map((type) => '[' + type + '](' + typePage(type) + ')').join(', ') + '. [Open the boss](bosses/' + room.key + ')',
      })),
    ],
  },
  ...ENEMY_TYPES.map(typeEntry),
];
