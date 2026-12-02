class_name GameData
## All the numbers live here. Add a character, weapon, enemy or item by adding
## one entry to the right dictionary - the game picks it up automatically.

# ---------------------------------------------------------------- stats
## Every stat the player has. Characters, items and level-ups add to these.
const BASE_STATS := {
	"max_hp": 15.0, "hp_regen": 0.0, "armor": 0.0, "dodge": 0.0,
	"speed": 0.0,            # % bonus
	"damage": 0.0,           # % bonus to all damage
	"melee": 0.0, "ranged": 0.0, "elemental": 0.0,  # flat bonus per class
	"attack_speed": 0.0,     # % bonus
	"crit": 5.0,             # % chance, crits do x2
	"range": 0.0,            # flat bonus
	"pickup": 80.0,          # pickup radius in px
	"life_steal": 0.0,       # % chance to heal 1 on hit
	"ability_haste": 0.0,    # % faster ability cooldown
	"dash_cd": 1.2,          # seconds
}

## Shown names for the HUD / level-up cards.
const STAT_NAMES := {
	"max_hp": "Max HP", "hp_regen": "HP Regen", "armor": "Armor", "dodge": "Dodge %",
	"speed": "Speed %", "damage": "Damage %", "melee": "Melee Dmg", "ranged": "Ranged Dmg",
	"elemental": "Elemental Dmg", "attack_speed": "Attack Speed %", "crit": "Crit %",
	"range": "Range", "pickup": "Pickup Radius", "life_steal": "Life Steal %",
	"ability_haste": "Ability Haste %", "dash_cd": "Dash Cooldown",
}

# ---------------------------------------------------------------- characters
## stats: added to BASE_STATS. class_mult: damage multiplier per weapon class.
const CHARACTERS := {
	"knight": {
		"name": "Knight", "texture": "res://assets/knight.png",
		"desc": "+5 Max HP, +3 Armor, +3 Melee\n-50% Ranged damage, -5% Speed\nAbility: Shockwave (push + hurt)",
		"stats": {"max_hp": 5, "armor": 3, "melee": 3, "speed": -5},
		"class_mult": {"ranged": 0.5},
		"weapon": "sword", "ability": "shockwave",
	},
	"ranger": {
		"name": "Ranger", "texture": "res://assets/ranger.png",
		"desc": "+60 Range, +10% Crit, +2 Ranged\n-4 Max HP, -2 Armor\nAbility: Volley (ring of arrows)",
		"stats": {"range": 60, "crit": 10, "ranged": 2, "max_hp": -4, "armor": -2},
		"class_mult": {"melee": 0.7},
		"weapon": "bow", "ability": "volley",
	},
	"mage": {
		"name": "Mage", "texture": "res://assets/mage.png",
		"desc": "+3 Elemental, +30% Ability Haste, +40 Pickup\n-30% Melee & Ranged damage, -2 Max HP\nAbility: Frost Nova (slow + hurt)",
		"stats": {"elemental": 3, "ability_haste": 30, "pickup": 40, "max_hp": -2},
		"class_mult": {"melee": 0.7, "ranged": 0.7},
		"weapon": "wand", "ability": "frost_nova",
	},
}

const ABILITIES := {
	"shockwave": {"name": "Shockwave", "cooldown": 6.0, "radius": 150.0, "damage": 8.0, "scale": "melee", "knockback": 700.0},
	"volley": {"name": "Volley", "cooldown": 5.0, "count": 14, "damage": 5.0, "scale": "ranged"},
	"frost_nova": {"name": "Frost Nova", "cooldown": 7.0, "radius": 200.0, "damage": 6.0, "scale": "elemental", "slow": 0.5, "slow_time": 3.0},
}

