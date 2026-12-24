/* Spec metadata, tiers and summaries.
 * Tier placements mirror Wowhead's WoW: Forever PvE tier lists (DPS list changelog: 2026-12-09; healer list: Resto Druid to S after the raid release).
 * Summaries are our own short write-ups of the reasoning, not copied text. */
window.FT_META = {
  updated: '2026-12-13', // only the fallback: the site shows the date of the newest data (siteUpdated in app.js)
  phase: 1,
  sources: {
    dps: 'https://www.wowhead.com/forever/guide/classes/tier-lists/dps-pve-rankings',
    tank: 'https://www.wowhead.com/forever/guide/classes/tier-lists/tank-pve-rankings',
    healer: 'https://www.wowhead.com/forever/guide/classes/tier-lists/healer-pve-rankings'
  }
};

window.FT_CLASSES = {
  warrior: { color: '#C69B6D', icon: 'classicon_warrior', name: { en: 'Warrior', pt: 'Guerreiro' } },
  paladin: { color: '#F48CBA', icon: 'classicon_paladin', name: { en: 'Paladin', pt: 'Paladino' } },
  hunter: { color: '#AAD372', icon: 'classicon_hunter', name: { en: 'Hunter', pt: 'Caçador' } },
  rogue: { color: '#FFF468', icon: 'classicon_rogue', name: { en: 'Rogue', pt: 'Ladino' } },
  priest: { color: '#FFFFFF', icon: 'classicon_priest', name: { en: 'Priest', pt: 'Sacerdote' } },
  shaman: { color: '#0070DD', icon: 'classicon_shaman', name: { en: 'Shaman', pt: 'Xamã' } },
  mage: { color: '#3FC7EB', icon: 'classicon_mage', name: { en: 'Mage', pt: 'Mago' } },
  warlock: { color: '#8788EE', icon: 'classicon_warlock', name: { en: 'Warlock', pt: 'Bruxo' } },
  druid: { color: '#FF7C0A', icon: 'classicon_druid', name: { en: 'Druid', pt: 'Druida' } }
};

