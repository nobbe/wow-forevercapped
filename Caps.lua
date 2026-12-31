-- All target values in one place, so they are easy to change.
local _, ns = ...

ns.targets = {
  raid = {
    name = "raid boss", levelDiff = 3,
    spellMiss = 17.0,    -- from the game's own hit tooltip
    miss = 8.0,          -- from the game's own hit tooltip (27 dual wielding)
    dodge = 6.5,         -- from the game's expertise tooltip
    parry = 14.0,        -- from the game's expertise tooltip
    critSuppression = 4.8, -- assumed from Classic
  },
  dungeon = {
    name = "dungeon boss", levelDiff = 2,
    spellMiss = 6.0,     -- assumed from Classic
    miss = 6.0,          -- from the WoWSims Forever simulator
    dodge = 6.0,         -- from the WoWSims Forever simulator
    parry = 6.0,         -- from the WoWSims Forever simulator
    critSuppression = 0.4,
  },
}

ns.ARMOR_CAP = 0.75 -- most damage reduction armor can give, assumed from Classic like its formula
ns.SHIELD_BLOCK_ID = 2565
ns.SHIELD_BLOCK_BONUS = 75 -- block from Shield Block, checked against the spell tooltip
ns.HOLY_SHIELD_IDS = { 1239570, 20928, 20927, 20925 } -- highest rank first, from the Forever spell data
ns.HOLY_SHIELD_BONUS = 30 -- only used if the spell text cannot be read
ns.DUAL_WIELD_MISS = 19
ns.GLANCING = 40         -- share of glancing blows on white hits against bosses, assumed from Classic
