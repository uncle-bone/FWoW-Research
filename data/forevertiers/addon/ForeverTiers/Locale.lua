local _, ns = ...

local L = {
	title = "Forever Tiers",
	tab_pre = "Pre-BiS",
	tab_bis = "BiS",
	tab_cons = "Consumables",
	build = "Build",
	other_classes = "Other classes",
	equipped = "Equipped",
	in_bags = "In bags",
	missing = "Missing",
	swap = "upgrade",
	alts = "Alternatives (vs. this item):",
	no_alts = "No tested alternative for this slot.",
	n_alts = "%d alternatives",
	n_alt1 = "1 alternative",
	level = "Lv %d",
	quest_level = "quest lv %d",
	from_level = "Obtainable from level %d",
	from_level_q = "Quest level %d (it opens a few levels earlier)",
	no_level = "No level requirement known",
	go = "Take me there",
	go_hint = "Click: point the way. Right-click: details only.",
	went_guide = "%s: guide opened in Polestar.",
	went_raid = "%s: Polestar guides you to %s.",
	went_point = "%s: marked %s on the map.",
	went_none = "%s: no route known. Source: %s",
	went_owned = "%s: you already have it.",
	went_tabs = "Polestar already has all its guide tabs open: close one and click again.",
	unknown_src = "unknown",
	note_pre = "Best gear without raid items.",
	note_raid = "Best gear with the items of %s (before: %s).",
	note_bis = "Best possible gear (before: %s).",
	note_cons = "Consumables the sim uses for this build.",
	tank_note = "Tanks: picked by the lowest damage taken (threat not counted).",
	footer = "WoWSims %s · %s · forevertiers.github.io",
	have = "%d of %d equipped",
	trash = "Trash",
	quest = "Quest",
	craft = "Crafted",
	rep = "Reputation",
	pvp = "PvP (honor or rank reward)",
	world_drop = "World drop",
	only_alliance = "Alliance only",
	only_horde = "Horde only",
	tt_pre = "pre-BiS",
	tt_raid = "best in %s",
	tt_gain = "%s %s in %s",
	tt_bis = "BiS",
	tt_cons = "consumable",
	hint = "Pick your build at the top of the window and click an item to be guided to it. /ftiers opens it.",
	help = "/ftiers: open or close the window. /ftiers minimap: hide or show the minimap button.",
	mm_hint = "Click: open. Right-click: change build. Drag: move.",
	cons = {
		flaskId = "Flask", elixirIds = "Elixirs", foodId = "Food", resourcePotId = "Mana / rage potion",
		offensivePotId = "Offensive potion", defensivePotId = "Defensive potion", conjuredId = "Rune / stone",
		mhImbueId = "Main hand", mhWeaponImbueId = "Main hand", ohImbueId = "Off hand", ohWeaponImbueId = "Off hand",
		swapMhImbueId = "Swap weapon", explosiveId = "Explosive", extraIds = "Other buffs",
	},
	slots = {
		"Head", "Neck", "Shoulders", "Back", "Chest", "Wrists", "Hands", "Waist", "Legs", "Feet",
		"Ring", "Ring", "Trinket", "Trinket", "Main hand", "Off hand", "Ranged / relic",
	},
	metric = { dps = "DPS", healer = "HPS", tank = "DTPS" },
	stats_button = "Stats",
	stats_hint = "Every stat your character has with the gear set of this tab.",
	stats_title = "Stats with: %s",
	col_solo = "No buffs",
	col_raid = "In raid",
	stats_note = "No buffs: gear, enchants and talents of the simmed build. In raid: with raid buffs and consumables. Your race, talents and enchants change these numbers. Source: WoWSims.",
	stats_none = "The stats of this set are not worked out yet. Update the addon later.",
	stat_groups = { attributes = "Attributes", melee = "Melee", ranged = "Ranged", spell = "Spell", defense = "Defense", resist = "Resistances" },
	stats = {
		hp = "Health", mana = "Mana", hp5 = "Health per 5 s", str = "Strength", agi = "Agility", sta = "Stamina",
		int = "Intellect", spi = "Spirit", ap = "Attack power", mHit = "Hit", mCrit = "Critical", mHaste = "Haste",
		ohHit = "Off-hand hit", ohCrit = "Off-hand critical", exp = "Expertise", arp = "Armor penetration",
		rap = "Ranged attack power", rHit = "Hit", rCrit = "Critical", rHaste = "Haste", sp = "Spell damage",
		heal = "Healing", arcane = "Arcane damage", fire = "Fire damage", frost = "Frost damage", holy = "Holy damage",
		nature = "Nature damage", shadow = "Shadow damage", sHit = "Spell hit", sCrit = "Spell critical",
		sHaste = "Spell haste", pierce = "Spell piercing", mp5 = "Mana per 5 s", armor = "Armor", def = "Defense",
		dodge = "Dodge", parry = "Parry", block = "Block", blockValue = "Block value", rArcane = "Arcane", rFire = "Fire",
		rFrost = "Frost", rNature = "Nature", rShadow = "Shadow",
	},
	races = { WindshaperSkyborne = "Windshaper Skyborne", NightElf = "Night Elf" },
}