# ---------------------------------------------------------------- weapons
## damage/cooldown are per tier (1..4). Buying a copy of a weapon you already
## own at the same tier merges them into the next tier.
## kind: melee = swing arc, shot = projectile, lob = arcing grenade.
const WEAPONS := {
	"sword": {"name": "Sword", "class": "melee", "kind": "melee", "price": 12,
		"damage": [8, 14, 22, 34], "cooldown": [0.9, 0.8, 0.7, 0.6], "range": 110, "arc": 1.6,
		"knockback": 260, "scale": 1.0, "color": Color(0.85, 0.88, 0.95)},
	"spear": {"name": "Spear", "class": "melee", "kind": "melee", "price": 14,
		"damage": [10, 17, 26, 40], "cooldown": [1.2, 1.1, 1.0, 0.9], "range": 170, "arc": 0.45,
		"knockback": 160, "scale": 1.0, "color": Color(0.75, 0.6, 0.4)},
	"pistol": {"name": "Pistol", "class": "ranged", "kind": "shot", "price": 10,
		"damage": [5, 8, 13, 20], "cooldown": [0.6, 0.55, 0.5, 0.4], "range": 420,
		"speed": 900, "pierce": 0, "count": 1, "spread": 0.0, "knockback": 60, "scale": 1.0, "color": Color(1, 0.9, 0.5)},
	"shotgun": {"name": "Shotgun", "class": "ranged", "kind": "shot", "price": 16,
		"damage": [3, 5, 8, 12], "cooldown": [1.2, 1.1, 1.0, 0.9], "range": 280,
		"speed": 800, "pierce": 1, "count": 5, "spread": 0.5, "knockback": 220, "scale": 0.8, "color": Color(1, 0.6, 0.3)},
	"bow": {"name": "Bow", "class": "ranged", "kind": "shot", "price": 13,
		"damage": [7, 12, 18, 28], "cooldown": [0.95, 0.85, 0.75, 0.65], "range": 520,
		"speed": 750, "pierce": 2, "count": 1, "spread": 0.0, "knockback": 90, "scale": 1.0, "color": Color(0.7, 1, 0.6)},
	"wand": {"name": "Wand", "class": "elemental", "kind": "shot", "price": 13,
		"damage": [4, 7, 11, 17], "cooldown": [0.8, 0.7, 0.6, 0.5], "range": 400,
		"speed": 600, "pierce": 0, "count": 1, "spread": 0.0, "knockback": 40, "burn": 3.0, "scale": 1.0, "color": Color(1, 0.4, 1)},
	"axe": {"name": "Woodcutter Axe", "class": "melee", "kind": "melee", "price": 16,
		"damage": [14, 23, 35, 52], "cooldown": [1.5, 1.35, 1.2, 1.05], "range": 105, "arc": 2.6,
		"knockback": 420, "scale": 1.3, "color": Color(0.7, 0.72, 0.78)},
	"crossbow": {"name": "Crossbow", "class": "ranged", "kind": "shot", "price": 17,
		"damage": [12, 19, 29, 44], "cooldown": [1.5, 1.35, 1.2, 1.05], "range": 600,
		"speed": 1200, "pierce": 4, "count": 1, "spread": 0.0, "knockback": 140, "scale": 1.2, "color": Color(0.95, 0.85, 0.6)},
	"frost_staff": {"name": "Frost Staff", "class": "elemental", "kind": "shot", "price": 15,
		"damage": [3, 5, 8, 12], "cooldown": [0.7, 0.62, 0.55, 0.45], "range": 380,
		"speed": 520, "pierce": 1, "count": 3, "spread": 0.5, "knockback": 20, "slow": 0.55, "scale": 0.8, "color": Color(0.6, 0.9, 1)},
	"grenade": {"name": "Grenade Tube", "class": "elemental", "kind": "lob", "price": 18,
		"damage": [10, 16, 25, 38], "cooldown": [1.8, 1.6, 1.4, 1.2], "range": 380, "blast": 90,
		"knockback": 380, "scale": 0.8, "color": Color(1, 0.5, 0.2)},
}
const MAX_WEAPONS := 2  # one per hand
const TIER_COLORS := [Color(0.85, 0.85, 0.85), Color(0.4, 0.7, 1), Color(0.8, 0.4, 1), Color(1, 0.35, 0.35)]

