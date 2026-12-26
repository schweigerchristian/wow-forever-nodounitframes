-- NodoUnitFrames Probe: what may an addon read about a unit on WoW Forever, and when?
--
-- Once a second it asks the game the questions unit frames need (health, power, dead,
-- range, incoming heals, threat, role, auras, raid marker) about you, your target, its
-- target and your group, and tries the ways of showing an answer (text, formatted text,
-- a status bar). It writes down only what kind of answer came back: a number, a yes/no,
-- nil, a hidden ("secret") value or an error. Each question is kept once per situation:
-- out of combat, in combat, in a boss fight; in the open world or in an instance.
--
-- Nothing is shown and nothing is sent. /nufprobe prints how much it has collected,
-- /nufprobe reset starts over. The answers land in SavedVariables\NUFProbeDB.lua at the
-- next /reload or logout.

local ADDON = ...

local isSecret = issecretvalue or function() return false end
local db
local fs, bar          -- hidden text and bar, for the "can it be shown" questions
local calc             -- heal prediction calculator, when the game has one
local healName         -- a heal of this character, for the spell range question

-- "number:4812", "boolean:true", "nil", "SECRET", "table" ...
local function describe(v)
  if isSecret(v) then return "SECRET" end
  local t = type(v)
  if t == "nil" then return "nil" end
  if t == "number" or t == "boolean" or t == "string" then return t .. ":" .. tostring(v) end
  return t
end

local function situation()
  local fight = (IsEncounterInProgress and IsEncounterInProgress()) and "boss"
    or (UnitAffectingCombat("player") and "combat" or "calm")
  local _, kind = IsInInstance()
  return fight .. "/" .. (kind or "none")
end

-- party1 and party3 are the same question: one entry for "partyN"
local function label(unit)
  return (unit:gsub("%d+", "N"))
end

local function pack(...) return { n = select("#", ...), ... } end