window.FT_SPECS = [
  // ---------- DPS ----------
  { id: 'rogue-subtlety', cls: 'rogue', role: 'dps', tier: 'S', icon: 'ability_stealth',
    name: { en: 'Subtlety', pt: 'Subterfúgio' },
    why: {
      en: 'The strongest single-target damage in the game right now. Garrote and Rupture stay up almost permanently and feed the new Death Mark talent, and Boot Knife makes Shank a dependable combo-point builder even on low gear. The catch: almost no AoE outside trinkets and consumables.',
      pt: 'O maior dano em alvo único do jogo hoje. Garrote e Ruptura ficam ativos quase o tempo todo e alimentam o novo talento Death Mark, e Boot Knife deixa o Shank um gerador de pontos de combo confiável mesmo com equipamento fraco. O ponto fraco: quase nenhum dano em área fora de berloques e consumíveis.'
    } },
  { id: 'shaman-enhancement', cls: 'shaman', role: 'dps', tier: 'S', icon: 'spell_nature_lightningshield',
    name: { en: 'Enhancement', pt: 'Aperfeiçoamento' },
    why: {
      en: 'Strong single-target damage that cleaves for free: Magma Totem and Fire Nova are already part of the single-target rotation. Add Windfury and Strength of Earth totems, and raids that want two Shamans will happily make one of them Enhancement.',
      pt: 'Dano forte em alvo único que já vem com dano em área de graça: Totem de Magma e Nova de Fogo fazem parte da rotação normal. Somando os totens de Fúria dos Ventos e Força da Terra, raides que querem dois Xamãs escolhem um Aperfeiçoamento sem pensar.'
    } },
  { id: 'hunter-survival', cls: 'hunter', role: 'dps', tier: 'S', icon: 'ability_hunter_swiftstrike',
    name: { en: 'Survival', pt: 'Sobrevivência' },
    why: {
      en: 'Very high single-target throughput, and the only Hunter spec that can melee-weave without running out of mana. Pure melee Survival does not reach S-tier numbers. Lone Wolf is the default, so pet buffs are given up for personal damage; a Survival/MM hybrid can still bring Trueshot Aura.',
      pt: 'Dano em alvo único muito alto, e a única spec de Caçador que consegue intercalar ataques corpo a corpo sem ficar sem mana. Jogar só corpo a corpo não chega ao nível S. Lobo Solitário é o padrão, então o buff do pet é trocado por dano pessoal; um híbrido Sobrevivência/Precisão ainda leva Aura de Tiro Certeiro.'
    } },
  { id: 'rogue-assassination', cls: 'rogue', role: 'dps', tier: 'A', icon: 'ability_rogue_eviscerate',
    name: { en: 'Assassination', pt: 'Assassinato' },
    why: {
      en: 'A little behind Subtlety on single target, but with a lower skill ceiling, so it is easier to hit high numbers. No AoE or cleave beyond trinkets, potions and tinkers, and it leans heavily on poison damage.',
      pt: 'Um pouco atrás de Subterfúgio em alvo único, mas com teto de habilidade menor, então é mais fácil tirar números altos. Não tem dano em área além de berloques, poções e engenhocas, e depende muito do dano de venenos.'
    } },
  { id: 'druid-feral-dps', cls: 'druid', role: 'dps', tier: 'A', icon: 'ability_druid_catform',
    name: { en: 'Feral (Cat)', pt: 'Feral (Gato)' },
    why: {
      en: 'Some of the best single-target damage plus the mandatory Leader of the Pack, with Innervate and Rebirth as situational utility. No real cleave or AoE, and Feral tanks already bring the same aura. Mana can get tight without a Paladin\'s Seal of Wisdom in the group.',
      pt: 'Um dos melhores danos em alvo único, mais o obrigatório Líder da Matilha, com Inervar e Renascimento de utilidade. Não tem dano em área de verdade, e Druidas tanques já levam a mesma aura. A mana aperta sem o Selo da Sabedoria de um Paladino no grupo.'
    } },
  { id: 'rogue-combat', cls: 'rogue', role: 'dps', tier: 'A', icon: 'ability_backstab',
    name: { en: 'Combat', pt: 'Combate' },
    why: {
      en: 'Slightly behind the other Rogue specs on a single target, but the moment a second target appears, Blade Flurry with Adrenaline Rush makes it the best Rogue by a clear margin. Utility is mostly Kick, stuns, Sap and Blind.',
      pt: 'Um pouco atrás dos outros Ladinos em alvo único, mas basta aparecer um segundo alvo para Lâminas Dançantes com Adrenalina o deixarem bem à frente. A utilidade é basicamente Chute, atordoamentos, Aturdir e Cegar.'
    } },
  { id: 'paladin-retribution', cls: 'paladin', role: 'dps', tier: 'A', icon: 'spell_holy_auraoflight',
    name: { en: 'Retribution', pt: 'Retribuição' },
    why: {
      en: 'High damage plus a lot of raid value: Seals of Wisdom and the Crusader, Blessings of Wisdom, Kings and Might. It can also soak with Divine Shield or Blessing of Protection, and with few magic dispels in Forever its spare globals are worth more. The easiest Paladin spec to fit into a roster.',
      pt: 'Dano alto e muito valor para a raide: Selos da Sabedoria e do Cruzado, Bênçãos da Sabedoria, dos Reis e do Poder. Também absorve mecânicas com Escudo Divino ou Bênção de Proteção, e como o Forever tem poucas dissipações mágicas, as ações livres da rotação valem mais. A spec de Paladino mais fácil de encaixar na raide.'
    } },
  { id: 'warrior-fury', cls: 'warrior', role: 'dps', tier: 'A', icon: 'ability_warrior_innerrage',
    name: { en: 'Fury', pt: 'Fúria' },
    why: {
      en: 'Competitive single-target damage, the best cleave in the game and strong utility. Recklessness is still on a 30-minute cooldown, but Fury holds up without it and spikes on short kills. Sunder Armor stacking and Challenging Shout add raid value.',
      pt: 'Dano em alvo único competitivo, o melhor dano em área próxima do jogo e boa utilidade. Imprudência ainda tem recarga de 30 minutos, mas o Fúria se sustenta sem ela e explode em lutas curtas. Empilhar Fender Armadura e o Brado Desafiador agregam à raide.'
    } },
  { id: 'warlock-affliction', cls: 'warlock', role: 'dps', tier: 'A', icon: 'spell_shadow_deathcoil',
    name: { en: 'Affliction', pt: 'Suplício' },
    why: {
      en: 'Spreads damage-over-time effects across several targets, which makes it excellent on council-style fights. Solid single-target, cleave and AoE, and brings Curse of the Elements and Curse of Recklessness.',
      pt: 'Espalha dano periódico em vários alvos, o que o torna excelente em lutas de conselho. Alvo único, área próxima e área sólidos, e leva Maldição dos Elementos e Maldição da Imprudência.'
    } },
  { id: 'hunter-marksmanship', cls: 'hunter', role: 'dps', tier: 'A', icon: 'ability_marksmanship',
    name: { en: 'Marksmanship', pt: 'Precisão' },
    why: {
      en: 'High single-target and cleave damage played as a stationary "turret" with no melee weaving, which makes it a much safer pick than Survival. Brings Trueshot Aura; Lone Wolf means no pet buffs.',
      pt: 'Dano alto em alvo único e em área próxima jogando parado como "torreta", sem intercalar corpo a corpo, o que deixa a spec bem mais segura que Sobrevivência. Leva Aura de Tiro Certeiro; com Lobo Solitário, sem buff de pet.'
    } },
  { id: 'mage-fire', cls: 'mage', role: 'dps', tier: 'A', icon: 'spell_fire_firebolt02',
    name: { en: 'Fire', pt: 'Fogo' },
    why: {
      en: 'Great single-target and AoE potential, but it loses a lot when targets swap often because Improved Scorch must be maintained, and it needs gear and buffs to get Heating Up going. Long Fireball casts make it fairly immobile; Blink helps. Utility is Arcane Intellect.',
      pt: 'Grande potencial em alvo único e em área, mas perde muito com troca frequente de alvo, porque precisa manter Chamuscar Aprimorado, e depende de equipamento e buffs para o Heating Up engrenar. Bolas de Fogo longas o deixam pouco móvel; Lampejo ajuda. Utilidade: Intelecto Arcano.'
    } },
  { id: 'warlock-demonology', cls: 'warlock', role: 'dps', tier: 'A', icon: 'spell_shadow_metamorphosis',
    name: { en: 'Demonology', pt: 'Demonologia' },
    why: {
      en: 'Competitive single target and excellent cleave and AoE. The Shadow Brand build currently edges out the Fire Brand / Searing Pain build. Brings Curse of the Elements, Soulstone and Healthstones.',
      pt: 'Alvo único competitivo e dano em área excelente. A build Shadow Brand está um pouco à frente da Fire Brand com Dor Lancinante. Leva Maldição dos Elementos, Pedra da Alma e Pedras de Vida.'
    } },
  { id: 'mage-arcane', cls: 'mage', role: 'dps', tier: 'A', icon: 'spell_holy_magicalsentry',
    name: { en: 'Arcane', pt: 'Arcano' },
    why: {
      en: 'The best burst of any Mage spec thanks to Arcane Power, and still competitive on long fights. Uses Heating Up like Fire but does not need Improved Scorch, so target swaps hurt less. You bring it for damage, not for extra utility.',
      pt: 'O melhor dano explosivo entre os Magos graças a Poder Arcano, e ainda competitivo em lutas longas. Usa Heating Up como o Fogo, mas não precisa de Chamuscar Aprimorado, então trocar de alvo pesa menos. Você o leva pelo dano, não por utilidade extra.'
    } },
  { id: 'hunter-beast-mastery', cls: 'hunter', role: 'dps', tier: 'B', icon: 'ability_hunter_beasttaming',
    name: { en: 'Beast Mastery', pt: 'Domínio das Feras' },
    why: {
      en: 'High single-target and cleave damage, and the only Hunter spec that actually brings its pet and its buff. Very mobile, so it handles mechanics that cost other specs a lot of damage.',
      pt: 'Dano alto em alvo único e em área próxima, e a única spec de Caçador que realmente leva o pet e o buff dele. Muito móvel, então lida com mecânicas que custam muito dano para outras specs.'
    } },
  { id: 'warrior-arms', cls: 'warrior', role: 'dps', tier: 'B', icon: 'ability_warrior_savageblow',
    name: { en: 'Arms', pt: 'Armas' },
    why: {
      en: 'Does what Fury does, a bit worse: roughly 6–10% less damage, and less sustained cleave even with Sweeping Strikes. Mortal Strike, Sunder Armor, Battle Shout and Demoralizing Shout keep it useful.',
      pt: 'Faz o mesmo que o Fúria, um pouco pior: cerca de 6–10% menos dano e menos dano em área sustentado, mesmo com Golpes Amplos. Golpe Mortal, Fender Armadura, Brado de Batalha e Brado Desmoralizante o mantêm útil.'
    } },
  { id: 'warlock-destruction', cls: 'warlock', role: 'dps', tier: 'B', icon: 'spell_shadow_rainoffire',
    name: { en: 'Destruction', pt: 'Destruição' },
    why: {
      en: 'Competitive in single target, cleave (multi-dotting and Bane of Havoc) and AoE (Shadow and Flame), but currently behind the other two Warlock specs. Faster burst than Affliction and no pet dependency like Demonology.',
      pt: 'Competitivo em alvo único, área próxima (vários DoTs e Bane of Havoc) e área (Sombra e Chama), mas hoje atrás dos outros dois Bruxos. Dano explosivo mais rápido que Suplício e sem depender de pet como Demonologia.'
    } },
  { id: 'druid-balance', cls: 'druid', role: 'dps', tier: 'B', icon: 'spell_nature_starfall',
    name: { en: 'Balance', pt: 'Equilíbrio' },
    why: {
      en: 'Solid damage with good cleave from Moonfire and Insect Swarm and heavy AoE from the buffed Hurricane, but it cannot move while building Eclipse for long Starfire casts. Brings the 2% hit reduction debuff on top of normal Druid utility.',
      pt: 'Dano sólido, bom em área próxima com Fogo Lunar e Enxame de Insetos e forte em área com o Furacão melhorado, mas não pode se mover enquanto acumula Eclipse para os Fogos Estelares longos. Leva o debuff de -2% de acerto além da utilidade normal de Druida.'
    } },
  { id: 'priest-shadow', cls: 'priest', role: 'dps', tier: 'B', icon: 'spell_shadow_shadowwordpain',
    name: { en: 'Shadow', pt: 'Sombra' },
    why: {
      en: 'Solid single target but weak cleave beyond spreading Shadow Word: Pain. Its main selling point is support: Vampiric Embrace healing for the party and Dark Inspiration\'s permanent party Spirit buff.',
      pt: 'Alvo único sólido, mas pouco dano em área além de espalhar Palavra Sombria: Dor. O grande atrativo é o suporte: a cura de Abraço Vampírico para o grupo e o buff permanente de Espírito do Dark Inspiration.'
    } },
  { id: 'shaman-elemental', cls: 'shaman', role: 'dps', tier: 'B', icon: 'spell_nature_lightning',
    name: { en: 'Elemental', pt: 'Elemental' },
    why: {
      en: 'Lots of utility, but Enhancement brings the same totems with more damage and Restoration is very strong, which squeezes Elemental. Call of Thunder now halves mana costs. Weak single target, competitive cleave and AoE.',
      pt: 'Muita utilidade, mas o Aperfeiçoamento leva os mesmos totens com mais dano e o Restauração está muito forte, o que aperta o Elemental. Chamado do Trovão agora corta o custo de mana pela metade. Fraco em alvo único, competitivo em área.'
    } },
  { id: 'mage-frost', cls: 'mage', role: 'dps', tier: 'C', icon: 'spell_frost_frostbolt02',
    name: { en: 'Frost', pt: 'Gélido' },
    why: {
      en: 'The weakest Mage spec for raid damage, since much of its kit is built for PvP. That also gives it more PvE utility: Ice Block, Cold Snap, Ice Barrier, slows, and AoE through Improved Cone of Cold.',
      pt: 'A spec de Mago mais fraca em dano de raide, porque boa parte do kit é pensada para PvP. Isso também dá mais utilidade em PvE: Bloco de Gelo, Pique de Frio, Barreira de Gelo, lentidões e dano em área com Cone de Frio Aprimorado.'
    } },

  // ---------- TANKS ----------
  { id: 'druid-feral-tank', cls: 'druid', role: 'tank', tier: 'S', icon: 'ability_racial_bearform',
    name: { en: 'Feral (Bear)', pt: 'Feral (Urso)' },
    why: {
      en: 'Wowhead\'s top tank for Forever. Bear form brings a huge armor and health pool, works as main tank or off-tank, and the Druid still adds Leader of the Pack, Innervate and Rebirth to the raid.',
      pt: 'O tanque número 1 do Wowhead para o Forever. A forma de urso dá muita armadura e vida, funciona como tanque principal ou secundário, e o Druida ainda leva Líder da Matilha, Inervar e Renascimento para a raide.'
    } },
  { id: 'warrior-protection', cls: 'warrior', role: 'tank', tier: 'A', icon: 'ability_warrior_defensivestance',
    name: { en: 'Protection', pt: 'Proteção' },
    why: {
      en: 'The classic tank: Shield Wall and Last Stand as emergency buttons, Sunder Armor stacking for the raid and strong threat on single targets. Ranked just below Feral.',
      pt: 'O tanque clássico: Parede de Escudos e Última Resistência como botões de emergência, Fender Armadura para a raide e ameaça forte em alvo único. Logo abaixo do Feral.'
    } },
  { id: 'paladin-protection', cls: 'paladin', role: 'tank', tier: 'A', icon: 'spell_holy_devotionaura',
    name: { en: 'Protection', pt: 'Proteção' },
    why: {
      en: 'Strong AoE threat with Consecration and a full set of Paladin blessings and auras. Tied with Protection Warrior in A-tier.',
      pt: 'Ameaça em área forte com Consagração e todo o pacote de bênçãos e auras de Paladino. Empatado com o Guerreiro Proteção no tier A.'
    } },

  // ---------- HEALERS ----------
  { id: 'druid-restoration', cls: 'druid', role: 'healer', tier: 'S', icon: 'spell_nature_healingtouch',
    name: { en: 'Restoration', pt: 'Restauração' },
    why: {
      en: 'Moved up to S by Wowhead after the raid release: its healing over time keeps several targets topped up while moving, which pays off on raid fights, and it brings Innervate and Rebirth.',
      pt: 'Subiu para S no Wowhead depois do lançamento da raide: a cura periódica mantém vários alvos cheios enquanto se movimenta, o que rende muito nas lutas de raide, e ainda leva Inervar e Renascimento.'
    } },
  { id: 'priest-holy', cls: 'priest', role: 'healer', tier: 'S', icon: 'spell_holy_guardianspirit',
    name: { en: 'Holy', pt: 'Sagrado' },
    why: {
      en: 'One of Wowhead\'s two S-tier healers for Forever: the most complete toolkit, with strong group healing through Prayer of Healing and solid tank healing, plus Power Word: Fortitude for the raid.',
      pt: 'Um dos dois curadores S do Wowhead para o Forever: o kit mais completo, com cura em grupo forte via Prece de Cura e boa cura no tanque, além de Palavra de Poder: Fortitude para a raide.'
    } },
  { id: 'shaman-restoration', cls: 'shaman', role: 'healer', tier: 'A', icon: 'spell_nature_magicimmunity',
    name: { en: 'Restoration', pt: 'Restauração' },
    why: {
      en: 'Chain Heal makes it one of the best group healers, and every Shaman brings totems that raid groups want. Restoration is strong enough that it pushes Elemental out of many rosters.',
      pt: 'Cura em Cadeia o torna um dos melhores curadores em grupo, e todo Xamã leva totens que a raide quer. Está tão forte que tira o Elemental de muitas raides.'
    } },
  { id: 'priest-discipline', cls: 'priest', role: 'healer', tier: 'B', icon: 'spell_holy_powerwordshield',
    name: { en: 'Discipline', pt: 'Disciplina' },
    why: {
      en: 'Built around absorbs and damage prevention with Power Word: Shield. Valuable on heavy-damage moments, but behind Holy in raw healing.',
      pt: 'Focado em absorção e prevenção de dano com Palavra de Poder: Escudo. Valioso em picos de dano, mas atrás do Sagrado em cura bruta.'
    } },
  { id: 'paladin-holy', cls: 'paladin', role: 'healer', tier: 'C', icon: 'spell_holy_holybolt',
    name: { en: 'Holy', pt: 'Sagrado' },
    why: {
      en: 'Efficient single-target healer that brings blessings and auras, but lacks the group healing of the other healers, so it ranks last for now.',
      pt: 'Curador eficiente em alvo único que leva bênçãos e auras, mas não tem a cura em grupo dos outros curadores, por isso fica em último por enquanto.'
    } },

  // Experimental builds: shown in the tiers with a flask badge; sim numbers appear once WoWSims supports them.
  { id: 'shaman-tank', cls: 'shaman', role: 'tank', tier: 'C', exp: true, icon: 'spell_nature_stoneskintotem',
    name: { en: 'Tank (Enhancement)', pt: 'Tanque (Aprimoramento)' },
    why: {
      en: 'A community build: Enhancement with a shield, tanking small groups. It is not an official tank spec and has no taunt, so for now it is a small-group option, not a raid tank. The community sim does not support it yet, so there are no numbers.',
      pt: 'Build da comunidade: Aprimoramento com escudo, tancando grupos pequenos. Não é uma spec oficial de tanque e não tem provocar, então por enquanto é opção para grupo pequeno, não para raide. O simulador da comunidade ainda não suporta, por isso ainda não há números.'
    } }
];