# ---------------------------------------------------------------- enemies
## All enemies are blobs. Strengths/weaknesses are flags enemy.gd understands:
## armor = flat damage removed per hit (rapid fire is bad, big hits are good)
## shield = blocks ranged shots from the front (flank it or use melee/elemental)
## weak_melee = takes x1.5 from melee, stun_weak = x2 damage while dazed after a leap
## split = spawns smaller blobs on death, explode = swells up and bursts near you
const ENEMIES := {
	"blob": {"texture": "res://assets/blob_green.png", "hp": 7, "speed": 120, "contact": 1, "mass": 1.0,
		"radius": 13, "xp": 1, "money": 1},
	"big_blob": {"texture": "res://assets/blob_big.png", "hp": 70, "speed": 60, "contact": 3, "mass": 4.0,
		"radius": 26, "xp": 5, "money": 4, "armor": 4, "split": "blob", "split_count": 3},
	"spitter": {"texture": "res://assets/blob_spitter.png", "hp": 14, "speed": 90, "contact": 1, "mass": 1.0,
		"radius": 15, "xp": 3, "money": 2, "keep_away": 300, "weak_melee": true, "fire_every": 2.4},
	"jumper": {"texture": "res://assets/blob_jumper.png", "hp": 24, "speed": 80, "contact": 2, "mass": 2.0,
		"radius": 16, "xp": 3, "money": 2, "leap": true, "stun_weak": true},
	"shell": {"texture": "res://assets/blob_shell.png", "hp": 32, "speed": 75, "contact": 2, "mass": 2.5,
		"radius": 16, "xp": 4, "money": 3, "shield": true},
	"mender": {"texture": "res://assets/blob_mender.png", "hp": 16, "speed": 85, "contact": 1, "mass": 1.0,
		"radius": 14, "xp": 3, "money": 3, "keep_away": 220, "heal_every": 3.0},
	"dart": {"texture": "res://assets/blob_dart.png", "hp": 5, "speed": 230, "contact": 1, "mass": 0.6,
		"radius": 10, "xp": 1, "money": 1},
	"boomer": {"texture": "res://assets/blob_boomer.png", "hp": 12, "speed": 140, "contact": 0, "mass": 1.0,
		"radius": 15, "xp": 2, "money": 2, "explode": true, "blast": 110, "blast_damage": 4},
}

## Which enemies appear from which wave, and how often (weight).
const SPAWN_TABLE := [
	{"enemy": "blob", "from": 1, "weight": 10},
	{"enemy": "boomer", "from": 1, "weight": 2},
	{"enemy": "jumper", "from": 2, "weight": 3},
	{"enemy": "spitter", "from": 2, "weight": 3},
	{"enemy": "shell", "from": 3, "weight": 3},
	{"enemy": "big_blob", "from": 4, "weight": 2},
	{"enemy": "dart", "from": 2, "weight": 3},
	{"enemy": "mender", "from": 2, "weight": 2},
]
## From this wave, a few blobs spawn as golden elites: x4 HP and x4 loot.
const ELITE_FROM := 3
const ELITE_CHANCE := 0.04

# ---------------------------------------------------------------- traits
## Pick one at the start, after the character. Each has an upside and a downside.
## Special flags (bubble, berserk, greed, scholar) are handled in game code.
const TRAITS := {
	"bubble": {"name": "Bubble Shield", "desc": "Blocks 1 hit, recharges in 8 s\n-10% Damage",
		"stats": {"damage": -10}, "bubble": 8.0},
	"berserk": {"name": "Berserker", "desc": "+30% Damage while under half HP\n-3 Armor",
		"stats": {"armor": -3}, "berserk": 30.0},
	"greedy": {"name": "Greedy", "desc": "+35% Money from kills\n-15% XP",
		"stats": {}, "greed": 0.35, "scholar": -0.15},
	"scholar": {"name": "Scholar", "desc": "+30% XP\n-10% Damage",
		"stats": {"damage": -10}, "scholar": 0.3},
	"sprinter": {"name": "Sprinter", "desc": "+15% Speed, faster dash\n-3 Max HP",
		"stats": {"speed": 15, "dash_cd": -0.4, "max_hp": -3}},
	"tank": {"name": "Tank", "desc": "+8 Max HP, +2 Armor\n-12% Speed",
		"stats": {"max_hp": 8, "armor": 2, "speed": -12}},
}

