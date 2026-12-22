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
	also = "Also an upgrade:",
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
	tt_pre = "pre-BiS",
	tt_raid = "best in %s",
	tt_gain = "%s %s in %s",
	tt_bis = "BiS",
	tt_cons = "consumable",
	hint = "Pick your build at the top of the window. /ftiers opens it.",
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
	L.also = "Também melhora:"
	L.note_pre = "O melhor equipamento sem itens de raide."
	L.note_raid = "O melhor equipamento com os itens de %s (antes: %s)."
	L.note_bis = "O melhor equipamento possível (antes: %s)."
	L.note_cons = "Os consumíveis que o simulador usa nesta build."
	L.tank_note = "Tanques: escolhido pelo menor dano recebido (sem contar ameaça)."
	L.have = "%d de %d equipados"
	L.trash = "Trash"
	L.quest = "Missão"
	L.craft = "Profissão"
	L.rep = "Reputação"
	L.tt_pre = "pré-BiS"
	L.tt_raid = "melhor em %s"
	L.tt_gain = "%s %s em %s"
	L.tt_cons = "consumível"
	L.hint = "Escolha sua build no topo da janela. /ftiers abre a janela."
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
