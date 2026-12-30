-- Splits hit, crit and expertise into gear, talents and buffs by reading the game's own
-- tooltip texts. Whatever is not recognised ends up in "base/other", so the total is always right.
local _, ns = ...

local STATS = {
  hit = {
    "chance to hit by (%d+%.?%d*)%%",
    "chance to hit with melee %a+ by (%d+%.?%d*)%%",
    "%+(%d+%.?%d*)%% hit%f[%A]",
  },
  crit = {
    "critical strike by (%d+%.?%d*)%%",
    "critical strike with melee[%a ]- by (%d+%.?%d*)%%",
    "critical strike chance by (%d+%.?%d*)%%",
    "critical chance by (%d+%.?%d*)%%",
    "critical chance of all spells and attacks by (%d+%.?%d*)%%",
    "%+(%d+%.?%d*)%% crit",
  },
  expertise = {
    "expertise by (%d+%.?%d*)",
    "%+(%d+%.?%d*)%%? expertise",
  },
}

-- Texts that do not (always) apply to the main hand: better left in "base/other".
local SKIP = {
  "with spells", "spell hit", "spell crit", "off%-hand", "with ranged", "of your", "taken",
  "with axes", "with swords", "with maces", "with polearms", "with daggers", "with fist",
}

local function Parse(text, temporaryOk)
  text = text:lower()
  for _, word in ipairs(SKIP) do
    if text:find(word) then return end
  end
  -- a talent that only works for a while shows up as a buff when it is active
  if not temporaryOk and (text:find(" sec") or text:find("after ")) then return end
  local found = {}
  for stat, patterns in pairs(STATS) do
    for _, pattern in ipairs(patterns) do
      local value = tonumber(text:match(pattern))
      if value then
        found[stat] = value
        break
      end
    end
  end
  return found
end

local function TooltipLines(data)
  local lines = {}
  for _, line in ipairs(data and data.lines or {}) do
    if line.leftText then lines[#lines + 1] = line.leftText end
  end
  return lines
end

local function Gear()
  local texts, setBonuses = {}, {}
  for slot = 1, 18 do
    for _, text in ipairs(TooltipLines(C_TooltipInfo.GetInventoryItem("player", slot))) do
      if text:find("^Set:") then
        -- an active set bonus is printed on every piece: count it once
        setBonuses[text] = true
      elseif not text:find("^%(%d+%) Set") then
        texts[#texts + 1] = text
      end
    end
  end
  for text in pairs(setBonuses) do texts[#texts + 1] = text end
  return texts
end

local function Talents()
  local texts = {}
  local configID = C_ClassTalents and C_ClassTalents.GetActiveConfigID()
  local config = configID and C_Traits.GetConfigInfo(configID)
  for _, treeID in ipairs(config and config.treeIDs or {}) do
    for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID)) do
      local node = C_Traits.GetNodeInfo(configID, nodeID)
      local rank = node and node.currentRank or 0
      if rank > 0 and node.activeEntry then
        local text = C_Traits.GetTraitDescription(node.activeEntry.entryID, rank)
        if text then texts[#texts + 1] = text end
      end
    end
  end
  return texts
end

local RAIDLESS = "no effect while in a raid instance"

-- which: nil for all buffs, "raid" for those that work in raids, "raidless" for the rest
local function Buffs(which)
  local texts = {}
  for index = 1, 60 do
    local aura = C_UnitAuras.GetAuraDataByIndex("player", index, "HELPFUL")
    if not aura then break end
    local data = C_TooltipInfo.GetUnitBuffByAuraInstanceID("player", aura.auraInstanceID)
    local lines = TooltipLines(data)
    local raidless = table.concat(lines, " "):lower():find(RAIDLESS) ~= nil
    if not which or raidless == (which == "raidless") then
      -- the first line is the name of the buff
      for i = 2, #lines do texts[#texts + 1] = lines[i] end
    end
  end
  return texts
end

local SOURCES = {
  { name = "gear", read = Gear, temporaryOk = true }, -- "Use:" and "Equip:" texts
  { name = "talents", read = Talents },
  { name = "buffs", read = Buffs, temporaryOk = true },
}

local function Sum(source, stat, which)
  local sum = 0
  for _, text in ipairs(source.read(which)) do
    -- on gear, only permanent effects count: "Use:" and "Chance on hit:" show up as buffs
    if not (source.name == "gear" and (text:find("^Use:") or text:find("^Chance on"))) then
      local found = Parse(text, source.temporaryOk)
      sum = sum + (found and found[stat] or 0)
    end
  end
  return sum
end

-- Chance not to be critically hit that talents give (in percent).
function ns.CritReduction()
  local ok, texts = pcall(Talents)
  local sum = 0
  for _, text in ipairs(ok and texts or {}) do
    local value = text:lower():match("critically hit[^%.%d]-(%d+%.?%d*)%%")
    if value and text:lower():find("reduces") and not text:lower():find("critically hit by spells") then sum = sum + tonumber(value) end
  end
  return sum
end

-- How much of a stat comes from buffs that stop working inside a raid.
function ns.RaidlessBonus(stat)
  if InCombatLockdown() then return 0 end
  local ok, value = pcall(Sum, { name = "buffs", read = Buffs, temporaryOk = true }, stat, "raidless")
  return ok and value or 0
end

-- Returns one tooltip line, or nil when the breakdown cannot be made (in combat).
function ns.Breakdown(stat, total, which)
  if InCombatLockdown() then return end
  local parts, known = {}, 0
  for _, source in ipairs(SOURCES) do
    local ok, value = pcall(Sum, source, stat, source.name == "buffs" and which or nil)
    if ok then
      known = known + value
      parts[#parts + 1] = ("%s %.1f%%"):format(source.name, value)
    else
      parts[#parts + 1] = source.name .. " ?"
    end
  end
  parts[#parts + 1] = ("base/other %.1f%%"):format(total - known)
  return table.concat(parts, ", ")
end

-- Saves every text that was read, so that missed wordings can be found and added.
function ns.Dump()
  local dump = {}
  for _, source in ipairs(SOURCES) do
    local ok, texts = pcall(source.read)
    dump[source.name] = texts
    if not ok then dump[source.name] = { "ERROR: " .. tostring(texts) } end
  end
  return dump
end