if GetLocale() == "ptBR" then
	L.tab_pre = "Pré-BiS"
	L.tab_cons = "Consumíveis"
	L.build = "Build"
	L.other_classes = "Outras classes"
	L.equipped = "Equipado"
	L.in_bags = "Na bolsa"
	L.missing = "Falta"
	L.swap = "troca"
	L.alts = "Alternativas (em relação a este item):"
	L.no_alts = "Nenhuma alternativa testada para este slot."
	L.n_alts = "%d alternativas"
	L.n_alt1 = "1 alternativa"
	L.level = "Nv %d"
	L.quest_level = "missão nv %d"
	L.from_level = "Dá para obter a partir do nível %d"
	L.from_level_q = "Missão de nível %d (libera alguns níveis antes)"
	L.no_level = "Sem nível mínimo conhecido"
	L.go = "Me leva até lá"
	L.go_hint = "Clique: aponta o caminho. Botão direito: só os detalhes."
	L.went_guide = "%s: guia aberto no Polestar."
	L.went_raid = "%s: o Polestar guia você até %s."
	L.went_point = "%s: marquei %s no mapa."
	L.went_none = "%s: não conheço o caminho. Origem: %s"
	L.went_owned = "%s: você já tem."
	L.went_tabs = "O Polestar já está com todas as abas de guia abertas: feche uma e clique de novo."
	L.unknown_src = "desconhecida"
	L.note_pre = "O melhor equipamento sem itens de raide."
	L.note_raid = "O melhor equipamento com os itens de %s (antes: %s)."
	L.note_bis = "O melhor equipamento possível (antes: %s)."
	L.note_cons = "Os consumíveis que o simulador usa nesta build."
	L.tank_note = "Tanques: escolhido pelo menor dano recebido (sem contar ameaça)."
	L.have = "%d de %d equipados"
	L.stats_button = "Status"
	L.stats_hint = "Todos os status do seu personagem com o set desta aba."
	L.stats_title = "Status com: %s"
	L.col_solo = "Sem buffs"
	L.col_raid = "Em raide"
	L.stats_note = "Sem buffs: equipamento, encantamentos e talentos da build simulada. Em raide: com buffs de raide e consumíveis. Sua raça, talentos e encantamentos mudam estes números. Fonte: WoWSims."
	L.stats_none = "Os status deste set ainda não foram calculados. Atualize o addon mais tarde."
	L.stat_groups = { attributes = "Atributos", melee = "Corpo a corpo", ranged = "À distância", spell = "Magia", defense = "Defesa", resist = "Resistências" }
	L.stats = {
		hp = "Vida", mana = "Mana", hp5 = "Vida a cada 5 s", str = "Força", agi = "Agilidade", sta = "Vigor",
		int = "Intelecto", spi = "Espírito", ap = "Poder de ataque", mHit = "Acerto", mCrit = "Crítico", mHaste = "Aceleração",
		ohHit = "Acerto (mão sec.)", ohCrit = "Crítico (mão sec.)", exp = "Aptidão", arp = "Penetração de armadura",
		rap = "Poder de ataque à dist.", rHit = "Acerto", rCrit = "Crítico", rHaste = "Aceleração", sp = "Dano mágico",
		heal = "Cura", arcane = "Dano arcano", fire = "Dano de fogo", frost = "Dano de gelo", holy = "Dano sagrado",
		nature = "Dano de natureza", shadow = "Dano de sombra", sHit = "Acerto mágico", sCrit = "Crítico mágico",
		sHaste = "Aceleração mágica", pierce = "Penetração mágica", mp5 = "Mana a cada 5 s", armor = "Armadura", def = "Defesa",
		dodge = "Esquiva", parry = "Aparo", block = "Bloqueio", blockValue = "Valor de bloqueio", rArcane = "Arcano",
		rFire = "Fogo", rFrost = "Gelo", rNature = "Natureza", rShadow = "Sombra",
	}
	L.races = {
		Human = "Humano", Dwarf = "Anão", Gnome = "Gnomo", NightElf = "Elfo Noturno", Orc = "Orc", Troll = "Troll",
		Tauren = "Tauren", Undead = "Morto-vivo", WindshaperSkyborne = "Windshaper Skyborne",
	}
	L.trash = "Trash"
	L.quest = "Missão"
	L.craft = "Profissão"
	L.rep = "Reputação"
	L.pvp = "PvP (recompensa de honra ou patente)"
	L.world_drop = "Drop aleatório pelo mundo"
	L.only_alliance = "Só Aliança"
	L.only_horde = "Só Horda"
	L.tt_pre = "pré-BiS"
	L.tt_raid = "melhor em %s"
	L.tt_gain = "%s %s em %s"
	L.tt_cons = "consumível"
	L.hint = "Escolha sua build no topo da janela e clique num item para ser guiado até ele. /ftiers abre a janela."
	L.help = "/ftiers: abre ou fecha a janela. /ftiers minimap: esconde ou mostra o botão do minimapa."
	L.mm_hint = "Clique: abre. Botão direito: troca a build. Arraste: move."
	L.cons = {
		flaskId = "Frasco", elixirIds = "Elixires", foodId = "Comida", resourcePotId = "Poção de mana / fúria",
		offensivePotId = "Poção ofensiva", defensivePotId = "Poção defensiva", conjuredId = "Runa / pedra",
		mhImbueId = "Mão principal", mhWeaponImbueId = "Mão principal", ohImbueId = "Mão secundária",
		ohWeaponImbueId = "Mão secundária", swapMhImbueId = "Arma de troca", explosiveId = "Explosivo",
		extraIds = "Outros buffs",
	}
	L.slots = {
		"Cabeça", "Pescoço", "Ombros", "Costas", "Peito", "Pulsos", "Mãos", "Cintura", "Pernas", "Pés",
		"Anel", "Anel", "Berloque", "Berloque", "Mão principal", "Mão secundária", "À distância / relíquia",
	}
end

ns.L = L