local function record(unit, question, fn, ...)
  local results = pack(pcall(fn, ...))
  local ok = results[1]
  local answer
  if not ok then
    answer = "ERROR " .. tostring(results[2]):gsub("^.-:%d+: ", ""):sub(1, 140)
  else
    local parts = {}
    for i = 2, math.min(results.n, 4) do parts[#parts + 1] = describe(results[i]) end
    if #parts == 0 then parts[1] = "nil" end
    answer = table.concat(parts, " | ")
  end
  local key = situation() .. " | " .. label(unit) .. " | " .. question
  local e = db.results[key]
  if not e then
    e = { first = answer, n = 0, kinds = {} }
    db.results[key] = e
  end
  e.n = e.n + 1
  e.last = answer
  local kind = answer:match("^(%a+)")
  e.kinds[kind] = (e.kinds[kind] or 0) + 1
end

local function aura(unit, filter)
  local a = C_UnitAuras.GetAuraDataByIndex(unit, 1, filter)
  if not a then return nil end
  return a.spellId, a.expirationTime, a.dispelName
end

local function ask(unit)
  if not UnitExists(unit) then return end
  record(unit, "UnitName", UnitName, unit)
  record(unit, "UnitClass", UnitClass, unit)
  record(unit, "UnitHealth", UnitHealth, unit)
  record(unit, "UnitHealthMax", UnitHealthMax, unit)
  if UnitHealthPercent then record(unit, "UnitHealthPercent", UnitHealthPercent, unit) end
  record(unit, "UnitPower", UnitPower, unit)
  record(unit, "UnitPowerMax", UnitPowerMax, unit)
  record(unit, "UnitPowerType", UnitPowerType, unit)
  record(unit, "UnitIsDeadOrGhost", UnitIsDeadOrGhost, unit)
  record(unit, "UnitIsConnected", UnitIsConnected, unit)
  record(unit, "UnitIsFriend", UnitIsFriend, "player", unit)
  record(unit, "UnitGroupRolesAssigned", UnitGroupRolesAssigned, unit)
  record(unit, "UnitIsGroupLeader", UnitIsGroupLeader, unit)
  record(unit, "GetRaidTargetIndex", GetRaidTargetIndex, unit)
  record(unit, "UnitIsUnit target", UnitIsUnit, unit, "target")

  -- range
  record(unit, "UnitInRange", UnitInRange, unit)
  if C_Spell and C_Spell.IsSpellInRange and healName then
    record(unit, "C_Spell.IsSpellInRange heal", C_Spell.IsSpellInRange, healName, unit)
  end
  if IsSpellInRange and healName then record(unit, "IsSpellInRange heal", IsSpellInRange, healName, unit) end
  -- (protected in combat: the game blocks it and logs an error, so asked only out of combat)
  if not InCombatLockdown() then record(unit, "CheckInteractDistance 4", CheckInteractDistance, unit, 4) end
  if UnitHealthMissing then record(unit, "UnitHealthMissing", UnitHealthMissing, unit) end

  -- threat
  record(unit, "UnitThreatSituation unit", UnitThreatSituation, unit)
  record(unit, "UnitThreatSituation player,unit", UnitThreatSituation, "player", unit)

  -- incoming heals
  if UnitGetIncomingHeals then record(unit, "UnitGetIncomingHeals", UnitGetIncomingHeals, unit) end
  if calc and UnitGetDetailedHealPrediction then
    record(unit, "HealPrediction calculator", function()
      calc:ResetPredictedValues()
      UnitGetDetailedHealPrediction(unit, "player", calc)
      return calc:GetIncomingHeals()
    end)
  end

  -- auras
  if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    record(unit, "Aura HELPFUL 1", aura, unit, "HELPFUL")
    record(unit, "Aura HARMFUL 1", aura, unit, "HARMFUL")
    record(unit, "Aura HARMFUL|RAID 1", aura, unit, "HARMFUL|RAID")
  end

  -- can the answers be shown or compared?
  record(unit, "SetText health", function() fs:SetText(UnitHealth(unit)) return true end)
  record(unit, "SetFormattedText health/max", function()
    fs:SetFormattedText("%d / %d", UnitHealth(unit), UnitHealthMax(unit))
    return true
  end)
  if AbbreviateNumbers then record(unit, "AbbreviateNumbers health", AbbreviateNumbers, UnitHealth(unit)) end
  record(unit, "StatusBar SetValue health", function()
    bar:SetMinMaxValues(0, UnitHealthMax(unit))
    bar:SetValue(UnitHealth(unit))
    return true
  end)
  record(unit, "Compare health < max", function() return UnitHealth(unit) < UnitHealthMax(unit) end)
  record(unit, "Arithmetic max - health", function() return UnitHealthMax(unit) - UnitHealth(unit) end)
end

local function units()
  local list = { "player", "target", "targettarget", "focus" }
  if IsInRaid() then
    -- three other raid members are enough
    local n = 0
    for i = 1, GetNumGroupMembers() do
      local u = "raid" .. i
      if n < 3 and UnitExists(u) and not UnitIsUnit(u, "player") then
        list[#list + 1] = u
        n = n + 1
      end
    end
  else
    for i = 1, 4 do list[#list + 1] = "party" .. i end
  end
  return list
end

local function tick()
  for _, u in ipairs(units()) do ask(u) end
  db.samples = (db.samples or 0) + 1
end

-- the first heal this character knows, for the spell range question
local HEALS = { "Healing Wave", "Lesser Healing Wave", "Flash Heal", "Lesser Heal", "Heal", "Healing Touch", "Holy Light", "Flash of Light" }
local function findHeal()
  for _, name in ipairs(HEALS) do
    local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(name)
    if info and info.name then return info.name end
    if GetSpellInfo and GetSpellInfo(name) then return name end
  end
end

local function start()
  NUFProbeDB = NUFProbeDB or {}
  db = NUFProbeDB
  db.results = db.results or {}
  local version, build, _, interface = GetBuildInfo()
  db.meta = {
    client = tostring(version) .. " (" .. tostring(build) .. ")", interface = interface,
    char = UnitName("player"), class = select(2, UnitClass("player")), started = date("%Y-%m-%d %H:%M"),
    api = {
      issecretvalue = issecretvalue ~= nil,
      CreateUnitHealPredictionCalculator = CreateUnitHealPredictionCalculator ~= nil,
      UnitGetDetailedHealPrediction = UnitGetDetailedHealPrediction ~= nil,
      UnitGetIncomingHeals = UnitGetIncomingHeals ~= nil,
      UnitHealthPercent = UnitHealthPercent ~= nil,
      C_Spell_IsSpellInRange = C_Spell ~= nil and C_Spell.IsSpellInRange ~= nil,
      IsSpellInRange = IsSpellInRange ~= nil,
      C_UnitAuras = C_UnitAuras ~= nil,
      SetAlphaFromBoolean = UIParent.SetAlphaFromBoolean ~= nil,
      UnitHealthMissing = UnitHealthMissing ~= nil,
      C_CurveUtil = C_CurveUtil ~= nil,
      AuraContainer = (function() local ok, c = pcall(CreateFrame, "AuraContainer", nil, UIParent, "CustomAuraContainerTemplate") if ok and c then c:Hide() end return ok and c ~= nil end)(),
      GetAuraDuration = C_UnitAuras ~= nil and C_UnitAuras.GetAuraDuration ~= nil,
      ClampMode = Enum ~= nil and Enum.UnitIncomingHealClampMode ~= nil,
    },
  }

  local holder = CreateFrame("Frame", nil, UIParent)
  holder:Hide()
  fs = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  bar = CreateFrame("StatusBar", nil, holder)
  if CreateUnitHealPredictionCalculator then calc = CreateUnitHealPredictionCalculator() end
  healName = findHeal()
  db.meta.heal = healName or "none"

  C_Timer.NewTicker(1, function() pcall(tick) end)
end

-- protected actions blocked for this addon (there should be none)
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ADDON_ACTION_BLOCKED")
events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
events:SetScript("OnEvent", function(_, event, who, what)
  if event == "PLAYER_LOGIN" then
    start()
  elseif who == ADDON and db then
    db.blocked = db.blocked or {}
    db.blocked[#db.blocked + 1] = event .. " " .. tostring(what)
  end
end)

SLASH_NUFPROBE1 = "/nufprobe"
SlashCmdList.NUFPROBE = function(msg)
  if not db then return end
  if strtrim(msg or "") == "reset" then
    wipe(db.results)
    db.samples = 0
    print("|cffb6cb53NodoUnitFrames Probe|r: started over.")
    return
  end
  local n, seen = 0, {}
  for key in pairs(db.results) do
    n = n + 1
    seen[key:match("^(%S+)")] = true
  end
  local list = {}
  for s in pairs(seen) do list[#list + 1] = s end
  table.sort(list)
  print(string.format("|cffb6cb53NodoUnitFrames Probe|r: %d answers from %d samples. Situations: %s. /reload saves them.",
    n, db.samples or 0, #list > 0 and table.concat(list, ", ") or "none yet"))
end