# ---------------------------------------------------------------- races
## Pick after the hero. tint colours the hero sprite.
const RACES := {
	"human": {"name": "Human", "desc": "+15% XP, 5 level-up choices instead of 4\n-2 Max HP",
		"stats": {"max_hp": -2}, "scholar": 0.15, "tint": Color(1, 1, 1)},
	"elf": {"name": "Elf", "desc": "+12% Speed, +40 Range, +5% Dodge\n-4 Max HP, -1 Armor",
		"stats": {"speed": 12, "range": 40, "dodge": 5, "max_hp": -4, "armor": -1}, "tint": Color(0.9, 1, 0.92)},
	"dwarf": {"name": "Dwarf", "desc": "+3 Armor, +2 Melee, +5 Max HP\n-10% Speed, -30 Range",
		"stats": {"armor": 3, "melee": 2, "max_hp": 5, "speed": -10, "range": -30}, "tint": Color(1, 0.9, 0.82)},
	"mossling": {"name": "Mossling", "desc": "Forest folk. +1.5 HP Regen, +60 Pickup\n-10% Damage",
		"stats": {"hp_regen": 1.5, "pickup": 60, "damage": -10}, "tint": Color(0.8, 1, 0.75)},
	"emberkin": {"name": "Emberkin", "desc": "+2 Elemental, +8% Attack Speed\n-2 Armor",
		"stats": {"elemental": 2, "attack_speed": 8, "armor": -2}, "tint": Color(1, 0.85, 0.75)},
}

# ---------------------------------------------------------------- affinities
## Pick after the race. Adds an effect to every hit (handled in scripts/paths.gd).
const AFFINITIES := {
	"fire": {"name": "Fire", "color": Color(1, 0.55, 0.2), "desc": "20% of hits set blobs on fire\n-1 Armor",
		"stats": {"armor": -1}},
	"frost": {"name": "Frost", "color": Color(0.55, 0.85, 1), "desc": "25% of hits chill blobs (slow)\n-8% Attack Speed",
		"stats": {"attack_speed": -8}},
	"nature": {"name": "Nature", "color": Color(0.5, 1, 0.45), "desc": "+0.5 HP Regen, 10% of kills heal 1\n-5% Speed",
		"stats": {"hp_regen": 0.5, "speed": -5}},
	"storm": {"name": "Storm", "color": Color(0.85, 0.8, 1), "desc": "+5% Crit, crits zap 2 nearby blobs\n-2 Max HP",
		"stats": {"crit": 5, "max_hp": -2}},
}

# ---------------------------------------------------------------- paths
## Unlocks you earn by how you build. "need" = stat minimums. "race",
## "affinity", "trait", "hero" must also match when set. After a wave, any
## path you meet is offered (pick 1). Max MAX_PATHS per run.
## Effects are coded in scripts/paths.gd under the same id.
const MAX_PATHS := 3
const PATHS := {
	"blademaster": {"name": "Blademaster", "desc": "Whirlwind: spin and cut all blobs near you every 4 s",
		"need": {"melee": 10}},
	"deadeye": {"name": "Deadeye", "desc": "Shots pierce 1 more blob, crits do x3",
		"need": {"ranged": 8, "crit": 20}},
	"archmage": {"name": "Archmage", "desc": "+35% Ability Haste, your ability casts twice",
		"need": {"elemental": 10, "ability_haste": 30}},
	"pyromancer": {"name": "Pyromancer", "desc": "Burning blobs explode when they die",
		"need": {"elemental": 6}, "affinity": "fire"},
	"frost_warden": {"name": "Frost Warden", "desc": "Cold aura: blobs near you are always slowed",
		"need": {"armor": 5}, "affinity": "frost"},
	"grove_keeper": {"name": "Grove Keeper", "desc": "Every 6 s: heal 2 and push blobs away",
		"need": {"hp_regen": 3}, "affinity": "nature"},
	"stormcaller": {"name": "Stormcaller", "desc": "Every 3 s lightning hits the 3 closest blobs",
		"need": {"attack_speed": 20}, "affinity": "storm"},
	"bulwark": {"name": "Bulwark", "desc": "Dashing into blobs slams them (damage from Armor)",
		"need": {"armor": 8}, "trait": "tank"},
	"bubble_weaver": {"name": "Bubble Weaver", "desc": "Bubble recharges in 4 s and bursts, hurting blobs",
		"need": {"elemental": 7}, "trait": "bubble"},
	"wind_runner": {"name": "Wind Runner", "desc": "Your dash leaves a cutting wind trail",
		"need": {"dodge": 12}, "trait": "sprinter"},
	"stoneheart": {"name": "Stoneheart", "desc": "+4 Armor, blobs that touch you get hurt",
		"need": {"max_hp": 28}, "race": "dwarf"},
	"moonbow": {"name": "Moonbow", "desc": "Every 5 s fire 8 moon arrows that pierce all",
		"need": {"range": 170}, "race": "elf"},
	"sporecaller": {"name": "Sporecaller", "desc": "Each XP shard heals 0.25 HP",
		"need": {"pickup": 180}, "race": "mossling"},
	"polymath": {"name": "Polymath", "desc": "+25% Damage",
		"need": {"melee": 4, "ranged": 4, "elemental": 4}, "race": "human"},
	"phoenix": {"name": "Phoenix", "desc": "Once per wave, rise from death with half HP in a fire blast",
		"need": {"elemental": 5}, "race": "emberkin", "affinity": "fire"},
	"juggernaut": {"name": "Juggernaut", "desc": "Shockwave also stuns blobs for 1 s",
		"need": {"armor": 6, "melee": 6}, "hero": "knight"},
}

