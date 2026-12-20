--!strict
-- Deproved 1K Minecraft PvP Configuration
-- Defines all 15 PvP items, default hotbar (matching Sword.webp), offhand, backpack, and armor.

export type ItemDef = {
	id: string,
	name: string,
	category: string, -- "Sword" | "Axe" | "Tool" | "Bow" | "Pearl" | "Potion" | "Food" | "Shield" | "Totem" | "Bucket" | "Ammo"
	damage: number,
	cooldown: number,
	knockback: number,
	reach: number,
	meshName: string?,
	iconKey: string,
	maxStack: number,
	desc: string,
}

export type SlotEntry = {
	id: string,
	count: number,
}

local PvPConfig = {}

PvPConfig.MAX_HEALTH = 20 -- 10 full Minecraft hearts
PvPConfig.MAX_ABSORPTION = 16 -- up to 8 golden hearts
PvPConfig.MAX_FOOD = 20 -- 10 full drumsticks
PvPConfig.MAX_ARMOR = 20 -- 10 full armor chestplates (full Diamond Armor)
PvPConfig.ARMOR_REDUCTION = 0.40 -- 40% PvP damage mitigation with full Diamond Armor
PvPConfig.SHIELD_REDUCTION = 0.65 -- 65% additional reduction when blocking
PvPConfig.KILL_XP = 35
PvPConfig.STAGE_XP = 15
PvPConfig.KILL_COINS = 25
PvPConfig.PEARL_SELF_DAMAGE = 2 -- 1 heart non-lethal
PvPConfig.GAPPLE_HEAL = 8
PvPConfig.GAPPLE_ABSORB = 8
PvPConfig.POTION_HEAL = 8
PvPConfig.TOTEM_HEAL = 8
PvPConfig.TOTEM_ABSORB = 8

