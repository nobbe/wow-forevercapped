local addonName, ns = ...

local CLASS = select(2, UnitClass("player"))
local PREFIX = "|cff58c6faForeverCapped:|r "
local db = {}

-- What each class can be. "dps" is melee damage.
local ROLES = {
  WARRIOR = { tank = true, dps = true },
  PALADIN = { tank = true, dps = true, caster = true },
  DRUID = { tank = true, dps = true, caster = true },
  SHAMAN = { tank = true, dps = true, caster = true },
  ROGUE = { dps = true },
  HUNTER = { ranged = true },
  MAGE = { caster = true },
  WARLOCK = { caster = true },
  PRIEST = { caster = true },
}
local roles = ROLES[CLASS]
if not roles then return end

local RIGHTEOUS_FURY = 25780

local function Target()
  return ns.targets[db.target or "raid"]
end

local function EquipLoc(slot)
  local item = GetInventoryItemID("player", slot)
  return item and select(4, C_Item.GetItemInfoInstant(item))
end

local function AutoRole()
  local shield = EquipLoc(INVSLOT_OFFHAND) == "INVTYPE_SHIELD"
  if CLASS == "WARRIOR" then
    return (shield or GetShapeshiftForm() == 2) and "tank" or "dps"
  elseif CLASS == "DRUID" then
    -- bear forms use rage, cat form uses energy
    local power = UnitPowerType("player")
    return (power == Enum.PowerType.Rage and "tank") or (power == Enum.PowerType.Energy and "dps") or "caster"
  elseif CLASS == "PALADIN" then
    if shield then
      return C_UnitAuras.GetPlayerAuraBySpellID(RIGHTEOUS_FURY) and "tank" or "caster"
    end
    return EquipLoc(INVSLOT_MAINHAND) == "INVTYPE_2HWEAPON" and "dps" or "caster"
  elseif CLASS == "SHAMAN" then
    return (IsDualWielding() or EquipLoc(INVSLOT_MAINHAND) == "INVTYPE_2HWEAPON") and "dps" or "caster"
  end
  return next(roles) -- the class has only one
end

local function Role()
  if db.role and roles[db.role] then return db.role end
  return AutoRole()
end

local function Melee()
  local role = Role()
  return role == "tank" or role == "dps"
end

-- Some buffs stop working in raids. When planning for a raid boss they are left out.
-- Inside a raid the game has already removed them.
local function PlanningForRaid()
  return (db.target or "raid") == "raid" and select(2, IsInInstance()) ~= "raid"
end

local function Lost(stat)
  return PlanningForRaid() and ns.RaidlessBonus(stat) or 0
end

local function Hit()
  return GetCombatRatingBonus(CR_HIT_MELEE) + GetHitModifier() - Lost("hit")
end

-- Talents can give the off-hand its own hit, so it is read separately.
local function OffhandHit()
  return GetCombatRatingBonus(CR_HIT_MELEE) + GetOffhandHitModifier() - Lost("hit")
end

local function RangedHit()
  return GetCombatRatingBonus(CR_HIT_RANGED) + GetRangedHitModifier() - Lost("hit")
end

local function SpellHit()
  return GetCombatRatingBonus(CR_HIT_SPELL) + GetSpellHitModifier()
end

local function Crit()
  return GetCritChance() - Lost("crit")
end

local function Expertise()
  local mainHand, offHand = GetExpertise()
  local lost = Lost("expertise")
  return mainHand - lost, offHand - lost
end

local function Defense()
  local base, modifier = UnitDefenseSkill("player")
  return base + modifier
end

-- Boss crit is 5% + 0.2% per level above you, and each defense removes 0.04%.
-- Talents that make you harder to crit lower the need.
local function DefenseNeed()
  local need = UnitLevel("player") * 5 + 125 + 5 * Target().levelDiff
  return math.ceil(need - ns.CritReduction() / 0.04)
end

-- Each check returns: reached (true/false) and the tooltip lines.
local function Line(label, have, need)
  if have >= need then
    return true, ("|cff20ff20%s: %.1f%% of %.1f%%, reached|r"):format(label, have, need)
  end
  return false, ("|cffff4040%s: %.1f%% of %.1f%%, missing %.1f%%|r"):format(label, have, need, need - have)
end

-- A hardcap not yet reached is information, not a problem: grey instead of red.
local function HardLine(label, have, need)
  local capped, line = Line(label, have, need)
  if not capped then
    line = ("|cffb0b0b0%s: %.1f%% of %.1f%%|r"):format(label, have, need)
  end
  return capped, line