# ---------------------------------------------------------------- items
## Shop items: permanent stat changes, often with a downside.
const ITEMS := {
	"whetstone": {"name": "Whetstone", "price": 15, "stats": {"melee": 3}},
	"scope": {"name": "Scope", "price": 15, "stats": {"range": 50, "ranged": 1}},
	"ember": {"name": "Ember Stone", "price": 15, "stats": {"elemental": 3}},
	"boots": {"name": "Swift Boots", "price": 18, "stats": {"speed": 10, "dash_cd": -0.15}},
	"magnet": {"name": "Magnet", "price": 12, "stats": {"pickup": 60}},
	"heart": {"name": "Big Heart", "price": 20, "stats": {"max_hp": 6, "hp_regen": 0.5}},
	"coffee": {"name": "Strong Coffee", "price": 20, "stats": {"attack_speed": 12, "armor": -1}},
	"clover": {"name": "Four-Leaf Clover", "price": 18, "stats": {"crit": 6}},
	"fang": {"name": "Leech Fang", "price": 22, "stats": {"life_steal": 4}},
	"plate": {"name": "Iron Plate", "price": 18, "stats": {"armor": 3, "speed": -3}},
	"glass": {"name": "Glass Cannon", "price": 25, "stats": {"damage": 20, "max_hp": -4}},
	"rune": {"name": "Hourglass Rune", "price": 20, "stats": {"ability_haste": 25}},
	"acorn": {"name": "Acorn Charm", "price": 14, "stats": {"max_hp": 3, "pickup": 30}},
	"feather": {"name": "Owl Feather", "price": 16, "stats": {"dodge": 6, "max_hp": -2}},
	"lantern": {"name": "Firefly Lantern", "price": 16, "stats": {"elemental": 2, "range": 30}},
	"mushroom": {"name": "Odd Mushroom", "price": 15, "stats": {"hp_regen": 1.5, "damage": -5}},
	"whistle": {"name": "Hunter's Whistle", "price": 17, "stats": {"ranged": 2, "crit": 3}},
}

## Level-up choices: one stat at a time.
const LEVEL_UPS := [
	{"max_hp": 3}, {"hp_regen": 0.5}, {"armor": 1}, {"dodge": 4}, {"speed": 6},
	{"damage": 8}, {"melee": 2}, {"ranged": 2}, {"elemental": 2}, {"attack_speed": 8},
	{"crit": 5}, {"range": 30}, {"pickup": 40}, {"life_steal": 3}, {"ability_haste": 12},
]

# ---------------------------------------------------------------- capture zones
## Stand inside the circle to fill it. Enemies rush in while you capture.
const ZONES := {
	"forge": {"name": "Forge", "color": Color(1, 0.55, 0.25), "time": 9.0, "reward": "+3 damage to your best class"},
	"shrine": {"name": "Shrine", "color": Color(0.4, 1, 0.6), "time": 8.0, "reward": "Full heal, +3 Max HP"},
	"vault": {"name": "Vault", "color": Color(1, 0.85, 0.3), "time": 10.0, "reward": "Big pile of money"},
	"library": {"name": "Library", "color": Color(0.5, 0.7, 1), "time": 10.0, "reward": "Instant level up"},
	"armory": {"name": "Armory", "color": Color(0.9, 0.4, 0.9), "time": 12.0, "reward": "Free random weapon"},
}

const ARENA_SIZE := Vector2(3200, 3200)

