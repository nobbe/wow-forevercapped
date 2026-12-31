-- Says on an item tooltip when putting the item on would take you below a cap, or up to one.
local _, ns = ...

local SLOTS = {
  INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 },
  INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 },
  INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 },
  INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 },
  INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 },
  INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 },
  INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
local SLOT_NAMES = { [11] = "ring 1", [12] = "ring 2", [13] = "trinket 1", [14] = "trinket 2",
  [16] = "main hand", [17] = "off-hand" }

-- Rating needed for 1% (or 1 defense) at level 60, used while you have none of the rating yourself.
local RATING_AT_60 = { CR_HIT_MELEE = 10, CR_HIT_SPELL = 10, CR_DEFENSE_SKILL = 1, CR_DODGE = 12,
  CR_PARRY = 15, CR_BLOCK = 5 }
local EXPERTISE_RATING = 10 -- per 1% at level 60

local function FromRating(name, rating)
  if rating == 0 then return 0 end
  local id = _G[name]
  local have = id and GetCombatRating(id) or 0
  if have > 0 then return rating * GetCombatRatingBonus(id) / have end
  return rating / RATING_AT_60[name]
end

local function EquipLoc(link)
  return link and select(4, C_Item.GetItemInfoInstant(link))
end

-- The stats of the given items added up.
local function Stats(links)
  local sum = { shield = false }
  for _, link in ipairs(links) do
    for key, value in pairs(C_Item.GetItemStats(link) or {}) do
      sum[key] = (sum[key] or 0) + value
    end
    if EquipLoc(link) == "INVTYPE_SHIELD" then sum.shield = true end
  end
  return sum
end

-- How much each cap stat changes when the items in "old" are replaced by "new".
local function Changes(old, new)
  local function Diff(key)
    return (new[key] or 0) - (old[key] or 0)
  end
  local hit = Diff("ITEM_MOD_HIT_RATING_SHORT")
  local defense = FromRating("CR_DEFENSE_SKILL", Diff("ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"))
  local change = {
    hit = FromRating("CR_HIT_MELEE", hit),
    spellhit = FromRating("CR_HIT_SPELL", hit + Diff("ITEM_MOD_HIT_SPELL_RATING_SHORT")),
    expertise = Diff("ITEM_MOD_EXPERTISE_RATING_SHORT") / EXPERTISE_RATING,
    defense = defense,
    armor = Diff("RESISTANCE0_NAME"),
  }
  local block = FromRating("CR_BLOCK", Diff("ITEM_MOD_BLOCK_RATING_SHORT"))
  if old.shield and not new.shield then
    block = -GetBlockChance() -- without a shield there is no block at all
  end
  -- each defense point gives 0.04% to miss, dodge, parry and block
  change.avoidance = FromRating("CR_DODGE", Diff("ITEM_MOD_DODGE_RATING_SHORT"))
    + FromRating("CR_PARRY", Diff("ITEM_MOD_PARRY_RATING_SHORT"))
    + block + defense * 0.16
  return change
end

-- Each way the item can be put on: which equipped items it would replace.
local function Replacements(loc)
  local mainHand = GetInventoryItemLink("player", 16)
  local twoHander = EquipLoc(mainHand) == "INVTYPE_2HWEAPON"
  if loc == "INVTYPE_2HWEAPON" then
    return { { 16, 17 } }
  elseif twoHander and SLOTS[loc][1] == 17 then
    return { { 16, 17 } }
  elseif loc == "INVTYPE_WEAPON" and (twoHander or not IsDualWielding()) then
    return { { 16 } }
  end
  local list = {}
  for _, slot in ipairs(SLOTS[loc]) do list[#list + 1] = { slot } end
  return list
end

local function Format(key, value)
  if key == "defense" or key == "armor" then return ("%d"):format(math.floor(value)) end
  return ("%.1f%%"):format(value)
end

-- Returns lines of { text, reached }: reached is true for a cap the item would get you to.
local function CapLines(link)
  local loc = EquipLoc(link)
  if not loc or not SLOTS[loc] then return {} end
  for slot = 1, 18 do
    if GetInventoryItemLink("player", slot) == link then return {} end -- already worn
  end
  local status = ns.CapStatus()
  local new = Stats({ link })
  local options = Replacements(loc)
  local lines = {}
  for _, slots in ipairs(options) do
    local worn = {}
    for _, slot in ipairs(slots) do
      worn[#worn + 1] = GetInventoryItemLink("player", slot)
    end
    local change = Changes(Stats(worn), new)
    local where = #options > 1 and SLOT_NAMES[slots[1]] and (" (as " .. SLOT_NAMES[slots[1]] .. ")") or ""
    for _, cap in ipairs(status) do
      local after = cap.have + change[cap.key]
      if cap.have >= cap.need and after < cap.need then
        lines[#lines + 1] = { ("Below %s%s: %s of %s, missing %s"):format(cap.label:lower(), where,
          Format(cap.key, after), Format(cap.key, cap.need), Format(cap.key, cap.need - after)) }
      elseif cap.have < cap.need and after >= cap.need then
        lines[#lines + 1] = { ("Reaches %s%s: %s of %s"):format(cap.label:lower(), where,
          Format(cap.key, after), Format(cap.key, cap.need)), true }
      end
    end
  end
  return lines
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip)
    if (tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip) or InCombatLockdown() then return end
    local _, link = tooltip:GetItem()
    if not link then return end
    local lines = CapLines(link)
    if #lines == 0 then return end
    tooltip:AddLine(" ")
    tooltip:AddLine("ForeverCapped", 0.35, 0.78, 0.98)
    for _, line in ipairs(lines) do
      local text, reached = line[1], line[2]
      tooltip:AddLine(text, reached and 0.13 or 1, reached and 1 or 0.25, reached and 0.13 or 0.25)
    end
  end)
end