end

local checks = {}
local Avoidance

function checks.hit()
  local t = Target()
  local role = Role()
  if role == "caster" then
    local capped, line = Line("Spell hit cap", SpellHit(), t.spellMiss)
    return capped, { line, "|cffb0b0b0Talents for a single spell school may not be included.|r" }
  elseif role == "ranged" then
    local capped, line = Line("Ranged hit cap", RangedHit(), t.miss)
    return capped, { line }
  end

  local dual = IsDualWielding()
  local capped, line = Line(dual and "Soft cap (specials)" or "Soft and hard cap", Hit(), t.miss)
  local lines = { line }
  if dual then
    local _, main = HardLine("Hard cap main hand (white hits)", Hit(), t.miss + ns.DUAL_WIELD_MISS)
    local _, off = HardLine("Hard cap off-hand (white hits)", OffhandHit(), t.miss + ns.DUAL_WIELD_MISS)
    lines[#lines + 1] = main
    lines[#lines + 1] = off
  end
  if CLASS == "PALADIN" or CLASS == "SHAMAN" then
    local _, spells = HardLine("Spell hit cap", SpellHit(), t.spellMiss)
    lines[#lines + 1] = spells
  end
  return capped, lines
end

function checks.expertise()
  if not Melee() then return false, {} end
  local t = Target()
  local mainHand, offHand = Expertise()
  local dual = IsDualWielding()
  local capped, line = Line(dual and "Soft cap main hand (no dodges)" or "Soft cap (no dodges)", mainHand, t.dodge)
  local lines = { line }
  if dual then
    local offCapped, off = Line("Soft cap off-hand (no dodges)", offHand, t.dodge)
    capped = capped and offCapped
    lines[#lines + 1] = off
  end
  if Role() == "tank" and t.parry then
    -- the weaker hand decides
    local lowest = dual and math.min(mainHand, offHand) or mainHand
    local _, parry = HardLine("Hard cap (no parries, from the front)", lowest, t.parry)
    lines[#lines + 1] = parry
  end
  return capped, lines
end

function checks.defense()
  if Role() ~= "tank" then return false, {} end
  local need, have = DefenseNeed(), Defense()
  if have >= need then
    return true, { ("|cff20ff20Crit immune: %d of %d, reached|r"):format(have, need) }
  end
  return false, { ("|cffff4040Crit immune: %d of %d, missing %d|r"):format(have, need, need - have) }
end

-- Armor stops at 75% damage reduction. Against an attacker of level L that is
-- armor / (armor + 400 + 85 * L) = 0.75, so armor = 3 * (400 + 85 * L).
function checks.armor()
  if Role() ~= "tank" then return false, {} end
  local _, have = UnitArmor("player")
  if IsSecret(have) then return false, {} end
  local constant = 400 + 85 * (UnitLevel("player") + Target().levelDiff)
  local need = ns.ARMOR_CAP / (1 - ns.ARMOR_CAP) * constant
  local reduction = math.min(have / (have + constant), ns.ARMOR_CAP) * 100
  if have >= need then
    return true, { ("|cff20ff20Armor cap: %d of %d, %.1f%% reduction, reached|r"):format(have, need, reduction) }
  end
  return false, { ("|cffff4040Armor cap: %d of %d, missing %d (%.1f%% of %d%% reduction)|r")
    :format(have, need, math.ceil(need - have), reduction, ns.ARMOR_CAP * 100) }
end

function checks.crit()
  if Role() ~= "dps" then return false, {} end
  local t = Target()
  local dual = IsDualWielding()
  local miss = t.miss + (dual and ns.DUAL_WIELD_MISS or 0)
  local expertise, offhandExpertise = Expertise()
  local crit = Crit()
  -- the crit cap is a ceiling, not a goal: only going over it is a problem
  local function CritLine(label, hit, exp)
    local cap = 100 - ns.GLANCING
      - math.max(miss - hit, 0)
      - math.max(t.dodge - exp, 0)
      + t.critSuppression
    if crit > cap then
      return ("|cffff8020%s: %.1f%% of %.1f%%, %.1f%% over (wasted)|r"):format(label, crit, cap, crit - cap)
    end
    return ("|cffb0b0b0%s: %.1f%% of %.1f%%, %.1f%% room left|r"):format(label, crit, cap, cap - crit)
  end
  local lines = { CritLine(dual and "Crit cap main hand" or "Crit cap white hits", Hit(), expertise) }
  if dual then
    lines[#lines + 1] = CritLine("Crit cap off-hand", OffhandHit(), offhandExpertise)
  end
  lines[#lines + 1] = "|cffb0b0b0Estimated, from behind. White hits only, not specials.|r"
  return false, lines
end

-- The extra block from the paladin's Holy Shield, read from the spell's own text.
local function HolyShield()
  for _, id in ipairs(ns.HOLY_SHIELD_IDS) do
    if C_SpellBook.IsSpellKnown(id) then
      local text = C_Spell.GetSpellDescription(id) or ""
      local bonus = tonumber(text:lower():match("block[^%d]-(%d+)%%")) or ns.HOLY_SHIELD_BONUS
      return bonus, C_UnitAuras.GetPlayerAuraBySpellID(id) ~= nil
    end
  end
end

-- miss + dodge + parry + block against the target
function Avoidance()
  local penalty = 0.2 * Target().levelDiff -- character sheet values are against your own level
  local function Against(chance)
    return math.max(chance - penalty, 0)
  end
  local miss = 5 + (Defense() - UnitLevel("player") * 5) * 0.04
  return Against(miss) + Against(GetDodgeChance()) + Against(GetParryChance()) + Against(GetBlockChance())
end

-- Uncrushable: miss + dodge + parry + block fill the whole boss attack table.
function checks.avoidance()
  if CLASS == "DRUID" then
    if Role() ~= "tank" then return false, {} end
    return false, { "|cffb0b0b0Bears cannot parry or block, so they cannot become uncrushable.|r" }
  elseif not roles.tank then
    return false, {}
  end
  local t = Target()
  if t.levelDiff < 3 then
    return false, { "|cffb0b0b0Dungeon bosses do not crush, so there is no avoidance cap (assumption).|r" }
  end
  local block = GetBlockChance()
  local total = Avoidance()
  local capped, line = Line("Uncrushable (miss+dodge+parry+block)", total, 100)
  local lines = { line }

  local name, bonus, active
  if block > 0 and CLASS == "WARRIOR" then
    name, bonus = "Shield Block", ns.SHIELD_BLOCK_BONUS
    active = C_UnitAuras.GetPlayerAuraBySpellID(ns.SHIELD_BLOCK_ID) ~= nil
  elseif block > 0 and CLASS == "PALADIN" then
    name = "Holy Shield"
    bonus, active = HolyShield()
  end
  if bonus and not active then
    local _, with = Line("With " .. name, total + bonus, 100)
    lines[#lines + 1] = with
  end
  return capped, lines
end

local function IsSecret(value)
  return issecretvalue and issecretvalue(value)
end

local function Evaluate(key)
  if IsSecret(GetCritChance()) or IsSecret(GetHitModifier()) or IsSecret(GetDodgeChance()) then return false, {} end
  return checks[key]()
end

-- The caps that matter for the current role, with the value you have now. Used by item tooltips.
function ns.CapStatus()
  if IsSecret(GetCritChance()) or IsSecret(GetHitModifier()) or IsSecret(GetDodgeChance()) then return {} end
  local t, role, status = Target(), Role(), {}
  local function Add(key, label, have, need)
    status[#status + 1] = { key = key, label = label, have = have, need = need }
  end
  if role == "caster" then
    Add("spellhit", "Spell hit cap", SpellHit(), t.spellMiss)
  elseif role == "ranged" then
    Add("hit", "Ranged hit cap", RangedHit(), t.miss)
  else
    Add("hit", "Hit cap", Hit(), t.miss)
    local mainHand, offHand = Expertise()
    Add("expertise", "Expertise cap", IsDualWielding() and math.min(mainHand, offHand) or mainHand, t.dodge)
  end
  if role == "tank" then
    Add("defense", "Crit immunity", Defense(), DefenseNeed())
    local _, armor = UnitArmor("player")
    if not IsSecret(armor) then
      local constant = 400 + 85 * (UnitLevel("player") + t.levelDiff)
      Add("armor", "Armor cap", armor, ns.ARMOR_CAP / (1 - ns.ARMOR_CAP) * constant)
    end
    if roles.tank and CLASS ~= "DRUID" and t.levelDiff >= 3 then
      Add("avoidance", "Uncrushable", Avoidance(), 100)
    end
  end
  return status
end

-- Where the values come from. Only for melee: the text patterns are for melee.
local function HasSources(key)
  return Melee() and not InCombatLockdown() and (key == "hit" or key == "crit" or key == "expertise")
end

local function AddSources(key)
  local total = (key == "hit" and Hit()) or (key == "crit" and Crit())
    or (key == "expertise" and Expertise())
  local lost = Lost(key)
  if lost > 0 then
    GameTooltip:AddLine(("Not counted: %.1f%% from buffs that do not work in raids."):format(lost), 1, 0.5, 0.13, true)
    GameTooltip:AddLine(("%s in a raid: %.1f%%"):format((key:gsub("^%l", string.upper)), total), 1, 0.5, 0.13)
  end
  local breakdown = ns.Breakdown(key, total, PlanningForRaid() and "raid" or nil)
  if breakdown then
    GameTooltip:AddLine("Sources (main hand): " .. breakdown, 0.69, 0.69, 0.69, true)
  end
end

local hooked = {}

local function AddToTooltip(statFrame)
  local key = statFrame.foreverCapped
  if not key or not GameTooltip:IsOwned(statFrame) then return end
  local _, lines = Evaluate(key)
  local sources = HasSources(key)
  if #lines == 0 and not sources then return end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("ForeverCapped, " .. Role() .. " vs " .. Target().name, 0.35, 0.78, 0.98)
  for _, line in ipairs(lines) do
    GameTooltip:AddLine(line)
  end
  if sources then AddSources(key) end
  GameTooltip:Show()
end

local function Mark(statFrame, key, unit)
  if unit and unit ~= "player" then return end
  statFrame.foreverCapped = key
  if not hooked[statFrame] then
    hooked[statFrame] = true
    statFrame:HookScript("OnEnter", AddToTooltip)
  end
  local capped = Evaluate(key)
  local text = statFrame.Value:GetText()
  if not text or IsSecret(text) then return end
  local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  if capped then
    statFrame.Value:SetText("|cff20ff20" .. plain .. "|r")
  elseif (key == "armor" and Role() == "tank" or key == "defense" and roles.tank and Defense() < DefenseNeed())
    and not text:find(RED_FONT_COLOR_CODE, 1, true) then
    -- the game paints any bonus green, which looks like a reached cap: make it white
    statFrame.Value:SetText(plain)
  end
end

-- Stat rows are pooled, so the mark is cleared every time a row is filled again.
hooksecurefunc("PaperDollFrame_SetLabelAndText", function(statFrame)
  statFrame.foreverCapped = nil
end)

for name, key in pairs({
  PaperDollFrame_SetHitChance = "hit",
  PaperDollFrame_SetMeleeHitChance = "hit",
  PaperDollFrame_SetExpertise = "expertise",
  PaperDollFrame_SetDefense = "defense",
  PaperDollFrame_SetArmor = "armor",
  PaperDollFrame_SetCritChance = "crit",
  PaperDollFrame_SetDodge = "avoidance",
  PaperDollFrame_SetParry = "avoidance",
  PaperDollFrame_SetBlock = "avoidance",
}) do
  if type(_G[name]) == "function" then
    hooksecurefunc(name, function(statFrame, unit) Mark(statFrame, key, unit) end)
  end
end

-- Blizzard hides the Expertise row at 0, which is when you are furthest from the cap.
if roles.tank or roles.dps then
  for _, category in ipairs(PAPERDOLL_STATCATEGORIES or {}) do
    if category.unit == "player" then
      for _, entry in ipairs(category.stats) do
        if entry.stat == "EXPERTISE" then entry.hideAt = nil end
      end
    end
  end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(_, _, name)
  if name ~= addonName then return end
  -- role and target are per character
  ForeverCappedCharDB = ForeverCappedCharDB or {}
  db = ForeverCappedCharDB
  ForeverCappedDB = ForeverCappedDB or {}
end)

SLASH_FOREVERCAPPED1 = "/fc"
SLASH_FOREVERCAPPED2 = "/forevercapped"
SlashCmdList.FOREVERCAPPED = function(input)
  local arg = strtrim(input or ""):lower()
  if arg == "dps" and roles.ranged then arg = "ranged" end
  if roles[arg] then
    db.role = arg
  elseif arg == "auto" then
    db.role = nil
  elseif arg == "dump" then
    ForeverCappedDB.dump = ns.Dump()
    print(PREFIX .. "texts saved. Type /reload to write them to disk.")
    return
  elseif arg == "raid" or arg == "dungeon" then
    db.target = arg
  elseif arg ~= "" then
    local names = {}
    for role in pairs(roles) do names[#names + 1] = role end
    print(PREFIX .. "/fc " .. table.concat(names, ", ") .. ", auto, raid, dungeon or dump")
    return
  end
  print(PREFIX .. "role " .. Role() .. (db.role and "" or " (auto)") .. ", target " .. Target().name
    .. ". Reopen the character window to refresh.")
end