PvPConfig.ITEMS = {
	diamond_sword = {
		id = "diamond_sword",
		name = "Diamond Sword",
		category = "Sword",
		damage = 7,
		cooldown = 0.48,
		knockback = 24,
		reach = 11.5,
		meshName = "diamond_sword",
		iconKey = "diamond_sword_icon",
		maxStack = 1,
		desc = "Fast diagonal slash • 7 DMG • RMB Block",
	},
	netherite_sword = {
		id = "netherite_sword",
		name = "Netherite Sword",
		category = "Sword",
		damage = 8,
		cooldown = 0.48,
		knockback = 26,
		reach = 11.5,
		meshName = "netherite_sword",
		iconKey = "netherite_sword",
		maxStack = 1,
		desc = "Heavy blade • 8 DMG • Press F to swap",
	},
	iron_sword = {
		id = "iron_sword",
		name = "Iron Sword",
		category = "Sword",
		damage = 6,
		cooldown = 0.48,
		knockback = 22,
		reach = 11.0,
		meshName = "iron_sword",
		iconKey = "iron_sword",
		maxStack = 1,
		desc = "Reliable steel blade • 6 DMG",
	},
	diamond_axe = {
		id = "diamond_axe",
		name = "Diamond Axe",
		category = "Axe",
		damage = 9,
		cooldown = 0.85,
		knockback = 30,
		reach = 11.5,
		meshName = "diamond_axe",
		iconKey = "diamond_axe",
		maxStack = 1,
		desc = "Shield-breaker cleave • 9 DMG",
	},
	diamond_pickaxe = {
		id = "diamond_pickaxe",
		name = "Diamond Pickaxe",
		category = "Tool",
		damage = 5,
		cooldown = 0.65,
		knockback = 18,
		reach = 10.5,
		meshName = "diamond_pickaxe",
		iconKey = "diamond_pickaxe",
		maxStack = 1,
		desc = "Utility tool • 5 DMG",
	},
	diamond_shovel = {
		id = "diamond_shovel",
		name = "Diamond Shovel",
		category = "Tool",
		damage = 4,
		cooldown = 0.65,
		knockback = 16,
		reach = 10.5,
		meshName = "diamond_shovel",
		iconKey = "diamond_shovel",
		maxStack = 1,
		desc = "Utility tool • 4 DMG",
	},
	diamond_hoe = {
		id = "diamond_hoe",
		name = "Diamond Hoe",
		category = "Tool",
		damage = 2,
		cooldown = 0.30,
		knockback = 12,
		reach = 10.5,
		meshName = "diamond_hoe",
		iconKey = "diamond_hoe",
		maxStack = 1,
		desc = "Ultra-fast poke • 2 DMG",
	},
	ender_pearl = {
		id = "ender_pearl",
		name = "Ender Pearl",
		category = "Pearl",
		damage = 0,
		cooldown = 1.0,
		knockback = 0,
		reach = 0,
		meshName = "ender_pearl",
		iconKey = "ender_pearl",
		maxStack = 16,
		desc = "RMB throw to teleport (-1 ❤)",
	},
	bow = {
		id = "bow",
		name = "Bow",
		category = "Bow",
		damage = 10,
		cooldown = 0.45,
		knockback = 20,
		reach = 0,
		meshName = "bow",
		iconKey = "bow",
		maxStack = 1,
		desc = "Hold RMB to draw & release arrow",
	},
	totem_of_undying = {
		id = "totem_of_undying",
		name = "Totem of Undying",
		category = "Totem",
		damage = 0,
		cooldown = 0.25,
		knockback = 0,
		reach = 0,
		meshName = "totem_of_undying",
		iconKey = "totem_of_undying",
		maxStack = 1,
		desc = "Saves you from death in main/offhand",
	},
	splash_potion = {
		id = "splash_potion",
		name = "Splash Potion of Healing",
		category = "Potion",
		damage = 0,
		cooldown = 0.85,
		knockback = 0,
		reach = 0,
		meshName = "splash_potion",
		iconKey = "splash_potion",
		maxStack = 16,
		desc = "RMB throw to heal +4 ❤ in area",
	},
	shield = {
		id = "shield",
		name = "Shield",
		category = "Shield",
		damage = 0,
		cooldown = 0.20,
		knockback = 0,
		reach = 0,
		meshName = "shield",
		iconKey = "shield_icon",
		maxStack = 1,
		desc = "Hold RMB to block 65% PvP damage",
	},
	water_bucket = {
		id = "water_bucket",
		name = "Water Bucket",
		category = "Bucket",
		damage = 0,
		cooldown = 0.70,
		knockback = 0,
		reach = 22,
		meshName = "water_bucket",
		iconKey = "water_bucket",
		maxStack = 1,
		desc = "RMB place temporary MLG water (4s)",
	},
	golden_apple = {
		id = "golden_apple",
		name = "Golden Apple",
		category = "Food",
		damage = 0,
		cooldown = 1.0,
		knockback = 0,
		reach = 0,
		meshName = "golden_apple",
		iconKey = "golden_apple",
		maxStack = 64,
		desc = "RMB eat: +4 ❤ & +4 golden hearts",
	},
	arrow = {
		id = "arrow",
		name = "Arrow",
		category = "Ammo",
		damage = 0,
		cooldown = 0.1,
		knockback = 0,
		reach = 0,
		meshName = nil,
		iconKey = "arrow",
		maxStack = 64,
		desc = "Ammunition for Bow",
	},
} :: { [string]: ItemDef }

-- Exact default 9-slot hotbar matching Sword.webp
PvPConfig.DEFAULT_HOTBAR = {
	{ id = "diamond_sword", count = 1 },
	{ id = "ender_pearl", count = 16 },
	{ id = "diamond_axe", count = 1 },
	{ id = "bow", count = 1 },
	{ id = "totem_of_undying", count = 1 },
	{ id = "splash_potion", count = 3 },
	{ id = "shield", count = 1 },
	{ id = "water_bucket", count = 1 },
	{ id = "golden_apple", count = 8 },
} :: { SlotEntry? }

PvPConfig.DEFAULT_OFFHAND = nil :: SlotEntry?

-- Default backpack slots 1..27 (main inventory grid 9x3)
function PvPConfig.createDefaultBackpack(): { [number]: SlotEntry? }
	local bp: { [number]: SlotEntry? } = {}
	bp[1] = { id = "diamond_pickaxe", count = 1 }
	bp[2] = { id = "diamond_shovel", count = 1 }
	bp[3] = { id = "diamond_hoe", count = 1 }
	bp[4] = { id = "iron_sword", count = 1 }
	bp[5] = { id = "arrow", count = 32 }
	bp[6] = { id = "netherite_sword", count = 1 }
	return bp
end

function PvPConfig.createDefaultHotbar(): { [number]: SlotEntry? }
	local hb: { [number]: SlotEntry? } = {}
	for i, entry in ipairs(PvPConfig.DEFAULT_HOTBAR) do
		if entry then
			hb[i] = { id = entry.id, count = entry.count }
		end
	end
	return hb
end

function PvPConfig.xpForLevel(level: number): number
	return 60 + math.max(0, level - 1) * 25
end

return PvPConfig