# ---------------------------------------------------------------- essences
## Each elemental drops essence of its element. Spend it at the altar between
## waves: learn element skills (auto-cast), fuse two elements, or imbue a weapon.
## Effects are in scripts/essence.gd.
const ELEMENTS := {
	"fire": {"name": "Fire", "color": Color(1, 0.5, 0.2)},
	"water": {"name": "Water", "color": Color(0.35, 0.7, 1)},
	"air": {"name": "Air", "color": Color(0.85, 0.9, 1)},
	"earth": {"name": "Earth", "color": Color(0.65, 0.85, 0.35)},
}
## A list = picks one at random (Mosslings are damp earth).
const ENEMY_ELEMENT := {"blob": ["earth", "water"], "shell": "earth", "boomer": "fire", "dart": "fire",
	"big_blob": "water", "mender": "water", "spitter": "air", "jumper": "air"}
const ESSENCE_DROP := 0.6     # chance a normal kill drops 1 essence (elites drop 5)
const IMBUE_COST := 10        # x rank, max rank 3
const SKILL_MAX_RANK := 3
## kind: nova (around you), zap (chain to nearest), rain (blasts on random foes).
## cost: essences per rank (x rank). Fusions need both base skills first.
const SKILLS := {
	"ember_burst": {"name": "Ember Burst", "els": ["fire"], "cost": 12, "kind": "nova", "every": 5.0,
		"radius": 110, "dmg": 6, "burn": 3, "desc": "Fire bursts out around you"},
	"tide_ring": {"name": "Tide Ring", "els": ["water"], "cost": 12, "kind": "nova", "every": 7.0,
		"radius": 150, "dmg": 3, "slow": 0.5, "kb": 350, "heal": 1, "desc": "A wave pushes foes back and heals you"},
	"gale_bolts": {"name": "Gale Bolts", "els": ["air"], "cost": 12, "kind": "zap", "every": 3.0,
		"radius": 260, "count": 3, "dmg": 5, "desc": "Wind bolts hit the 3 nearest foes"},
	"quake": {"name": "Quake", "els": ["earth"], "cost": 12, "kind": "nova", "every": 8.0,
		"radius": 140, "dmg": 5, "daze": 0.8, "kb": 120, "desc": "The ground shakes and stuns foes"},
	"steam_geyser": {"name": "Steam Geyser", "els": ["fire", "water"], "cost": 15, "kind": "rain", "every": 6.0,
		"radius": 70, "count": 3, "dmg": 8, "burn": 2, "slow": 0.4, "desc": "Hot steam bursts under 3 foes"},
	"wildfire": {"name": "Wildfire", "els": ["fire", "air"], "cost": 15, "kind": "zap", "every": 4.0,
		"radius": 300, "count": 5, "dmg": 5, "burn": 3, "desc": "Burning wind hits 5 foes"},
	"magma_rift": {"name": "Magma Rift", "els": ["fire", "earth"], "cost": 15, "kind": "nova", "every": 9.0,
		"radius": 170, "dmg": 12, "burn": 4, "kb": 200, "desc": "The earth cracks open with lava"},
	"storm_squall": {"name": "Storm Squall", "els": ["water", "air"], "cost": 15, "kind": "rain", "every": 5.0,
		"radius": 55, "count": 5, "dmg": 5, "slow": 0.5, "desc": "Cold rain bursts on 5 foes"},
	"mire_grasp": {"name": "Mire Grasp", "els": ["water", "earth"], "cost": 15, "kind": "nova", "every": 7.0,
		"radius": 180, "dmg": 4, "slow": 0.7, "daze": 0.5, "heal": 1, "desc": "Mud grabs foes around you, heals you"},
	"sandstorm": {"name": "Sandstorm", "els": ["air", "earth"], "cost": 15, "kind": "zap", "every": 4.0,
		"radius": 220, "count": 4, "dmg": 6, "daze": 0.5, "desc": "Sand blasts 4 foes and stuns them"},
}
const IMBUE_DESC := {"fire": "hits burn", "water": "hits slow, some heal", "air": "hits chain to a foe", "earth": "hits crush (+dmg, push)"}

# ---------------------------------------------------------------- gear drops
## Elementals sometimes drop gear: a weapon (goes to your pack) or a charm (works at once).
const GEAR_DROP := 0.012      # per normal kill, + 0.1% per wave; elites use ELITE_GEAR_DROP
const ELITE_GEAR_DROP := 0.35
const RARITIES := [
	{"name": "Plain", "weight": 60.0, "mult": 1.0},
	{"name": "Fine", "weight": 28.0, "mult": 1.5},
	{"name": "Rare", "weight": 10.0, "mult": 2.0},
	{"name": "Mythic", "weight": 2.0, "mult": 3.0},
]
const PACK_SIZE := 3
